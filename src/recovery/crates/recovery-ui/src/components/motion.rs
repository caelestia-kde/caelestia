use iced::Color;
use recovery_core::theme::BezierCurve;

#[derive(Debug, Clone, Copy)]
pub struct AnimValue {
    from: f32,
    to: f32,
    progress: f32,
    duration_s: f32,
    curve: BezierCurve,
    active: bool,
}

impl AnimValue {
    #[must_use]
    pub const fn snapped(value: f32) -> Self {
        Self {
            from: value,
            to: value,
            progress: 1.0,
            duration_s: 0.0,
            curve: BezierCurve::new(0.0, 0.0, 1.0, 1.0),
            active: false,
        }
    }

    pub fn start(&mut self, target: f32, duration_s: f32, curve: BezierCurve) {
        if !duration_s.is_finite() || duration_s <= 0.0 || (self.value() - target).abs() < 1e-4 {
            *self = Self::snapped(target);
            return;
        }
        self.from = self.value();
        self.to = target;
        self.progress = 0.0;
        self.duration_s = duration_s;
        self.curve = curve;
        self.active = true;
    }

    pub fn tick(&mut self, dt: f32) -> bool {
        if !self.active {
            return false;
        }
        if !dt.is_finite() || dt <= 0.0 {
            return true;
        }
        self.progress = (self.progress + dt / self.duration_s).clamp(0.0, 1.0);
        if self.progress >= 1.0 {
            self.from = self.to;
            self.active = false;
            return false;
        }
        true
    }

    #[must_use]
    pub fn value(&self) -> f32 {
        if !self.active {
            return self.to;
        }
        let eased = self.curve.sample(self.progress);
        self.from + (self.to - self.from) * eased
    }

    #[must_use]
    pub const fn is_active(&self) -> bool {
        self.active
    }
}

#[must_use]
pub fn lerp_color(a: Color, b: Color, t: f32) -> Color {
    let k = t.clamp(0.0, 1.0);
    Color::from_rgba(
        a.r + (b.r - a.r) * k,
        a.g + (b.g - a.g) * k,
        a.b + (b.b - a.b) * k,
        a.a + (b.a - a.a) * k,
    )
}
