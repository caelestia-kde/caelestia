use std::collections::HashMap;
use std::fs;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use std::time::Duration;

use recovery_core::RecoveryError;
use recovery_core::actions::run_bounded_command;
use recovery_core::context::{
    RecoveryPaths, ensure_private_dir, read_bounded, resolve_allowed_path,
    try_acquire_instance_lock,
};
use recovery_core::doctor;

static COUNTER: AtomicU64 = AtomicU64::new(0);

struct TempDir(PathBuf);

impl TempDir {
    fn new(label: &str) -> Result<Self, std::io::Error> {
        let id = COUNTER.fetch_add(1, Ordering::Relaxed);
        let dir = std::env::temp_dir().join(format!(
            "caelestia-recovery-it-{label}-{}-{id}",
            std::process::id()
        ));
        if dir.exists() {
            fs::remove_dir_all(&dir)?;
        }
        fs::create_dir_all(&dir)?;
        Ok(Self(dir))
    }

    fn path(&self) -> &Path {
        &self.0
    }
}

impl Drop for TempDir {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn private_runtime_dir_enforces_0700_and_rejects_symlink() -> Result<(), Box<dyn std::error::Error>>
{
    let tmp = TempDir::new("rt")?;
    let private_dir = tmp.path().join("run-dir");
    ensure_private_dir(&private_dir)?;
    let mode = fs::symlink_metadata(&private_dir)?.permissions().mode() & 0o777;
    assert_eq!(mode, 0o700);

