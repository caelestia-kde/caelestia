use iced::widget::{Column, Row, Space, button, container, scrollable, stack, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::ledger::{SAFE_MODE_AFTER, crash_text, format_epoch};

use crate::app::{Message, RecoveryApp};
use crate::components::buttons::{ButtonVariant, icon_text_button};
use crate::components::common::pill_badge;
use crate::components::icons::{IconKind, icon};
use crate::components::motion::lerp_color;
use crate::components::ring::{health_ring, health_ring_diameter};
use crate::components::shape::{BadgeShape, status_badge};
use crate::routes::Route;
use crate::theme::UiTheme;

fn bento_row_heights(t: &UiTheme) -> (f32, f32) {
    let ring_px = health_ring_diameter(t.title_size_px() * 0.85);
    let doctor_min_h = 42.0
        + ring_px
        + 12.0
        + (t.small_size_px() * 1.35)
        + 6.0
        + (t.body_size_px() * 1.05 * 1.35 * 2.0)
        + 6.0
        + (t.small_size_px() * 1.35 + 8.0)
        + 14.0
        + 8.0;
    let safe_min_h = 42.0 + 42.0 + 12.0 + (t.small_size_px() * 0.9 * 1.35);
    let crash_min_h = 42.0
        + (t.small_size_px() * 1.35)
        + 2.0
        + (t.body_size_px() * 1.35 * 2.0)
        + 2.0
        + (t.small_size_px() * 0.92 * 1.35);
    (
        doctor_min_h.max(288.0),
        safe_min_h.max(crash_min_h).max(124.0),
    )
}

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let is_running = app.is_running();

    let (middle_h, bottom_h) = bento_row_heights(t);

    let hero = hero_card(app);
    let middle = Row::new()
        .spacing(16)
        .width(Length::Fill)
        .height(Length::Fixed(middle_h))
        .push(
            container(doctor_bento(app))
                .width(Length::FillPortion(1))
                .height(Length::Fill),
        )
        .push(
            container(logs_bento(app))
                .width(Length::FillPortion(1))
                .height(Length::Fill),
        );
    let bottom = Row::new()
        .spacing(16)
        .width(Length::Fill)
        .height(Length::Fixed(bottom_h))
        .push(
            container(safe_mode_tile(app))
                .width(Length::FillPortion(1))
                .height(Length::Fill),
        )
        .push(
            container(crash_tile(app))
                .width(Length::FillPortion(1))
                .height(Length::Fill),
        );

    let bento = Column::new()
        .spacing(16)
        .width(Length::Fill)
        .push(hero)
        .push(middle)
        .push(bottom);

    let foreground = scrollable(
        container(bento)
            .width(Length::Fill)
            .padding(Padding::from([26.0, 28.0]))
            .align_x(Alignment::Center),
    )
    .width(Length::Fill)
    .height(Length::Fill)
    .spacing(12.0);

    if is_running {
        let bg = app.bg_shapes.view(
            [
                t.primary_container(),
                t.secondary_container(),
                t.tertiary_container(),
                t.outline_variant(),
            ],
            t.is_dark(),
        );
        stack![bg, foreground].into()
    } else {
        foreground.into()
    }
}

