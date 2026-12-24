use std::borrow::Cow;

use iced::border::Radius;
use iced::widget::{Column, Row, Space, button, container, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};

use crate::components::icons::{IconKind, icon};
use crate::components::sidebar::{CONNECTED_RADIUS, ROW_HORIZONTAL_PADDING};
use crate::theme::UiTheme;

pub struct ConnectedRow<'a, M> {
    pub icon: Option<IconKind>,
    pub icon_color: Option<Color>,
    pub title: Cow<'a, str>,
    pub subtitle: Option<Cow<'a, str>>,
    pub danger: bool,
    pub on_press: Option<M>,
}

pub fn connected_slot_radius(first: bool, last: bool) -> Radius {
    Radius {
        top_left: if first { CONNECTED_RADIUS } else { 0.0 },
        top_right: if first { CONNECTED_RADIUS } else { 0.0 },
        bottom_right: if last { CONNECTED_RADIUS } else { 0.0 },
        bottom_left: if last { CONNECTED_RADIUS } else { 0.0 },
    }
}

pub fn connected_divider<'a, M: 'a>(theme: &UiTheme, bg: Color) -> Element<'a, M> {
    let divider_color = Color {
        a: 0.5,
        ..theme.outline_variant()
    };
    container(
        container(Space::new().width(Length::Fill).height(Length::Fixed(1.0))).style(move |_| {
            container::Style {
                background: Some(divider_color.into()),
                ..Default::default()
            }
        }),
    )
    .width(Length::Fill)
    .padding(Padding::from([0.0, ROW_HORIZONTAL_PADDING]))
    .style(move |_| container::Style {
        background: Some(bg.into()),
        ..Default::default()
    })
    .into()
}

pub fn connected_section<'a, M: Clone + 'a>(
    theme: &UiTheme,
    heading: &'a str,
    subheading: Option<String>,
    rows: Vec<ConnectedRow<'a, M>>,
) -> Element<'a, M> {
    let count = rows.len();
    let row_bg = theme.surface_container();

    let mut group_col = Column::new().spacing(0).width(Length::Fill);
    for (i, item) in rows.into_iter().enumerate() {
        if i > 0 {
            group_col = group_col.push(connected_divider(theme, row_bg));
        }
        group_col = group_col.push(connected_row(theme, item, i == 0, i + 1 == count));
    }

    let group_box = container(group_col)
        .width(Length::Fill)
        .style(move |_| container::Style {
            background: Some(row_bg.into()),
            border: Border {
                radius: Radius::from(CONNECTED_RADIUS),
                ..Default::default()
            },
            ..Default::default()
        });

    let mut head = Column::new().spacing(2).push(
        text(heading)
            .font(theme.title_font())
            .size(theme.body_size_px())
            .color(theme.on_surface_variant()),
    );
    if let Some(sub) = subheading {
        head = head.push(
            text(sub)
                .font(theme.sans_font())
                .size(theme.small_size_px())
                .color(theme.on_surface_variant()),
        );
    }

    Column::new()
        .spacing(10)
        .width(Length::Fill)
        .push(container(head).padding(Padding::from([0.0, 4.0])))
        .push(group_box)
        .into()
}

pub fn connected_row<'a, M: Clone + 'a>(
    theme: &UiTheme,
    item: ConnectedRow<'a, M>,
    first: bool,
    last: bool,
) -> Element<'a, M> {
    connected_row_with_trailing(theme, item, first, last, IconKind::ChevronRight, None)
}

pub fn connected_row_with_trailing<'a, M: Clone + 'a>(
    theme: &UiTheme,
    item: ConnectedRow<'a, M>,
    first: bool,
    last: bool,
    chevron: IconKind,
    trailing: Option<Element<'a, M>>,
) -> Element<'a, M> {
    let enabled = item.on_press.is_some();
    let base_bg = theme.surface_container();
    let hover_bg = if item.danger {
        Color {
            a: 0.25,
            ..theme.error_container()
        }
    } else {
        theme.surface_container_high()
    };
    let fg = if !enabled {
        Color {
            a: 0.45,
            ..theme.on_surface()
        }
    } else if item.danger {
        theme.error()
    } else {
        theme.on_surface()
    };
    let icon_fg = if !enabled {
        Color {
            a: 0.45,
            ..theme.on_surface_variant()
        }
    } else if item.danger {
        theme.error()
    } else {
        item.icon_color
            .unwrap_or_else(|| theme.on_surface_variant())
    };
    let trailing_fg = if !enabled {
        Color {
            a: 0.45,
            ..theme.on_surface_variant()
        }
    } else if item.danger {
        theme.error()
    } else {
        theme.on_surface_variant()
    };
    let sub_fg = if enabled {
        theme.on_surface_variant()
    } else {
        Color {
            a: 0.45,
            ..theme.on_surface_variant()
        }
    };

    let radius = connected_slot_radius(first, last);

    let mut labels = Column::new().spacing(0).width(Length::Fill).push(
        text(item.title)
            .font(theme.sans_font())
            .size(theme.body_size_px() * 0.96)
            .color(fg),
    );
    if let Some(sub) = item.subtitle {
        labels = labels.push(
            text(sub)
                .font(theme.sans_font())
                .size(theme.small_size_px() * 0.92)
                .color(sub_fg),
        );
    }

    let min_label_height = (theme.body_size_px() * 0.96 + theme.small_size_px() * 0.92) * 1.35;
    let label_box = Row::new()
        .spacing(0)
        .width(Length::Fill)
        .align_y(Alignment::Center)
        .push(
            Space::new()
                .width(0.0)
                .height(Length::Fixed(min_label_height)),
        )
        .push(labels);

    let mut content = Row::new().spacing(12).align_y(Alignment::Center);
    if let Some(kind) = item.icon {
        content = content.push(icon(kind, 18.0, icon_fg));
    }
    content = content.push(label_box);
    if let Some(extra) = trailing {
        content = content.push(extra);
    }
    content = content.push(icon(chevron, 14.0, trailing_fg));

    let mut btn = button(content)
        .width(Length::Fill)
        .padding(Padding::from([12.0, ROW_HORIZONTAL_PADDING]))
        .style(move |_, status| {
            let hover =
                enabled && matches!(status, button::Status::Hovered | button::Status::Pressed);
            button::Style {
                background: Some((if hover { hover_bg } else { base_bg }).into()),
                text_color: fg,
                border: Border {
                    radius,
                    ..Default::default()
                },
                ..Default::default()
            }
        });
    if let Some(msg) = item.on_press {
        btn = btn.on_press(msg);
    }
    btn.into()
}
