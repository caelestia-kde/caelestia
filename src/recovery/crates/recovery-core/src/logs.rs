use std::borrow::Cow;
use std::time::Duration;

use chrono::{DateTime, Local};
use serde::Deserialize;

use crate::RecoveryError;
use crate::actions::run_bounded_command;
use crate::context::{MAX_COMMAND_BYTES, RecoveryPaths, validate_unit_name};

const JOURNAL_TIMEOUT: Duration = Duration::from_secs(5);
const MAX_ENTRIES: usize = 200;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogSeverity {
    Error,
    Warning,
    Info,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogCategory {
    Library,
    QtMismatch,
    Qml,
    Crash,
    Unit,
    General,
}

#[derive(Debug, Clone)]
pub struct LogEntry {
    pub timestamp: String,
    pub severity: LogSeverity,
    pub category: LogCategory,
    pub summary: String,
    pub hint: String,
    pub raw: String,
}

#[derive(Debug, Clone, Default)]
pub struct LogSummary {
    pub errors: usize,
    pub warnings: usize,
    pub has_library_issue: bool,
    pub has_qt_mismatch: bool,
    pub has_crash: bool,
    pub headline: String,
    pub detail: String,
}

#[derive(Deserialize)]
struct RawJournalLine {
    #[serde(rename = "MESSAGE")]
    message: Option<serde_json::Value>,
    #[serde(rename = "PRIORITY")]
    priority: Option<String>,
    #[serde(rename = "__REALTIME_TIMESTAMP")]
    realtime_us: Option<String>,
}

#[must_use]
pub fn strip_ansi(input: &str) -> Cow<'_, str> {
    if !input.contains('\x1b') {
        return Cow::Borrowed(input);
    }
    let mut out = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    while let Some(ch) = chars.next() {
        if ch == '\x1b' && chars.peek() == Some(&'[') {
            let _ = chars.next();
            for next in chars.by_ref() {
                if next.is_ascii_alphabetic() {
                    break;
                }
            }
            continue;
        }
        out.push(ch);
    }
    Cow::Owned(out)
}

#[must_use]
pub fn parse_journal_json(raw: &str) -> Vec<LogEntry> {
    parse_journal_json_for_unit(raw, "caelestia-shell.service")
}

#[must_use]
pub fn parse_journal_json_for_unit(raw: &str, unit: &str) -> Vec<LogEntry> {
    let unit_lower = unit.to_lowercase();
    let mut entries = Vec::new();
    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let Ok(parsed) = serde_json::from_str::<RawJournalLine>(trimmed) else {
            continue;
        };
        let Some(msg_val) = parsed.message else {
            continue;
        };
        let msg = match msg_val {
            serde_json::Value::String(s) => s,
            serde_json::Value::Array(bytes) => {
                let raw_bytes: Vec<u8> = bytes
                    .into_iter()
                    .filter_map(|v| v.as_u64().and_then(|n| u8::try_from(n).ok()))
                    .collect();
                String::from_utf8_lossy(&raw_bytes).into_owned()
            }
            _ => continue,
        };
        let clean = strip_ansi(msg.trim()).into_owned();
        if clean.is_empty() {
            continue;
        }
        let ts = format_realtime_us(parsed.realtime_us.as_deref());
        let priority = parsed
            .priority
            .as_deref()
            .and_then(|p| p.parse::<u8>().ok());
        entries.push(classify_entry(ts, priority, clean, &unit_lower));
        if entries.len() >= MAX_ENTRIES {
            break;
        }
    }
    entries
}

