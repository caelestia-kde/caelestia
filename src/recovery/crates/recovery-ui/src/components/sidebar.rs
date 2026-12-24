use iced::widget::{Column, container};
use iced::{Border, Element, Length};

use crate::app::{Message, Tab};
use crate::components::buttons::nav_item;
use crate::theme::UiTheme;

pub const SIDEBAR_WIDTH: f32 = 180.0;
pub const SIDEBAR_BREAKPOINT: f32 = 620.0;

pub fn sidebar<'a>(theme: &UiTheme, active: Tab, width: f32) -> Element<'a, Message> {
    let items = Column::new()
        .spacing(6)
        .padding([52, 12])
        .push(nav_item(
            theme,
            "Home",
            active == Tab::Home,
            Message::SelectTab(Tab::Home),
        ))
        .push(nav_item(
            theme,
            "Logs",
            active == Tab::Logs,
            Message::SelectTab(Tab::Logs),
        ))
        .push(nav_item(
            theme,
            "Doctor",
            active == Tab::Doctor,
            Message::SelectTab(Tab::Doctor),
        ))
        .push(nav_item(
            theme,
            "System",
            active == Tab::System,
            Message::SelectTab(Tab::System),
        ));

    let bg = theme.surface_container_low();
    let border = theme.outline_variant();
    let inner = container(items)
        .width(Length::Fixed(SIDEBAR_WIDTH))
        .height(Length::Fill);
    container(inner)
        .width(Length::Fixed(width.max(0.0)))
        .height(Length::Fill)
        .clip(true)
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                color: border,
                width: 1.0,
                radius: 0.0.into(),
            },
            ..Default::default()
        })
        .into()
}
