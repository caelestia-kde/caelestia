use std::borrow::Cow;
use std::cmp::Reverse;
use std::time::Duration;

use chrono::{DateTime, Local};
use serde::Deserialize;

use crate::RecoveryError;
use crate::actions::run_bounded_command;
use crate::context::{MAX_COMMAND_BYTES, RecoveryPaths, validate_unit_name};

const JOURNAL_TIMEOUT: Duration = Duration::from_secs(5);
const MAX_ENTRIES: usize = 200;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum LogSeverity {
    Error,
    Warning,
    Info,
    Debug,
}

impl LogSeverity {
    pub const ALL: [Self; 4] = [Self::Error, Self::Warning, Self::Info, Self::Debug];

    #[must_use]
    pub const fn label(self) -> &'static str {
        match self {
            Self::Error => "Error",
            Self::Warning => "Warning",
            Self::Info => "Info",
            Self::Debug => "Debug",
        }
    }

    #[must_use]
    pub const fn index(self) -> usize {
        match self {
            Self::Error => 0,
            Self::Warning => 1,
            Self::Info => 2,
            Self::Debug => 3,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum LogCategory {
    Library,
    QtMismatch,
    Crash,
    Qml,
    Unit,
    General,
}

impl LogCategory {
    #[must_use]
    pub const fn label(self) -> &'static str {
        match self {
            Self::Library => "Library",
            Self::QtMismatch => "Qt mismatch",
            Self::Crash => "Crash",
            Self::Qml => "QML",
            Self::Unit => "Service",
            Self::General => "General",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum LogGroupBy {
    #[default]
    Severity,
    Category,
    Source,
}

impl LogGroupBy {
    pub const ALL: [Self; 3] = [Self::Severity, Self::Category, Self::Source];

    #[must_use]
    pub const fn label(self) -> &'static str {
        match self {
            Self::Severity => "Severity",
            Self::Category => "Category",
            Self::Source => "Source",
        }
    }
}

impl std::fmt::Display for LogGroupBy {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.label())
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AnsiSpan {
    pub text: String,
    pub fg_code: Option<u8>,
    pub bold: bool,
}

#[derive(Debug, Clone)]
pub struct LogEntry {
    pub timestamp: String,
    pub severity: LogSeverity,
    pub category: LogCategory,
    pub source: String,
    pub summary: String,
    pub hint: String,
    pub raw: String,
    pub raw_ansi: String,
    pub is_caused_by: bool,
    pub is_continuation: bool,
}

#[derive(Debug, Clone)]
pub struct FriendlyLogItem<'a> {
    pub entry: &'a LogEntry,
    pub count: usize,
    pub latest_timestamp: &'a str,
    pub caused_by: Vec<&'a LogEntry>,
}

#[derive(Debug, Clone)]
pub struct LogGroup<'a> {
    pub key: String,
    pub label: String,
    pub severity: LogSeverity,
    pub items: Vec<FriendlyLogItem<'a>>,
    pub default_collapsed: bool,
}

#[derive(Debug, Clone, Default)]
pub struct LogSummary {
    pub errors: usize,
    pub warnings: usize,
    pub infos: usize,
    pub debugs: usize,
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

enum EscapeSeq {
    Sgr(String),
    Other,
}

fn consume_escape(chars: &mut std::iter::Peekable<std::str::Chars<'_>>) -> EscapeSeq {
    match chars.peek().copied() {
        Some('[') => {
            let _ = chars.next();
            let mut params = String::new();
            let mut terminator = None;
            for next in chars.by_ref() {
                if ('@'..='~').contains(&next) {
                    terminator = Some(next);
                    break;
                }
                if params.len() < 64 {
                    params.push(next);
                }
            }
            if terminator == Some('m') {
                EscapeSeq::Sgr(params)
            } else {
                EscapeSeq::Other
            }
        }
        Some(']') => {
            let _ = chars.next();
            while let Some(next) = chars.next() {
                if next == '\x07' {
                    break;
                }
                if next == '\x1b' && chars.peek() == Some(&'\\') {
                    let _ = chars.next();
                    break;
                }
            }
            EscapeSeq::Other
        }
        _ => EscapeSeq::Other,
    }
}

#[must_use]
pub fn strip_ansi(input: &str) -> Cow<'_, str> {
    if !input.contains('\x1b') {
        return Cow::Borrowed(input);
    }
    let mut out = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    while let Some(ch) = chars.next() {
        if ch == '\x1b' {
            let _ = consume_escape(&mut chars);
            continue;
        }
        out.push(ch);
    }
    Cow::Owned(out)
}

#[must_use]
pub fn parse_ansi_spans(input: &str) -> Vec<AnsiSpan> {
    if !input.contains('\x1b') {
        if input.is_empty() {
            return Vec::new();
        }
        return vec![AnsiSpan {
            text: input.to_owned(),
            fg_code: None,
            bold: false,
        }];
    }

    let mut spans = Vec::new();
    let mut buf = String::new();
    let mut fg_code: Option<u8> = None;
    let mut bold = false;
    let mut chars = input.chars().peekable();

    while let Some(ch) = chars.next() {
        if ch == '\x1b' {
            if let EscapeSeq::Sgr(params) = consume_escape(&mut chars) {
                let (next_fg, next_bold) = apply_sgr(&params, fg_code, bold);
                if (next_fg != fg_code || next_bold != bold) && !buf.is_empty() {
                    spans.push(AnsiSpan {
                        text: std::mem::take(&mut buf),
                        fg_code,
                        bold,
                    });
                }
                fg_code = next_fg;
                bold = next_bold;
            }
            continue;
        }
        buf.push(ch);
    }

    if !buf.is_empty() {
        spans.push(AnsiSpan {
            text: buf,
            fg_code,
            bold,
        });
    }
    spans
}

fn apply_sgr(params: &str, mut fg: Option<u8>, mut bold: bool) -> (Option<u8>, bool) {
    if params.is_empty() {
        return (None, false);
    }
    let codes: Vec<u8> = params
        .split(';')
        .filter_map(|p| p.parse::<u8>().ok())
        .collect();
    let mut i = 0;
    while i < codes.len() {
        match codes[i] {
            0 => {
                fg = None;
                bold = false;
            }
            1 => bold = true,
            22 => bold = false,
            30..=37 | 90..=97 => fg = Some(codes[i]),
            39 => fg = None,
            38 | 48 | 58 => match codes.get(i + 1).copied() {
                Some(5) => i += 2,
                Some(2) => i += 4,
                _ => {}
            },
            _ => {}
        }
        i += 1;
    }
    (fg, bold)
}

#[must_use]
pub fn filter_raw_entries<'a>(
    entries: &'a [LogEntry],
    enabled: [bool; 4],
    query: &str,
) -> Vec<&'a LogEntry> {
    let needle = query.trim().to_lowercase();
    entries
        .iter()
        .filter(|entry| {
            enabled[entry.severity.index()]
                && (needle.is_empty()
                    || entry.raw.to_lowercase().contains(&needle)
                    || entry.source.to_lowercase().contains(&needle))
        })
        .collect()
}

