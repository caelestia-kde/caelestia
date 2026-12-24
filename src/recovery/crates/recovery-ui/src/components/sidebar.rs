use iced::border::Radius;
use iced::widget::{Column, Space, container, text};
use iced::{Color, Element, Length, Padding};

use crate::app::{Message, Tab};
use crate::components::buttons::{NavItemRow, nexus_nav_item};
use crate::components::icons::IconKind;
use crate::theme::UiTheme;

pub const NAV_OUTER_MARGIN: f32 = 16.0;
pub const PANE_GAP: f32 = 16.0;
pub const PANE_MARGIN: f32 = 12.0;
pub const NAV_MIN_WIDTH: f32 = 280.0;
pub const NAV_MAX_WIDTH: f32 = 600.0;
pub const NAV_WIDTH_RATIO: f32 = 0.32;
pub const CONNECTED_RADIUS: f32 = 28.0;
pub const ROW_HORIZONTAL_PADDING: f32 = 20.0;

#[must_use]
pub fn nav_pane_width(window_width: f32) -> f32 {
    if !window_width.is_finite() {
        return NAV_MIN_WIDTH;
    }
    (window_width * NAV_WIDTH_RATIO)
        .round()
        .clamp(NAV_MIN_WIDTH, NAV_MAX_WIDTH)
}

#[must_use]
pub fn content_pane_size(window_width: f32, window_height: f32) -> (f32, f32) {
    let nav_total = nav_pane_width(window_width) + NAV_OUTER_MARGIN + PANE_GAP;
    let w = (window_width - nav_total - PANE_MARGIN).max(1.0);
    let h = (window_height - PANE_MARGIN * 2.0).max(1.0);
    (w, h)
}

pub fn sidebar<'a>(theme: &UiTheme, active: Tab, window_width: f32) -> Element<'a, Message> {
    let entries = [
        (
            Tab::Home,
            IconKind::Home,
            "Home",
            "Shell status and quick overview",
        ),
        (
            Tab::Logs,
            IconKind::Logs,
            "Logs",
            "Journal entries, filters, and raw view",
        ),
        (
            Tab::Doctor,
            IconKind::Doctor,
            "Doctor",
            "Health checks, fixes, and diagnostics",
        ),
        (
            Tab::System,
            IconKind::System,
            "System",
            "Service controls, updates, and support",
        ),
    ];

    let mut group_col = Column::new().spacing(0).width(Length::Fill);
    let divider_color = Color {
        a: 0.5,
        ..theme.outline_variant()
    };
    let divider_bg = theme.surface_container_high();
    let count = entries.len();

    for (i, (tab, icon_kind, title, subtitle)) in entries.iter().enumerate() {
        let is_active = active == *tab;
        if i > 0 {
            let line_bg = if is_active {
                theme.secondary_container()
            } else {
                divider_bg
            };
            group_col = group_col.push(
                container(
                    container(Space::new().width(Length::Fill).height(Length::Fixed(1.0))).style(
                        move |_| container::Style {
                            background: Some(divider_color.into()),
                            ..Default::default()
                        },
                    ),
                )
                .width(Length::Fill)
                .padding(Padding::from([0.0, ROW_HORIZONTAL_PADDING]))
                .style(move |_| container::Style {
                    background: Some(line_bg.into()),
                    ..Default::default()
                }),
            );
        }
        group_col = group_col.push(nexus_nav_item(
            theme,
            NavItemRow {
                kind: *icon_kind,
                title,
                subtitle,
                active: is_active,
                first: i == 0,
                last: i + 1 == count,
            },
            Message::SelectTab(*tab),
        ));
    }

    let group_bg = theme.surface_container();
    let connected_group =
        container(group_col)
            .width(Length::Fill)
            .style(move |_| container::Style {
                background: Some(group_bg.into()),
                border: iced::Border {
                    radius: Radius::from(CONNECTED_RADIUS),
                    ..Default::default()
                },
                ..Default::default()
            });

    let col = Column::new()
        .spacing(8)
        .width(Length::Fill)
        .push(
            container(
                text("Recovery")
                    .font(theme.sans_font())
                    .size(theme.small_size_px())
                    .color(theme.on_surface_variant()),
            )
            .padding(Padding {
                top: 4.0,
                right: ROW_HORIZONTAL_PADDING,
                bottom: 0.0,
                left: ROW_HORIZONTAL_PADDING,
            }),
        )
        .push(connected_group);

    let width = nav_pane_width(window_width);
    container(col)
        .width(Length::Fixed(width + NAV_OUTER_MARGIN + PANE_GAP))
        .height(Length::Fill)
        .padding(Padding {
            top: NAV_OUTER_MARGIN,
            right: PANE_GAP,
            bottom: NAV_OUTER_MARGIN,
            left: NAV_OUTER_MARGIN,
        })
        .into()
}
