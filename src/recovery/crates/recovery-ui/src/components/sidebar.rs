use iced::widget::{Column, Space, container, text};
use iced::{Color, Element, Length, Padding};

use crate::app::{Message, Tab};
use crate::components::buttons::nexus_nav_item;
use crate::components::icons::IconKind;
use crate::theme::UiTheme;

pub const SIDEBAR_WIDTH: f32 = 264.0;

pub fn sidebar<'a>(theme: &UiTheme, active: Tab) -> Element<'a, Message> {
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

    let mut col = Column::new().spacing(2).width(Length::Fill).push(
        container(
            text("Recovery")
                .font(theme.sans_font())
                .size(theme.small_size_px())
                .color(theme.on_surface_variant()),
        )
        .padding(Padding {
            top: 4.0,
            right: 14.0,
            bottom: 8.0,
            left: 14.0,
        }),
    );

    let divider_color = Color {
        a: 0.28,
        ..theme.outline_variant()
    };
    for (i, (tab, icon_kind, title, subtitle)) in entries.iter().enumerate() {
        let is_active = active == *tab;
        col = col.push(nexus_nav_item(
            theme,
            *icon_kind,
            title,
            subtitle,
            is_active,
            Message::SelectTab(*tab),
        ));
        if i + 1 < entries.len() && !is_active && active != entries[i + 1].0 {
            col = col.push(
                container(
                    container(Space::new().width(Length::Fill).height(Length::Fixed(1.0))).style(
                        move |_| container::Style {
                            background: Some(divider_color.into()),
                            ..Default::default()
                        },
                    ),
                )
                .padding(Padding::from([0.0, 14.0])),
            );
        }
    }

    container(col)
        .width(Length::Fixed(SIDEBAR_WIDTH))
        .height(Length::Fill)
        .padding(Padding {
            top: 18.0,
            right: 10.0,
            bottom: 18.0,
            left: 14.0,
        })
        .into()
}