#[must_use]
pub fn build_friendly_groups<'a>(
    entries: &'a [LogEntry],
    group_by: LogGroupBy,
    enabled: [bool; 4],
    query: &str,
) -> Vec<LogGroup<'a>> {
    let needle = query.trim().to_lowercase();
    let mut chained: Vec<(&'a LogEntry, Vec<&'a LogEntry>)> = Vec::new();
    let mut last_error_idx: Option<usize> = None;

    for entry in entries {
        if entry.is_caused_by {
            if let Some(idx) = last_error_idx {
                if !chained[idx].1.iter().any(|prev| prev.raw == entry.raw) {
                    chained[idx].1.push(entry);
                }
                continue;
            }
        } else if entry.is_continuation {
            continue;
        }
        let idx = chained.len();
        if entry.severity == LogSeverity::Error {
            last_error_idx = Some(idx);
        } else {
            last_error_idx = None;
        }
        chained.push((entry, Vec::new()));
    }

    let mut deduped: Vec<FriendlyLogItem<'a>> = Vec::new();
    for (entry, caused_by) in chained {
        let mut matches_level = enabled[entry.severity.index()];
        if !matches_level && caused_by.iter().any(|c| enabled[c.severity.index()]) {
            matches_level = true;
        }
        if !matches_level {
            continue;
        }
        if !needle.is_empty() && !entry_matches_query(entry, &caused_by, &needle) {
            continue;
        }

        if let Some(existing) = deduped.iter_mut().find(|item| {
            item.entry.severity == entry.severity
                && item.entry.source == entry.source
                && item.entry.raw == entry.raw
        }) {
            existing.count += 1;
            existing.latest_timestamp = entry.timestamp.as_str();
            for child in caused_by {
                if !existing.caused_by.iter().any(|prev| prev.raw == child.raw) {
                    existing.caused_by.push(child);
                }
            }
        } else {
            deduped.push(FriendlyLogItem {
                entry,
                count: 1,
                latest_timestamp: entry.timestamp.as_str(),
                caused_by,
            });
        }
    }

    let mut groups: Vec<LogGroup<'a>> = Vec::new();
    for item in deduped {
        let (key, label, default_collapsed) = match group_by {
            LogGroupBy::Severity => {
                let sev = item.entry.severity;
                (
                    format!("sev:{}", sev.index()),
                    sev.label().to_owned(),
                    matches!(sev, LogSeverity::Info | LogSeverity::Debug),
                )
            }
            LogGroupBy::Category => {
                let cat = item.entry.category;
                (
                    format!("cat:{}", cat.label()),
                    cat.label().to_owned(),
                    false,
                )
            }
            LogGroupBy::Source => (
                format!("src:{}", item.entry.source),
                item.entry.source.clone(),
                false,
            ),
        };

        if let Some(group) = groups.iter_mut().find(|g| g.key == key) {
            if item.entry.severity < group.severity {
                group.severity = item.entry.severity;
            }
            group.items.push(item);
        } else {
            groups.push(LogGroup {
                key,
                label,
                severity: item.entry.severity,
                items: vec![item],
                default_collapsed,
            });
        }
    }

    for group in &mut groups {
        group
            .items
            .sort_by_key(|item| (item.entry.severity, Reverse(item.count)));
    }

    match group_by {
        LogGroupBy::Severity => groups.sort_by_key(|g| g.severity),
        LogGroupBy::Category => groups.sort_by_key(|g| {
            let cat = g
                .items
                .first()
                .map_or(LogCategory::General, |i| i.entry.category);
            (g.severity, cat)
        }),
        LogGroupBy::Source => {
            groups.sort_by(|a, b| {
                a.severity
                    .cmp(&b.severity)
                    .then_with(|| b.items.len().cmp(&a.items.len()))
                    .then_with(|| a.label.cmp(&b.label))
            });
        }
    }

    groups
}

