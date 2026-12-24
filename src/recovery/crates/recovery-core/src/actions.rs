use std::ffi::OsStr;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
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

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum InstallOrigin {
    Package {
        manager: String,
        command: String,
    },
    Script {
        uninstall_path: PathBuf,
        install_path: Option<PathBuf>,
    },
    Unknown,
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

pub async fn stop_shell(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    let unit = validate_unit_name(&paths.unit)?;
    let _ = run_bounded_command(
        "systemctl",
        &["--user", "stop", unit],
        HELPER_TIMEOUT,
        MAX_COMMAND_BYTES,
        false,
    )
    .await?;
    Ok(format!("Stopped {unit}"))
}

pub async fn kill_shell(paths: &RecoveryPaths) -> Result<String, RecoveryError> {
    let unit = validate_unit_name(&paths.unit)?;
    let _ = run_bounded_command(
        "systemctl",
        &["--user", "kill", "--signal=SIGKILL", unit],
        HELPER_TIMEOUT,
        MAX_COMMAND_BYTES,
        false,
    )
    .await?;
    Ok(format!("Sent SIGKILL to {unit}"))
}

pub async fn probe_install_origin(paths: &RecoveryPaths) -> InstallOrigin {
    let managers = [
        (
            "pacman",
            vec!["-Q", "caelestia-kde"],
            "sudo pacman -Rns caelestia-kde",
        ),
        (
            "rpm",
            vec!["-q", "caelestia-kde"],
            "sudo dnf remove caelestia-kde",
        ),
        (
            "dpkg-query",
            vec!["-W", "-f=${Status}", "caelestia-kde"],
            "sudo apt-get remove caelestia-kde",
        ),
    ];
    for (tool, args, remove_cmd) in managers {
        if !command_exists(tool) {
            continue;
        }
        if let Ok(out) =
            run_bounded_command(tool, &args, SYSTEMCTL_TIMEOUT, MAX_COMMAND_BYTES, false).await
            && (tool != "dpkg-query" || out.stdout.trim() == "install ok installed")
        {
            return InstallOrigin::Package {
                manager: tool.into(),
                command: remove_cmd.into(),
            };
        }
    }

    if let Some(explicit) = std::env::var_os("CAELESTIA_DIR") {
        let dir = PathBuf::from(explicit);
        if let Some(origin) = verify_checkout_scripts(&dir, false).await {
            return origin;
        }
    }

    let mut candidates = Vec::new();
    if let Ok(raw) = crate::context::read_bounded(
        &paths.config_dir.join(".checkout"),
        crate::context::MAX_STATE_BYTES,
    ) {
        let trimmed = raw.trim();
        if !trimmed.is_empty() {
            candidates.push(PathBuf::from(trimmed));
        }
    }
    candidates.push(paths.home.join("caelestia"));
    candidates.push(paths.home.join("caelestia-kde"));
    candidates.push(paths.home.join(".config/caelestia-update/repo"));
    candidates.push(paths.home.join(".cache/caelestia-update-repo"));

    for dir in candidates {
        if let Some(origin) = verify_checkout_scripts(&dir, true).await {
            return origin;
        }
    }
    InstallOrigin::Unknown
}

async fn verify_checkout_scripts(dir: &Path, check_remote: bool) -> Option<InstallOrigin> {
    if !dir.is_absolute() || !is_real_dir(dir) {
        return None;
    }
    let scripts_dir = dir.join("scripts");
    let uninstall = dir.join("uninstall.sh");
    let setup = scripts_dir.join("setup.sh");
    if !is_real_dir(&scripts_dir)
        || !is_regular_non_symlink(&uninstall)
        || !is_regular_non_symlink(&setup)
    {
        return None;
    }
    if check_remote && !matches_project_remote(dir).await {
        return None;
    }
    let install = dir.join("install.sh");
    let install_path = is_regular_non_symlink(&install).then_some(install);
    Some(InstallOrigin::Script {
        uninstall_path: uninstall,
        install_path,
    })
}

fn is_real_dir(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|m| !m.file_type().is_symlink() && m.file_type().is_dir())
}

fn is_regular_non_symlink(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|m| !m.file_type().is_symlink() && m.file_type().is_file())
}

