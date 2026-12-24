use std::collections::HashMap;
use std::fs::{self, File, OpenOptions};
use std::io::Read;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};

use rustix::fs::{FlockOperation, OFlags, flock};
use rustix::process::getuid;

use crate::RecoveryError;

pub const MAX_STATE_BYTES: u64 = 256 * 1024;
pub const MAX_COMMAND_BYTES: u64 = 4 * 1024 * 1024;

#[derive(Debug, Clone)]
pub struct RecoveryPaths {
    pub home: PathBuf,
    pub health_dir: PathBuf,
    pub crashes_dir: PathBuf,
    pub runtime_dir: Option<PathBuf>,
    pub unit: String,
    pub shell_config: PathBuf,
    pub config_dir: PathBuf,
    pub health_script: PathBuf,
    pub doctor_script: PathBuf,
    pub crash_report_script: PathBuf,
    pub caelestia_config_dir: PathBuf,
    pub shell_json: PathBuf,
    pub kdeglobals: PathBuf,
    pub scheme_json: PathBuf,
    pub tokens_json: PathBuf,
    pub install_dir: PathBuf,
}

impl RecoveryPaths {
    pub fn from_env() -> Result<Self, RecoveryError> {
        let env: HashMap<String, String> = std::env::vars().collect();
        Self::from_env_map(&env)
    }