fn entry_matches_query(entry: &LogEntry, caused_by: &[&LogEntry], needle: &str) -> bool {
    entry.summary.to_lowercase().contains(needle)
        || entry.raw.to_lowercase().contains(needle)
        || entry.source.to_lowercase().contains(needle)
        || entry.hint.to_lowercase().contains(needle)
        || caused_by.iter().any(|c| {
            c.raw.to_lowercase().contains(needle) || c.summary.to_lowercase().contains(needle)
        })
}

#[must_use]
pub fn format_plain_log(entries: &[LogEntry]) -> String {
    let refs: Vec<&LogEntry> = entries.iter().collect();
    format_plain_refs(&refs)
}

#[must_use]
pub fn format_plain_refs(entries: &[&LogEntry]) -> String {
    let mut out = String::new();
    for entry in entries {
        if !out.is_empty() {
            out.push('\n');
        }
        out.push_str(&entry.timestamp);
        out.push(' ');
        out.push_str(&entry.raw);
    }
    out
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
        let raw_ansi = msg.trim().to_owned();
        let clean = strip_ansi(&raw_ansi).into_owned();
        if clean.is_empty() {
            continue;
        }
        let ts = format_realtime_us(parsed.realtime_us.as_deref());
        let priority = parsed
            .priority
            .as_deref()
            .and_then(|p| p.parse::<u8>().ok());
        entries.push(classify_entry(ts, priority, clean, raw_ansi, &unit_lower));
        if entries.len() >= MAX_ENTRIES {
            break;
        }
    }
    entries
}