fn hero_card<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let (badge_label, shape, target_fill, target_ring, target_fg, headline, unit_line) =
        match (&app.unit_status, app.unit_failed) {
            (Some(s), _) if s.is_running() => (
                "Running",
                BadgeShape::Cycle(app.home_shape_phase),
                t.success_container(),
                t.success(),
                t.on_success_container(),
                "Shell is running",
                format!(
                    "caelestia-shell.service · {} ({})",
                    s.active_state, s.sub_state
                ),
            ),
            (Some(s), _) => (
                "Stopped",
                BadgeShape::Clover8,
                t.error_container(),
                t.error(),
                t.on_error_container(),
                "Shell is stopped",
                format!(
                    "caelestia-shell.service · {} ({})",
                    s.active_state, s.sub_state
                ),
            ),
            (None, true) => (
                "Unknown",
                BadgeShape::SoftSquare,
                t.surface_container_highest(),
                t.outline_variant(),
                t.on_surface_variant(),
                "Service unavailable",
                "Could not query caelestia-shell.service".to_owned(),
            ),
            (None, false) => (
                "...",
                BadgeShape::SoftSquare,
                t.surface_container_highest(),
                t.outline_variant(),
                t.on_surface_variant(),
                "Checking shell...",
                "Querying caelestia-shell.service".to_owned(),
            ),
        };

    let color_t = app.home_badge_color_t.value();
    let (prev_fill, prev_ring, prev_fg) = app.home_prev_colors;
    let fill = lerp_color(prev_fill, target_fill, color_t);
    let ring = lerp_color(prev_ring, target_ring, color_t);
    let fg = lerp_color(prev_fg, target_fg, color_t);

    let mut chips = Row::new()
        .spacing(8)
        .align_y(Alignment::Center)
        .push(pill_badge(
            t,
            format!("Build {}", app.ledger.build),
            t.surface_container_high(),
            t.on_surface_variant(),
        ));
    if let Some(ts) = app.ledger.healthy_at {
        chips = chips.push(pill_badge(
            t,
            format!("Healthy {}", format_epoch(ts)),
            t.surface_container_high(),
            t.on_surface_variant(),
        ));
    }

    let mut actions = Row::new().spacing(10).align_y(Alignment::Center);
    let show_restart = app.unit_failed || matches!(&app.unit_status, Some(s) if !s.is_running());
    if show_restart {
        actions = actions.push(icon_text_button(
            t,
            ButtonVariant::Primary,
            IconKind::Restart,
            "Restart shell",
            (!app.system_busy).then_some(Message::RestartShell),
        ));
    }
    if app.ledger.safe_mode {
        actions = actions.push(icon_text_button(
            t,
            ButtonVariant::Tonal,
            IconKind::Extension,
            "Turn plugins on",
            (!app.system_busy).then_some(Message::TurnPluginsOn),
        ));
    }

    let mut right = Column::new()
        .spacing(10)
        .width(Length::Fill)
        .push(
            text(headline)
                .font(t.title_font())
                .size(t.title_size_px() * 1.1)
                .width(Length::Fill)
                .wrapping(text::Wrapping::WordOrGlyph)
                .color(t.on_surface()),
        )
        .push(
            text(unit_line)
                .font(t.mono_font())
                .size(t.small_size_px())
                .width(Length::Fill)
                .wrapping(text::Wrapping::WordOrGlyph)
                .color(t.on_surface_variant()),
        )
        .push(chips.wrap().vertical_spacing(6.0));
    if show_restart || app.ledger.safe_mode {
        right = right.push(actions.wrap().vertical_spacing(8.0));
    }

    let body = Row::new()
        .spacing(24)
        .width(Length::Fill)
        .align_y(Alignment::Center)
        .push(status_badge(
            badge_label,
            shape,
            fill,
            ring,
            fg,
            t.title_font(),
            t.title_size_px(),
            app.home_badge_scale.value(),
        ))
        .push(right);

    bento_card(t, body.into(), false, None)
}

