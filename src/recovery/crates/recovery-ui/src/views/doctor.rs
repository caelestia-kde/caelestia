use iced::widget::{Column, Row, Space, button, container, scrollable, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::doctor::{
    CATEGORY_ORDER, CheckRecord, CheckStatus, DoctorReport, FixKind, FixSpec, attention_checks,
    checks_by_category, has_safe_fixes,
};

use crate::app::{Message, RecoveryApp};
use crate::components::buttons::{ButtonVariant, filter_chip, text_button};
use crate::components::common::{centered_message, pill_badge};
use crate::components::ring::health_ring;
use crate::theme::UiTheme;

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let can_auto_fix = app.doctor.as_ref().is_some_and(has_safe_fixes) && !app.doctor_busy;

    let mut actions = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            if app.doctor_busy {
                "Checking..."
            } else {
                "Run check"
            },
            (!app.doctor_busy).then_some(Message::RunDoctor),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            if app.doctor_dry_run {
                "Preview safe fixes"
            } else {
                "Fix safe issues"
            },
            can_auto_fix.then_some(Message::RunDoctorAutoFix),
        ))
        .push(filter_chip(
            t,
            "Dry run".into(),
            app.doctor_dry_run,
            t.primary(),
            Message::ToggleDoctorDryRun,
        ));

    if let Some(status) = &app.doctor_status {
        actions = actions.push(
            text(status.as_str())
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(t.on_surface_variant()),
        );
    }

    let header = Row::new()
        .spacing(16)
        .align_y(Alignment::Center)
        .push(
            text("Doctor")
                .font(t.title_font())
                .size(t.title_size_px() * 1.15)
                .color(t.on_surface()),
        )
        .push(actions.wrap().vertical_spacing(10.0))
        .wrap()
        .vertical_spacing(12.0);

    let body: Element<'a, Message> = if let Some(err) = &app.doctor_error {
        centered_message(t, err.as_str(), t.error())
    } else if let Some(report) = &app.doctor {
        report_view(app, report)
    } else {
        centered_message(t, "Running checks...", t.on_surface_variant())
    };

    Column::new()
        .spacing(20)
        .padding(Padding::from([
            if app.sidebar_open() { 26.0 } else { 58.0 },
            28.0,
        ]))
        .width(Length::Fill)
        .height(Length::Fill)
        .push(header)
        .push(body)
        .into()
}

fn report_view<'a>(app: &'a RecoveryApp, report: &'a DoctorReport) -> Element<'a, Message> {
    let t = &app.theme;
    let ratio = app.doctor_ring_ratio.value().clamp(0.0, 1.0);
    let pct = (ratio * 100.0).round() as u32;
    let issues = report.summary.issues();
    let ring_accent = if report.summary.error > 0 {
        t.error()
    } else if report.summary.warning > 0 {
        t.tertiary()
    } else {
        t.success()
    };

    let summary_text = if issues == 0 {
        "All checks passed".to_owned()
    } else if issues == 1 {
        "1 issue needs attention".to_owned()
    } else {
        format!("{issues} issues need attention")
    };

    let hero = container(
        Column::new()
            .spacing(14)
            .align_x(Alignment::Center)
            .push(health_ring(
                ratio,
                format!("{pct}%"),
                ring_accent,
                t.surface_container_highest(),
                t.on_surface(),
                t.title_font(),
                t.title_size_px(),
            ))
            .push(
                text(summary_text)
                    .font(t.sans_font())
                    .size(t.body_size_px())
                    .color(t.on_surface_variant()),
            ),
    )
    .width(Length::Fill)
    .padding(Padding::from([8.0, 0.0]))
    .align_x(Alignment::Center);

    let mut content = Column::new().spacing(22).width(Length::Fill).push(hero);

    let attention = attention_checks(report);
    if !attention.is_empty() {
        let mut section = Column::new().spacing(12).width(Length::Fill).push(
            text("Needs attention")
                .font(t.title_font())
                .size(t.body_size_px())
                .color(t.on_surface()),
        );
        for check in attention {
            section = section.push(check_card(app, check));
        }
        content = content.push(section);
    }

    let areas = checks_by_category(report);
    if !areas.is_empty() {
        let mut by_area = Column::new().spacing(12).width(Length::Fill).push(
            text("Checks by area")
                .font(t.title_font())
                .size(t.body_size_px())
                .color(t.on_surface()),
        );
        for (area, checks) in areas {
            by_area = by_area.push(area_section(app, area, &checks));
        }
        content = content.push(by_area);
    }

    scrollable(content)
        .width(Length::Fill)
        .height(Length::Fill)
        .into()
}

