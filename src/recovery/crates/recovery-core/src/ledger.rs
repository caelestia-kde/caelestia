use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;

use chrono::{DateTime, Local};

use crate::context::{MAX_STATE_BYTES, RecoveryPaths, read_bounded};

pub const SAFE_MODE_AFTER: u32 = 3;
const CRASH_LOOP_COUNT: u32 = 2;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RecoveryRecord {
    pub kind: String,
    pub detail: String,
    pub acknowledged: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CrashRecord {
    pub epoch: u64,
    pub result: String,
    pub status: String,
    pub detail: String,
}

#[derive(Debug, Clone, Default)]
pub struct LedgerSnapshot {
    pub build: String,
    pub recovery: Option<RecoveryRecord>,
    pub crash: Option<CrashRecord>,
    pub streak_count: u32,
    pub healthy_at: Option<u64>,
    pub safe_mode: bool,
    pub crash_folders: Vec<(u64, PathBuf)>,
}

#[derive(Debug, Clone, Default)]
pub struct UnitStatus {
    pub active_state: String,
    pub sub_state: String,
}

impl UnitStatus {
    #[must_use]
    pub fn is_running(&self) -> bool {
        self.active_state == "active"
    }

    #[must_use]
    pub fn from_systemctl_output(raw: &str) -> Self {
        let mut map = HashMap::new();
        for line in raw.lines() {
            if let Some((k, v)) = line.split_once('=') {
                map.insert(k.trim(), v.trim());
            }
        }
        Self {
            active_state: map.get("ActiveState").copied().unwrap_or_default().into(),
            sub_state: map.get("SubState").copied().unwrap_or_default().into(),
        }
    }
}

#[must_use]
pub fn read_ledger(paths: &RecoveryPaths) -> LedgerSnapshot {
    let read = |name: &str| {
        read_bounded(&paths.health_dir.join(name), MAX_STATE_BYTES)
            .ok()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
    };
    let build = read_bounded(&paths.install_dir.join(".current_commit"), MAX_STATE_BYTES)
        .ok()
        .map(|s| s.trim().chars().take(7).collect::<String>())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "unknown".into());
    let streak_count = read("shell-streak").map(|s| parse_streak(&s)).unwrap_or(0);
    let healthy_at = read("shell-healthy").and_then(|s| s.split('|').next()?.parse::<u64>().ok());

    LedgerSnapshot {
        build,
        recovery: read("shell-recovery").and_then(|s| parse_recovery(&s)),
        crash: read("shell-crash").and_then(|s| parse_crash(&s)),
        streak_count,
        healthy_at,
        safe_mode: paths.health_dir.join("safe-mode").exists(),
        crash_folders: list_crash_folders(paths),
    }
}

#[must_use]
pub fn parse_recovery(line: &str) -> Option<RecoveryRecord> {
    let mut parts = line.trim().splitn(4, '|');
    let kind = parts.next()?.to_string();
    if kind.is_empty() {
        return None;
    }
    let detail = parts.next().unwrap_or_default().to_string();
    let _epoch = parts.next();
    let acknowledged = parts.next() == Some("1");
    Some(RecoveryRecord {
        kind,
        detail,
        acknowledged,
    })
}

#[must_use]
pub fn parse_crash(line: &str) -> Option<CrashRecord> {
    let mut parts = line.trim().splitn(4, '|');
    let epoch = parts.next()?.parse::<u64>().ok()?;
    let result = parts.next().unwrap_or_default().to_string();
    let status = parts.next().unwrap_or_default().to_string();
    let detail = parts.next().unwrap_or_default().to_string();
    Some(CrashRecord {
        epoch,
        result,
        status,
        detail,
    })
}

#[must_use]
pub fn parse_streak(line: &str) -> u32 {
    line.trim()
        .split('|')
        .next()
        .and_then(|s| s.parse::<u32>().ok())
        .unwrap_or(0)
}

