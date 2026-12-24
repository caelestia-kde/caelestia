use std::borrow::Cow;

use iced::widget::{
    Column, Row, Space, button, container, mouse_area, pick_list, rich_text, scrollable, span,
    text, text_input,
};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::logs::{
    FriendlyLogItem, LogEntry, LogGroup, LogGroupBy, LogSeverity, build_friendly_groups,
    filter_raw_entries, parse_ansi_spans,
};

use crate::app::{Message, RecoveryApp};
use crate::components::buttons::{ButtonVariant, icon_text_button};
use crate::components::common::{centered_message, page_header, pill_badge, with_tooltip};
use crate::components::icons::{IconKind, icon};
use crate::components::rows::{connected_divider, connected_slot_radius};
use crate::theme::UiTheme;

struct GroupStyleState {
    collapsed: bool,
    pinned: bool,
    hovered: bool,
    first: bool,
    last: bool,
}

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let mode_label = if app.logs_raw { "Friendly" } else { "Raw" };
    let mode_icon = if app.logs_raw {
        IconKind::Notes
    } else {
        IconKind::Code
    };

    let has_filtered = !filter_raw_entries(&app.logs, [true; 4], &app.logs_query).is_empty();
    let actions = Row::new()
        .spacing(10)
        .align_y(Alignment::Center)
        .push(icon_text_button(
            t,
            ButtonVariant::Tonal,
            IconKind::Restart,
            "Refresh",
            app.logs_loaded.then_some(Message::RefreshLogs),
        ))
        .push(with_tooltip(
            t,
            icon_text_button(
                t,
                ButtonVariant::Tonal,
                mode_icon,
                mode_label,
                Some(Message::ToggleLogsMode),
            ),
            "Switch between grouped and raw log views",
        ))
        .push(with_tooltip(
            t,
            icon_text_button(
                t,
                ButtonVariant::Tonal,
                IconKind::Copy,
                "Copy log",
                has_filtered.then_some(Message::CopyLog),
            ),
            "Copy currently filtered log lines",
        ));

    let header = page_header(
        t,
        "Logs",
        app.copy_status.as_deref(),
        Some(actions.wrap().vertical_spacing(10.0).into()),
    );

    let search = styled_search(t, &app.logs_query);
    let mut controls = Row::new()
        .spacing(14)
        .align_y(Alignment::Center)
        .push(search);
    if !app.logs_raw {
        controls = controls.push(styled_group_picker(t, app.logs_group_by));
    }

    let body: Element<'a, Message> = if let Some(err) = &app.logs_error {
        centered_message(t, err.as_str(), t.error())
    } else if !app.logs_loaded {
        centered_message(t, "Loading...", t.on_surface_variant())
    } else if app.logs.is_empty() {
        centered_message(t, "No logs found", t.on_surface_variant())
    } else if app.logs_raw {
        raw_view(t, &app.logs, [true; 4], &app.logs_query)
    } else {
        friendly_view(app)
    };

    Column::new()
        .spacing(18)
        .padding(Padding::from([26.0, 28.0]))
        .width(Length::Fill)
        .height(Length::Fill)
        .push(header)
        .push(controls)
        .push(body)
        .into()
}

