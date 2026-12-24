use std::ffi::OsStr;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::Stdio;
use std::time::Duration;

use tokio::io::{AsyncRead, AsyncReadExt};
use tokio::process::Command;

use crate::RecoveryError;
use crate::context::{MAX_COMMAND_BYTES, RecoveryPaths, resolve_allowed_path, validate_unit_name};
use crate::ledger::UnitStatus;

const SYSTEMCTL_TIMEOUT: Duration = Duration::from_secs(2);
const HELPER_TIMEOUT: Duration = Duration::from_secs(10);
const REPORT_TIMEOUT: Duration = Duration::from_secs(15);

pub const ISSUE_URL: &str =
    "https://github.com/caelestia-kde/caelestia/issues/new?template=crash.yml";

const TERMINALS: &[(&str, &[&str])] = &[
    ("konsole", &["-e"]),
    ("kitty", &[]),
    ("foot", &[]),
    ("alacritty", &["-e"]),
    ("wezterm", &["start", "--"]),
    ("gnome-terminal", &["--"]),
    ("xterm", &["-e"]),
];

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ShellPage {
    Settings,
    Updates,
}

#[derive(Debug, Clone)]
pub struct CommandOutput {
    pub code: i32,
    pub stdout: String,
    pub stderr: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RebuildLaunch {
    Launched(String),
    NoTerminal,
}

pub async fn run_bounded_command(
    program: &str,
    args: &[&str],
    timeout: Duration,
    max_bytes: u64,
    allow_nonzero: bool,
) -> Result<CommandOutput, RecoveryError> {
    let mut cmd = Command::new(program);
    cmd.args(args)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true);

    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {
            return Err(RecoveryError::MissingProgram(program.into()));
        }
        Err(err) => return Err(RecoveryError::Io(err)),
    };

    let stdout_pipe = child.stdout.take();
    let stderr_pipe = child.stderr.take();

    let wait_fut = async {
        let (stdout_res, stderr_res) = tokio::join!(
            read_pipe_bounded(stdout_pipe, max_bytes),
            read_pipe_bounded(stderr_pipe, max_bytes),
        );
        let stdout = stdout_res?;
        let stderr = stderr_res?;
        let status = child.wait().await?;
        Ok::<CommandOutput, RecoveryError>(CommandOutput {
            code: status.code().unwrap_or(-1),
            stdout,
            stderr,
        })
    };

    let output = tokio::time::timeout(timeout, wait_fut)
        .await
        .map_err(|_| RecoveryError::Timeout {
            program: program.into(),
            secs: timeout.as_secs(),
        })??;

    if !allow_nonzero && output.code != 0 {
        let snippet: String = output.stderr.trim().chars().take(240).collect();
        return Err(RecoveryError::CommandFailed {
            program: program.into(),
            code: output.code,
            stderr: snippet,
        });
    }
    Ok(output)
}

async fn read_pipe_bounded<R: AsyncRead + Unpin>(
    pipe: Option<R>,
    max_bytes: u64,
) -> Result<String, RecoveryError> {
    let Some(reader) = pipe else {
        return Ok(String::new());
    };
    let mut buf = Vec::new();
    reader.take(max_bytes).read_to_end(&mut buf).await?;
    Ok(String::from_utf8_lossy(&buf).into_owned())
}

pub async fn fetch_unit_status(paths: &RecoveryPaths) -> Result<UnitStatus, RecoveryError> {
    let unit = validate_unit_name(&paths.unit)?;
    let args = ["--user", "show", unit, "--property=ActiveState,SubState"];
    let output = run_bounded_command(
        "systemctl",
        &args,
        SYSTEMCTL_TIMEOUT,
        MAX_COMMAND_BYTES,
        false,
    )
    .await?;
    Ok(UnitStatus::from_systemctl_output(&output.stdout))
}

pub async fn restart_shell(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    let unit = validate_unit_name(&paths.unit)?;
    let _ = run_bounded_command(
        "systemctl",
        &["--user", "reset-failed", unit],
        SYSTEMCTL_TIMEOUT,
        MAX_COMMAND_BYTES,
        true,
    )
    .await;
    let _ = run_bounded_command(
        "systemctl",
        &["--user", "restart", unit],
        HELPER_TIMEOUT,
        MAX_COMMAND_BYTES,
        false,
    )
    .await?;
    Ok(format!("Restart requested for {unit}"))
}

pub async fn turn_plugins_back_on(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    run_health_subcommand(paths, &["safe-mode", "off"]).await?;
    let _ = run_bounded_command(
        "systemctl",
        &["--user", "unset-environment", "CAELESTIA_SAFE_MODE"],
        SYSTEMCTL_TIMEOUT,
        MAX_COMMAND_BYTES,
        true,
    )
    .await;
    restart_shell(paths).await?;
    Ok("Plugin safe mode turned off and shell restarted".into())
}

pub async fn ack_recovery(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    run_health_subcommand(paths, &["ack"]).await?;
    Ok("Recovery notice marked as read".into())
}