async fn matches_project_remote(dir: &Path) -> bool {
    if !command_exists("git") {
        return false;
    }
    let dir_str = dir.to_string_lossy();
    for args in [
        ["-C", dir_str.as_ref(), "remote", "get-url", "origin"],
        [
            "-C",
            dir_str.as_ref(),
            "config",
            "--get",
            "remote.origin.url",
        ],
    ] {
        if let Ok(out) =
            run_bounded_command("git", &args, SYSTEMCTL_TIMEOUT, MAX_COMMAND_BYTES, false).await
            && is_matching_project_remote(&out.stdout)
        {
            return true;
        }
    }
    false
}

pub fn is_matching_project_remote(raw: &str) -> bool {
    let trimmed = raw.trim().trim_end_matches('/');
    let stripped = trimmed.strip_suffix(".git").unwrap_or(trimmed);
    matches!(
        stripped,
        "https://github.com/ladybug-me/caelestia-kde"
            | "https://github.com/caelestia-kde/caelestia"
            | "git@github.com:ladybug-me/caelestia-kde"
            | "git@github.com:caelestia-kde/caelestia"
            | "ssh://git@github.com/ladybug-me/caelestia-kde"
            | "ssh://git@github.com/caelestia-kde/caelestia"
    )
}

pub fn launch_script_in_terminal(script: &Path) -> Result<RebuildLaunch, RecoveryError> {
    if !script.is_absolute()
        || !is_regular_non_symlink(script)
        || !script.parent().is_some_and(is_real_dir)
    {
        return Err(RecoveryError::DisallowedTarget(
            script.display().to_string(),
        ));
    }
    let script_arg = script.as_os_str();
    let args = [OsStr::new("bash"), script_arg];
    launch_in_terminal(&args)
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
    let args = [OsStr::new(&cli), OsStr::new("update")];
    launch_in_terminal(&args)
}

#[must_use]
pub fn terminal_available() -> bool {
    TERMINALS.iter().any(|(term, _)| command_exists(term))
}

#[must_use]
pub fn clipboard_available() -> bool {
    command_exists("wl-copy") || command_exists("xclip")
}

fn launch_in_terminal(cmd_args: &[&OsStr]) -> Result<RebuildLaunch, RecoveryError> {
    for (term, prefix) in TERMINALS {
        if !command_exists(term) {
            continue;
        }
        if std::process::Command::new(term)
            .args(*prefix)
            .args(cmd_args)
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_project_remote_urls() {
        assert!(is_matching_project_remote(
            "https://github.com/caelestia-kde/caelestia.git\n"
        ));
        assert!(is_matching_project_remote(
            "git@github.com:ladybug-me/caelestia-kde/"
        ));
        assert!(!is_matching_project_remote(
            "https://github.com/evil/caelestia.git"
        ));
        assert!(!is_matching_project_remote(""));
    }

    #[tokio::test]
    async fn verify_checkout_scripts_rejects_relative_and_symlink_dirs() {
        use std::sync::atomic::{AtomicU64, Ordering};
        static COUNTER: AtomicU64 = AtomicU64::new(0);
        struct TempDir(PathBuf);
        impl Drop for TempDir {
            fn drop(&mut self) {
                let _ = fs::remove_dir_all(&self.0);
            }
        }
        let id = COUNTER.fetch_add(1, Ordering::Relaxed);
        let root = TempDir(
            std::env::temp_dir().join(format!("caelestia-rec-act-{}-{id}", std::process::id())),
        );
        let real = root.0.join("real");
        let scripts = real.join("scripts");
        assert!(fs::create_dir_all(&scripts).is_ok());
        assert!(fs::write(real.join("uninstall.sh"), "").is_ok());
        assert!(fs::write(scripts.join("setup.sh"), "").is_ok());

        assert!(verify_checkout_scripts(&real, false).await.is_some());
        assert!(
            verify_checkout_scripts(Path::new("relative-dir"), false)
                .await
                .is_none()
        );

        let link = root.0.join("link");
        assert!(std::os::unix::fs::symlink(&real, &link).is_ok());
        assert!(verify_checkout_scripts(&link, false).await.is_none());
        assert!(launch_script_in_terminal(&link.join("uninstall.sh")).is_err());

        let symlinked_scripts_repo = root.0.join("sym-scripts");
        assert!(fs::create_dir_all(&symlinked_scripts_repo).is_ok());
        assert!(fs::write(symlinked_scripts_repo.join("uninstall.sh"), "").is_ok());
        assert!(
            std::os::unix::fs::symlink(&scripts, symlinked_scripts_repo.join("scripts")).is_ok()
        );
        assert!(
            verify_checkout_scripts(&symlinked_scripts_repo, false)
                .await
                .is_none()
        );
    }
}
