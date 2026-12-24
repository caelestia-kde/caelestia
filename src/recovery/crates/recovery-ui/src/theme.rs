use std::path::Path;
use std::sync::OnceLock;

use iced::theme::Palette;
use iced::{Color, Font, Theme};
use recovery_core::theme::{AppearanceHints, M3Palette, Scheme, parse_hex_rgba};

const DEFAULT_DPI: f32 = 96.0;
const BASE_TITLE_PT: f32 = 16.0;
const BASE_BODY_PT: f32 = 14.0;
const BASE_SMALL_PT: f32 = 12.0;

#[must_use]
pub const fn pt_to_px_at_dpi(pt: f32, dpi: f32) -> f32 {
    pt * (dpi / 72.0)
}

fn cache_font_family(slot: &'static OnceLock<&'static str>, name: &str) -> &'static str {
    slot.get_or_init(|| Box::leak(name.to_owned().into_boxed_str()))
}

#[derive(Debug, Clone)]
pub struct UiTheme {
    pub scheme: Scheme,
    pub appearance: AppearanceHints,
    pub dpi: f32,
}

impl UiTheme {
    #[must_use]
    pub fn load(
        scheme_path: &Path,
        kdeglobals_path: &Path,
        shell_json_path: &Path,
        tokens_path: &Path,
    ) -> Self {
        Self {
            scheme: Scheme::load_or_default(scheme_path),
            appearance: AppearanceHints::load_system_or_default(
                kdeglobals_path,
                shell_json_path,
                tokens_path,
            ),
            dpi: DEFAULT_DPI,
        }
    }

    #[must_use]
    pub fn anim_enabled(&self) -> bool {
        self.appearance.anim.enabled
    }

    #[must_use]
    pub fn anim_speed(&self) -> f32 {
        1.0 / self.appearance.anim.scale.max(0.1)
    }

    #[must_use]
    pub fn anim_hints(&self) -> &recovery_core::theme::AnimHints {
        &self.appearance.anim
    }

    #[must_use]
    pub fn sans_font(&self) -> Font {
        static BODY: OnceLock<&'static str> = OnceLock::new();
        match self.appearance.fonts.body.as_deref() {
            Some(name) => Font::with_name(cache_font_family(&BODY, name)),
            None => Font::DEFAULT,
        }
    }

    #[must_use]
    pub fn title_font(&self) -> Font {
        static TITLE: OnceLock<&'static str> = OnceLock::new();
        match self.appearance.fonts.title.as_deref() {
            Some(name) => Font::with_name(cache_font_family(&TITLE, name)),
            None => self.sans_font(),
        }
    }

    #[must_use]
    pub fn mono_font(&self) -> Font {
        static MONO: OnceLock<&'static str> = OnceLock::new();
        match self.appearance.fonts.mono.as_deref() {
            Some(name) => Font::with_name(cache_font_family(&MONO, name)),
            None => Font::MONOSPACE,
        }
    }

    fn base_body_pt(&self) -> f32 {
        if self.appearance.fonts.follow_system_scale
            && let Some(pt) = self.appearance.fonts.body_size_pt
        {
            return pt;
        }
        BASE_BODY_PT * self.appearance.fonts.scale
    }

    #[must_use]
    pub fn title_size_px(&self) -> f32 {
        let pt = if self.appearance.fonts.follow_system_scale
            && let Some(pt) = self.appearance.fonts.body_size_pt
        {
            pt + 3.0
        } else {
            BASE_TITLE_PT * self.appearance.fonts.scale
        };
        pt_to_px_at_dpi(pt, self.dpi)
    }

    #[must_use]
    pub fn body_size_px(&self) -> f32 {
        pt_to_px_at_dpi(self.base_body_pt(), self.dpi)
    }

    #[must_use]
    pub fn small_size_px(&self) -> f32 {
        let pt = if self.appearance.fonts.follow_system_scale
            && let Some(pt) = self.appearance.fonts.body_size_pt
        {
            (pt - 2.0).max(9.0)
        } else {
            BASE_SMALL_PT * self.appearance.fonts.scale
        };
        pt_to_px_at_dpi(pt, self.dpi)
    }