#[must_use]
pub fn summarize_logs(entries: &[LogEntry]) -> LogSummary {
    let mut summary = LogSummary::default();
    for entry in entries {
        match entry.severity {
            LogSeverity::Error => summary.errors += 1,
            LogSeverity::Warning => summary.warnings += 1,
            LogSeverity::Info => {}
        }
        match entry.category {
            LogCategory::Library => summary.has_library_issue = true,
            LogCategory::QtMismatch => summary.has_qt_mismatch = true,
            LogCategory::Crash => summary.has_crash = true,
            LogCategory::Qml | LogCategory::Unit | LogCategory::General => {}
        }
    }

    if summary.has_library_issue {
        summary.headline = "A compiled shell library is out of date".into();
        summary.detail = "A system library changed after the shell was built. Rebuilding with 'caelestia update' links it against the installed libraries.".into();
    } else if summary.has_qt_mismatch {
        summary.headline = "Qt version mismatch detected".into();
        summary.detail = "The shell plugins were built against a different Qt version. Run 'caelestia update' to rebuild them.".into();
    } else if summary.has_crash {
        summary.headline = "The shell crashed with a native signal".into();
        summary.detail =
            "Check the crash report below or copy a full crash report before opening an issue."
                .into();
    }
    summary
}

pub async fn fetch_journal(paths: &RecoveryPaths) -> Result<Vec<LogEntry>, RecoveryError> {
    let unit = validate_unit_name(&paths.unit)?;
    let args = [
        "--user",
        "-u",
        unit,
        "-n",
        "200",
        "--no-pager",
        "-o",
        "json",
    ];
    let output = run_bounded_command(
        "journalctl",
        &args,
        JOURNAL_TIMEOUT,
        MAX_COMMAND_BYTES,
        true,
    )
    .await?;
    Ok(parse_journal_json_for_unit(&output.stdout, unit))
}

fn format_realtime_us(raw: Option<&str>) -> String {
    let Some(us) = raw.and_then(|s| s.parse::<i64>().ok()) else {
        return "--:--:--".into();
    };
    let secs = us.div_euclid(1_000_000);
    let nanos = (us.rem_euclid(1_000_000) * 1_000) as u32;
    DateTime::from_timestamp(secs, nanos)
        .map(|dt| dt.with_timezone(&Local).format("%H:%M:%S").to_string())
        .unwrap_or_else(|| "--:--:--".into())
}

fn find_missing_so(msg: &str) -> Option<&str> {
    msg.split_whitespace().rev().find_map(|token| {
        let trimmed = token.trim_matches(|c: char| matches!(c, ':' | '\'' | '"' | ',' | '(' | ')'));
        (trimmed.contains(".so") && trimmed.starts_with("lib")).then_some(trimmed)
    })
}