fn doctor_bento<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let ratio = app.doctor_ring_ratio.value().clamp(0.0, 1.0);
    let pct = (ratio * 100.0).round() as u32;

    let (ring_accent, headline, badge_label, badge_bg, badge_fg, bar) =
        if app.doctor_error.is_some() {
            (
                t.error(),
                "Scan failed".to_owned(),
                "Error".to_owned(),
                t.error_container(),
                t.on_error_container(),
                segmented_bar(t, &[(1, t.error())]),
            )
        } else if let Some(report) = &app.doctor {
            let s = &report.summary;
            let issues = s.issues();
            let (accent, title, lbl, b_bg, b_fg) = if s.error > 0 {
                (
                    t.error(),
                    format!("{issues} need attention"),
                    plural(s.error, "error", "errors"),
                    t.error_container(),
                    t.on_error_container(),
                )
            } else if s.warning > 0 {
                (
                    t.tertiary(),
                    plural(s.warning, "warning", "warnings"),
                    format!("{} passed", s.ok),
                    t.secondary_container(),
                    t.on_secondary_container(),
                )
            } else {
                (
                    t.success(),
                    "Shell is healthy".to_owned(),
                    format!("{} passed", s.ok),
                    t.success_container(),
                    t.on_success_container(),
                )
            };
            let bar = segmented_bar(
                t,
                &[
                    (s.ok, t.success()),
                    (s.warning, t.tertiary()),
                    (s.error, t.error()),
                ],
            );
            (accent, title, lbl, b_bg, b_fg, bar)
        } else {
            (
                t.primary(),
                "Running checks".to_owned(),
                "Pending".to_owned(),
                t.surface_container_high(),
                t.on_surface_variant(),
                segmented_bar(t, &[]),
            )
        };

    let info_col = Column::new()
        .spacing(6)
        .width(Length::Fill)
        .push(
            text("Doctor")
                .font(t.sans_font())
                .size(t.small_size_px())
                .width(Length::Fill)
                .color(t.on_surface_variant()),
        )
        .push(
            text(headline)
                .font(t.title_font())
                .size(t.body_size_px() * 1.05)
                .width(Length::Fill)
                .wrapping(text::Wrapping::WordOrGlyph)
                .color(t.on_surface()),
        )
        .push(pill_badge(t, badge_label, badge_bg, badge_fg));

    let body = Column::new()
        .width(Length::Fill)
        .height(Length::Fill)
        .push(
            container(health_ring(
                ratio,
                format!("{pct}%"),
                ring_accent,
                t.surface_container_highest(),
                t.on_surface(),
                t.title_font(),
                t.title_size_px() * 0.85,
            ))
            .width(Length::Fill)
            .align_x(Alignment::Center),
        )
        .push(Space::new().height(Length::Fixed(12.0)))
        .push(info_col)
        .push(Space::new().height(Length::Fill))
        .push(bar);

    bento_card(
        t,
        body.into(),
        true,
        Some(Message::OpenRoute(Route::Doctor)),
    )
}

