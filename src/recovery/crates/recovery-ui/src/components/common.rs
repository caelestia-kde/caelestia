use std::time::Duration;

use iced::widget::{Row, container, text, tooltip};
use iced::{Alignment, Border, Color, Element, Length, Padding};

use crate::theme::UiTheme;

pub fn page_header<'a, M: 'a>(
    t: &UiTheme,
    title: &'a str,
    status: Option<&'a str>,
    trailing: Option<Element<'a, M>>,
) -> Element<'a, M> {
    let mut left = Row::new().spacing(14).align_y(Alignment::Center).push(
        text(title)
            .font(t.title_font())
            .size(t.title_size_px() * 1.15)
            .color(t.on_surface()),
    );
    if let Some(msg) = status {
        left = left.push(
            text(msg)
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(t.on_surface_variant()),
        );
    }

    let mut row = Row::new()
        .spacing(16)
        .align_y(Alignment::Center)
        .width(Length::Fill)
        .push(left.width(Length::Fill));
    if let Some(right) = trailing {
        row = row.push(right);
    }
    row.into()
}

pub fn with_tooltip<'a, M: 'a>(
    t: &UiTheme,
    content: impl Into<Element<'a, M>>,
    label: &'a str,
) -> Element<'a, M> {
    let bg = t.surface_container_highest();
    let border_color = Color {
        a: 0.45,
        ..t.outline_variant()
    };
    let fg = t.on_surface();
    let tip = container(
        text(label)
            .font(t.sans_font())
            .size(t.small_size_px())
            .color(fg),
    )
    .padding(Padding::from([6.0, 10.0]))
    .style(move |_| container::Style {
        background: Some(bg.into()),
        border: Border {
            color: border_color,
            width: 1.0,
            radius: 10.0.into(),
        },
        ..Default::default()
    });
    tooltip(content, tip, tooltip::Position::Bottom)
        .delay(Duration::from_millis(400))
        .gap(6.0)
        .into()
}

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
