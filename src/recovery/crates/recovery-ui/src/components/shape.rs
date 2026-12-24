use std::f32::consts::{FRAC_PI_2, TAU};

use iced::widget::canvas::{self, Canvas, Fill, Frame, Geometry, Path, Stroke};
use iced::widget::{container, stack, text};
use iced::{Alignment, Color, Element, Font, Length, Point, Rectangle, Renderer, Theme};

const SAMPLES: usize = 200;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BadgeShape {
    Cookie12,
    Clover8,
    SoftSquare,
}

// Badge renders directly from resolved colors, font, and animated scale without an extra wrapper struct.
#[allow(clippy::too_many_arguments)]
pub fn status_badge<'a, M: 'a>(
    label: &'static str,
    shape: BadgeShape,
    fill: Color,
    ring: Color,
    text_color: Color,
    font: Font,
    font_size_px: f32,
    scale: f32,
) -> Element<'a, M> {
    let size = (font_size_px * 10.5).clamp(170.0, 230.0);
    let bg = Canvas::new(ExpressiveShape {
        shape,
        fill,
        ring,
        scale: scale.clamp(0.5, 1.3),
    })
    .width(Length::Fixed(size))
    .height(Length::Fixed(size));
    let caption = container(text(label).font(font).size(font_size_px).color(text_color))
        .width(Length::Fixed(size))
        .height(Length::Fixed(size))
        .align_x(Alignment::Center)
        .align_y(Alignment::Center);

    stack![bg, caption].into()
}

fn shape_path(shape: BadgeShape, center: Point, base_r: f32, rotation: f32) -> Path {
    Path::new(|b| {
        for i in 0..=SAMPLES {
            let local = -FRAC_PI_2 + TAU * (i as f32 / SAMPLES as f32);
            let r = match shape {
                BadgeShape::Cookie12 => base_r * (0.91 + 0.085 * (12.0 * local).cos()),
                BadgeShape::Clover8 => base_r * (0.90 + 0.095 * (8.0 * local).cos()),
                BadgeShape::SoftSquare => {
                    let c = local.cos().abs().powf(4.0);
                    let s = local.sin().abs().powf(4.0);
                    base_r * 0.88 / (c + s).powf(0.25)
                }
            };
            let theta = local + rotation;
            let p = Point::new(center.x + r * theta.cos(), center.y + r * theta.sin());
            if i == 0 {
                b.move_to(p);
            } else {
                b.line_to(p);
            }
        }
        b.close();
    })
}

struct ExpressiveShape {
    shape: BadgeShape,
    fill: Color,
    ring: Color,
    scale: f32,
}

impl<M> canvas::Program<M> for ExpressiveShape {
    type State = ();

    fn draw(
        &self,
        _state: &Self::State,
        renderer: &Renderer,
        _theme: &Theme,
        bounds: Rectangle,
        _cursor: iced::mouse::Cursor,
    ) -> Vec<Geometry> {
        let mut frame = Frame::new(renderer, bounds.size());
        let center = Point::new(bounds.width * 0.5, bounds.height * 0.5);
        let base_r = bounds.width.min(bounds.height) * 0.44 * self.scale;
        if base_r <= 4.0 {
            return vec![frame.into_geometry()];
        }

        let halo_path = shape_path(self.shape, center, base_r * 1.07, 0.0);
        frame.fill(
            &halo_path,
            Fill::from(Color {
                a: 0.14,
                ..self.ring
            }),
        );

        let main_path = shape_path(self.shape, center, base_r, 0.0);
        frame.fill(&main_path, Fill::from(self.fill));
        frame.stroke(
            &main_path,
            Stroke::default().with_width(1.75).with_color(Color {
                a: 0.45,
                ..self.ring
            }),
        );

        vec![frame.into_geometry()]
    }
}
