use std::borrow::Cow;

use iced::widget::{
    Column, Row, Space, button, container, pick_list, rich_text, scrollable, span, text, text_input,
};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::logs::{
    FriendlyLogItem, LogEntry, LogGroup, LogGroupBy, LogSeverity, build_friendly_groups,
    filter_raw_entries, parse_ansi_spans,
};

use crate::app::{Message, RecoveryApp};
use crate::components::buttons::{ButtonVariant, filter_chip, text_button};
use crate::theme::UiTheme;

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let mode_label = if app.logs_raw { "Friendly" } else { "Raw" };

    let has_filtered = !filter_raw_entries(&app.logs, app.logs_levels, &app.logs_query).is_empty();
    let mut actions = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Refresh",
            app.logs_loaded.then_some(Message::RefreshLogs),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            mode_label,
            Some(Message::ToggleLogsMode),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Copy log",
            has_filtered.then_some(Message::CopyLog),
        ));

    if let Some(status) = &app.copy_status {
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
            text("Logs")
                .font(t.title_font())
                .size(t.title_size_px() * 1.15)
                .color(t.on_surface()),
        )
        .push(actions.wrap().vertical_spacing(10.0))
        .wrap()
        .vertical_spacing(12.0);

    let search = styled_search(t, &app.logs_query);
    let mut controls = Row::new()
        .spacing(14)
        .align_y(Alignment::Center)
        .push(search);
    if !app.logs_raw {
        controls = controls.push(styled_group_picker(t, app.logs_group_by));
    }

    let counts = [
        app.log_summary.errors,
        app.log_summary.warnings,
        app.log_summary.infos,
        app.log_summary.debugs,
    ];
    let mut chips = Row::new().spacing(12).align_y(Alignment::Center);
    for sev in LogSeverity::ALL {
        let idx = sev.index();
        let label = format!("{} {}", sev.label(), counts[idx]);
        chips = chips.push(filter_chip(
            t,
            label,
            app.logs_levels[idx],
            severity_color(t, sev),
            Message::ToggleLogLevel(sev),
        ));
    }

    let chips = chips.wrap().vertical_spacing(10.0);

    let body: Element<'a, Message> = if let Some(err) = &app.logs_error {
        centered_message(t, err.as_str(), t.error())
    } else if !app.logs_loaded {
        centered_message(t, "Loading...", t.on_surface_variant())
    } else if app.logs.is_empty() {
        centered_message(t, "No logs found", t.on_surface_variant())
    } else if app.logs_raw {
        raw_view(t, &app.logs, app.logs_levels, &app.logs_query)
    } else {
        friendly_view(app)
    };

    Column::new()
        .spacing(18)
        .padding(Padding::from([
            if app.sidebar_open() { 26.0 } else { 58.0 },
            28.0,
        ]))
        .width(Length::Fill)
        .height(Length::Fill)
        .push(header)
        .push(controls)
        .push(chips)
        .push(body)
        .into()
}

fn styled_search<'a>(t: &UiTheme, query: &'a str) -> Element<'a, Message> {
    let bg = t.surface_container_low();
    let bg_focus = t.surface_container();
    let border = t.outline_variant();
    let border_focus = t.primary();
    let fg = t.on_surface();
    let muted = t.on_surface_variant();
    text_input("Search logs...", query)
        .on_input(Message::SetLogsQuery)
        .font(t.sans_font())
        .size(t.body_size_px())
        .padding(Padding::from([12.0, 20.0]))
        .width(Length::Fill)
        .style(move |_, status| {
            let active = matches!(status, text_input::Status::Focused { .. });
            text_input::Style {
                background: (if active { bg_focus } else { bg }).into(),
                border: Border {
                    color: if active { border_focus } else { border },
                    width: if active { 1.5 } else { 1.0 },
                    radius: 999.0.into(),
                },
                icon: muted,
                placeholder: muted,
                value: fg,
                selection: Color {
                    a: 0.30,
                    ..border_focus
                },
            }
        })
        .into()
}