fn area_section<'a>(
    app: &'a RecoveryApp,
    area: &'a str,
    checks: &[&'a CheckRecord],
) -> Element<'a, Message> {
    let t = &app.theme;
    let expanded = app.expanded_areas.contains(area);
    let issue_count = checks.iter().filter(|c| c.status.is_issue()).count();
    let accent = if checks.iter().any(|c| c.status == CheckStatus::Error) {
        t.error()
    } else if issue_count > 0 {
        t.tertiary()
    } else {
        t.success()
    };
    let arrow = if expanded { "▾" } else { "▸" };
    let header_bg = t.surface_container_low();
    let header_hover = t.surface_container_high();
    let fg = t.on_surface();
    let badge_text = if issue_count > 0 {
        format!("{issue_count}/{}", checks.len())
    } else {
        checks.len().to_string()
    };

    let header_row = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(
            text(arrow)
                .font(t.sans_font())
                .size(t.body_size_px())
                .color(accent),
        )
        .push(
            text(area)
                .font(t.title_font())
                .size(t.body_size_px())
                .color(fg),
        )
        .push(Space::new().width(Length::Fill))
        .push(pill_badge(
            t,
            badge_text,
            Color { a: 0.16, ..accent },
            accent,
        ));

    let mut header = Row::new().spacing(12).align_y(Alignment::Center).push(
        container(
            button(header_row)
                .width(Length::Fill)
                .padding(Padding::from([12.0, 18.0]))
                .on_press(Message::ToggleDoctorArea(area.to_owned()))
                .style(move |_, status| {
                    let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
                    button::Style {
                        background: Some((if hover { header_hover } else { header_bg }).into()),
                        text_color: fg,
                        border: Border {
                            radius: 16.0.into(),
                            ..Default::default()
                        },
                        ..Default::default()
                    }
                }),
        )
        .width(Length::Fill),
    );
    if CATEGORY_ORDER.contains(&area) && expanded {
        header = header.push(text_button(
            t,
            ButtonVariant::Tonal,
            "Re-check",
            (!app.doctor_busy).then(|| Message::RunDoctorCategory(area.to_owned())),
        ));
    }

    let mut section = Column::new().spacing(10).width(Length::Fill).push(header);
    if expanded {
        for check in checks {
            section = section.push(check_card(app, check));
        }
    }
    section.into()
}

