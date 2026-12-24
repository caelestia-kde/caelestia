use std::f32::consts::{FRAC_PI_2, TAU};

use iced::widget::canvas::{self, Canvas, Fill, Frame, Geometry, Path, Stroke};
use iced::widget::{container, stack, text};
use iced::{Alignment, Color, Element, Font, Length, Point, Rectangle, Renderer, Theme};

const SAMPLES: usize = 200;

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum BadgeShape {
    Cycle(f32),
    Clover8,
    SoftSquare,
}

#[derive(Debug, Clone, Copy)]
enum CycleKind {
    Clover4,
    Flower6,
    Clover8,
    SoftSquare,
    Diamond,
    Burst10,
}

const CYCLE_SHAPES: [CycleKind; 6] = [
    CycleKind::Clover4,
    CycleKind::Flower6,
    CycleKind::Clover8,
    CycleKind::SoftSquare,
    CycleKind::Diamond,
    CycleKind::Burst10,
];

pub const CYCLE_SHAPE_COUNT: usize = CYCLE_SHAPES.len();

fn normalize_phase(raw_phase: f32) -> f32 {
    if raw_phase.is_finite() {
        raw_phase.rem_euclid(CYCLE_SHAPE_COUNT as f32)
    } else {
        0.0
    }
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

fn cycle_radius(kind: CycleKind, local: f32, base_r: f32) -> f32 {
    match kind {
        CycleKind::Clover4 => base_r * (0.86 + 0.13 * (4.0 * local).cos()),
        CycleKind::Flower6 => base_r * (0.89 + 0.10 * (6.0 * local).cos()),
        CycleKind::Clover8 => base_r * (0.90 + 0.095 * (8.0 * local).cos()),
        CycleKind::SoftSquare => {
            let c = local.cos().abs().powf(4.0);
            let s = local.sin().abs().powf(4.0);
            base_r * 0.88 / (c + s).powf(0.25)
        }
        CycleKind::Diamond => {
            let c = local.cos().abs().powf(1.6);
            let s = local.sin().abs().powf(1.6);
            base_r * 0.92 / (c + s).powf(1.0 / 1.6)
        }
        CycleKind::Burst10 => base_r * (0.91 + 0.08 * (10.0 * local).cos()),
    }
}

fn shape_path(shape: BadgeShape, center: Point, base_r: f32, rotation: f32) -> Path {
    let (kind_a, kind_b, morph_t, extra_rot) = match shape {
        BadgeShape::Cycle(raw_phase) => {
            let phase = normalize_phase(raw_phase);
            let idx = (phase.floor() as usize) % CYCLE_SHAPE_COUNT;
            let next = (idx + 1) % CYCLE_SHAPE_COUNT;
            let frac = phase.fract();
            let u = ((frac - 0.55) / 0.45).clamp(0.0, 1.0);
            let smooth = u * u * (3.0 - 2.0 * u);
            (
                CYCLE_SHAPES[idx],
                CYCLE_SHAPES[next],
                smooth,
                phase * (TAU / CYCLE_SHAPE_COUNT as f32),
            )
        }
        BadgeShape::Clover8 => (CycleKind::Clover8, CycleKind::Clover8, 0.0, 0.0),
        BadgeShape::SoftSquare => (CycleKind::SoftSquare, CycleKind::SoftSquare, 0.0, 0.0),
    };

    Path::new(|b| {
        for i in 0..=SAMPLES {
            let local = -FRAC_PI_2 + TAU * (i as f32 / SAMPLES as f32);
            let r_a = cycle_radius(kind_a, local, base_r);
            let r_b = cycle_radius(kind_b, local, base_r);
            let r = r_a * (1.0 - morph_t) + r_b * morph_t;
            let theta = local + rotation + extra_rot;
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalize_phase_handles_nan_negative_and_wrap() {
        let len = CYCLE_SHAPE_COUNT as f32;
        assert_eq!(normalize_phase(f32::NAN), 0.0);
        assert_eq!(normalize_phase(f32::INFINITY), 0.0);
        assert!((normalize_phase(-0.5) - (len - 0.5)).abs() < 1e-5);
        assert!((normalize_phase(len + 1.25) - 1.25).abs() < 1e-5);
    }
}