fn logs_bento<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let s = &app.log_summary;

    let (headline, center, bar): (String, Element<'a, Message>, Element<'a, Message>) =
        if app.logs_error.is_some() {
            (
                "Unavailable".to_owned(),
                container(
                    text("Could not read journal")
                        .font(t.sans_font())
                        .size(t.small_size_px())
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface_variant()),
                )
                .width(Length::Fill)
                .into(),
                segmented_bar(t, &[(1, t.error())]),
            )
        } else if !app.logs_loaded {
            (
                "Loading...".to_owned(),
                container(
                    text("Reading shell journal")
                        .font(t.sans_font())
                        .size(t.small_size_px())
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface_variant()),
                )
                .width(Length::Fill)
                .into(),
                segmented_bar(t, &[]),
            )
        } else {
            let issues = s.errors + s.warnings;
            let title = if s.has_library_issue {
                "Library issue".to_owned()
            } else if s.has_qt_mismatch {
                "Qt mismatch".to_owned()
            } else if issues == 0 {
                "All clear".to_owned()
            } else {
                format!("{issues} flagged")
            };
            let rows = [
                ("Errors", s.errors, t.error()),
                ("Warnings", s.warnings, t.tertiary()),
                ("Info", s.infos, t.primary()),
                ("Debug", s.debugs, t.outline_variant()),
            ];
            let divider_color = Color {
                a: 0.24,
                ..t.outline_variant()
            };
            let mut breakdown = Column::new().width(Length::Fill);
            for (idx, (label, count, color)) in rows.into_iter().enumerate() {
                if idx > 0 {
                    breakdown = breakdown.push(
                        container(Space::new().width(Length::Fill).height(Length::Fixed(1.0)))
                            .style(move |_| container::Style {
                                background: Some(divider_color.into()),
                                ..Default::default()
                            }),
                    );
                }
                let dot_color = if count > 0 {
                    color
                } else {
                    Color { a: 0.35, ..color }
                };
                let count_color = if count > 0 {
                    t.on_surface()
                } else {
                    t.on_surface_variant()
                };
                breakdown = breakdown.push(
                    container(
                        Row::new()
                            .spacing(10)
                            .width(Length::Fill)
                            .align_y(Alignment::Center)
                            .push(
                                container(
                                    Space::new()
                                        .width(Length::Fixed(8.0))
                                        .height(Length::Fixed(8.0)),
                                )
                                .style(move |_| container::Style {
                                    background: Some(dot_color.into()),
                                    border: Border {
                                        radius: 999.0.into(),
                                        ..Default::default()
                                    },
                                    ..Default::default()
                                }),
                            )
                            .push(
                                text(label)
                                    .font(t.sans_font())
                                    .size(t.small_size_px())
                                    .width(Length::Fill)
                                    .color(t.on_surface_variant()),
                            )
                            .push(
                                text(count.to_string())
                                    .font(t.title_font())
                                    .size(t.body_size_px())
                                    .color(count_color),
                            ),
                    )
                    .width(Length::Fill)
                    .padding(Padding::from([6.0, 2.0])),
                );
            }
            let bar = segmented_bar(
                t,
                &[
                    (s.errors, t.error()),
                    (s.warnings, t.tertiary()),
                    (s.infos, t.primary()),
                    (s.debugs, t.outline_variant()),
                ],
            );
            (title, breakdown.into(), bar)
        };

    let header = Row::new()
        .spacing(12)
        .width(Length::Fill)
        .align_y(Alignment::Center)
        .push(icon_tile(
            IconKind::Logs,
            t.primary_container(),
            t.primary(),
        ))
        .push(
            Column::new()
                .spacing(2)
                .width(Length::Fill)
                .push(
                    text("Logs")
                        .font(t.sans_font())
                        .size(t.small_size_px())
                        .width(Length::Fill)
                        .color(t.on_surface_variant()),
                )
                .push(
                    text(headline)
                        .font(t.title_font())
                        .size(t.body_size_px() * 1.05)
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface()),
                ),
        )
        .push(icon(IconKind::ChevronRight, 14.0, t.on_surface_variant()));

    let body = Column::new()
        .width(Length::Fill)
        .height(Length::Fill)
        .push(header)
        .push(Space::new().height(Length::Fill))
        .push(center)
        .push(Space::new().height(Length::Fill))
        .push(bar);

    bento_card(t, body.into(), true, Some(Message::OpenRoute(Route::Logs)))
}

