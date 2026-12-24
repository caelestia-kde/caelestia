use iced::widget::{Column, Row, button, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};

use crate::components::icons::{IconKind, icon};
use crate::theme::UiTheme;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ButtonVariant {
    Primary,
    Tonal,
    Text,
    Danger,
}

pub fn text_button<'a, M: Clone + 'a>(
    theme: &UiTheme,
    variant: ButtonVariant,
    label: &'a str,
    on_press: Option<M>,
) -> Element<'a, M> {
    let (bg, fg) = match variant {
        ButtonVariant::Primary => (Some(theme.primary()), theme.on_primary()),
        ButtonVariant::Tonal => (
            Some(theme.secondary_container()),
            theme.on_secondary_container(),
        ),
        ButtonVariant::Text => (None, theme.primary()),
        ButtonVariant::Danger => (Some(theme.error_container()), theme.on_error_container()),
    };
    let mut btn = button(
        text(label)
            .font(theme.sans_font())
            .size(theme.small_size_px())
            .color(fg),
    )
    .padding(Padding::from([10.0, 20.0]))
    .style(move |_, status| {
        let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
        let eff_bg = if hover {
            Some(bg.unwrap_or(Color { a: 0.12, ..fg }))
        } else {
            bg
        };
        button::Style {
            background: eff_bg.map(Into::into),
            text_color: fg,
            border: Border {
                radius: 999.0.into(),
                ..Default::default()
            },
            ..Default::default()
        }
    });
    if let Some(msg) = on_press {
        btn = btn.on_press(msg);
    }
    btn.into()
}

pub fn filter_chip<'a, M: Clone + 'a>(
    theme: &UiTheme,
    label: String,
    active: bool,
    accent: Color,
    on_press: M,
) -> Element<'a, M> {
    let bg = if active {
        Color { a: 0.20, ..accent }
    } else {
        theme.surface_container()
    };
    let fg = if active {
        accent
    } else {
        theme.on_surface_variant()
    };
    let border_color = if active {
        accent
    } else {
        Color {
            a: 0.35,
            ..theme.outline_variant()
        }
    };
    button(
        text(label)
            .font(theme.sans_font())
            .size(theme.small_size_px())
            .color(fg),
    )
    .padding(Padding::from([8.0, 16.0]))
    .on_press(on_press)
    .style(move |_, status| {
        let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
        let eff_bg = if hover {
            Color { a: 0.26, ..accent }
        } else {
            bg
        };
        button::Style {
            background: Some(eff_bg.into()),
            text_color: fg,
            border: Border {
                color: border_color,
                width: 1.0,
                radius: 999.0.into(),
            },
            ..Default::default()
        }
    })
    .into()
}

pub fn nexus_nav_item<'a, M: Clone + 'a>(
    theme: &UiTheme,
    kind: IconKind,
    title: &'static str,
    subtitle: &'static str,
    active: bool,
    on_press: M,
) -> Element<'a, M> {
    let bg = if active {
        theme.secondary_container()
    } else {
        theme.surface_container()
    };
    let hover_bg = if active {
        theme.secondary_container()
    } else {
        theme.surface_container_high()
    };
    let fg = if active {
        theme.on_secondary_container()
    } else {
        theme.on_surface_variant()
    };
    let title_fg = if active {
        theme.on_secondary_container()
    } else {
        theme.on_surface()
    };
    let sub_fg = if active {
        Color {
            a: 0.85,
            ..theme.on_secondary_container()
        }
    } else {
        theme.on_surface_variant()
    };

    let labels = Column::new()
        .spacing(2)
        .width(Length::Fill)
        .push(
            text(title)
                .font(theme.sans_font())
                .size(theme.body_size_px() * 0.96)
                .color(title_fg),
        )
        .push(
            text(subtitle)
                .font(theme.sans_font())
                .size(theme.small_size_px() * 0.92)
                .color(sub_fg),
        );

    let content = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(icon(kind, 18.0, fg))
        .push(labels)
        .push(icon(IconKind::ChevronRight, 14.0, sub_fg));

    button(content)
        .width(Length::Fill)
        .padding(Padding::from([12.0, 14.0]))
        .on_press(on_press)
        .style(move |_, status| {
            let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
            let eff_bg = if hover { hover_bg } else { bg };
            button::Style {
                background: Some(eff_bg.into()),
                text_color: title_fg,
                border: Border {
                    radius: 16.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }
        })
        .into()
}
