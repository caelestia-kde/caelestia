use std::f32::consts::{FRAC_PI_2, PI, TAU};

use iced::widget::canvas::{self, Canvas, Fill, Frame, Geometry, Path};
use iced::{Color, Element, Length, Point, Rectangle, Renderer, Theme};

const SHAPE_COUNT: usize = 14;
const MIN_SIZE: f32 = 36.0;
const MAX_SIZE: f32 = 124.0;
const MIN_SPEED: f32 = 4.0;
const MAX_SPEED: f32 = 18.0;
const MIN_ROT_DEG: f32 = -12.0;
const MAX_ROT_DEG: f32 = 12.0;
const LIGHT_OPACITIES: [f32; 4] = [0.34, 0.34, 0.08, 0.20];
const DARK_OPACITIES: [f32; 4] = [0.16, 0.16, 0.04, 0.16];
const SAMPLES: usize = 96;

#[derive(Debug, Clone, Copy)]
pub enum DriftKind {
    Circle,
    Cookie4,
    Cookie6,
    Cookie7,
    Cookie9,
    Cookie12,
    Sunny,
    VerySunny,
    SoftBurst,
    Pentagon,
    Gem,
    Arch,
    Arrow,
    Pill,
    Triangle,
    Fan,
    Oval,
}

const SHAPE_POOL: [DriftKind; 17] = [
    DriftKind::Circle,
    DriftKind::Cookie4,
    DriftKind::Cookie6,
    DriftKind::Cookie7,
    DriftKind::Cookie9,
    DriftKind::Cookie12,
    DriftKind::Sunny,
    DriftKind::VerySunny,
    DriftKind::SoftBurst,
    DriftKind::Pentagon,
    DriftKind::Gem,
    DriftKind::Arch,
    DriftKind::Arrow,
    DriftKind::Pill,
    DriftKind::Triangle,
    DriftKind::Fan,
    DriftKind::Oval,
];

#[derive(Debug, Clone)]
pub struct DriftingShape {
    kind: DriftKind,
    x: f32,
    y: f32,
    size: f32,
    vx: f32,
    vy: f32,
    rot: f32,
    vr: f32,
    color_idx: usize,
}

#[derive(Debug, Clone)]
pub struct ShapeField {
    shapes: Vec<DriftingShape>,
    width: f32,
    height: f32,
    initialized: bool,
}

impl ShapeField {
    #[must_use]
    pub fn seeded(seed: u64, width: f32, height: f32) -> Self {
        let mut rng = Rng(seed.max(1));
        let mut shapes = Vec::with_capacity(SHAPE_COUNT);
        for i in 0..SHAPE_COUNT {
            let size = MIN_SIZE + (i as f32 / SHAPE_COUNT as f32) * (MAX_SIZE - MIN_SIZE);
            let kind = SHAPE_POOL[rng.next_usize(SHAPE_POOL.len())];
            let color_idx = rng.next_usize(4);
            let vx = rng.signed_range(MIN_SPEED, MAX_SPEED);
            let vy = rng.signed_range(MIN_SPEED, MAX_SPEED);
            let vr = rng.range(MIN_ROT_DEG, MAX_ROT_DEG).to_radians();
            let rot = rng.range(0.0, TAU);
            let x = rng.range(0.0, (width - size).max(1.0));
            let y = rng.range(0.0, (height - size).max(1.0));
            shapes.push(DriftingShape {
                kind,
                x,
                y,
                size,
                vx,
                vy,
                rot,
                vr,
                color_idx,
            });
        }
        Self {
            shapes,
            width,
            height,
            initialized: width > 0.0 && height > 0.0,
        }
    }

    pub fn set_bounds(&mut self, width: f32, height: f32) {
        if width <= 0.0 || height <= 0.0 {
            return;
        }
        if !self.initialized {
            let mut rng = Rng(0xC4E1_E571_A000_0001);
            for s in &mut self.shapes {
                s.x = rng.range(0.0, (width - s.size).max(1.0));
                s.y = rng.range(0.0, (height - s.size).max(1.0));
            }
            self.initialized = true;
        }
        self.width = width;
        self.height = height;
    }

    pub fn step(&mut self, dt: f32) {
        let w = self.width;
        let h = self.height;
        if w <= 0.0 || h <= 0.0 {
            return;
        }
        for s in &mut self.shapes {
            s.x += s.vx * dt;
            s.y += s.vy * dt;
            s.rot += s.vr * dt;

            if s.x + s.size < 0.0 {
                s.x = w;
            } else if s.x > w {
                s.x = -s.size;
            }

            if s.y + s.size < 0.0 {
                s.y = h;
            } else if s.y > h {
                s.y = -s.size;
            }
        }
    }

    pub fn view<'a, M: 'a>(&'a self, colors: [Color; 4], is_dark: bool) -> Element<'a, M> {
        let opacities = if is_dark {
            DARK_OPACITIES
        } else {
            LIGHT_OPACITIES
        };
        Canvas::new(FieldProgram {
            shapes: &self.shapes,
            colors,
            opacities,
        })
        .width(Length::Fill)
        .height(Length::Fill)
        .into()
    }
}

struct FieldProgram<'a> {
    shapes: &'a [DriftingShape],
    colors: [Color; 4],
    opacities: [f32; 4],
}

impl<M> canvas::Program<M> for FieldProgram<'_> {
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
        for s in self.shapes {
            let center = Point::new(s.x + s.size * 0.5, s.y + s.size * 0.5);
            let r = s.size * 0.5;
            let base = self.colors[s.color_idx];
            let color = Color {
                a: self.opacities[s.color_idx],
                ..base
            };
            let path = build_drift_path(s.kind, center, r, s.rot);
            frame.fill(&path, Fill::from(color));
        }
        vec![frame.into_geometry()]
    }
}