fn safe_mode_tile<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let (tile_bg, tile_fg, state_text) = if app.ledger.safe_mode {
        (t.error_container(), t.on_error_container(), "Active")
    } else if app.ledger.streak_count > 0 {
        (t.secondary_container(), t.tertiary(), "Watching")
    } else {
        (t.success_container(), t.on_success_container(), "Off")
    };

    let mut dots = Row::new().spacing(6).align_y(Alignment::Center);
    for step in 0..SAFE_MODE_AFTER {
        let filled = app.ledger.safe_mode || app.ledger.streak_count > step;
        let dot_color = if app.ledger.safe_mode {
            t.error()
        } else if filled {
            t.tertiary()
        } else {
            t.surface_container_highest()
        };
        dots = dots.push(
            container(
                Space::new()
                    .width(Length::Fixed(18.0))
                    .height(Length::Fixed(6.0)),
            )
            .style(move |_| container::Style {
                background: Some(dot_color.into()),
                border: Border {
                    radius: 999.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }),
        );
    }
    let streak_label = format!(
        "{}/{} failed starts",
        app.ledger.streak_count.min(SAFE_MODE_AFTER),
        SAFE_MODE_AFTER
    );

    let body = Column::new()
        .width(Length::Fill)
        .height(Length::Fill)
        .push(
            Row::new()
                .spacing(12)
                .width(Length::Fill)
                .align_y(Alignment::Center)
                .push(icon_tile(IconKind::Extension, tile_bg, tile_fg))
                .push(
                    Column::new()
                        .spacing(2)
                        .width(Length::Fill)
                        .push(
                            text("Safe mode")
                                .font(t.sans_font())
                                .size(t.small_size_px())
                                .width(Length::Fill)
                                .color(t.on_surface_variant()),
                        )
                        .push(
                            text(state_text)
                                .font(t.title_font())
                                .size(t.body_size_px())
                                .width(Length::Fill)
                                .wrapping(text::Wrapping::WordOrGlyph)
                                .color(t.on_surface()),
                        ),
                ),
        )
        .push(Space::new().height(Length::Fill))
        .push(
            Row::new()
                .spacing(10)
                .width(Length::Fill)
                .align_y(Alignment::Center)
                .push(dots)
                .push(
                    text(streak_label)
                        .font(t.sans_font())
                        .size(t.small_size_px() * 0.9)
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface_variant()),
                ),
        );

    bento_card(
        t,
        body.into(),
        true,
        Some(Message::OpenRoute(Route::System)),
    )
}

fn crash_tile<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let (tile_bg, tile_fg, icon_kind, title_text, sub_text) = match &app.ledger.crash {
        Some(crash) => (
            t.primary_container(),
            t.primary(),
            IconKind::InfoCircle,
            crash_text(&crash.result, &crash.status),
            format_epoch(crash.epoch),
        ),
        None => (
            t.success_container(),
            t.on_success_container(),
            IconKind::CheckCircle,
            "No crashes".to_owned(),
            if app.ledger.crash_folders.is_empty() {
                "Clean history".to_owned()
            } else {
                plural(app.ledger.crash_folders.len(), "saved dump", "saved dumps")
            },
        ),
    };

    let body = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .width(Length::Fill)
        .push(icon_tile(icon_kind, tile_bg, tile_fg))
        .push(
            Column::new()
                .spacing(2)
                .width(Length::Fill)
                .push(
                    text("Last crash")
                        .font(t.sans_font())
                        .size(t.small_size_px())
                        .width(Length::Fill)
                        .color(t.on_surface_variant()),
                )
                .push(
                    text(title_text)
                        .font(t.title_font())
                        .size(t.body_size_px())
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface()),
                )
                .push(
                    text(sub_text)
                        .font(t.sans_font())
                        .size(t.small_size_px() * 0.92)
                        .width(Length::Fill)
                        .wrapping(text::Wrapping::WordOrGlyph)
                        .color(t.on_surface_variant()),
                ),
        )
        .push(icon(IconKind::ChevronRight, 14.0, t.on_surface_variant()));

    bento_card(
        t,
        container(body)
            .width(Length::Fill)
            .height(Length::Fill)
            .align_y(Alignment::Center)
            .into(),
        true,
        Some(Message::OpenRoute(Route::Logs)),
    )
}

fn icon_tile<'a, M: 'a>(kind: IconKind, bg: Color, fg: Color) -> Element<'a, M> {
    container(icon(kind, 20.0, fg))
        .width(Length::Fixed(42.0))
        .height(Length::Fixed(42.0))
        .align_x(Alignment::Center)
        .align_y(Alignment::Center)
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

