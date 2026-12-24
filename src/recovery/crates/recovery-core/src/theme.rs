use std::path::Path;

use serde::Deserialize;

use crate::context::{MAX_STATE_BYTES, read_bounded};

#[derive(Debug, Clone, Deserialize)]
#[serde(default)]
pub struct Scheme {
    pub name: String,
    pub mode: String,
    pub colours: M3Palette,
}

impl Default for Scheme {
    fn default() -> Self {
        Self::fallback_dark()
    }
}

impl Scheme {
    #[must_use]
    pub fn fallback_dark() -> Self {
        Self {
            name: "caelestia-fallback".into(),
            mode: "dark".into(),
            colours: M3Palette::default(),
        }
    }

    #[must_use]
    pub fn load_or_default(path: &Path) -> Self {
        let Ok(raw) = read_bounded(path, MAX_STATE_BYTES) else {
            return Self::fallback_dark();
        };
        serde_json::from_str(&raw).unwrap_or_else(|_| Self::fallback_dark())
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(default)]
pub struct M3Palette {
    pub background: String,
    #[serde(rename = "onBackground")]
    pub on_background: String,
    pub surface: String,
    #[serde(rename = "surfaceDim")]
    pub surface_dim: String,
    #[serde(rename = "surfaceBright")]
    pub surface_bright: String,
    #[serde(rename = "surfaceContainerLowest")]
    pub surface_container_lowest: String,
    #[serde(rename = "surfaceContainerLow")]
    pub surface_container_low: String,
    #[serde(rename = "surfaceContainer")]
    pub surface_container: String,
    #[serde(rename = "surfaceContainerHigh")]
    pub surface_container_high: String,
    #[serde(rename = "surfaceContainerHighest")]
    pub surface_container_highest: String,
    #[serde(rename = "onSurface")]
    pub on_surface: String,
    #[serde(rename = "surfaceVariant")]
    pub surface_variant: String,
    #[serde(rename = "onSurfaceVariant")]
    pub on_surface_variant: String,
    #[serde(rename = "inverseSurface")]
    pub inverse_surface: String,
    #[serde(rename = "inverseOnSurface")]
    pub inverse_on_surface: String,
    pub outline: String,
    #[serde(rename = "outlineVariant")]
    pub outline_variant: String,
    pub shadow: String,
    pub scrim: String,
    #[serde(rename = "surfaceTint")]
    pub surface_tint: String,
    pub primary: String,
    #[serde(rename = "onPrimary")]
    pub on_primary: String,
    #[serde(rename = "primaryContainer")]
    pub primary_container: String,
    #[serde(rename = "onPrimaryContainer")]
    pub on_primary_container: String,
    #[serde(rename = "inversePrimary")]
    pub inverse_primary: String,
    pub secondary: String,
    #[serde(rename = "onSecondary")]
    pub on_secondary: String,
    #[serde(rename = "secondaryContainer")]
    pub secondary_container: String,
    #[serde(rename = "onSecondaryContainer")]
    pub on_secondary_container: String,
    pub tertiary: String,
    #[serde(rename = "onTertiary")]
    pub on_tertiary: String,
    #[serde(rename = "tertiaryContainer")]
    pub tertiary_container: String,
    #[serde(rename = "onTertiaryContainer")]
    pub on_tertiary_container: String,
    pub error: String,
    #[serde(rename = "onError")]
    pub on_error: String,
    #[serde(rename = "errorContainer")]
    pub error_container: String,
    #[serde(rename = "onErrorContainer")]
    pub on_error_container: String,
    pub success: String,
    #[serde(rename = "onSuccess")]
    pub on_success: String,
    #[serde(rename = "successContainer")]
    pub success_container: String,
    #[serde(rename = "onSuccessContainer")]
    pub on_success_container: String,
    #[serde(rename = "primaryFixed")]
    pub primary_fixed: String,
    #[serde(rename = "primaryFixedDim")]
    pub primary_fixed_dim: String,
    #[serde(rename = "onPrimaryFixed")]
    pub on_primary_fixed: String,
    #[serde(rename = "onPrimaryFixedVariant")]
    pub on_primary_fixed_variant: String,
    #[serde(rename = "secondaryFixed")]
    pub secondary_fixed: String,
    #[serde(rename = "secondaryFixedDim")]
    pub secondary_fixed_dim: String,
    #[serde(rename = "onSecondaryFixed")]
    pub on_secondary_fixed: String,
    #[serde(rename = "onSecondaryFixedVariant")]
    pub on_secondary_fixed_variant: String,
    #[serde(rename = "tertiaryFixed")]
    pub tertiary_fixed: String,
    #[serde(rename = "tertiaryFixedDim")]
    pub tertiary_fixed_dim: String,
    #[serde(rename = "onTertiaryFixed")]
    pub on_tertiary_fixed: String,
    #[serde(rename = "onTertiaryFixedVariant")]
    pub on_tertiary_fixed_variant: String,
}

impl Default for M3Palette {
    fn default() -> Self {
        Self {
            background: "131313".into(),
            on_background: "e4e2e1".into(),
            surface: "131313".into(),
            surface_dim: "131313".into(),
            surface_bright: "393939".into(),
            surface_container_lowest: "0d0e0e".into(),
            surface_container_low: "1b1c1c".into(),
            surface_container: "1f2020".into(),
            surface_container_high: "292a2a".into(),
            surface_container_highest: "343535".into(),
            on_surface: "e4e2e1".into(),
            surface_variant: "424848".into(),
            on_surface_variant: "c2c8c7".into(),
            inverse_surface: "e4e2e1".into(),
            inverse_on_surface: "303030".into(),
            outline: "8c9292".into(),
            outline_variant: "424848".into(),
            shadow: "000000".into(),
            scrim: "000000".into(),
            surface_tint: "b6cacb".into(),
            primary: "b6cacb".into(),
            on_primary: "213435".into(),
            primary_container: "829697".into(),
            on_primary_container: "000000".into(),
            inverse_primary: "4f6263".into(),
            secondary: "c1c8c8".into(),
            on_secondary: "2a3232".into(),
            secondary_container: "434a4b".into(),
            on_secondary_container: "dee5e5".into(),
            tertiary: "ccc3d7".into(),
            on_tertiary: "332e3d".into(),
            tertiary_container: "978fa2".into(),
            on_tertiary_container: "000000".into(),
            error: "ffb4ab".into(),
            on_error: "690005".into(),
            error_container: "93000a".into(),
            on_error_container: "ffdad6".into(),
            success: "b5ccba".into(),
            on_success: "213528".into(),
            success_container: "374b3e".into(),
            on_success_container: "d1e9d6".into(),
            primary_fixed: "d2e7e7".into(),
            primary_fixed_dim: "b6cacb".into(),
            on_primary_fixed: "0b1e20".into(),
            on_primary_fixed_variant: "374a4b".into(),
            secondary_fixed: "dde4e4".into(),
            secondary_fixed_dim: "c1c8c8".into(),
            on_secondary_fixed: "161d1d".into(),
            on_secondary_fixed_variant: "414848".into(),
            tertiary_fixed: "e8dff4".into(),
            tertiary_fixed_dim: "ccc3d7".into(),
            on_tertiary_fixed: "1e1928".into(),
            on_tertiary_fixed_variant: "4a4455".into(),
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq)]
pub struct FontHints {
    pub body: Option<String>,
    pub title: Option<String>,
    pub mono: Option<String>,
    pub body_size_pt: Option<f32>,
    pub mono_size_pt: Option<f32>,
    pub scale: f32,
    pub follow_system_scale: bool,
}

#[derive(Debug, Clone, PartialEq)]
pub struct AnimHints {
    pub enabled: bool,
    pub scale: f32,
}

impl Default for AnimHints {
    fn default() -> Self {
        Self {
            enabled: true,
            scale: 1.0,
        }
    }
}

#[derive(Debug, Clone, Default, PartialEq)]
pub struct AppearanceHints {
    pub fonts: FontHints,
    pub anim: AnimHints,
}

fn deserialize_opt<'de, D, T>(d: D) -> Result<Option<T>, D::Error>
where
    D: serde::Deserializer<'de>,
    T: serde::de::DeserializeOwned,
{
    let value = serde_json::Value::deserialize(d)?;
    Ok(serde_json::from_value(value).ok())
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawShellConfig {
    #[serde(deserialize_with = "deserialize_opt")]
    appearance: Option<RawAppearance>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawAppearance {
    #[serde(deserialize_with = "deserialize_opt")]
    font: Option<RawAppearanceFont>,
    #[serde(deserialize_with = "deserialize_opt")]
    anim: Option<RawAppearanceAnim>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawAppearanceAnim {
    #[serde(deserialize_with = "deserialize_opt")]
    enabled: Option<bool>,
    #[serde(deserialize_with = "deserialize_opt")]
    durations: Option<RawAnimDurations>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawAnimDurations {
    #[serde(deserialize_with = "deserialize_opt")]
    scale: Option<f32>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawAppearanceFont {
    #[serde(deserialize_with = "deserialize_opt")]
    body: Option<RawFontFamily>,
    #[serde(deserialize_with = "deserialize_opt")]
    title: Option<RawFontFamily>,
    #[serde(deserialize_with = "deserialize_opt")]
    mono: Option<RawFontFamily>,
    #[serde(deserialize_with = "deserialize_opt")]
    scale: Option<f32>,
    #[serde(rename = "followSystemScale", deserialize_with = "deserialize_opt")]
    follow_system_scale: Option<bool>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawFontFamily {
    #[serde(deserialize_with = "deserialize_opt")]
    family: Option<String>,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawTokens {
    font: RawFontSection,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawFontSection {
    family: RawFontFamilies,
}

#[derive(Deserialize, Default)]
#[serde(default)]
struct RawFontFamilies {
    sans: Option<String>,
    mono: Option<String>,
}

impl FontHints {
    #[must_use]
    pub fn load_or_default(path: &Path) -> Self {
        let mut hints = Self {
            scale: 1.0,
            follow_system_scale: true,
            ..Default::default()
        };
        let Ok(raw) = read_bounded(path, MAX_STATE_BYTES) else {
            return hints;
        };
        let Ok(parsed) = serde_json::from_str::<RawTokens>(&raw) else {
            return hints;
        };
        hints.body = parsed.font.family.sans.and_then(|s| sanitize_font_name(&s));
        hints.mono = parsed.font.family.mono.and_then(|s| sanitize_font_name(&s));
        hints
    }

    #[must_use]
    pub fn load_system_or_default(
        kdeglobals_path: &Path,
        shell_json_path: &Path,
        tokens_path: &Path,
    ) -> Self {
        AppearanceHints::load_system_or_default(kdeglobals_path, shell_json_path, tokens_path).fonts
    }
}

impl AppearanceHints {
    #[must_use]
    pub fn load_system_or_default(
        kdeglobals_path: &Path,
        shell_json_path: &Path,
        tokens_path: &Path,
    ) -> Self {
        let mut fonts = FontHints {
            scale: 1.0,
            follow_system_scale: true,
            ..Default::default()
        };
        let mut anim = AnimHints::default();

        if let Ok(raw) = read_bounded(kdeglobals_path, MAX_STATE_BYTES) {
            let mut in_general = false;
            for line in raw.lines() {
                let trimmed = line.trim();
                if trimmed.starts_with('[') && trimmed.ends_with(']') {
                    in_general = trimmed == "[General]";
                    continue;
                }
                if !in_general {
                    continue;
                }
                if let Some(val) = trimmed.strip_prefix("font=")
                    && let Some((family, pt)) = parse_kde_font(val)
                {
                    fonts.body = Some(family);
                    fonts.body_size_pt = pt;
                } else if let Some(val) = trimmed.strip_prefix("fixed=")
                    && let Some((family, pt)) = parse_kde_font(val)
                {
                    fonts.mono = Some(family);
                    fonts.mono_size_pt = pt;
                }
            }
        }

        let tokens = FontHints::load_or_default(tokens_path);
        if tokens.body.is_some() {
            fonts.body = tokens.body;
        }
        if tokens.mono.is_some() {
            fonts.mono = tokens.mono;
        }

        // Only deserialize appearance.{font,anim} from shell.json so no other keys or secrets are retained.
        if let Ok(raw) = read_bounded(shell_json_path, MAX_STATE_BYTES)
            && let Ok(parsed) = serde_json::from_str::<RawShellConfig>(&raw)
            && let Some(appearance) = parsed.appearance
        {
            if let Some(font) = appearance.font {
                if let Some(body) = font
                    .body
                    .and_then(|f| f.family)
                    .and_then(|s| sanitize_font_name(&s))
                {
                    fonts.body = Some(body);
                }
                if let Some(title) = font
                    .title
                    .and_then(|f| f.family)
                    .and_then(|s| sanitize_font_name(&s))
                {
                    fonts.title = Some(title);
                }
                if let Some(mono) = font
                    .mono
                    .and_then(|f| f.family)
                    .and_then(|s| sanitize_font_name(&s))
                {
                    fonts.mono = Some(mono);
                }
                if let Some(follow) = font.follow_system_scale {
                    fonts.follow_system_scale = follow;
                }
                if let Some(scale) = font.scale.filter(|v| v.is_finite() && *v > 0.0) {
                    fonts.scale = scale.clamp(0.5, 2.5);
                }
            }
            if let Some(anim_cfg) = appearance.anim {
                if let Some(enabled) = anim_cfg.enabled {
                    anim.enabled = enabled;
                }
                if let Some(scale) = anim_cfg
                    .durations
                    .and_then(|d| d.scale)
                    .filter(|v| v.is_finite() && *v > 0.0)
                {
                    anim.scale = scale.clamp(0.1, 3.0);
                }
            }
        }
        Self { fonts, anim }
    }
}

fn sanitize_font_name(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.len() > 128 || trimmed.chars().any(char::is_control) {
        return None;
    }
    Some(trimmed.to_string())
}

#[must_use]
pub fn parse_kde_font(value: &str) -> Option<(String, Option<f32>)> {
    let mut parts = value.split(',');
    let family = sanitize_font_name(parts.next()?)?;
    let pt = parts
        .next()
        .and_then(|s| s.trim().parse::<f32>().ok())
        .filter(|v| v.is_finite() && *v >= 8.0)
        .map(|v| v.clamp(8.0, 32.0));
    Some((family, pt))
}

#[must_use]
pub fn parse_hex_rgba(raw: &str) -> Option<[f32; 4]> {
    let hex = raw.trim().strip_prefix('#').unwrap_or_else(|| raw.trim());
    let byte = |slice: &str| {
        u8::from_str_radix(slice, 16)
            .ok()
            .map(|v| f32::from(v) / 255.0)
    };
    match hex.len() {
        6 => Some([
            byte(hex.get(0..2)?)?,
            byte(hex.get(2..4)?)?,
            byte(hex.get(4..6)?)?,
            1.0,
        ]),
        8 => Some([
            byte(hex.get(0..2)?)?,
            byte(hex.get(2..4)?)?,
            byte(hex.get(4..6)?)?,
            byte(hex.get(6..8)?)?,
        ]),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_hex_with_and_without_hash() {
        assert_eq!(
            parse_hex_rgba("#ff0080"),
            Some([1.0, 0.0, 128.0 / 255.0, 1.0])
        );
        assert_eq!(
            parse_hex_rgba("00ff0080"),
            Some([0.0, 1.0, 0.0, 128.0 / 255.0])
        );
        assert_eq!(parse_hex_rgba("bad"), None);
        assert_eq!(parse_hex_rgba("zzzzzz"), None);
    }

    #[test]
    fn falls_back_on_missing_scheme() {
        let scheme = Scheme::load_or_default(Path::new("/nonexistent/caelestia-scheme.json"));
        assert_eq!(scheme.name, "caelestia-fallback");
        assert_eq!(scheme.mode, "dark");
    }

    #[test]
    fn parses_corrupt_scheme_as_fallback() {
        use std::sync::atomic::{AtomicU64, Ordering};
        static COUNTER: AtomicU64 = AtomicU64::new(0);
        struct TempDir(std::path::PathBuf);
        impl Drop for TempDir {
            fn drop(&mut self) {
                let _ = std::fs::remove_dir_all(&self.0);
            }
        }
        let id = COUNTER.fetch_add(1, Ordering::Relaxed);
        let dir = TempDir(
            std::env::temp_dir().join(format!("caelestia-rec-theme-{}-{id}", std::process::id())),
        );
        let _ = std::fs::create_dir_all(&dir.0);
        let path = dir.0.join("scheme.json");
        let _ = std::fs::write(&path, "{not-valid-json");
        let scheme = Scheme::load_or_default(&path);
        assert_eq!(scheme.name, "caelestia-fallback");
    }

    #[test]
    fn parses_kde_font_safely() {
        assert_eq!(
            parse_kde_font("Adwaita Sans,13,-1,5,400,0,0,0"),
            Some(("Adwaita Sans".into(), Some(13.0)))
        );
        assert_eq!(
            parse_kde_font("Hack,-1,-1,5,400"),
            Some(("Hack".into(), None))
        );
        assert_eq!(
            parse_kde_font("BigFont,99,-1"),
            Some(("BigFont".into(), Some(32.0)))
        );
        assert_eq!(parse_kde_font("Bad\nName,12"), None);
        assert_eq!(parse_kde_font(",12"), None);
    }

    #[test]
    fn loads_system_font_with_shell_json_override_and_fallback() {
        use std::sync::atomic::{AtomicU64, Ordering};
        static COUNTER: AtomicU64 = AtomicU64::new(0);
        struct TempDir(std::path::PathBuf);
        impl Drop for TempDir {
            fn drop(&mut self) {
                let _ = std::fs::remove_dir_all(&self.0);
            }
        }
        let id = COUNTER.fetch_add(1, Ordering::Relaxed);
        let dir = TempDir(
            std::env::temp_dir().join(format!("caelestia-rec-fonts-{}-{id}", std::process::id())),
        );
        let _ = std::fs::create_dir_all(&dir.0);
        let kde = dir.0.join("kdeglobals");
        let shell = dir.0.join("shell.json");
        let tokens = dir.0.join("shell-tokens.json");
        let _ = std::fs::write(
            &kde,
            "[General]\nfont=Adwaita Sans,13,-1,5,400\nfixed=Hack,11,-1,5,400\n",
        );
        let _ = std::fs::write(&tokens, r#"{"font":{"family":{"sans":"TokenDefault"}}}"#);
        let _ = std::fs::write(
            &shell,
            r#"{"appearance":{"font":{"body":{"family":"Google Sans Flex"},"followSystemScale":false,"scale":1.15},"anim":{"enabled":false,"durations":{"scale":0.5}}},"unrelatedSecret":"ignore"}"#,
        );
        let appearance = AppearanceHints::load_system_or_default(&kde, &shell, &tokens);
        assert_eq!(appearance.fonts.body.as_deref(), Some("Google Sans Flex"));
        assert_eq!(appearance.fonts.mono.as_deref(), Some("Hack"));
        assert_eq!(appearance.fonts.body_size_pt, Some(13.0));
        assert!(!appearance.fonts.follow_system_scale);
        assert!((appearance.fonts.scale - 1.15).abs() < 0.001);
        assert!(!appearance.anim.enabled);
        assert!((appearance.anim.scale - 0.5).abs() < 0.001);

        let _ = std::fs::write(
            &shell,
            r#"{"appearance":{"font":{"body":{"family":"KeptFont"},"scale":"bad"},"anim":{"enabled":false}}}"#,
        );
        let partial = AppearanceHints::load_system_or_default(&kde, &shell, &tokens);
        assert_eq!(partial.fonts.body.as_deref(), Some("KeptFont"));
        assert!((partial.fonts.scale - 1.0).abs() < 0.001);
        assert!(!partial.anim.enabled);

        let fallback = AppearanceHints::load_system_or_default(
            Path::new("/nonexistent/kdeglobals"),
            Path::new("/nonexistent/shell.json"),
            Path::new("/nonexistent/tokens.json"),
        );
        assert_eq!(fallback.fonts.body, None);
        assert!(fallback.fonts.follow_system_scale);
        assert!(fallback.anim.enabled);
    }
}