    fn color_or_default(&self, value: &str, fallback_hex: &str) -> Color {
        parse_hex_rgba(value)
            .or_else(|| parse_hex_rgba(fallback_hex))
            .map(|[r, g, b, a]| Color::from_rgba(r, g, b, a))
            .unwrap_or(Color::BLACK)
    }

    #[must_use]
    pub fn background(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.background,
            &M3Palette::default().background,
        )
    }

    #[must_use]
    pub fn surface_container_low(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.surface_container_low,
            &M3Palette::default().surface_container_low,
        )
    }

    #[must_use]
    pub fn surface_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.surface_container,
            &M3Palette::default().surface_container,
        )
    }

    #[must_use]
    pub fn surface_container_high(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.surface_container_high,
            &M3Palette::default().surface_container_high,
        )
    }

    #[must_use]
    pub fn surface_container_highest(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.surface_container_highest,
            &M3Palette::default().surface_container_highest,
        )
    }

    #[must_use]
    pub fn on_surface(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.on_surface,
            &M3Palette::default().on_surface,
        )
    }

    #[must_use]
    pub fn on_surface_variant(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.on_surface_variant,
            &M3Palette::default().on_surface_variant,
        )
    }

    #[must_use]
    pub fn outline_variant(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.outline_variant,
            &M3Palette::default().outline_variant,
        )
    }

    #[must_use]
    pub fn primary(&self) -> Color {
        self.color_or_default(&self.scheme.colours.primary, &M3Palette::default().primary)
    }

    #[must_use]
    pub fn is_dark(&self) -> bool {
        !self.scheme.mode.eq_ignore_ascii_case("light")
    }

    #[must_use]
    pub fn primary_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.primary_container,
            &M3Palette::default().primary_container,
        )
    }

    #[must_use]
    pub fn secondary_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.secondary_container,
            &M3Palette::default().secondary_container,
        )
    }

    #[must_use]
    pub fn on_secondary_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.on_secondary_container,
            &M3Palette::default().on_secondary_container,
        )
    }

    #[must_use]
    pub fn tertiary_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.tertiary_container,
            &M3Palette::default().tertiary_container,
        )
    }

    #[must_use]
    pub fn tertiary(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.tertiary,
            &M3Palette::default().tertiary,
        )
    }

    #[must_use]
    pub fn success(&self) -> Color {
        self.color_or_default(&self.scheme.colours.success, &M3Palette::default().success)
    }

    #[must_use]
    pub fn success_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.success_container,
            &M3Palette::default().success_container,
        )
    }

    #[must_use]
    pub fn on_success_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.on_success_container,
            &M3Palette::default().on_success_container,
        )
    }

    #[must_use]
    pub fn error(&self) -> Color {
        self.color_or_default(&self.scheme.colours.error, &M3Palette::default().error)
    }

    #[must_use]
    pub fn error_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.error_container,
            &M3Palette::default().error_container,
        )
    }

    #[must_use]
    pub fn on_error_container(&self) -> Color {
        self.color_or_default(
            &self.scheme.colours.on_error_container,
            &M3Palette::default().on_error_container,
        )
    }

    #[must_use]
    pub fn scrim(&self) -> Color {
        self.color_or_default(&self.scheme.colours.scrim, &M3Palette::default().scrim)
    }

    #[must_use]
    pub fn ansi_color(&self, code: u8) -> Color {
        match code {
            30 | 90 => self.on_surface_variant(),
            31 | 91 => self.error(),
            32 | 92 => self.success(),
            33 | 93 => self.tertiary(),
            34 | 94 => self.primary(),
            35 | 95 => self.tertiary_container(),
            36 | 96 => self.primary_container(),
            37 | 97 => self.on_surface(),
            _ => self.on_surface(),
        }
    }

    #[must_use]
    pub fn to_iced_theme(&self) -> Theme {
        Theme::custom(
            "Caelestia M3",
            Palette {
                background: self.background(),
                text: self.on_surface(),
                primary: self.primary(),
                success: self.success(),
                warning: self.tertiary(),
                danger: self.error(),
            },
        )
    }
}