pub async fn clear_record(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    run_health_subcommand(paths, &["clear"]).await?;
    Ok("Recovery record cleared".into())
}

async fn run_health_subcommand(paths: &RecoveryPaths, sub: &[&str]) -> Result<(), RecoveryError> {
    if !paths.health_script.is_file() {
        return Err(RecoveryError::Message(format!(
            "health helper missing: {}",
            paths.health_script.display()
        )));
    }
    let script = paths.health_script.to_string_lossy();
    let mut args = Vec::with_capacity(sub.len() + 1);
    args.push(script.as_ref());
    args.extend_from_slice(sub);
    let _ = run_bounded_command("bash", &args, HELPER_TIMEOUT, MAX_COMMAND_BYTES, false).await?;
    Ok(())
}

pub async fn generate_crash_report(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    if !paths.crash_report_script.is_file() {
        return Err(RecoveryError::Message(format!(
            "crash report helper missing: {}",
            paths.crash_report_script.display()
        )));
    }
    let script = paths.crash_report_script.to_string_lossy();
    let output =
        run_bounded_command("bash", &[&script], REPORT_TIMEOUT, MAX_COMMAND_BYTES, false).await?;
    Ok(output.stdout)
}

pub fn open_issue_url() -> Result<(), RecoveryError> {
    spawn_xdg_open(OsStr::new(ISSUE_URL))
}

pub fn open_allowed_path(paths: &RecoveryPaths, target: &Path) -> Result<(), RecoveryError> {
    let allowed = resolve_allowed_path(target, &paths.allowed_open_roots())?;
    spawn_xdg_open(allowed.as_os_str())
}

fn spawn_xdg_open(target: &OsStr) -> Result<(), RecoveryError> {
    if target.as_encoded_bytes().starts_with(b"-") {
        return Err(RecoveryError::DisallowedTarget(
            target.to_string_lossy().into_owned(),
        ));
    }
    std::process::Command::new("xdg-open")
        .arg(target)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|err| {
            if err.kind() == std::io::ErrorKind::NotFound {
                RecoveryError::MissingProgram("xdg-open".into())
            } else {
                RecoveryError::Io(err)
            }
        })?;
    Ok(())
}

pub async fn open_shell_page(
    paths: &RecoveryPaths,
    page: ShellPage,
) -> Result<String, RecoveryError> {
    let args: &[&str] = match page {
        ShellPage::Settings => &["shell", "nexus", "open"],
        ShellPage::Updates => &["shell", "nexus", "openPage", "0", "8"],
    };
    let cli = resolve_caelestia_cli(paths);
    let _ = run_bounded_command(&cli, args, SYSTEMCTL_TIMEOUT, MAX_COMMAND_BYTES, false).await?;
    Ok("Opened page in running shell".into())
}

pub async fn copy_to_clipboard(text: String) -> Result<String, RecoveryError> {
    let candidates: &[(&str, &[&str])] =
        &[("wl-copy", &[]), ("xclip", &["-selection", "clipboard"])];
    for (prog, args) in candidates {
        let mut cmd = Command::new(prog);
        cmd.args(*args)
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .kill_on_drop(true);
        let Ok(mut child) = cmd.spawn() else {
            continue;
        };
        let copy_fut = async {
            if let Some(mut stdin) = child.stdin.take() {
                use tokio::io::AsyncWriteExt;
                let _ = stdin.write_all(text.as_bytes()).await;
                drop(stdin);
            }
            child.wait().await
        };
        if let Ok(Ok(status)) = tokio::time::timeout(Duration::from_secs(3), copy_fut).await
            && status.success()
        {
            return Ok("Copied to clipboard".into());
        }
    }
    Err(RecoveryError::Message(
        "no clipboard tool available (install wl-clipboard or xclip)".into(),
    ))
}

pub fn launch_rebuild_terminal(paths: &RecoveryPaths) -> Result<RebuildLaunch, RecoveryError> {
    let cli = resolve_caelestia_cli(paths);
    for (term, prefix) in TERMINALS {
        if !command_exists(term) {
            continue;
        }
        if std::process::Command::new(term)
            .args(*prefix)
            .arg(&cli)
            .arg("update")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .is_ok()
        {
            return Ok(RebuildLaunch::Launched((*term).into()));
        }
    }
    Ok(RebuildLaunch::NoTerminal)
}

fn resolve_caelestia_cli(paths: &RecoveryPaths) -> String {
    if command_exists("caelestia") {
        return "caelestia".into();
    }
    let user_bin = paths.home.join(".local/bin/caelestia");
    if is_executable(&user_bin) {
        return user_bin.to_string_lossy().into_owned();
    }
    let sys_bin = Path::new("/usr/bin/caelestia");
    if is_executable(sys_bin) {
        return "/usr/bin/caelestia".into();
    }
    "caelestia".into()
}

fn is_executable(path: &Path) -> bool {
    fs::metadata(path).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
}

fn command_exists(name: &str) -> bool {
    let Some(path_var) = std::env::var_os("PATH") else {
        return false;
    };
    std::env::split_paths(&path_var).any(|dir| is_executable(&dir.join(name)))
}