fn check_card<'a>(app: &'a RecoveryApp, check: &'a CheckRecord) -> Element<'a, Message> {
    let t = &app.theme;
    let expanded = app.expanded_checks.contains(&check.id);
    let accent = status_color(t, check.status);
    let bg = t.surface_container();
    let title_text = if check.title.is_empty() {
        check.id.as_str()
    } else {
        check.title.as_str()
    };

    let fg = t.on_surface();
    let hover_bg = Color { a: 0.06, ..accent };
    let arrow = if expanded { "▾" } else { "▸" };
    let top = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(
            text(arrow)
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(accent),
        )
        .push(pill_badge(
            t,
            check.status.label().to_owned(),
            Color { a: 0.18, ..accent },
            accent,
        ))
        .push(
            text(title_text)
                .font(t.sans_font())
                .size(t.body_size_px())
                .color(fg),
        )
        .wrap()
        .vertical_spacing(8.0);

    let title_btn = button(top)
        .padding(Padding::from([4.0, 6.0]))
        .on_press(Message::ToggleDoctorCheck(check.id.clone()))
        .style(move |_, status| {
            let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
            button::Style {
                background: hover.then_some(hover_bg.into()),
                text_color: fg,
                border: Border {
                    radius: 12.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }
        });

    let mut row = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(container(title_btn).width(Length::Fill));

    let visible = visible_fix(check);
    if !expanded && let Some(fix) = visible {
        let (kind_label, kind_color) = fix_kind_style(t, fix.kind);
        row = row.push(pill_badge(
            t,
            kind_label.to_owned(),
            Color {
                a: 0.14,
                ..kind_color
            },
            kind_color,
        ));
    }

    let mut body = Column::new()
        .spacing(12)
        .width(Length::Fill)
        .push(row.wrap().vertical_spacing(10.0));

    if expanded {
        if !check.detail.is_empty() {
            body = body.push(
                text(check.detail.as_str())
                    .font(t.sans_font())
                    .size(t.small_size_px())
                    .color(t.on_surface_variant()),
            );
        }
        if !check.blocked_by.is_empty() {
            body = body.push(
                text(format!("Blocked by: {}", check.blocked_by.join(", ")))
                    .font(t.sans_font())
                    .size(t.small_size_px())
                    .color(t.tertiary()),
            );
        }
        if !check.evidence.is_empty() && check.status.is_issue() {
            let mut ev_col = Column::new().spacing(6).width(Length::Fill);
            for line in &check.evidence {
                ev_col = ev_col.push(
                    text(line.as_str())
                        .font(t.mono_font())
                        .size(t.small_size_px())
                        .color(t.on_surface_variant()),
                );
            }
            let ev_bg = t.surface_container_low();
            body = body.push(
                container(ev_col)
                    .width(Length::Fill)
                    .padding(Padding::from([10.0, 14.0]))
                    .style(move |_| container::Style {
                        background: Some(ev_bg.into()),
                        border: Border {
                            radius: 12.0.into(),
                            ..Default::default()
                        },
                        ..Default::default()
                    }),
            );
        }
        if !check.docs.is_empty() {
            body = body.push(
                text(format!("Docs: {}", check.docs))
                    .font(t.sans_font())
                    .size(t.small_size_px())
                    .color(t.on_surface_variant()),
            );
        }
        if let Some(fix) = visible {
            body = body.push(fix_card(app, check, fix));
        }
    }

    container(body)
        .width(Length::Fill)
        .padding(Padding::from([16.0, 20.0]))
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                color: Color { a: 0.30, ..accent },
                width: 1.0,
                radius: 20.0.into(),
            },
            ..Default::default()
        })
        .into()
}

