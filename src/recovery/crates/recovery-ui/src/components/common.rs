use iced::widget::{container, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};

use crate::theme::UiTheme;

pub fn pill_badge<'a, M: 'a>(t: &UiTheme, label: String, bg: Color, fg: Color) -> Element<'a, M> {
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

pub fn centered_message<'a, M: 'a>(t: &UiTheme, label: &'a str, color: Color) -> Element<'a, M> {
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
