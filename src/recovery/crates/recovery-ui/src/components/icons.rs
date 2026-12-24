use std::f32::consts::TAU;
use std::sync::OnceLock;

use iced::advanced::graphics::text::font_system;
use iced::widget::canvas::{self, Canvas, Frame, Geometry, LineCap, LineJoin, Path, Stroke};
use iced::widget::text;
use iced::{Alignment, Color, Element, Font, Length, Point, Rectangle, Renderer, Theme};

const MATERIAL_SYMBOLS_FAMILY: &str = "Material Symbols Rounded";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IconKind {
    Home,
    Logs,
    Doctor,
    System,
    CheckCircle,
    WarnCircle,
    ErrorCircle,
    InfoCircle,
    ChevronRight,
    ChevronDown,
    Pin,
    Restart,
    Stop,
    Kill,
    Extension,
    Upgrade,
    Install,
    Delete,
    Copy,
    Bug,
    Search,
    Code,
    Notes,
    Back,
}

impl IconKind {
    const fn ligature(self) -> &'static str {
        match self {
            Self::Home => "home",
            Self::Logs => "description",
            Self::Doctor => "health_and_safety",
            Self::System => "settings",
            Self::CheckCircle => "check_circle",
            Self::WarnCircle => "warning",
            Self::ErrorCircle => "error",
            Self::InfoCircle => "info",
            Self::ChevronRight => "chevron_right",
            Self::ChevronDown => "keyboard_arrow_down",
            Self::Pin => "keep",
            Self::Restart => "restart_alt",
            Self::Stop => "stop_circle",
            Self::Kill => "dangerous",
            Self::Extension => "extension",
            Self::Upgrade => "upgrade",
            Self::Install => "install_desktop",
            Self::Delete => "delete",
            Self::Copy => "content_copy",
            Self::Bug => "bug_report",
            Self::Search => "search",
            Self::Code => "code",
            Self::Notes => "notes",
            Self::Back => "arrow_back",
        }
    }
}

fn has_material_symbols_font() -> bool {
    static AVAILABLE: OnceLock<bool> = OnceLock::new();
    *AVAILABLE.get_or_init(|| {
        let Ok(mut guard) = font_system().write() else {
            return false;
        };
        guard.raw().db().faces().any(|face| {
            face.families
                .iter()
                .any(|(name, _)| name.eq_ignore_ascii_case(MATERIAL_SYMBOLS_FAMILY))
        })
    })
}

pub fn icon<'a, M: 'a>(kind: IconKind, size: f32, color: Color) -> Element<'a, M> {
    if has_material_symbols_font() {
        return text(kind.ligature())
            .font(Font::with_name(MATERIAL_SYMBOLS_FAMILY))
            .shaping(text::Shaping::Advanced)
            .size(size)
            .line_height(1.0)
            .color(color)
            .width(Length::Fixed(size))
            .height(Length::Fixed(size))
            .align_x(Alignment::Center)
            .align_y(Alignment::Center)
            .into();
    }
    Canvas::new(IconProgram { kind, color })
        .width(Length::Fixed(size))
        .height(Length::Fixed(size))
        .into()
}

struct IconProgram {
    kind: IconKind,
    color: Color,
}

impl<M> canvas::Program<M> for IconProgram {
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
        let w = bounds.width;
        let h = bounds.height;
        let s = w.min(h);
        let sw = (s * 0.1).max(1.25);
        let stroke = Stroke::default()
            .with_width(sw)
            .with_line_cap(LineCap::Round)
            .with_line_join(LineJoin::Round)
            .with_color(self.color);

        let pt = |x: f32, y: f32| Point::new(w * x, h * y);