fn styled_group_picker<'a>(t: &UiTheme, current: LogGroupBy) -> Element<'a, Message> {
    let bg = t.secondary_container();
    let fg = t.on_secondary_container();
    let border = t.outline_variant();
    let menu_bg = t.surface_container_high();
    pick_list(LogGroupBy::ALL, Some(current), Message::SetLogsGroupBy)
        .font(t.sans_font())
        .text_size(t.body_size_px())
        .padding(Padding::from([12.0, 20.0]))
        .style(move |_, _| pick_list::Style {
            text_color: fg,
            placeholder_color: fg,
            handle_color: fg,
            background: bg.into(),
            border: Border {
                color: border,
                width: 0.0,
                radius: 999.0.into(),
            },
        })
        .menu_style(move |_| iced::widget::overlay::menu::Style {
            background: menu_bg.into(),
            border: Border {
                color: border,
                width: 1.0,
                radius: 16.0.into(),
            },
            text_color: fg,
            selected_text_color: fg,
            selected_background: bg.into(),
            shadow: Default::default(),
        })
        .into()
}

fn friendly_view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let groups = build_friendly_groups(
        &app.logs,
        app.logs_group_by,
        app.logs_levels,
        &app.logs_query,
    );
    if groups.is_empty() {
        return centered_message(t, "No matching logs", t.on_surface_variant());
    }

    let mut list = Column::new().spacing(20).width(Length::Fill);
    for group in groups {
        let collapsed = app.is_group_collapsed(&group.key, group.default_collapsed);
        list = list.push(group_section(t, group, collapsed));
    }
    scrollable(list)
        .width(Length::Fill)
        .height(Length::Fill)
        .into()
}

fn group_section<'a>(t: &UiTheme, group: LogGroup<'a>, collapsed: bool) -> Element<'a, Message> {
    let total_lines: usize = group.items.iter().map(|i| i.count).sum();
    let accent = severity_color(t, group.severity);
    let arrow = if collapsed { "▸" } else { "▾" };
    let header_bg = t.surface_container_low();
    let header_hover = t.surface_container_high();
    let fg = t.on_surface();
    let muted = t.on_surface_variant();

    let header_content = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(
            text(arrow)
                .font(t.sans_font())
                .size(t.body_size_px())
                .color(accent),
        )
        .push(
            text(group.label)
                .font(t.title_font())
                .size(t.body_size_px())
                .color(fg),
        )
        .push(Space::new().width(Length::Fill))
        .push(pill_badge(
            t,
            total_lines.to_string(),
            t.surface_container_high(),
            muted,
        ));

    let header = button(header_content)
        .width(Length::Fill)
        .padding(Padding::from([12.0, 18.0]))
        .on_press(Message::ToggleLogGroup(group.key, collapsed))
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
        });

    let mut section = Column::new().spacing(12).width(Length::Fill).push(header);
    if !collapsed {
        for item in group.items {
            section = section.push(entry_card(t, item));
        }
    }
    section.into()
}

fn entry_card<'a>(t: &UiTheme, item: FriendlyLogItem<'a>) -> Element<'a, Message> {
    let entry = item.entry;
    let accent = severity_color(t, entry.severity);
    let bg = t.surface_container();
    let mut meta = Row::new()
        .spacing(10)
        .align_y(Alignment::Center)
        .push(pill_badge(
            t,
            entry.severity.label().to_owned(),
            Color { a: 0.18, ..accent },
            accent,
        ))
        .push(pill_badge(
            t,
            entry.source.clone(),
            t.surface_container_high(),
            t.on_surface_variant(),
        ));

    if item.count > 1 {
        meta = meta.push(pill_badge(
            t,
            format!("×{}", item.count),
            t.secondary_container(),
            t.on_secondary_container(),
        ));
    }

    meta = meta.push(
        text(item.latest_timestamp)
            .font(t.mono_font())
            .size(t.small_size_px())
            .color(t.on_surface_variant()),
    );

    let mut content = Column::new()
        .spacing(10)
        .width(Length::Fill)
        .push(meta.wrap().vertical_spacing(6.0))
        .push(
            text(entry.summary.as_str())
                .font(t.sans_font())
                .size(t.body_size_px())
                .color(t.on_surface()),
        );

    if !entry.hint.is_empty() {
        content = content.push(
            text(entry.hint.as_str())
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(t.on_surface_variant()),
        );
    }

    if !item.caused_by.is_empty() {
        content = content.push(caused_by_chain(t, &item.caused_by, accent));
    }

    container(content)
        .width(Length::Fill)
        .padding(Padding::from([16.0, 20.0]))
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                color: Color { a: 0.35, ..accent },
                width: 1.0,
                radius: 20.0.into(),
            },
            ..Default::default()
        })
        .into()
}