#[must_use]
pub fn summarize_logs(entries: &[LogEntry]) -> LogSummary {
    let mut summary = LogSummary::default();
    let mut prev_was_error = false;
    for entry in entries {
        if entry.is_continuation {
            continue;
        }
        match entry.category {
            LogCategory::Library => summary.has_library_issue = true,
            LogCategory::QtMismatch => summary.has_qt_mismatch = true,
            LogCategory::Crash => summary.has_crash = true,
            LogCategory::Qml | LogCategory::Unit | LogCategory::General => {}
        }
        if entry.is_caused_by && prev_was_error {
            continue;
        }
        match entry.severity {
            LogSeverity::Error => {
                summary.errors += 1;
                prev_was_error = true;
            }
            LogSeverity::Warning => {
                summary.warnings += 1;
                prev_was_error = false;
            }
            LogSeverity::Info => {
                summary.infos += 1;
                prev_was_error = false;
            }
            LogSeverity::Debug => {
                summary.debugs += 1;
                prev_was_error = false;
            }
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

fn parse_level_prefix(msg: &str) -> Option<(LogSeverity, Option<&str>, &str)> {
    let (head, rest) = msg.split_once(':')?;
    let head = head.trim();
    let (level_str, source) = match head.split_once(char::is_whitespace) {
        Some((lvl, src)) => {
            let src = src.trim();
            if src.is_empty() || src.len() > 64 || src.contains(char::is_whitespace) {
                return None;
            }
            (lvl, Some(src))
        }
        None => (head, None),
    };
    let severity = match level_str {
        "FATAL" | "CRITICAL" | "ERROR" => LogSeverity::Error,
        "WARN" | "WARNING" => LogSeverity::Warning,
        "INFO" => LogSeverity::Info,
        "DEBUG" => LogSeverity::Debug,
        _ => return None,
    };
    Some((severity, source, rest.trim()))
}

fn find_missing_so(msg: &str) -> Option<&str> {
    msg.split_whitespace().rev().find_map(|token| {
        let trimmed = token.trim_matches(|c: char| matches!(c, ':' | '\'' | '"' | ',' | '(' | ')'));
        (trimmed.contains(".so") && trimmed.starts_with("lib")).then_some(trimmed)
    })
}

fn is_systemd_line(lower: &str, unit_lower: &str) -> bool {
    lower.contains(unit_lower)
        || lower.contains("main process exited")
        || lower.contains("failed with result")
        || lower.starts_with("started ")
        || lower.starts_with("stopped ")
        || lower.starts_with("stopping ")
        || lower.starts_with("starting ")
        || lower.starts_with("reloading ")
        || lower.starts_with("reloaded ")
}

fn classify_entry(
    timestamp: String,
    priority: Option<u8>,
    raw: String,
    raw_ansi: String,
    unit_lower: &str,
) -> LogEntry {
    let prefixed = parse_level_prefix(&raw);
    let body = prefixed.map_or(raw.as_str(), |(_, _, rest)| rest);
    let body_lower = body.to_lowercase();
    let lower = raw.to_lowercase();

    let is_caused_by = body_lower.starts_with("caused by ");
    let missing_so = find_missing_so(&raw);
    let is_missing_so = missing_so.is_some()
        && (lower.contains("not found")
            || lower.contains("no such file")
            || lower.contains("cannot open shared object")
            || lower.contains("não é possível abrir")
            || lower.contains("arquivo ou diretório inexistente")
            || lower.contains("impossible d'ouvrir")
            || lower.contains("kann nicht geöffnet werden"));
    let is_qt_mismatch =
        lower.contains("incompatible qt library") || lower.contains("qt version mismatch");
    let is_crash = lower.contains("sigsegv")
        || lower.contains("sigabrt")
        || lower.contains("sigill")
        || lower.contains("sigbus")
        || lower.contains("core dumped")
        || lower.contains("segmentation fault");

    let (severity, source, category, summary, hint, is_continuation) = if let Some(lib) =
        missing_so.filter(|_| is_missing_so)
    {
        (
            LogSeverity::Error,
            prefixed
                .and_then(|(_, s, _)| s)
                .unwrap_or("library")
                .to_owned(),
            LogCategory::Library,
            format!("Missing shared library: {lib}"),
            "System packages moved past the library version the shell was linked against. Run 'caelestia update' to rebuild.".into(),
            false,
        )
    } else if is_qt_mismatch {
        (
            LogSeverity::Error,
            prefixed.and_then(|(_, s, _)| s).unwrap_or("qt").to_owned(),
            LogCategory::QtMismatch,
            "Qt library version mismatch".into(),
            "Rebuild the shell plugins against the installed Qt version using 'caelestia update'."
                .into(),
            false,
        )
    } else if is_crash {
        (
            LogSeverity::Error,
            prefixed
                .and_then(|(_, s, _)| s)
                .unwrap_or("systemd")
                .to_owned(),
            LogCategory::Crash,
            truncate_chars(body, 140),
            "The shell process terminated abnormally. Copy a crash report to inspect the trace."
                .into(),
            false,
        )
    } else if let Some((pref_sev, pref_src, rest)) = prefixed {
        let src = pref_src.unwrap_or("shell").to_owned();
        let (category, hint) = if is_caused_by && body_lower.contains("unavailable") {
            (
                LogCategory::Library,
                "A QML module or plugin failed to load.".into(),
            )
        } else if body_lower.contains("type ") && body_lower.contains("unavailable") {
            (
                LogCategory::Library,
                "A QML module or plugin failed to load. Look for an earlier missing library error."
                    .into(),
            )
        } else if body_lower.contains("module ") && body_lower.contains("is not installed") {
            (
                LogCategory::Qml,
                "A QML import could not be resolved. Check the import name or QML2_IMPORT_PATH."
                    .into(),
            )
        } else if pref_src == Some("scene")
            || pref_src == Some("qml")
            || body_lower.contains("referenceerror")
            || body_lower.contains("typeerror")
            || body_lower.contains("binding loop")
        {
            (
                LogCategory::Qml,
                if pref_sev == LogSeverity::Error {
                    "A QML file reported an error during startup or runtime.".into()
                } else {
                    String::new()
                },
            )
        } else {
            (LogCategory::General, String::new())
        };
        (
            pref_sev,
            src,
            category,
            truncate_chars(rest, 140),
            hint,
            false,
        )
    } else if is_systemd_line(&lower, unit_lower) {
        let sev = if lower.contains("failed") || lower.contains("exited") {
            LogSeverity::Error
        } else {
            LogSeverity::Info
        };
        (
            sev,
            "systemd".into(),
            LogCategory::Unit,
            truncate_chars(&raw, 140),
            String::new(),
            false,
        )
    } else if is_caused_by {
        (
            LogSeverity::Error,
            "shell".into(),
            LogCategory::Qml,
            truncate_chars(&raw, 140),
            String::new(),
            false,
        )
    } else {
        let sev = if priority.is_some_and(|p| p <= 3) {
            LogSeverity::Error
        } else if priority == Some(4) {
            LogSeverity::Warning
        } else {
            LogSeverity::Info
        };
        (
            sev,
            "output".into(),
            LogCategory::General,
            truncate_chars(&raw, 140),
            String::new(),
            true,
        )
    };

    LogEntry {
        timestamp,
        severity,
        category,
        source,
        summary,
        hint,
        raw,
        raw_ansi,
        is_caused_by,
        is_continuation,
    }
}

fn truncate_chars(text: &str, max: usize) -> String {
    let mut chars = text.chars();
    let mut out: String = chars.by_ref().take(max).collect();
    if chars.next().is_some() {
        out.push('…');
    }
    out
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
    fn respects_warn_prefix_over_reference_error_body() {
        let raw = r#"{"MESSAGE":"WARN scene: @components/effects/SnowShader.qml[44:-1]: ReferenceError: Tokens is not defined","PRIORITY":"6"}
{"MESSAGE":"DEBUG: WindowScreencastRequest: uuid set to \"abc\"","PRIORITY":"6"}
{"MESSAGE":"INFO qml: [caelestia] nexus=created","PRIORITY":"6"}
{"MESSAGE":"Metadata:","PRIORITY":"6"}
{"MESSAGE":"major_brand     : isom","PRIORITY":"6"}
"#;
        let entries = parse_journal_json(raw);
        assert_eq!(entries[0].severity, LogSeverity::Warning);
        assert_eq!(entries[0].source, "scene");
        assert_eq!(entries[0].category, LogCategory::Qml);
        assert_eq!(entries[1].severity, LogSeverity::Debug);
        assert_eq!(entries[1].source, "shell");
        assert_eq!(entries[2].severity, LogSeverity::Info);
        assert_eq!(entries[2].source, "qml");
        assert!(entries[3].is_continuation);
        assert!(entries[4].is_continuation);
        let summary = summarize_logs(&entries);
        assert_eq!(summary.errors, 0);
        assert_eq!(summary.warnings, 1);
        assert_eq!(summary.infos, 1);
        assert_eq!(summary.debugs, 1);
    }

    #[test]
    fn detects_localized_missing_shared_library_and_chains_caused_by() {
        let raw = r#"{"MESSAGE":"ERROR: Failed to load configuration","PRIORITY":"6","__REALTIME_TIMESTAMP":"1700000000000000"}
{"MESSAGE":"ERROR:   caused by @services/QuickShare.qml[8:1]: Type QuickShare unavailable","PRIORITY":"6"}
{"MESSAGE":"ERROR: Não foi possível carregar libcaelestia-quickshareplugin.so: libprotobuf.so.36.2.0: não é possível abrir arquivo compartilhado: Arquivo ou diretório inexistente","PRIORITY":"3"}
"#;
        let entries = parse_journal_json(raw);
        assert!(entries[1].is_caused_by);
        assert_eq!(entries[2].category, LogCategory::Library);
        assert_eq!(
            entries[2].summary,
            "Missing shared library: libprotobuf.so.36.2.0"
        );

        let groups = build_friendly_groups(&entries, LogGroupBy::Severity, [true; 4], "");
        assert_eq!(groups.len(), 1);
        let items = &groups[0].items;
        let config_item = items
            .iter()
            .find(|i| i.entry.summary == "Failed to load configuration");
        assert!(config_item.is_some());
        if let Some(item) = config_item {
            assert_eq!(item.caused_by.len(), 1);
            assert!(item.caused_by[0].summary.contains("Type QuickShare"));
        }
    }

    #[test]
    fn detects_missing_qml_module_and_qt_crash() {
        let raw = r#"{"MESSAGE":"ERROR:   caused by @shell.qml[37:1]: module \"qs.utils1\" is not installed"}
{"MESSAGE":"Cannot mix incompatible Qt library (6.12.0) with this library (6.12.1)"}
{"MESSAGE":"Main process exited, code=dumped, status=11/SEGV (SIGSEGV)"}
"#;
        let entries = parse_journal_json(raw);
        assert_eq!(entries[0].category, LogCategory::Qml);
        assert_eq!(entries[0].severity, LogSeverity::Error);
        assert_eq!(entries[1].category, LogCategory::QtMismatch);
        assert_eq!(entries[2].category, LogCategory::Crash);
    }

    #[test]
    fn parses_ansi_sgr_spans_and_drops_non_sgr() {
        let spans = parse_ansi_spans("\x1b[1;31mERR\x1b[0m \x1b[2K\x1b[93mwarn\x1b[39m plain");
        assert_eq!(
            spans,
            vec![
                AnsiSpan {
                    text: "ERR".into(),
                    fg_code: Some(31),
                    bold: true,
                },
                AnsiSpan {
                    text: " ".into(),
                    fg_code: None,
                    bold: false,
                },
                AnsiSpan {
                    text: "warn".into(),
                    fg_code: Some(93),
                    bold: false,
                },
                AnsiSpan {
                    text: " plain".into(),
                    fg_code: None,
                    bold: false,
                },
            ]
        );
        assert!(parse_ansi_spans("").is_empty());
        assert_eq!(parse_ansi_spans("\x1b[31").len(), 0);
    }

    #[test]
    fn deduplicates_groups_and_filters_raw_and_friendly() {
        let raw = r#"{"MESSAGE":"WARN scene: same warning","__REALTIME_TIMESTAMP":"1700000001000000"}
{"MESSAGE":"WARN scene: same warning","__REALTIME_TIMESTAMP":"1700000002000000"}
{"MESSAGE":"Metadata:"}
{"MESSAGE":"INFO qml: ready"}
"#;
        let entries = parse_journal_json(raw);
        let sev_groups = build_friendly_groups(&entries, LogGroupBy::Severity, [true; 4], "");
        assert_eq!(sev_groups.len(), 2);
        assert_eq!(sev_groups[0].label, "Warning");
        assert!(!sev_groups[0].default_collapsed);
        assert_eq!(sev_groups[0].items.len(), 1);
        assert_eq!(sev_groups[0].items[0].count, 2);
        assert_eq!(sev_groups[1].label, "Info");
        assert!(sev_groups[1].default_collapsed);

        let src_groups = build_friendly_groups(&entries, LogGroupBy::Source, [true; 4], "scene");
        assert_eq!(src_groups.len(), 1);
        assert_eq!(src_groups[0].label, "scene");

        let raw_lines = filter_raw_entries(&entries, [true; 4], "Metadata");
        assert_eq!(raw_lines.len(), 1);
        assert!(format_plain_log(&entries).contains("Metadata:"));
    }

    #[test]
    fn summarizes_orphan_and_chained_caused_by_and_dedups_full_raw() {
        let orphan = r#"{"MESSAGE":"ERROR:   caused by @services/QuickShare.qml[8:1]: Type QuickShare unavailable"}"#;
        let e1 = parse_journal_json(orphan);
        let s1 = summarize_logs(&e1);
        assert_eq!(s1.errors, 1);
        assert!(s1.has_library_issue);

        let chained = r#"{"MESSAGE":"ERROR: Failed to load configuration"}
{"MESSAGE":"ERROR:   caused by @services/QuickShare.qml[8:1]: Type QuickShare unavailable"}"#;
        let e2 = parse_journal_json(chained);
        let s2 = summarize_logs(&e2);
        assert_eq!(s2.errors, 1);
        assert!(s2.has_library_issue);

        let prefix = "a".repeat(145);
        let dup = format!(
            "{{\"MESSAGE\":\"WARN s: {prefix}ONE\"}}\n{{\"MESSAGE\":\"WARN s: {prefix}TWO\"}}"
        );
        let e3 = parse_journal_json(&dup);
        let g3 = build_friendly_groups(&e3, LogGroupBy::Severity, [true; 4], "");
        assert_eq!(g3[0].items.len(), 2);
        assert!(g3[0].items[0].entry.summary.ends_with('…'));

        let spans = parse_ansi_spans("\x1b[38;5;1mX\x1b[0m\x1b[38;2;0;31;0mY\x1b[0m\x1b]0;t\x07Z");
        assert_eq!(
            spans,
            vec![AnsiSpan {
                text: "XYZ".into(),
                fg_code: None,
                bold: false,
            }]
        );
        assert_eq!(strip_ansi("\x1b]0;title\x07clean").as_ref(), "clean");
    }
}