#[must_use]
pub fn crash_text(result: &str, status: &str) -> String {
    match result {
        "timeout" => "timed out".into(),
        "signal" => match status.parse::<u32>() {
            Ok(4) => "illegal instruction (SIGILL)".into(),
            Ok(6) => "aborted (SIGABRT)".into(),
            Ok(7) => "bus error (SIGBUS)".into(),
            Ok(8) => "floating point error (SIGFPE)".into(),
            Ok(11) => "segmentation fault (SIGSEGV)".into(),
            _ => format!("killed by signal {status}"),
        },
        _ => format!("exited with status {status}"),
    }
}

#[must_use]
pub fn recovery_text(kind: &str, detail: &str) -> (String, String) {
    match kind {
        "rolled-back" => {
            let body = if detail.is_empty() {
                "The new build did not start, so the previous one was put back. Nothing you had was deleted.".into()
            } else {
                format!(
                    "The new build did not start, so the previous one ({detail}) was put back. Nothing you had was deleted."
                )
            };
            ("Caelestia rolled back the update".into(), body)
        }
        "native-crash" => (
            format!("Caelestia restarted without plugins after crashing {CRASH_LOOP_COUNT} times"),
            format!(
                "The shell crashed {CRASH_LOOP_COUNT} times in a row, so it was started with plugins turned off. Nothing was deleted and your settings are unchanged."
            ),
        ),
        "safe-mode" => (
            "Caelestia needed safe mode".into(),
            format!(
                "The shell failed to start {SAFE_MODE_AFTER} times in a row, so it was started with plugins turned off. Nothing was deleted and your settings are unchanged."
            ),
        ),
        _ => (
            if kind.is_empty() {
                "Caelestia recovered".into()
            } else {
                kind.into()
            },
            if detail.is_empty() {
                "The shell had to recover from a problem.".into()
            } else {
                detail.into()
            },
        ),
    }
}

#[must_use]
pub fn format_epoch(epoch: u64) -> String {
    let Ok(secs) = i64::try_from(epoch) else {
        return epoch.to_string();
    };
    DateTime::from_timestamp(secs, 0)
        .map(|dt| {
            dt.with_timezone(&Local)
                .format("%d %b %Y, %H:%M")
                .to_string()
        })
        .unwrap_or_else(|| epoch.to_string())
}

fn list_crash_folders(paths: &RecoveryPaths) -> Vec<(u64, PathBuf)> {
    let Ok(entries) = fs::read_dir(&paths.crashes_dir) else {
        return Vec::new();
    };
    let mut folders = Vec::new();
    for entry in entries.flatten() {
        let path = entry.path();
        let Ok(meta) = fs::symlink_metadata(&path) else {
            continue;
        };
        if !meta.is_dir() {
            continue;
        }
        let mtime = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map(|d| d.as_secs())
            .unwrap_or(0);
        folders.push((mtime, path));
    }
    folders.sort_by_key(|a| std::cmp::Reverse(a.0));
    folders.truncate(10);
    folders
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_recovery_crash_and_streak_lines() {
        let rec = parse_recovery("rolled-back|abc1234|1700000000|1");
        assert_eq!(
            rec,
            Some(RecoveryRecord {
                kind: "rolled-back".into(),
                detail: "abc1234".into(),
                acknowledged: true,
            })
        );
        let crash = parse_crash("1700000010|signal|11|boom|extra");
        assert_eq!(
            crash,
            Some(CrashRecord {
                epoch: 1_700_000_010,
                result: "signal".into(),
                status: "11".into(),
                detail: "boom|extra".into(),
            })
        );
        assert_eq!(parse_streak("4|1700000000"), 4);
        assert_eq!(parse_streak("bad"), 0);
    }

    #[test]
    fn formats_crash_and_recovery_text() {
        assert_eq!(crash_text("signal", "11"), "segmentation fault (SIGSEGV)");
        assert_eq!(crash_text("timeout", "0"), "timed out");
        assert_eq!(crash_text("exit-code", "2"), "exited with status 2");
        let (title, body) = recovery_text("rolled-back", "1234567");
        assert!(title.contains("rolled back"));
        assert!(body.contains("1234567"));
    }
}