fn caused_by_chain<'a>(
    t: &UiTheme,
    children: &[&'a LogEntry],
    accent: Color,
) -> Element<'a, Message> {
    let mut rows = Column::new().spacing(8).width(Length::Fill);
    for child in children {
        let tick = container(
            Space::new()
                .width(Length::Fixed(2.0))
                .height(Length::Fixed(16.0)),
        )
        .style(move |_| container::Style {
            background: Some(Color { a: 0.45, ..accent }.into()),
            border: Border {
                radius: 999.0.into(),
                ..Default::default()
            },
            ..Default::default()
        });
        rows = rows.push(
            Row::new()
                .spacing(10)
                .align_y(Alignment::Start)
                .push(tick)
                .push(
                    text("↳")
                        .font(t.mono_font())
                        .size(t.body_size_px())
                        .color(accent),
                )
                .push(
                    text(child.summary.as_str())
                        .font(t.mono_font())
                        .size(t.small_size_px())
                        .color(t.on_surface_variant()),
                ),
        );
    }

    let chain_bg = t.surface_container_low();
    container(rows)
        .width(Length::Fill)
        .padding(Padding::from([12.0, 16.0]))
        .style(move |_| container::Style {
            background: Some(chain_bg.into()),
            border: Border {
                radius: 14.0.into(),
                ..Default::default()
            },
            ..Default::default()
        })
        .into()
}

fn pill_badge<'a>(t: &UiTheme, label: String, bg: Color, fg: Color) -> Element<'a, Message> {
    container(
        text(label)
            .font(t.sans_font())
            .size(t.small_size_px())
            .color(fg),
    )
    .padding(Padding::from([4.0, 12.0]))
    .style(move |_| container::Style {
        background: Some(bg.into()),
        border: Border {
            radius: 999.0.into(),
            ..Default::default()
        },
        ..Default::default()
    })
    .into()
}

fn raw_view<'a>(
    t: &UiTheme,
    entries: &'a [LogEntry],
    enabled: [bool; 4],
    query: &str,
) -> Element<'a, Message> {
    let filtered = filter_raw_entries(entries, enabled, query);
    if filtered.is_empty() {
        return centered_message(t, "No matching logs", t.on_surface_variant());
    }

    let mono = t.mono_font();
    let font_size = t.small_size_px();
    let mut lines = Column::new().spacing(6).width(Length::Fill);

    for entry in filtered {
        let sev_color = severity_color(t, entry.severity);
        let has_ansi = entry.raw_ansi.contains('\x1b');
        let mut spans: Vec<iced::widget::text::Span<'a, ()>> = vec![
            span(Cow::Owned(format!("{} ", entry.timestamp)))
                .font(mono)
                .size(font_size)
                .color(t.on_surface_variant()),
        ];

        if has_ansi {
            for seg in parse_ansi_spans(&entry.raw_ansi) {
                let color = seg
                    .fg_code
                    .map_or_else(|| t.on_surface(), |code| t.ansi_color(code));
                let mut s = span(Cow::Owned(seg.text))
                    .font(mono)
                    .size(font_size)
                    .color(color);
                if seg.bold {
                    s = s.font(iced::Font {
                        weight: iced::font::Weight::Bold,
                        ..mono
                    });
                }
                spans.push(s);
            }
        } else {
            let color = match entry.severity {
                LogSeverity::Info => t.on_surface(),
                LogSeverity::Debug => t.on_surface_variant(),
                LogSeverity::Warning | LogSeverity::Error => sev_color,
            };
            spans.push(
                span(Cow::Borrowed(entry.raw.as_str()))
                    .font(mono)
                    .size(font_size)
                    .color(color),
            );
        }

        lines = lines.push(rich_text(spans).width(Length::Fill));
    }

    let bg = t.surface_container_low();
    let border = t.outline_variant();
    let panel = container(lines)
        .width(Length::Fill)
        .padding(Padding::from([18.0, 22.0]))
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                color: border,
                width: 1.0,
                radius: 20.0.into(),
            },
            ..Default::default()
        });

    scrollable(panel)
        .width(Length::Fill)
        .height(Length::Fill)
        .into()
}

fn severity_color(t: &UiTheme, severity: LogSeverity) -> Color {
    match severity {
        LogSeverity::Error => t.error(),
        LogSeverity::Warning => t.tertiary(),
        LogSeverity::Info => t.primary(),
        LogSeverity::Debug => t.on_surface_variant(),
    }
}

fn centered_message<'a>(t: &UiTheme, label: &'a str, color: Color) -> Element<'a, Message> {
    container(
        text(label)
            .font(t.sans_font())
            .size(t.body_size_px())
            .color(color),
    )
    .width(Length::Fill)
    .height(Length::Fill)
    .align_x(Alignment::Center)
    .align_y(Alignment::Center)
    .into()
}
