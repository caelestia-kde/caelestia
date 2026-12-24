use iced::widget::{Column, container, stack, text};
use iced::{Alignment, Element, Length};

use crate::app::{Message, RecoveryApp};
use crate::components::buttons::{ButtonVariant, text_button};
use crate::components::motion::lerp_color;
use crate::components::shape::{BadgeShape, status_badge};

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let is_running = app.is_running();

    let (label, shape, target_fill, target_ring, target_fg) =
        match (&app.unit_status, app.unit_failed) {
            (Some(s), _) if s.is_running() => (
                "Running",
                BadgeShape::Cookie12,
                t.success_container(),
                t.success(),
                t.on_success_container(),
            ),
            (Some(_), _) => (
                "Stopped",
                BadgeShape::Clover8,
                t.error_container(),
                t.error(),
                t.on_error_container(),
            ),
            (None, true) => (
                "Unknown",
                BadgeShape::SoftSquare,
                t.surface_container_highest(),
                t.outline_variant(),
                t.on_surface_variant(),
            ),
            (None, false) => (
                "...",
                BadgeShape::SoftSquare,
                t.surface_container_highest(),
                t.outline_variant(),
                t.on_surface_variant(),
            ),
        };

    let color_t = app.home_badge_color_t.value();
    let (prev_fill, prev_ring, prev_fg) = app.home_prev_colors;
    let fill = lerp_color(prev_fill, target_fill, color_t);
    let ring = lerp_color(prev_ring, target_ring, color_t);
    let fg = lerp_color(prev_fg, target_fg, color_t);

    let mut content = Column::new()
        .spacing(18)
        .align_x(Alignment::Center)
        .push(status_badge(
            label,
            shape,
            fill,
            ring,
            fg,
            t.title_font(),
            t.title_size_px(),
            app.home_badge_scale.value(),
        ));

    let show_highlight = app.unit_failed || matches!(&app.unit_status, Some(s) if !s.is_running());
    if show_highlight && let Some((point, ref_label, target_tab)) = app.home_highlight() {
        content = content
            .push(
                text(point)
                    .font(t.sans_font())
                    .size(t.body_size_px())
                    .color(t.on_surface_variant()),
            )
            .push(text_button(
                t,
                ButtonVariant::Text,
                ref_label,
                Some(Message::SelectTab(target_tab)),
            ));
    }

    let foreground = container(content)
        .width(Length::Fill)
        .height(Length::Fill)
        .align_x(Alignment::Center)
        .align_y(Alignment::Center);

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