fn fix_card<'a>(
    app: &'a RecoveryApp,
    check: &'a CheckRecord,
    fix: &'a FixSpec,
) -> Element<'a, Message> {
    let t = &app.theme;
    let expanded = app.expanded_fixes.contains(&check.id);
    let (kind_label, kind_color) = fix_kind_style(t, fix.kind);
    let arrow = if expanded { "▾" } else { "▸" };
    let title = if fix.label.is_empty() {
        "Suggested fix"
    } else {
        fix.label.as_str()
    };
    let fg = t.on_surface();
    let card_bg = t.surface_container_low();
    let hover_bg = t.surface_container_high();

    let header_row = Row::new()
        .spacing(10)
        .align_y(Alignment::Center)
        .push(
            text(arrow)
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(kind_color),
        )
        .push(pill_badge(
            t,
            kind_label.to_owned(),
            Color {
                a: 0.16,
                ..kind_color
            },
            kind_color,
        ))
        .push(
            text(format!("Fix: {title}"))
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(fg),
        )
        .wrap()
        .vertical_spacing(6.0);

    let header_btn = button(header_row)
        .width(Length::Fill)
        .padding(Padding::from([10.0, 14.0]))
        .on_press(Message::ToggleDoctorFix(check.id.clone()))
        .style(move |_, status| {
            let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
            button::Style {
                background: hover.then_some(hover_bg.into()),
                text_color: fg,
                border: Border {
                    radius: 12.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }
        });

    let mut content = Column::new()
        .spacing(10)
        .width(Length::Fill)
        .push(header_btn);

    if expanded {
        let mut details = Column::new().spacing(12).width(Length::Fill);

        if !fix.command.is_empty() {
            let cmd_bg = t.surface_container_high();
            details = details.push(
                container(
                    text(fix.command.as_str())
                        .font(t.mono_font())
                        .size(t.small_size_px())
                        .color(t.on_surface()),
                )
                .width(Length::Fill)
                .padding(Padding::from([12.0, 16.0]))
                .style(move |_| container::Style {
                    background: Some(cmd_bg.into()),
                    border: Border {
                        radius: 12.0.into(),
                        ..Default::default()
                    },
                    ..Default::default()
                }),
            );
        }

        let mut actions = Row::new().spacing(10).align_y(Alignment::Center);
        if matches!(fix.kind, FixKind::Auto | FixKind::Explicit) && check.status.is_issue() {
            let apply_label = if app.doctor_dry_run {
                "Preview fix"
            } else if fix.label.is_empty() {
                "Apply fix"
            } else {
                fix.label.as_str()
            };
            actions = actions.push(text_button(
                t,
                ButtonVariant::Tonal,
                apply_label,
                (!app.doctor_busy && check.blocked_by.is_empty())
                    .then(|| Message::RunDoctorFix(check.id.clone())),
            ));
        }
        if !fix.command.is_empty() {
            actions = actions.push(text_button(
                t,
                ButtonVariant::Tonal,
                "Copy command",
                Some(Message::CopyDoctorCommand(fix.command.clone())),
            ));
        }
        if !fix.ui.is_empty() {
            let ui_label = match fix.ui.as_str() {
                "open_log" => Some("Open Logs"),
                "open_folder" => Some("Open folder"),
                "open_config" => Some("Open config"),
                "open_page" if fix.ui_target == "updates" => Some("Open Updates"),
                "open_page" => Some("Open Settings"),
                _ => None,
            };
            if let Some(lbl) = ui_label {
                actions = actions.push(text_button(
                    t,
                    ButtonVariant::Tonal,
                    lbl,
                    Some(Message::OpenDoctorFixUi(
                        fix.ui.clone(),
                        fix.ui_target.clone(),
                    )),
                ));
            }
        }

        details = details.push(actions.wrap().vertical_spacing(8.0));
        content = content.push(container(details).width(Length::Fill).padding(Padding {
            top: 0.0,
            right: 14.0,
            bottom: 10.0,
            left: 14.0,
        }));
    }

    container(content)
        .width(Length::Fill)
        .padding(Padding::from([4.0, 4.0]))
        .style(move |_| container::Style {
            background: Some(card_bg.into()),
            border: Border {
                color: Color {
                    a: 0.25,
                    ..kind_color
                },
                width: 1.0,
                radius: 16.0.into(),
            },
            ..Default::default()
        })
        .into()
}

fn visible_fix(check: &CheckRecord) -> Option<&FixSpec> {
    let fix = check.fix.as_ref()?;
    let show = match fix.kind {
        FixKind::Auto | FixKind::Explicit => check.status.is_issue(),
        FixKind::Manual => !fix.command.is_empty() || !fix.ui.is_empty(),
    };
    show.then_some(fix)
}

fn fix_kind_style(t: &UiTheme, kind: FixKind) -> (&'static str, Color) {
    match kind {
        FixKind::Auto => ("Auto", t.success()),
        FixKind::Explicit => ("Explicit", t.primary()),
        FixKind::Manual => ("Manual", t.tertiary()),
    }
}

fn status_color(t: &UiTheme, status: CheckStatus) -> Color {
    match status {
        CheckStatus::Error => t.error(),
        CheckStatus::Warning => t.tertiary(),
        CheckStatus::Ok => t.success(),
        CheckStatus::Info => t.primary(),
        CheckStatus::Skipped | CheckStatus::Unknown => t.on_surface_variant(),
    }
}
