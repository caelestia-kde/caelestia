use iced::widget::{button, text};
use iced::{Border, Color, Element, Length, Padding};

use crate::theme::UiTheme;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ButtonVariant {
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
        theme.surface_container_low()
    };
    let fg = if active {
        accent
    } else {
        theme.on_surface_variant()
    };
    let border_color = if active {
        accent
    } else {
        theme.outline_variant()
    };
    button(
        text(label)
            .font(theme.sans_font())
            .size(theme.small_size_px())
            .color(fg),
    )
    .padding(Padding::from([10.0, 18.0]))
    .on_press(on_press)
    .style(move |_, status| {
        let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
        let eff_bg = if hover {
            Color { a: 0.28, ..accent }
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

pub fn nav_item<'a, M: Clone + 'a>(
    theme: &UiTheme,
    label: &'a str,
    active: bool,
    on_press: M,
) -> Element<'a, M> {
    let bg = active.then_some(theme.secondary_container());
    let fg = if active {
        theme.on_secondary_container()
    } else {
        theme.on_surface_variant()
    };
    button(
        text(label)
            .font(theme.sans_font())
            .size(theme.body_size_px())
            .color(fg),
    )
    .width(Length::Fill)
    .padding(Padding::from([10.0, 14.0]))
    .on_press(on_press)
    .style(move |_, status| {
        let hover = matches!(status, button::Status::Hovered | button::Status::Pressed);
        let eff_bg = match (bg, hover) {
            (Some(c), _) => Some(c),
            (None, true) => Some(Color { a: 0.08, ..fg }),
            (None, false) => None,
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
    })
    .into()
}
