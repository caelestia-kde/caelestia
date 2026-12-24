use std::collections::{HashMap, HashSet};
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use iced::widget::{container, row, stack};
use iced::{Element, Length, Subscription, Task, Theme, window};
use recovery_core::actions::{self, InstallOrigin, RebuildLaunch, ShellPage};
use recovery_core::context::RecoveryPaths;
use recovery_core::doctor::{self, CheckStatus, DoctorReport};
use recovery_core::ledger::{self, LedgerSnapshot, UnitStatus};
use recovery_core::logs::{self, LogEntry, LogGroupBy, LogSeverity, LogSummary};

use crate::components::background_shapes::ShapeField;
use crate::components::buttons::{ButtonVariant, text_button};
use crate::components::sidebar::{SIDEBAR_BREAKPOINT, SIDEBAR_WIDTH, sidebar};
use crate::theme::UiTheme;
use crate::views;

pub const DEFAULT_WINDOW_WIDTH: f32 = 1040.0;
pub const DEFAULT_WINDOW_HEIGHT: f32 = 700.0;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Tab {
    Home,
    Logs,
    Doctor,
    System,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SystemDialog {
    Kill,
    Reinstall,
    Uninstall,
}

#[derive(Debug, Clone)]
pub enum Message {
    Noop,
    SelectTab(Tab),
    ToggleSidebar,
    ToggleLogsMode,
    RefreshLogs,
    SetLogsGroupBy(LogGroupBy),
    SetLogsQuery(String),
    ToggleLogLevel(LogSeverity),
    ToggleLogGroup(String, bool),
    CopyLog,
    CopyLogDone(Result<String, String>),
    RunDoctor,
    RunDoctorCategory(String),
    RunDoctorAutoFix,
    RunDoctorFix(String),
    ToggleDoctorDryRun,
    ToggleDoctorArea(String),
    ToggleDoctorCheck(String),
    ToggleDoctorFix(String),
    OpenDoctorFixUi(String, String),
    CopyDoctorCommand(String),
    CopyDoctorDone(Result<String, String>),
    RestartShell,
    StopShell,
    TurnPluginsOn,
    LaunchUpdate,
    CopyCrashReport,
    CopySystemCommand(String),
    OpenIssueUrl,
    OpenSystemDialog(SystemDialog),
    CloseSystemDialog,
    ConfirmSystemDialog(SystemDialog),
    InstallOriginLoaded(InstallOrigin),
    SystemActionDone(Result<String, String>),
    SystemNotice(Result<String, String>),
    CrashReportCopied(Result<String, String>),
    WindowResized(f32, f32),
    Frame(Instant),
    UnitStatusLoaded(Result<UnitStatus, String>),
    DoctorLoaded(u64, bool, Result<DoctorReport, String>),
    LogsLoaded(u64, Result<Vec<LogEntry>, String>),
}

pub struct RecoveryApp {
    paths: RecoveryPaths,
    pub theme: UiTheme,
    pub active_tab: Tab,
    pub unit_status: Option<UnitStatus>,
    pub unit_failed: bool,
    pub doctor: Option<DoctorReport>,
    pub doctor_busy: bool,
    pub doctor_dry_run: bool,
    pub doctor_error: Option<String>,
    pub doctor_status: Option<String>,
    doctor_req_id: u64,
    pub expanded_areas: HashSet<String>,
    pub expanded_checks: HashSet<String>,
    pub expanded_fixes: HashSet<String>,
    pub logs: Vec<LogEntry>,
    pub logs_loaded: bool,
    pub logs_error: Option<String>,
    logs_req_id: u64,
    pub logs_raw: bool,
    pub logs_group_by: LogGroupBy,
    pub logs_query: String,
    pub logs_levels: [bool; 4],
    collapsed_overrides: HashMap<String, bool>,
    pub copy_status: Option<String>,
    pub log_summary: LogSummary,
    pub ledger: LedgerSnapshot,
    pub install_origin: Option<InstallOrigin>,
    pub terminal_available: bool,
    pub system_busy: bool,
    pub system_status: Option<String>,
    pub system_manual_cmd: Option<String>,
    pub system_dialog: Option<SystemDialog>,
    pub bg_shapes: ShapeField,
    last_frame: Option<Instant>,
    window_width: f32,
    window_height: f32,
    sidebar_override: Option<bool>,
}

impl RecoveryApp {
    pub fn boot(paths: RecoveryPaths, theme: UiTheme) -> (Self, Task<Message>) {
        let ledger = ledger::read_ledger(&paths);
        let seed = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0)
            ^ u64::from(std::process::id());
        let bg_shapes = ShapeField::seeded(
            seed,
            DEFAULT_WINDOW_WIDTH - SIDEBAR_WIDTH,
            DEFAULT_WINDOW_HEIGHT,
        );
        let app = Self {
            paths: paths.clone(),
            theme,
            active_tab: Tab::Home,
            unit_status: None,
            unit_failed: false,
            doctor: None,
            doctor_busy: true,
            doctor_dry_run: false,
            doctor_error: None,
            doctor_status: None,
            doctor_req_id: 0,
            expanded_areas: HashSet::new(),
            expanded_checks: HashSet::new(),
            expanded_fixes: HashSet::new(),
            logs: Vec::new(),
            logs_loaded: false,
            logs_error: None,
            logs_req_id: 0,
            logs_raw: false,
            logs_group_by: LogGroupBy::Severity,
            logs_query: String::new(),
            logs_levels: [true; 4],
            collapsed_overrides: HashMap::new(),
            copy_status: None,
            log_summary: LogSummary::default(),
            ledger,
            install_origin: None,
            terminal_available: actions::terminal_available(),
            system_busy: false,
            system_status: None,
            system_manual_cmd: None,
            system_dialog: None,
            bg_shapes,
            last_frame: None,
            window_width: DEFAULT_WINDOW_WIDTH,
            window_height: DEFAULT_WINDOW_HEIGHT,
            sidebar_override: None,
        };
        let p1 = paths.clone();
        let p2 = paths.clone();
        let p3 = paths.clone();
        let p4 = paths;
        let task = Task::batch([
            Task::perform(
                async move {
                    actions::fetch_unit_status(&p1)
                        .await
                        .map_err(|e| e.to_string())
                },
                Message::UnitStatusLoaded,
            ),
            Task::perform(
                async move { doctor::run_scan(&p2).await.map_err(|e| e.to_string()) },
                |res| Message::DoctorLoaded(0, false, res),
            ),
            Task::perform(
                async move { logs::fetch_journal(&p3).await.map_err(|e| e.to_string()) },
                |res| Message::LogsLoaded(0, res),
            ),
            Task::perform(
                async move { actions::probe_install_origin(&p4).await },
                Message::InstallOriginLoaded,
            ),
        ]);
        (app, task)
    }

    #[must_use]
    pub fn is_running(&self) -> bool {
        self.unit_status
            .as_ref()
            .is_some_and(UnitStatus::is_running)
    }

    #[must_use]
    pub fn is_group_collapsed(&self, key: &str, default_collapsed: bool) -> bool {
        self.collapsed_overrides
            .get(key)
            .copied()
            .unwrap_or(default_collapsed)
    }

    #[must_use]
    pub fn sidebar_open(&self) -> bool {
        self.sidebar_override
            .unwrap_or(self.window_width >= SIDEBAR_BREAKPOINT)
    }

    #[must_use]
    pub fn home_highlight(&self) -> Option<(&str, &'static str, Tab)> {
        if self.log_summary.has_library_issue {
            return Some((
                "A compiled shell library is missing or out of date",
                "Open System →",
                Tab::System,
            ));
        }
        if self.log_summary.has_qt_mismatch {
            return Some(("Qt version mismatch detected", "Open System →", Tab::System));
        }
        if self.ledger.safe_mode {
            return Some(("Running in plugin safe mode", "Open System →", Tab::System));
        }
        if let Some(report) = &self.doctor
            && report.checks.iter().any(|c| c.status == CheckStatus::Error)
        {
            return Some(("Checks reported errors", "Open Doctor →", Tab::Doctor));
        }
        if self.log_summary.errors > 0 || self.ledger.crash.is_some() {
            return Some(("Errors found in shell logs", "Open Logs →", Tab::Logs));
        }
        None
    }

    #[must_use]
    pub fn title(&self) -> String {
        "Caelestia Recovery".into()
    }

    #[must_use]
    pub fn iced_theme(&self) -> Theme {
        self.theme.to_iced_theme()
    }

    pub fn subscription(&self) -> Subscription<Message> {
        let resize = window::resize_events()
            .map(|(_, size)| Message::WindowResized(size.width, size.height));
        if self.active_tab == Tab::Home && self.is_running() && self.theme.anim_enabled() {
            let frames = window::frames().map(Message::Frame);
            Subscription::batch([resize, frames])
        } else {
            resize
        }
    }

    fn sync_bg_bounds(&mut self) {
        let main_w = if self.sidebar_open() {
            (self.window_width - SIDEBAR_WIDTH).max(1.0)
        } else {
            self.window_width
        };
        self.bg_shapes.set_bounds(main_w, self.window_height);
    }

    fn begin_doctor_request(&mut self) -> (u64, RecoveryPaths) {
        self.doctor_req_id = self.doctor_req_id.wrapping_add(1);
        self.doctor_busy = true;
        self.doctor_error = None;
        self.doctor_status = None;
        (self.doctor_req_id, self.paths.clone())
    }

    fn begin_system_action(&mut self) -> RecoveryPaths {
        self.system_busy = true;
        self.system_status = None;
        self.system_manual_cmd = None;
        self.paths.clone()
    }

    pub fn update(&mut self, msg: Message) -> Task<Message> {
        match msg {
            Message::Noop => {}
            Message::SelectTab(tab) => {
                self.active_tab = tab;
                self.last_frame = None;
                self.copy_status = None;
                self.doctor_status = None;
                self.system_status = None;
                self.system_manual_cmd = None;
                if self.window_width < SIDEBAR_BREAKPOINT {
                    self.sidebar_override = Some(false);
                }
                self.sync_bg_bounds();
            }
            Message::ToggleSidebar => {
                let next = !self.sidebar_open();
                self.sidebar_override = Some(next);
                self.sync_bg_bounds();
            }
            Message::ToggleLogsMode => {
                self.logs_raw = !self.logs_raw;
                self.copy_status = None;
            }
            Message::RefreshLogs => {
                self.logs_req_id = self.logs_req_id.wrapping_add(1);
                let req_id = self.logs_req_id;
                self.logs_loaded = false;
                self.logs_error = None;
                self.copy_status = None;
                let p = self.paths.clone();
                return Task::perform(
                    async move { logs::fetch_journal(&p).await.map_err(|e| e.to_string()) },
                    move |res| Message::LogsLoaded(req_id, res),
                );
            }
            Message::SetLogsGroupBy(group_by) => {
                self.logs_group_by = group_by;
                self.collapsed_overrides.clear();
            }
            Message::SetLogsQuery(query) => {
                self.logs_query = query;
            }
            Message::ToggleLogLevel(sev) => {
                let idx = sev.index();
                self.logs_levels[idx] = !self.logs_levels[idx];
            }
            Message::ToggleLogGroup(key, was_collapsed) => {
                self.collapsed_overrides.insert(key, !was_collapsed);
            }
            Message::CopyLog => {
                let filtered =
                    logs::filter_raw_entries(&self.logs, self.logs_levels, &self.logs_query);
                let text = logs::format_plain_refs(&filtered);
                return Task::perform(
                    async move {
                        actions::copy_to_clipboard(text)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::CopyLogDone,
                );
            }
            Message::CopyLogDone(res) => {
                self.copy_status = Some(match res {
                    Ok(msg) => msg,
                    Err(err) => err,
                });
            }
            Message::RunDoctor => {
                let (req_id, p) = self.begin_doctor_request();
                return Task::perform(
                    async move { doctor::run_scan(&p).await.map_err(|e| e.to_string()) },
                    move |res| Message::DoctorLoaded(req_id, false, res),
                );
            }
            Message::RunDoctorCategory(cat) => {
                let (req_id, p) = self.begin_doctor_request();
                return Task::perform(
                    async move {
                        doctor::run_category_scan(&p, &cat)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    move |res| Message::DoctorLoaded(req_id, true, res),
                );
            }
            Message::RunDoctorAutoFix => {
                let dry_run = self.doctor_dry_run;
                let (req_id, p) = self.begin_doctor_request();
                return Task::perform(
                    async move {
                        doctor::run_auto_fix(&p, dry_run)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    move |res| Message::DoctorLoaded(req_id, false, res),
                );
            }
            Message::RunDoctorFix(id) => {
                let dry_run = self.doctor_dry_run;
                let (req_id, p) = self.begin_doctor_request();
                return Task::perform(
                    async move {
                        doctor::run_fix(&p, &id, dry_run)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    move |res| Message::DoctorLoaded(req_id, false, res),
                );
            }
            Message::ToggleDoctorDryRun => {
                self.doctor_dry_run = !self.doctor_dry_run;
                self.doctor_status = None;
            }
            Message::OpenDoctorFixUi(kind, target) => match kind.as_str() {
                "open_log" => {
                    self.active_tab = Tab::Logs;
                    self.doctor_status = None;
                }
                "open_folder" | "open_config" => {
                    let res =
                        actions::open_allowed_path(&self.paths, std::path::Path::new(&target));
                    if let Err(err) = res {
                        self.doctor_status = Some(err.to_string());
                    }
                }
                "open_page" => {
                    let page = if target == "updates" {
                        ShellPage::Updates
                    } else {
                        ShellPage::Settings
                    };
                    let p = self.paths.clone();
                    return Task::perform(
                        async move {
                            actions::open_shell_page(&p, page)
                                .await
                                .map_err(|e| e.to_string())
                        },
                        Message::CopyDoctorDone,
                    );
                }
                _ => {}
            },
            Message::ToggleDoctorArea(area) => {
                if !self.expanded_areas.remove(&area) {
                    self.expanded_areas.insert(area);
                }
            }
            Message::ToggleDoctorCheck(id) => {
                if !self.expanded_checks.remove(&id) {
                    self.expanded_checks.insert(id);
                }
            }
            Message::ToggleDoctorFix(id) => {
                if !self.expanded_fixes.remove(&id) {
                    self.expanded_fixes.insert(id);
                }
            }
            Message::CopyDoctorCommand(cmd) => {
                return Task::perform(
                    async move {
                        actions::copy_to_clipboard(cmd)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::CopyDoctorDone,
                );
            }
            Message::CopyDoctorDone(res) => {
                self.doctor_status = Some(match res {
                    Ok(msg) => msg,
                    Err(err) => err,
                });
            }
            Message::RestartShell => {
                let p = self.begin_system_action();
                return Task::perform(
                    async move { actions::restart_shell(&p).await.map_err(|e| e.to_string()) },
                    Message::SystemActionDone,
                );
            }
            Message::StopShell => {
                let p = self.begin_system_action();
                return Task::perform(
                    async move { actions::stop_shell(&p).await.map_err(|e| e.to_string()) },
                    Message::SystemActionDone,
                );
            }
            Message::TurnPluginsOn => {
                let p = self.begin_system_action();
                return Task::perform(
                    async move {
                        actions::turn_plugins_back_on(&p)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::SystemActionDone,
                );
            }
            Message::LaunchUpdate => {
                self.system_manual_cmd = None;
                self.system_status = Some(match actions::launch_rebuild_terminal(&self.paths) {
                    Ok(RebuildLaunch::Launched(term)) => format!("Opened update in {term}"),
                    Ok(RebuildLaunch::NoTerminal) => {
                        self.system_manual_cmd = Some("caelestia update".into());
                        "No terminal found — run manually:".into()
                    }
                    Err(err) => err.to_string(),
                });
            }
            Message::CopyCrashReport => {
                self.system_manual_cmd = None;
                if !actions::clipboard_available() {
                    self.system_status = Some("Clipboard tool not found — run manually:".into());
                    self.system_manual_cmd = Some("caelestia crash copy".into());
                    return Task::none();
                }
                self.system_busy = true;
                self.system_status = None;
                let p = self.paths.clone();
                return Task::perform(
                    async move {
                        let report = actions::generate_crash_report(&p)
                            .await
                            .map_err(|e| e.to_string())?;
                        actions::copy_to_clipboard(report)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::CrashReportCopied,
                );
            }
            Message::CrashReportCopied(res) => {
                self.system_busy = false;
                match res {
                    Ok(msg) => self.system_status = Some(msg),
                    Err(err) => {
                        self.system_status = Some(err);
                        self.system_manual_cmd = Some("caelestia crash copy".into());
                    }
                }
            }
            Message::SystemNotice(res) => {
                self.system_status = Some(match res {
                    Ok(msg) => msg,
                    Err(err) => err,
                });
            }
            Message::CopySystemCommand(cmd) => {
                self.system_dialog = None;
                if !actions::clipboard_available() {
                    self.system_status = Some("Clipboard tool not found — run manually:".into());
                    self.system_manual_cmd = Some(cmd);
                    return Task::none();
                }
                return Task::perform(
                    async move {
                        actions::copy_to_clipboard(cmd)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::SystemNotice,
                );
            }
            Message::OpenIssueUrl => {
                if let Err(err) = actions::open_issue_url() {
                    self.system_status = Some(err.to_string());
                }
            }
            Message::OpenSystemDialog(dialog) => {
                self.terminal_available = actions::terminal_available();
                self.system_dialog = Some(dialog);
            }
            Message::CloseSystemDialog => {
                self.system_dialog = None;
            }
            Message::ConfirmSystemDialog(dialog) => {
                self.system_dialog = None;
                self.system_manual_cmd = None;
                match dialog {
                    SystemDialog::Kill => {
                        let p = self.begin_system_action();
                        return Task::perform(
                            async move { actions::kill_shell(&p).await.map_err(|e| e.to_string()) },
                            Message::SystemActionDone,
                        );
                    }
                    SystemDialog::Reinstall => {
                        if let Some(InstallOrigin::Script {
                            install_path: Some(script),
                            ..
                        }) = &self.install_origin
                        {
                            self.system_status =
                                Some(match actions::launch_script_in_terminal(script) {
                                    Ok(RebuildLaunch::Launched(term)) => {
                                        format!("Opened installer in {term}")
                                    }
                                    Ok(RebuildLaunch::NoTerminal) => {
                                        "No terminal found to run the installer.".into()
                                    }
                                    Err(err) => err.to_string(),
                                });
                        }
                    }
                    SystemDialog::Uninstall => {
                        if let Some(InstallOrigin::Script { uninstall_path, .. }) =
                            &self.install_origin
                        {
                            self.system_status =
                                Some(match actions::launch_script_in_terminal(uninstall_path) {
                                    Ok(RebuildLaunch::Launched(term)) => {
                                        format!("Opened uninstaller in {term}")
                                    }
                                    Ok(RebuildLaunch::NoTerminal) => {
                                        "No terminal found to run the uninstaller.".into()
                                    }
                                    Err(err) => err.to_string(),
                                });
                        }
                    }
                }
            }
            Message::InstallOriginLoaded(origin) => {
                self.install_origin = Some(origin);
            }
            Message::SystemActionDone(res) => {
                self.system_busy = false;
                self.system_status = Some(match res {
                    Ok(msg) => msg,
                    Err(err) => err,
                });
                self.ledger = ledger::read_ledger(&self.paths);
                let p = self.paths.clone();
                return Task::perform(
                    async move {
                        actions::fetch_unit_status(&p)
                            .await
                            .map_err(|e| e.to_string())
                    },
                    Message::UnitStatusLoaded,
                );
            }
            Message::WindowResized(w, h) => {
                let crossed =
                    (self.window_width >= SIDEBAR_BREAKPOINT) != (w >= SIDEBAR_BREAKPOINT);
                self.window_width = w;
                self.window_height = h;
                if crossed {
                    self.sidebar_override = None;
                }
                self.sync_bg_bounds();
            }
            Message::Frame(now) => {
                if let Some(prev) = self.last_frame {
                    let dt = now.duration_since(prev).as_secs_f32().clamp(0.0, 0.1);
                    self.bg_shapes.step(dt * self.theme.anim_speed());
                }
                self.last_frame = Some(now);
            }
            Message::UnitStatusLoaded(Ok(status)) => {
                self.unit_status = Some(status);
                self.unit_failed = false;
            }
            Message::UnitStatusLoaded(Err(_)) => {
                self.unit_status = None;
                self.unit_failed = true;
            }
            Message::DoctorLoaded(req_id, partial, Ok(report)) => {
                if req_id != self.doctor_req_id {
                    return Task::none();
                }
                self.doctor_busy = false;
                self.doctor_error = None;
                let fixed = report
                    .actions
                    .iter()
                    .filter(|a| a.changed && !a.dry_run)
                    .count();
                let previews: Vec<&str> = report
                    .actions
                    .iter()
                    .filter(|a| a.dry_run && !a.message.is_empty())
                    .map(|a| a.message.as_str())
                    .collect();
                if !previews.is_empty() {
                    self.doctor_status = Some(format!("Dry run: {}", previews.join(" · ")));
                } else if fixed > 0 {
                    self.doctor_status = Some(if fixed == 1 {
                        "Applied 1 fix".into()
                    } else {
                        format!("Applied {fixed} fixes")
                    });
                } else if let Some(msg) = report
                    .actions
                    .iter()
                    .find(|a| !a.changed && !a.message.is_empty())
                    .map(|a| a.message.clone())
                {
                    self.doctor_status = Some(msg);
                } else if let Some(note) = report.notes.first() {
                    self.doctor_status = Some(note.clone());
                } else if partial {
                    self.doctor_status = Some("Re-checked".into());
                }
                if partial && let Some(existing) = &mut self.doctor {
                    doctor::merge_partial_report(existing, report);
                } else {
                    self.doctor = Some(report);
                }
            }
            Message::DoctorLoaded(req_id, _, Err(err)) => {
                if req_id != self.doctor_req_id {
                    return Task::none();
                }
                self.doctor_busy = false;
                if self.doctor.is_some() {
                    self.doctor_status = Some(err);
                } else {
                    self.doctor_error = Some(err);
                }
            }
            Message::LogsLoaded(req_id, Ok(entries)) => {
                if req_id != self.logs_req_id {
                    return Task::none();
                }
                self.log_summary = logs::summarize_logs(&entries);
                self.logs = entries;
                self.logs_loaded = true;
                self.logs_error = None;
            }
            Message::LogsLoaded(req_id, Err(err)) => {
                if req_id != self.logs_req_id {
                    return Task::none();
                }
                self.logs_loaded = true;
                self.logs_error = Some(err);
            }
        }
        Task::none()
    }

    pub fn view(&self) -> Element<'_, Message> {
        let t = &self.theme;
        let main_view: Element<'_, Message> = match self.active_tab {
            Tab::Home => views::home::view(self),
            Tab::Logs => views::logs::view(self),
            Tab::Doctor => views::doctor::view(self),
            Tab::System => views::system::view(self),
        };

        let base: Element<'_, Message> = if self.sidebar_open() {
            row![sidebar(t, self.active_tab), main_view]
                .width(Length::Fill)
                .height(Length::Fill)
                .into()
        } else {
            main_view
        };

        let toggle_label = if self.sidebar_open() { "×" } else { "☰" };
        let toggle = container(text_button(
            t,
            ButtonVariant::Tonal,
            toggle_label,
            Some(Message::ToggleSidebar),
        ))
        .padding(10);

        if let Some(dialog) = self.system_dialog {
            stack![base, toggle, views::system::confirm_overlay(self, dialog)].into()
        } else {
            stack![base, toggle].into()
        }
    }
}
