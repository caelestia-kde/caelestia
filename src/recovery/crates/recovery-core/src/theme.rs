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
    #[serde(rename = "onSurfaceVariant")]
    pub on_surface_variant: String,
    pub outline: String,
    #[serde(rename = "outlineVariant")]
    pub outline_variant: String,
    pub primary: String,
    #[serde(rename = "onPrimary")]
    pub on_primary: String,
    #[serde(rename = "primaryContainer")]
    pub primary_container: String,
    #[serde(rename = "onPrimaryContainer")]
    pub on_primary_container: String,
    pub secondary: String,
    #[serde(rename = "secondaryContainer")]
    pub secondary_container: String,
    #[serde(rename = "onSecondaryContainer")]
    pub on_secondary_container: String,
    pub tertiary: String,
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
}

impl Default for M3Palette {
    fn default() -> Self {
        Self {
            background: "131313".into(),
            on_background: "e4e2e1".into(),
            surface: "131313".into(),
            surface_container_lowest: "0d0e0e".into(),
            surface_container_low: "1b1c1c".into(),
            surface_container: "1f2020".into(),
            surface_container_high: "292a2a".into(),
            surface_container_highest: "343535".into(),
            on_surface: "e4e2e1".into(),
            on_surface_variant: "c2c8c7".into(),
            outline: "8c9292".into(),
            outline_variant: "424848".into(),
            primary: "b6cacb".into(),
            on_primary: "213435".into(),
            primary_container: "829697".into(),
            on_primary_container: "000000".into(),
            secondary: "c1c8c8".into(),
            secondary_container: "434a4b".into(),
            on_secondary_container: "dee5e5".into(),
            tertiary: "ccc3d7".into(),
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
        }
    }
}

#[derive(Debug, Clone, Default)]
pub struct FontHints {
    pub body: Option<String>,
    pub mono: Option<String>,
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
        let Ok(raw) = read_bounded(path, MAX_STATE_BYTES) else {
            return Self::default();
        };
        let Ok(parsed) = serde_json::from_str::<RawTokens>(&raw) else {
            return Self::default();
        };
        Self {
            body: parsed.font.family.sans.filter(|s| !s.trim().is_empty()),
            mono: parsed.font.family.mono.filter(|s| !s.trim().is_empty()),
        }
    }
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
}