fn classify_entry(
    timestamp: String,
    priority: Option<u8>,
    raw: String,
    unit_lower: &str,
) -> LogEntry {
    let lower = raw.to_lowercase();
    let missing_so = find_missing_so(&raw);
    let is_missing_so = missing_so.is_some()
        && (lower.contains("not found")
            || lower.contains("no such file")
            || lower.contains("cannot open shared object")
            || lower.contains("não é possível abrir")
            || lower.contains("arquivo ou diretório inexistente")
            || lower.contains("impossible d'ouvrir")
            || lower.contains("kann nicht geöffnet werden"));

    let (severity, category, summary, hint) = if let Some(lib) =
        missing_so.filter(|_| is_missing_so)
    {
        (
            LogSeverity::Error,
            LogCategory::Library,
            format!("Missing shared library: {lib}"),
            "System packages moved past the library version the shell was linked against. Run 'caelestia update' to rebuild.".into(),
        )
    } else if lower.contains("incompatible qt library") || lower.contains("qt version mismatch") {
        (
            LogSeverity::Error,
            LogCategory::QtMismatch,
            "Qt library version mismatch".into(),
            "Rebuild the shell plugins against the installed Qt version using 'caelestia update'."
                .into(),
        )
    } else if lower.contains("type ") && lower.contains("unavailable") {
        (
            LogSeverity::Error,
            LogCategory::Library,
            raw.chars().take(120).collect(),
            "A QML module or plugin failed to load. Look for an earlier 'missing shared library' error.".into(),
        )
    } else if lower.contains("module ") && lower.contains("is not installed") {
        (
            LogSeverity::Error,
            LogCategory::Qml,
            raw.chars().take(120).collect(),
            "A QML import could not be resolved. Check the import name or QML2_IMPORT_PATH.".into(),
        )
    } else if lower.contains("sigsegv")
        || lower.contains("sigabrt")
        || lower.contains("sigill")
        || lower.contains("sigbus")
        || lower.contains("core dumped")
        || lower.contains("segmentation fault")
    {
        (
            LogSeverity::Error,
            LogCategory::Crash,
            raw.chars().take(120).collect(),
            "The shell process terminated abnormally. Copy a crash report to inspect the trace."
                .into(),
        )
    } else if lower.contains("referenceerror")
        || lower.contains("typeerror")
        || lower.contains("binding loop")
        || lower.contains("failed to load configuration")
    {
        let sev = if lower.contains("binding loop") {
            LogSeverity::Warning
        } else {
            LogSeverity::Error
        };
        (
            sev,
            LogCategory::Qml,
            raw.chars().take(120).collect(),
            "A QML file reported an error during startup or runtime.".into(),
        )
    } else if lower.contains(unit_lower)
        || lower.contains("main process exited")
        || lower.contains("failed with result")
    {
        let sev = if lower.contains("failed") || lower.contains("exited") {
            LogSeverity::Error
        } else {
            LogSeverity::Info
        };
        (
            sev,
            LogCategory::Unit,
            raw.chars().take(120).collect(),
            String::new(),
        )
    } else {
        let sev = if lower.contains("error:")
            || lower.contains("fatal")
            || priority.is_some_and(|p| p <= 3)
        {
            LogSeverity::Error
        } else if lower.contains("warn") || priority == Some(4) {
            LogSeverity::Warning
        } else {
            LogSeverity::Info
        };
        (
            sev,
            LogCategory::General,
            raw.chars().take(120).collect(),
            String::new(),
        )
    };

    LogEntry {
        timestamp,
        severity,
        category,
        summary,
        hint,
        raw,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strips_ansi_without_allocating_when_clean() {
        let plain = strip_ansi("plain text");
        assert!(matches!(plain, Cow::Borrowed(_)));
        let colored = strip_ansi("\x1b[31mERROR\x1b[0m: boom");
        assert_eq!(colored.as_ref(), "ERROR: boom");
    }

    #[test]
    fn detects_localized_missing_shared_library() {
        let raw = r#"{"MESSAGE":"ERROR: Não foi possível carregar libcaelestia-quickshareplugin.so: libprotobuf.so.36.2.0: não é possível abrir arquivo compartilhado: Arquivo ou diretório inexistente","PRIORITY":"3","__REALTIME_TIMESTAMP":"1700000000000000"}
not-json-at-all
{"MESSAGE":"ERROR: caused by @services/QuickShare.qml[8:1]: Type QuickShare unavailable","PRIORITY":"3"}
"#;
        let entries = parse_journal_json(raw);
        assert_eq!(entries.len(), 2);
        assert_eq!(entries[0].category, LogCategory::Library);
        assert_eq!(entries[0].severity, LogSeverity::Error);
        assert_eq!(
            entries[0].summary,
            "Missing shared library: libprotobuf.so.36.2.0"
        );
        assert_eq!(entries[1].category, LogCategory::Library);
        let summary = summarize_logs(&entries);
        assert!(summary.has_library_issue);
        assert_eq!(summary.errors, 2);
    }

    #[test]
    fn detects_missing_qml_module() {
        let raw = r#"{"MESSAGE":"ERROR:   caused by @shell.qml[37:1]: module \"qs.utils1\" is not installed"}"#;
        let entries = parse_journal_json(raw);
        assert_eq!(entries.len(), 1);
        assert_eq!(entries[0].category, LogCategory::Qml);
        assert_eq!(entries[0].severity, LogSeverity::Error);
        assert!(entries[0].hint.contains("QML import"));
    }

    #[test]
    fn detects_qt_mismatch_and_signal_crash() {
        let raw = r#"{"MESSAGE":"Cannot mix incompatible Qt library (6.12.0) with this library (6.12.1)"}
{"MESSAGE":"Main process exited, code=dumped, status=11/SEGV (SIGSEGV)"}
"#;
        let entries = parse_journal_json(raw);
        assert_eq!(entries[0].category, LogCategory::QtMismatch);
        assert_eq!(entries[1].category, LogCategory::Crash);
    }
}