fn segmented_bar<'a, M: 'a>(t: &UiTheme, segments: &[(usize, Color)]) -> Element<'a, M> {
    let non_zero: Vec<(u16, Color)> = segments
        .iter()
        .filter(|(n, _)| *n > 0)
        .map(|(n, c)| ((*n).min(usize::from(u16::MAX)) as u16, *c))
        .collect();
    if non_zero.is_empty() {
        let track = t.surface_container_highest();
        return container(Space::new().width(Length::Fill).height(Length::Fixed(8.0)))
            .width(Length::Fill)
            .style(move |_| container::Style {
                background: Some(track.into()),
                border: Border {
                    radius: 999.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            })
            .into();
    }

    let mut bar = Row::new().spacing(3).width(Length::Fill);
    for (portion, color) in non_zero {
        bar = bar.push(
            container(Space::new().width(Length::Fill).height(Length::Fixed(8.0)))
                .width(Length::FillPortion(portion))
                .style(move |_| container::Style {
                    background: Some(color.into()),
                    border: Border {
                        radius: 999.0.into(),
                        ..Default::default()
                    },
                    ..Default::default()
                }),
        );
    }
    bar.into()
}

fn plural(count: usize, singular: &str, plural: &str) -> String {
    if count == 1 {
        format!("1 {singular}")
    } else {
        format!("{count} {plural}")
    }
}

fn bento_card<'a, M: Clone + 'a>(
    t: &UiTheme,
    content: Element<'a, M>,
    fill_height: bool,
    on_press: Option<M>,
) -> Element<'a, M> {
    let bg = t.surface_container();
    let hover_bg = t.surface_container_high();
    let fg = t.on_surface();
    let border_color = Color {
        a: 0.45,
        ..t.outline_variant()
    };
    let h = if fill_height {
        Length::Fill
    } else {
        Length::Shrink
    };
    let clipped = container(content).width(Length::Fill).height(h).clip(true);

    if let Some(msg) = on_press {
        button(clipped)
            .width(Length::Fill)
            .height(h)
            .padding(Padding::from([20.0, 22.0]))
            .on_press(msg)
            .style(move |_, status| {
                let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
                button::Style {
                    background: Some((if hover { hover_bg } else { bg }).into()),
                    text_color: fg,
                    border: Border {
                        color: border_color,
                        width: 1.0,
                        radius: 26.0.into(),
                    },
                    ..Default::default()
                }
            })
            .into()
    } else {
        container(clipped)
            .width(Length::Fill)
            .height(h)
            .padding(Padding::from([20.0, 22.0]))
            .style(move |_| container::Style {
                background: Some(bg.into()),
                border: Border {
                    color: border_color,
                    width: 1.0,
                    radius: 26.0.into(),
                },
                ..Default::default()
            })
            .into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use recovery_core::theme::{AppearanceHints, Scheme};

    #[test]
    fn bento_row_heights_scale_above_minimums_without_clipping() {
        for scale in [0.85_f32, 1.0, 1.35] {
            let mut appearance = AppearanceHints::default();
            appearance.fonts.follow_system_scale = false;
            appearance.fonts.scale = scale;
            let theme = UiTheme::from_parts(Scheme::default(), appearance);
            let (middle_h, bottom_h) = bento_row_heights(&theme);

            let ring_px = health_ring_diameter(theme.title_size_px() * 0.85);
            let doctor_min = 42.0
                + ring_px
                + 12.0
                + (theme.small_size_px() * 1.35)
                + 6.0
                + (theme.body_size_px() * 1.05 * 1.35 * 2.0)
                + 6.0
                + (theme.small_size_px() * 1.35 + 8.0)
                + 14.0
                + 8.0;
            let safe_min = 42.0 + 42.0 + 12.0 + (theme.small_size_px() * 0.9 * 1.35);

            assert!(middle_h >= doctor_min);
            assert!(middle_h >= 288.0);
            assert!(bottom_h >= safe_min);
            assert!(bottom_h >= 124.0);
        }
    }
}