    pub fn from_env_map(env: &HashMap<String, String>) -> Result<Self, RecoveryError> {
        let home = non_empty(env, "HOME")
            .map(PathBuf::from)
            .or_else(dirs::home_dir)
            .ok_or_else(|| RecoveryError::Message("cannot determine HOME directory".into()))?;
        let config_home = non_empty(env, "XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".config"));
        let state_home = non_empty(env, "XDG_STATE_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".local/state"));
        let cache_home = non_empty(env, "XDG_CACHE_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home.join(".cache"));
        let health_dir = non_empty(env, "CAELESTIA_HEALTH_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|| state_home.join("caelestia"));
        let crashes_dir = non_empty(env, "CAELESTIA_CRASHES_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|| cache_home.join("quickshell/crashes"));
        let runtime_dir = non_empty(env, "XDG_RUNTIME_DIR").map(PathBuf::from);
        let raw_unit = non_empty(env, "CAELESTIA_HEALTH_UNIT").unwrap_or("caelestia-shell.service");
        let unit = validate_unit_name(raw_unit)?.to_string();

        let shell_config = resolve_shell_config(env, &home);
        let config_dir = shell_config
            .parent()
            .map(Path::to_path_buf)
            .unwrap_or_else(|| home.join(".config/quickshell/caelestia"));
        let scripts_dir = config_dir.join("scripts");
        let health_script = non_empty(env, "CAELESTIA_SHELL_HEALTH")
            .map(PathBuf::from)
            .unwrap_or_else(|| scripts_dir.join("shell-health.sh"));
        let doctor_script = scripts_dir.join("shell-doctor.py");
        let crash_report_script = scripts_dir.join("crash-report.sh");

        let state_install = config_home.join("quickshell/caelestia");
        let install_dir = if has_install_marker(&state_install) {
            state_install
        } else if has_install_marker(&config_dir) {
            config_dir.clone()
        } else {
            state_install
        };

        let caelestia_config_dir = config_home.join("caelestia");
        let shell_json = caelestia_config_dir.join("shell.json");
        let kdeglobals = config_home.join("kdeglobals");
        let scheme_json = state_home.join("caelestia/scheme.json");
        let tokens_json = caelestia_config_dir.join("shell-tokens.json");

        Ok(Self {
            home,
            health_dir,
            crashes_dir,
            runtime_dir,
            unit,
            shell_config,
            config_dir,
            health_script,
            doctor_script,
            crash_report_script,
            caelestia_config_dir,
            shell_json,
            kdeglobals,
            scheme_json,
            tokens_json,
            install_dir,
        })
    }

    #[must_use]
    pub fn private_runtime_dir(&self) -> PathBuf {
        match &self.runtime_dir {
            Some(rt) => rt.join("caelestia"),
            None => self.health_dir.join("run"),
        }
    }

    #[must_use]
    pub fn allowed_open_roots(&self) -> Vec<PathBuf> {
        vec![
            self.caelestia_config_dir.clone(),
            self.health_dir.clone(),
            self.crashes_dir.clone(),
            self.config_dir.clone(),
        ]
    }
}

fn non_empty<'a>(env: &'a HashMap<String, String>, key: &str) -> Option<&'a str> {
    env.get(key).map(String::as_str).filter(|v| !v.is_empty())
}

fn has_install_marker(dir: &Path) -> bool {
    dir.join(".current_commit").exists() || dir.join(".current_version").exists()
}

fn resolve_shell_config(env: &HashMap<String, String>, home: &Path) -> PathBuf {
    if let Some(explicit) = non_empty(env, "CAELESTIA_SHELL_CONFIG") {
        return PathBuf::from(explicit);
    }
    let system = PathBuf::from("/etc/xdg/quickshell/caelestia/shell.qml");
    if system.is_file() {
        return system;
    }
    home.join(".config/quickshell/caelestia/shell.qml")
}

pub fn validate_unit_name(unit: &str) -> Result<&str, RecoveryError> {
    let Some(stem) = unit.strip_suffix(".service") else {
        return Err(RecoveryError::InvalidIdentifier(unit.to_string()));
    };
    if stem.is_empty()
        || stem.starts_with('-')
        || !stem
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'.' | b'@' | b'-'))
    {
        return Err(RecoveryError::InvalidIdentifier(unit.to_string()));
    }
    Ok(unit)
}

pub fn validate_check_id(id: &str) -> Result<&str, RecoveryError> {
    if id.is_empty()
        || id.starts_with('-')
        || !id.bytes().all(|b| {
            b.is_ascii_lowercase() || b.is_ascii_digit() || matches!(b, b'.' | b'_' | b'-')
        })
    {
        return Err(RecoveryError::InvalidIdentifier(id.to_string()));
    }
    Ok(id)
}

pub fn ensure_private_dir(dir: &Path) -> Result<PathBuf, RecoveryError> {
    if let Ok(meta) = fs::symlink_metadata(dir) {
        if meta.file_type().is_symlink() {
            return Err(RecoveryError::UnsafePath {
                path: dir.to_path_buf(),
                reason: "path is a symlink",
            });
        }
        if !meta.file_type().is_dir() {
            return Err(RecoveryError::UnsafePath {
                path: dir.to_path_buf(),
                reason: "path is not a directory",
            });
        }
    } else {
        fs::create_dir_all(dir)?;
    }

    let meta = fs::symlink_metadata(dir)?;
    if meta.file_type().is_symlink() || !meta.file_type().is_dir() {
        return Err(RecoveryError::UnsafePath {
            path: dir.to_path_buf(),
            reason: "directory changed unexpectedly",
        });
    }
    let expected_uid = getuid().as_raw();
    if meta.uid() != expected_uid {
        return Err(RecoveryError::UnsafePath {
            path: dir.to_path_buf(),
            reason: "directory is not owned by the current user",
        });
    }
    fs::set_permissions(dir, fs::Permissions::from_mode(0o700))?;
    Ok(dir.to_path_buf())
}

pub struct InstanceLock {
    _file: File,
}

pub fn try_acquire_instance_lock(
    runtime_dir: &Path,
) -> Result<Option<InstanceLock>, RecoveryError> {
    let dir = ensure_private_dir(runtime_dir)?;
    let lock_path = dir.join("recovery.lock");
    if let Ok(meta) = fs::symlink_metadata(&lock_path)
        && meta.file_type().is_symlink()
    {
        return Err(RecoveryError::UnsafePath {
            path: lock_path,
            reason: "lock file is a symlink",
        });
    }

    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .mode(0o600)
        .custom_flags(OFlags::NOFOLLOW.bits() as i32)
        .open(&lock_path)?;

    let meta = file.metadata()?;
    if meta.uid() != getuid().as_raw() {
        return Err(RecoveryError::UnsafePath {
            path: lock_path,
            reason: "lock file is not owned by the current user",
        });
    }
    file.set_permissions(fs::Permissions::from_mode(0o600))?;

    match flock(&file, FlockOperation::NonBlockingLockExclusive) {
        Ok(()) => Ok(Some(InstanceLock { _file: file })),
        Err(rustix::io::Errno::WOULDBLOCK) => Ok(None),
        Err(err) => Err(RecoveryError::Io(err.into())),
    }
}

pub fn is_regular_non_symlink(path: &Path) -> bool {
    fs::symlink_metadata(path).is_ok_and(|m| !m.file_type().is_symlink() && m.file_type().is_file())
}

pub fn read_bounded(path: &Path, max_bytes: u64) -> Result<String, RecoveryError> {
    let file = File::open(path)?;
    let mut limited = file.take(max_bytes.saturating_add(1));
    let mut buf = Vec::new();
    limited.read_to_end(&mut buf)?;
    if buf.len() as u64 > max_bytes {
        return Err(RecoveryError::TooLarge {
            path: path.display().to_string(),
            max_bytes,
        });
    }
    Ok(String::from_utf8_lossy(&buf).into_owned())
}

pub fn resolve_allowed_path(candidate: &Path, roots: &[PathBuf]) -> Result<PathBuf, RecoveryError> {
    let raw = candidate.to_string_lossy();
    if raw.is_empty() || !candidate.is_absolute() || raw.contains("://") || raw.contains('\0') {
        return Err(RecoveryError::DisallowedTarget(raw.into_owned()));
    }
    let canonical = fs::canonicalize(candidate)?;
    for root in roots {
        if let Ok(canonical_root) = fs::canonicalize(root)
            && canonical.starts_with(&canonical_root)
        {
            return Ok(canonical);
        }
    }
    Err(RecoveryError::DisallowedTarget(raw.into_owned()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_unit_names() {
        assert!(validate_unit_name("caelestia-shell.service").is_ok());
        assert!(validate_unit_name("user@1000.service").is_ok());
        assert!(validate_unit_name("bad").is_err());
        assert!(validate_unit_name("-bad.service").is_err());
        assert!(validate_unit_name("bad;rm.service").is_err());
        assert!(validate_unit_name("../evil.service").is_err());
    }

    #[test]
    fn validates_check_ids() {
        assert!(validate_check_id("install.qml-libraries").is_ok());
        assert!(validate_check_id("env.wayland_socket").is_ok());
        assert!(validate_check_id("").is_err());
        assert!(validate_check_id("--fix").is_err());
        assert!(validate_check_id("BAD.ID").is_err());
        assert!(validate_check_id("a;b").is_err());
    }

    #[test]
    fn resolves_env_overrides() {
        let mut env = HashMap::new();
        env.insert("HOME".into(), "/home/tester".into());
        env.insert(
            "CAELESTIA_HEALTH_DIR".into(),
            "/home/tester/custom-state".into(),
        );
        env.insert(
            "CAELESTIA_HEALTH_UNIT".into(),
            "custom-shell.service".into(),
        );
        let paths = RecoveryPaths::from_env_map(&env);
        assert!(paths.is_ok());
        if let Ok(p) = paths {
            assert_eq!(p.health_dir, PathBuf::from("/home/tester/custom-state"));
            assert_eq!(p.unit, "custom-shell.service");
            assert_eq!(
                p.private_runtime_dir(),
                PathBuf::from("/home/tester/custom-state/run")
            );
        }
    }
}