        match self.kind {
            IconKind::Home => {
                let roof = Path::new(|b| {
                    b.move_to(pt(0.14, 0.50));
                    b.line_to(pt(0.50, 0.18));
                    b.line_to(pt(0.86, 0.50));
                });
                let body = Path::new(|b| {
                    b.move_to(pt(0.24, 0.44));
                    b.line_to(pt(0.24, 0.84));
                    b.line_to(pt(0.76, 0.84));
                    b.line_to(pt(0.76, 0.44));
                });
                frame.stroke(&roof, stroke);
                frame.stroke(&body, stroke);
            }
            IconKind::Logs => {
                for y in [0.28, 0.50, 0.72] {
                    let line = Path::line(pt(0.18, y), pt(0.82, y));
                    frame.stroke(&line, stroke);
                }
            }
            IconKind::Doctor => {
                let shield = Path::new(|b| {
                    b.move_to(pt(0.50, 0.14));
                    b.line_to(pt(0.82, 0.27));
                    b.line_to(pt(0.80, 0.54));
                    b.quadratic_curve_to(pt(0.74, 0.74), pt(0.50, 0.88));
                    b.quadratic_curve_to(pt(0.26, 0.74), pt(0.20, 0.54));
                    b.line_to(pt(0.18, 0.27));
                    b.close();
                });
                let plus_v = Path::line(pt(0.50, 0.36), pt(0.50, 0.64));
                let plus_h = Path::line(pt(0.36, 0.50), pt(0.64, 0.50));
                frame.stroke(&shield, stroke);
                frame.stroke(&plus_v, stroke);
                frame.stroke(&plus_h, stroke);
            }
            IconKind::System => {
                let outer = Path::circle(pt(0.50, 0.50), s * 0.24);
                frame.stroke(&outer, stroke);
                for i in 0..8 {
                    let a = TAU * (i as f32 / 8.0);
                    let r1 = s * 0.27;
                    let r2 = s * 0.39;
                    let c = pt(0.50, 0.50);
                    let tick = Path::line(
                        Point::new(c.x + r1 * a.cos(), c.y + r1 * a.sin()),
                        Point::new(c.x + r2 * a.cos(), c.y + r2 * a.sin()),
                    );
                    frame.stroke(&tick, stroke);
                }
            }
            IconKind::CheckCircle => {
                let ring = Path::circle(pt(0.50, 0.50), s * 0.40);
                let check = Path::new(|b| {
                    b.move_to(pt(0.31, 0.51));
                    b.line_to(pt(0.45, 0.65));
                    b.line_to(pt(0.70, 0.37));
                });
                frame.stroke(&ring, stroke);
                frame.stroke(&check, stroke);
            }
            IconKind::WarnCircle => {
                let tri = Path::new(|b| {
                    b.move_to(pt(0.50, 0.16));
                    b.line_to(pt(0.86, 0.80));
                    b.line_to(pt(0.14, 0.80));
                    b.close();
                });
                let bar = Path::line(pt(0.50, 0.38), pt(0.50, 0.59));
                let dot = Path::circle(pt(0.50, 0.70), sw * 0.55);
                frame.stroke(&tri, stroke);
                frame.stroke(&bar, stroke);
                frame.fill(&dot, self.color);
            }
            IconKind::ErrorCircle => {
                let ring = Path::circle(pt(0.50, 0.50), s * 0.40);
                let d1 = Path::line(pt(0.35, 0.35), pt(0.65, 0.65));
                let d2 = Path::line(pt(0.65, 0.35), pt(0.35, 0.65));
                frame.stroke(&ring, stroke);
                frame.stroke(&d1, stroke);
                frame.stroke(&d2, stroke);
            }
            IconKind::InfoCircle => {
                let ring = Path::circle(pt(0.50, 0.50), s * 0.40);
                let dot = Path::circle(pt(0.50, 0.32), sw * 0.55);
                let stem = Path::line(pt(0.50, 0.46), pt(0.50, 0.70));
                frame.stroke(&ring, stroke);
                frame.fill(&dot, self.color);
                frame.stroke(&stem, stroke);
            }
            IconKind::ChevronRight => {
                let chev = Path::new(|b| {
                    b.move_to(pt(0.36, 0.24));
                    b.line_to(pt(0.64, 0.50));
                    b.line_to(pt(0.36, 0.76));
                });
                frame.stroke(&chev, stroke);
            }
            IconKind::ChevronDown => {
                let chev = Path::new(|b| {
                    b.move_to(pt(0.24, 0.38));
                    b.line_to(pt(0.50, 0.64));
                    b.line_to(pt(0.76, 0.38));
                });
                frame.stroke(&chev, stroke);
            }
            IconKind::Pin => {
                let head = Path::line(pt(0.32, 0.20), pt(0.68, 0.20));
                let body = Path::new(|b| {
                    b.move_to(pt(0.38, 0.20));
                    b.line_to(pt(0.38, 0.44));
                    b.line_to(pt(0.26, 0.58));
                    b.line_to(pt(0.74, 0.58));
                    b.line_to(pt(0.62, 0.44));
                    b.line_to(pt(0.62, 0.20));
                });
                let needle = Path::line(pt(0.50, 0.58), pt(0.50, 0.86));
                frame.stroke(&head, stroke);
                frame.stroke(&body, stroke);
                frame.stroke(&needle, stroke);
            }
            _ => {
                let ring = Path::circle(pt(0.50, 0.50), s * 0.34);
                frame.stroke(&ring, stroke);
            }
        }

        vec![frame.into_geometry()]
    }
}