    let real = tmp.path().join("real");
    let link = tmp.path().join("link");
    fs::create_dir_all(&real)?;
    symlink(&real, &link)?;
    assert!(matches!(
        ensure_private_dir(&link),
        Err(RecoveryError::UnsafePath { .. })
    ));
    Ok(())
}

#[test]
fn instance_lock_is_exclusive_and_rejects_symlink() -> Result<(), Box<dyn std::error::Error>> {
    let tmp = TempDir::new("lock")?;
    let rt = tmp.path().join("rt");

    let first = try_acquire_instance_lock(&rt)?;
    assert!(first.is_some());
    let second = try_acquire_instance_lock(&rt)?;
    assert!(second.is_none());
    drop(first);

    let third = try_acquire_instance_lock(&rt)?;
    assert!(third.is_some());
    drop(third);

    let rt_sym = tmp.path().join("rt-sym");
    ensure_private_dir(&rt_sym)?;
    let target = tmp.path().join("victim");
    fs::write(&target, "")?;
    symlink(&target, rt_sym.join("recovery.lock"))?;
    assert!(matches!(
        try_acquire_instance_lock(&rt_sym),
        Err(RecoveryError::UnsafePath { .. })
    ));
    Ok(())
}

#[test]
fn resolve_allowed_path_blocks_traversal_and_uri_schemes() -> Result<(), Box<dyn std::error::Error>>
{
    let tmp = TempDir::new("paths")?;
    let allowed = tmp.path().join("allowed");
    let outside = tmp.path().join("outside");
    fs::create_dir_all(&allowed)?;
    fs::create_dir_all(&outside)?;
    let ok_file = allowed.join("report.txt");
    let bad_file = outside.join("secret.txt");
    fs::write(&ok_file, "ok")?;
    fs::write(&bad_file, "nope")?;

    let escape_link = allowed.join("escape");
    symlink(&bad_file, &escape_link)?;

    let roots = vec![allowed.clone()];
    assert!(resolve_allowed_path(&ok_file, &roots).is_ok());
    assert!(resolve_allowed_path(&allowed.join("../outside/secret.txt"), &roots).is_err());
    assert!(resolve_allowed_path(&escape_link, &roots).is_err());
    assert!(resolve_allowed_path(Path::new("https://example.com"), &roots).is_err());
    assert!(resolve_allowed_path(Path::new("file:///etc/passwd"), &roots).is_err());
    assert!(resolve_allowed_path(Path::new("relative/path"), &roots).is_err());
    Ok(())
}

#[test]
fn read_bounded_rejects_oversized_files() -> Result<(), Box<dyn std::error::Error>> {
    let tmp = TempDir::new("bounded")?;
    let file = tmp.path().join("big.txt");
    fs::write(&file, "abcdefghij")?;
    assert_eq!(read_bounded(&file, 10)?, "abcdefghij");
    assert!(matches!(
        read_bounded(&file, 9),
        Err(RecoveryError::TooLarge { .. })
    ));
    Ok(())
}

#[tokio::test]
async fn runs_doctor_stub_with_valid_json() -> Result<(), Box<dyn std::error::Error>> {
    let tmp = TempDir::new("doctor")?;
    let cfg_dir = tmp.path().join("qs");
    let scripts = cfg_dir.join("scripts");
    fs::create_dir_all(&scripts)?;
    fs::write(cfg_dir.join("shell.qml"), "")?;
    fs::write(
        scripts.join("shell-doctor.py"),
        r#"import json, sys
print(json.dumps({
    "schema": 1,
    "summary": {"ok": 0, "info": 0, "warning": 0, "error": 1, "skipped": 0, "fixed": 0},
    "checks": [{"id": "install.qml-libraries", "category": "Install", "title": "Missing lib", "status": "error"}],
    "notes": []
}))
sys.exit(1)
"#,
    )?;

    let mut env = HashMap::new();
    env.insert("HOME".into(), tmp.path().display().to_string());
    env.insert(
        "CAELESTIA_SHELL_CONFIG".into(),
        cfg_dir.join("shell.qml").display().to_string(),
    );
    let paths = RecoveryPaths::from_env_map(&env)?;
    let report = doctor::run_scan(&paths).await?;
    assert_eq!(report.schema, 1);
    assert_eq!(report.summary.error, 1);
    assert_eq!(report.checks[0].id, "install.qml-libraries");
    Ok(())
}

#[tokio::test]
async fn doctor_exit_code_2_surfaces_stderr() -> Result<(), Box<dyn std::error::Error>> {
    let tmp = TempDir::new("doctor-exit2")?;
    let cfg_dir = tmp.path().join("qs");
    let scripts = cfg_dir.join("scripts");
    fs::create_dir_all(&scripts)?;
    fs::write(cfg_dir.join("shell.qml"), "")?;
    fs::write(
        scripts.join("shell-doctor.py"),
        "import sys\nprint('bad check id', file=sys.stderr)\nsys.exit(2)\n",
    )?;
    let mut env = HashMap::new();
    env.insert("HOME".into(), tmp.path().display().to_string());
    env.insert(
        "CAELESTIA_SHELL_CONFIG".into(),
        cfg_dir.join("shell.qml").display().to_string(),
    );
    let paths = RecoveryPaths::from_env_map(&env)?;
    let err = doctor::run_scan(&paths).await;
    assert!(matches!(
        err,
        Err(RecoveryError::CommandFailed { code: 2, ref stderr, .. }) if stderr.contains("bad check id")
    ));
    Ok(())
}

#[tokio::test]
async fn doctor_rejects_missing_schema() -> Result<(), Box<dyn std::error::Error>> {
    let tmp = TempDir::new("doctor-schema0")?;
    let cfg_dir = tmp.path().join("qs");
    let scripts = cfg_dir.join("scripts");
    fs::create_dir_all(&scripts)?;
    fs::write(cfg_dir.join("shell.qml"), "")?;
    fs::write(scripts.join("shell-doctor.py"), "print('{}')\n")?;
    let mut env = HashMap::new();
    env.insert("HOME".into(), tmp.path().display().to_string());
    env.insert(
        "CAELESTIA_SHELL_CONFIG".into(),
        cfg_dir.join("shell.qml").display().to_string(),
    );
    let paths = RecoveryPaths::from_env_map(&env)?;
    assert!(doctor::run_scan(&paths).await.is_err());
    Ok(())
}

#[tokio::test]
async fn run_bounded_command_handles_large_stderr_and_timeout()
-> Result<(), Box<dyn std::error::Error>> {
    let out = run_bounded_command(
        "python3",
        &[
            "-c",
            "import sys; sys.stderr.write('e' * 131072); sys.stdout.write('o' * 1024)",
        ],
        Duration::from_secs(5),
        256 * 1024,
        false,
    )
    .await?;
    assert_eq!(out.stderr.len(), 131_072);
    assert_eq!(out.stdout.len(), 1024);

    let timed = run_bounded_command(
        "python3",
        &["-c", "import time; time.sleep(10)"],
        Duration::from_secs(1),
        1024,
        false,
    )
    .await;
    assert!(matches!(timed, Err(RecoveryError::Timeout { .. })));
    Ok(())
}