fn build_drift_path(kind: DriftKind, center: Point, radius: f32, rot: f32) -> Path {
    Path::new(|b| match kind {
        DriftKind::Circle => {
            b.circle(center, radius);
        }
        DriftKind::Oval => {
            sample_polar(b, center, rot, |a| (radius, radius * 0.68, a));
        }
        DriftKind::Pill => {
            sample_polar(b, center, rot, |a| {
                let c = a.cos().abs().powf(4.0);
                let s = a.sin().abs().powf(4.0);
                let d = (c + s).powf(0.25).max(0.01);
                (radius / d, (radius * 0.56) / d, a)
            });
        }
        DriftKind::Cookie4 => {
            sample_radial(b, center, radius, rot, |a| 0.84 + 0.16 * (4.0 * a).cos());
        }
        DriftKind::Cookie6 => {
            sample_radial(b, center, radius, rot, |a| 0.86 + 0.14 * (6.0 * a).cos());
        }
        DriftKind::Cookie7 => {
            sample_radial(b, center, radius, rot, |a| 0.87 + 0.13 * (7.0 * a).cos());
        }
        DriftKind::Cookie9 => {
            sample_radial(b, center, radius, rot, |a| 0.89 + 0.11 * (9.0 * a).cos());
        }
        DriftKind::Cookie12 => {
            sample_radial(b, center, radius, rot, |a| 0.91 + 0.09 * (12.0 * a).cos());
        }
        DriftKind::Sunny => {
            sample_radial(b, center, radius, rot, |a| 0.82 + 0.18 * (8.0 * a).cos());
        }
        DriftKind::VerySunny => {
            sample_radial(b, center, radius, rot, |a| 0.78 + 0.22 * (10.0 * a).cos());
        }
        DriftKind::SoftBurst => {
            sample_radial(b, center, radius, rot, |a| {
                0.76 + 0.24 * (10.0 * a).cos().abs().powf(1.4)
            });
        }
        DriftKind::Pentagon => {
            sample_rounded_poly(b, center, radius, rot, 5, 0.22);
        }
        DriftKind::Triangle => {
            sample_rounded_poly(b, center, radius, rot, 3, 0.26);
        }
        DriftKind::Gem => {
            sample_rounded_poly(b, center, radius, rot, 6, 0.16);
        }
        DriftKind::Arch => {
            sample_polar(b, center, rot, |a| {
                let y = if a.sin() > 0.25 {
                    0.55 + 0.45 * (0.25 / a.sin().max(0.25))
                } else {
                    1.0
                };
                (radius * 0.90, radius * y, a)
            });
        }
        DriftKind::Arrow => {
            sample_polar(b, center, rot, |a| {
                let tip = (1.0 - (a / PI).abs().min(1.0)).powf(0.5);
                let scale = 0.62 + 0.38 * (a.cos().max(0.0) * 1.1 + tip * 0.2);
                (radius * scale.min(1.0), radius * scale.min(1.0), a)
            });
        }
        DriftKind::Fan => {
            sample_radial(b, center, radius, rot, |a| {
                let half = (a.cos() * 0.5 + 0.5).powf(0.6);
                0.45 + 0.55 * half
            });
        }
    })
}

fn sample_radial(
    b: &mut iced::widget::canvas::path::Builder,
    center: Point,
    radius: f32,
    rot: f32,
    factor: impl Fn(f32) -> f32,
) {
    for i in 0..=SAMPLES {
        let local = -FRAC_PI_2 + TAU * (i as f32 / SAMPLES as f32);
        let r = radius * factor(local);
        let theta = local + rot;
        let p = Point::new(center.x + r * theta.cos(), center.y + r * theta.sin());
        if i == 0 {
            b.move_to(p);
        } else {
            b.line_to(p);
        }
    }
    b.close();
}

fn sample_polar(
    b: &mut iced::widget::canvas::path::Builder,
    center: Point,
    rot: f32,
    radii: impl Fn(f32) -> (f32, f32, f32),
) {
    let (cr, sr) = (rot.cos(), rot.sin());
    for i in 0..=SAMPLES {
        let local = -PI + TAU * (i as f32 / SAMPLES as f32);
        let (rx, ry, a) = radii(local);
        let lx = rx * a.cos();
        let ly = ry * a.sin();
        let p = Point::new(center.x + lx * cr - ly * sr, center.y + lx * sr + ly * cr);
        if i == 0 {
            b.move_to(p);
        } else {
            b.line_to(p);
        }
    }
    b.close();
}

fn sample_rounded_poly(
    b: &mut iced::widget::canvas::path::Builder,
    center: Point,
    radius: f32,
    rot: f32,
    sides: usize,
    roundness: f32,
) {
    let n = sides as f32;
    let sector = TAU / n;
    let cos_half = (PI / n).cos();
    sample_radial(b, center, radius, rot, |a| {
        let rel = (a + FRAC_PI_2).rem_euclid(sector) - sector * 0.5;
        let poly = cos_half / rel.cos().max(0.01);
        poly * (1.0 - roundness) + roundness
    });
}

struct Rng(u64);

impl Rng {
    fn next_u64(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.0 = x;
        x
    }

    fn next_f32(&mut self) -> f32 {
        ((self.next_u64() >> 40) as f32) / ((1u64 << 24) as f32)
    }

    fn range(&mut self, min: f32, max: f32) -> f32 {
        min + self.next_f32() * (max - min)
    }

    fn signed_range(&mut self, min: f32, max: f32) -> f32 {
        let v = self.range(min, max);
        if self.next_u64() & 1 == 0 { -v } else { v }
    }

    fn next_usize(&mut self, bound: usize) -> usize {
        (self.next_u64() as usize) % bound.max(1)
    }
}