fn styled_search<'a>(t: &UiTheme, query: &'a str) -> Element<'a, Message> {
    let bg = t.surface_container_low();
    let border = t.outline_variant();
    let border_focus = t.primary();
    let fg = t.on_surface();
    let muted = t.on_surface_variant();
    let input = text_input("Search logs...", query)
        .on_input(Message::SetLogsQuery)
        .font(t.sans_font())
        .size(t.body_size_px())
        .padding(Padding::from([10.0, 4.0]))
        .width(Length::Fill)
        .style(move |_, _| text_input::Style {
            background: Color::TRANSPARENT.into(),
            border: Border::default(),
            icon: muted,
            placeholder: muted,
            value: fg,
            selection: Color {
                a: 0.30,
                ..border_focus
            },
        });
    container(
        Row::new()
            .spacing(10)
            .align_y(Alignment::Center)
            .push(icon(IconKind::Search, 18.0, muted))
            .push(input),
    )
    .width(Length::Fill)
    .padding(Padding::from([0.0, 16.0]))
    .style(move |_| container::Style {
        background: Some(bg.into()),
        border: Border {
            color: border,
            width: 1.0,
            radius: 999.0.into(),
        },
        ..Default::default()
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
    let groups = build_friendly_groups(&app.logs, app.logs_group_by, [true; 4], &app.logs_query);
    if groups.is_empty() {
        return centered_message(t, "No matching logs", t.on_surface_variant());
    }

    let count = groups.len();
    let mut list = Column::new().spacing(0).width(Length::Fill);
    for (i, group) in groups.into_iter().enumerate() {
        if i > 0 {
            list = list.push(connected_divider(t, t.surface_container()));
        }
        let pinned = app.pinned_log_groups.contains(&group.key);
        let collapsed = if pinned {
            false
        } else {
            app.is_group_collapsed(&group.key, group.default_collapsed)
        };
        let hovered = app.hovered_log_group.as_deref() == Some(group.key.as_str());
        let state = GroupStyleState {
            collapsed,
            pinned,
            hovered,
            first: i == 0,
            last: i + 1 == count,
        };
        list = list.push(group_section(t, group, state));
    }
    scrollable(list)
        .width(Length::Fill)
        .height(Length::Fill)
        .spacing(12.0)
        .into()
}

fn group_section<'a>(
    t: &UiTheme,
    group: LogGroup<'a>,
    state: GroupStyleState,
) -> Element<'a, Message> {
    let GroupStyleState {
        collapsed,
        pinned,
        hovered,
        first,
        last,
    } = state;
    let total_lines: usize = group.items.iter().map(|i| i.count).sum();
    let accent = severity_color(t, group.severity);
    let arrow_icon = if pinned {
        IconKind::Pin
    } else if collapsed {
        IconKind::ChevronRight
    } else {
        IconKind::ChevronDown
    };
    let card_bg = if hovered {
        t.surface_container_high()
    } else {
        t.surface_container()
    };
    let badge_bg = if hovered {
        t.surface_container_highest()
    } else {
        t.surface_container_high()
    };
    let fg = t.on_surface();
    let muted = t.on_surface_variant();
    let pin_key = group.key.clone();
    let enter_key = group.key.clone();
    let exit_key = group.key.clone();
    let pin_hover_bg = Color { a: 0.14, ..accent };
    let card_radius = connected_slot_radius(first, last);
    let header_radius = connected_slot_radius(first, last && collapsed);

    let pin_btn = button(icon(arrow_icon, 16.0, accent))
        .padding(Padding::from([4.0, 4.0]))
        .on_press(Message::TogglePinLogGroup(pin_key))
        .style(move |_, status| {
            let btn_hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
            button::Style {
                background: btn_hover.then_some(pin_hover_bg.into()),
                border: Border {
                    radius: 8.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }
        });

    let header_content = Row::new()
        .spacing(10)
        .align_y(Alignment::Center)
        .push(pin_btn)
        .push(
            text(group.label)
                .font(t.title_font())
                .size(t.body_size_px())
                .color(fg),
        )
        .push(Space::new().width(Length::Fill))
        .push(pill_badge(t, total_lines.to_string(), badge_bg, muted));

    let header = mouse_area(
        button(header_content)
            .width(Length::Fill)
            .padding(Padding::from([14.0, 20.0]))
            .on_press(Message::ToggleLogGroup(group.key, collapsed))
            .style(move |_, _| button::Style {
                background: None,
                text_color: fg,
                border: Border {
                    radius: header_radius,
                    ..Default::default()
                },
                ..Default::default()
            }),
    )
    .on_enter(Message::EnterLogGroup(enter_key))
    .on_exit(Message::ExitLogGroup(exit_key));

    let mut section = Column::new().width(Length::Fill).push(header);
    if !collapsed {
        let mut items_col = Column::new().spacing(10).width(Length::Fill);
        for item in group.items {
            items_col = items_col.push(entry_card(t, item, hovered));
        }
        let inner_scroll = scrollable(items_col).width(Length::Fill).spacing(10.0);
        section = section.push(
            container(inner_scroll)
                .width(Length::Fill)
                .max_height(380.0)
                .padding(Padding {
                    top: 0.0,
                    right: 14.0,
                    bottom: 14.0,
                    left: 14.0,
                }),
        );
    }

    container(section)
        .width(Length::Fill)
        .style(move |_| container::Style {
            background: Some(card_bg.into()),
            border: Border {
                radius: card_radius,
                ..Default::default()
            },
            ..Default::default()
        })
        .into()
}

fn entry_card<'a>(
    t: &UiTheme,
    item: FriendlyLogItem<'a>,
    parent_hovered: bool,
) -> Element<'a, Message> {
    let entry = item.entry;
    let accent = severity_color(t, entry.severity);
    let bg = if parent_hovered {
        t.surface_container_highest()
    } else {
        t.surface_container_high()
    };
    let source_bg = if parent_hovered {
        Color {
            a: 0.09,
            ..t.on_surface()
        }
    } else {
        t.surface_container_highest()
    };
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
            source_bg,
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
                radius: 14.0.into(),
                ..Default::default()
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

    let bg = t.surface_container_lowest();
    let panel = container(lines)
        .width(Length::Fill)
        .padding(Padding::from([18.0, 22.0]))
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                radius: 18.0.into(),
                ..Default::default()
            },
            ..Default::default()
        });

    scrollable(panel)
        .width(Length::Fill)
        .height(Length::Fill)
        .spacing(12.0)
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
