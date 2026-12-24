use std::time::Duration;

use serde::Deserialize;

use crate::RecoveryError;
use crate::actions::run_bounded_command;
use crate::context::{MAX_COMMAND_BYTES, RecoveryPaths, validate_check_id};

const DOCTOR_TIMEOUT: Duration = Duration::from_secs(25);

#[derive(Debug, Clone, Deserialize, Default)]
#[serde(default)]
pub struct DoctorReport {
    pub schema: u32,
    pub summary: DoctorSummary,
    pub checks: Vec<CheckRecord>,
    pub actions: Vec<ActionRecord>,
    pub notes: Vec<String>,
}

#[derive(Debug, Clone, Deserialize, Default)]
#[serde(default)]
pub struct DoctorSummary {
    pub ok: usize,
    pub info: usize,
    pub warning: usize,
    pub error: usize,
    pub skipped: usize,
    pub fixed: usize,
}

impl DoctorSummary {
    #[must_use]
    pub fn total(&self) -> usize {
        self.ok + self.info + self.warning + self.error + self.skipped
    }

    #[must_use]
    pub fn issues(&self) -> usize {
        self.error + self.warning
    }

    #[must_use]
    pub fn health_ratio(&self) -> f32 {
        let active = self.total().saturating_sub(self.skipped);
        if active == 0 {
            return 1.0;
        }
        let weighted = (self.ok + self.info) as f32 + (self.warning as f32 * 0.5);
        (weighted / active as f32).clamp(0.0, 1.0)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum CheckStatus {
    Ok,
    Info,
    Warning,
    Error,
    Skipped,
    #[default]
    #[serde(other)]
    Unknown,
}

impl CheckStatus {
    #[must_use]
    pub fn is_issue(self) -> bool {
        matches!(self, Self::Error | Self::Warning)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum FixKind {
    Auto,
    Explicit,
    #[default]
    #[serde(other)]
    Manual,
}

#[derive(Debug, Clone, Deserialize, Default)]
#[serde(default)]
pub struct FixSpec {
    pub kind: FixKind,
    pub route: String,
    pub label: String,
    pub action: String,
    pub command: String,
    pub ui: String,
    #[serde(rename = "uiTarget")]
    pub ui_target: String,
}

#[derive(Debug, Clone, Deserialize, Default)]
#[serde(default)]
pub struct CheckRecord {
    pub id: String,
    pub category: String,
    pub title: String,
    pub status: CheckStatus,
    pub detail: String,
    pub evidence: Vec<String>,
    #[serde(rename = "blockedBy")]
    pub blocked_by: Vec<String>,
    pub fix: Option<FixSpec>,
    pub fixed: bool,
    pub docs: String,
}

#[derive(Debug, Clone, Deserialize, Default)]
#[serde(default)]
pub struct ActionRecord {
    pub id: String,
    pub changed: bool,
    #[serde(rename = "dryRun")]
    pub dry_run: bool,
    pub message: String,
}

#[must_use]
pub fn is_safe_fix(spec: &FixSpec) -> bool {
    spec.kind == FixKind::Auto
}

pub async fn run_scan(paths: &RecoveryPaths) -> Result<DoctorReport, RecoveryError> {
    let args = ["--json"];
    run_doctor(paths, &args).await
}

pub async fn run_fix(paths: &RecoveryPaths, check_id: &str) -> Result<DoctorReport, RecoveryError> {
    let valid_id = validate_check_id(check_id)?;
    let args = ["--json", "--fix", valid_id];
    run_doctor(paths, &args).await
}

pub async fn run_auto_fix(paths: &RecoveryPaths) -> Result<DoctorReport, RecoveryError> {
    let args = ["--json", "--auto-fix"];
    run_doctor(paths, &args).await
}

async fn run_doctor(paths: &RecoveryPaths, flags: &[&str]) -> Result<DoctorReport, RecoveryError> {
    if !paths.doctor_script.is_file() {
        return Err(RecoveryError::Message(format!(
            "doctor script missing: {}",
            paths.doctor_script.display()
        )));
    }
    let script = paths.doctor_script.to_string_lossy();
    let mut argv: Vec<&str> = Vec::with_capacity(flags.len() + 1);
    argv.push(&script);
    argv.extend_from_slice(flags);

    // Doctor returns exit code 1 when checks report warnings/errors while still emitting valid JSON.
    let output =
        run_bounded_command("python3", &argv, DOCTOR_TIMEOUT, MAX_COMMAND_BYTES, true).await?;
    if output.code != 0 && output.code != 1 {
        let snippet: String = output.stderr.trim().chars().take(240).collect();
        return Err(RecoveryError::CommandFailed {
            program: "shell-doctor.py".into(),
            code: output.code,
            stderr: snippet,
        });
    }
    let report: DoctorReport = serde_json::from_str(&output.stdout)?;
    if report.schema != 1 {
        return Err(RecoveryError::Message(format!(
            "unsupported doctor JSON schema version: {}",
            report.schema
        )));
    }
    Ok(report)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_schema_one_report_and_blocked_by() {
        let json = r#"{
            "schema": 1,
            "summary": {"ok": 1, "info": 1, "warning": 1, "error": 1, "skipped": 1, "fixed": 1},
            "checks": [
                {
                    "id": "install.qml-libraries",
                    "category": "Install",
                    "title": "Missing shared library",
                    "status": "error",
                    "detail": "libprotobuf.so.36.2.0 missing",
                    "evidence": ["libcaelestia-quickshareplugin.so"],
                    "fix": {"kind": "manual", "route": "manual", "label": "Rebuild", "command": "caelestia update"}
                },
                {
                    "id": "plugins.load-errors",
                    "category": "Plugins",
                    "title": "Plugin failed to load",
                    "status": "skipped",
                    "blockedBy": ["install.qml-libraries"]
                },
                {
                    "id": "env.session",
                    "category": "Environment",
                    "status": "info"
                },
                {
                    "id": "resources.disk",
                    "category": "Resources",
                    "status": "warning"
                },
                {
                    "id": "future.check",
                    "category": "Other",
                    "status": "totally_new_status"
                }
            ],
            "actions": [
                {"id": "services.failed-units", "changed": true, "dryRun": false, "message": "Reset"}
            ],
            "notes": ["Safe mode is active"]
        }"#;
        let report: DoctorReport = serde_json::from_str(json).unwrap_or_default();
        assert_eq!(report.schema, 1);
        assert_eq!(report.summary.total(), 5);
        assert_eq!(report.summary.issues(), 2);
        assert!((report.summary.health_ratio() - 0.625).abs() < 0.001);
        assert_eq!(report.checks[1].status, CheckStatus::Skipped);
        assert_eq!(report.checks[1].blocked_by, vec!["install.qml-libraries"]);
        assert_eq!(report.checks[2].status, CheckStatus::Info);
        assert_eq!(report.checks[3].status, CheckStatus::Warning);
        assert_eq!(report.checks[4].status, CheckStatus::Unknown);
        assert!(report.actions[0].changed);
        assert!(!report.actions[0].dry_run);
        assert_eq!(
            report.checks[0].fix.as_ref().map(|f| f.kind),
            Some(FixKind::Manual)
        );
    }
}
