mod app;
mod components;
mod routes;
mod theme;
mod views;

use anyhow::{Context, Result};
use iced::{Color, Pixels, Settings, Size, window};
use recovery_core::context::{RecoveryPaths, try_acquire_instance_lock};

use crate::app::{DEFAULT_WINDOW_HEIGHT, DEFAULT_WINDOW_WIDTH, RecoveryApp};
use crate::theme::UiTheme;

const APP_ID: &str = "caelestia-recovery";
const ICON_SIZE: u32 = 48;

fn build_window_icon(accent: Color, bg: Color) -> Option<window::Icon> {
    let mut rgba = Vec::with_capacity((ICON_SIZE * ICON_SIZE * 4) as usize);
    let half = (ICON_SIZE as f32) * 0.5;
    let outer_r = half - 2.0;
    let ring_r = outer_r - 5.5;
    let dot_r = outer_r * 0.24;

    let mix = |a: Color, b: Color, t: f32| -> [u8; 4] {
        let ch = |x: f32, y: f32| ((x * (1.0 - t) + y * t).clamp(0.0, 1.0) * 255.0).round() as u8;
        [ch(a.r, b.r), ch(a.g, b.g), ch(a.b, b.b), 255]
    };

    for y in 0..ICON_SIZE {
        for x in 0..ICON_SIZE {
            let dx = (x as f32 + 0.5) - half;
            let dy = (y as f32 + 0.5) - half;
            let d = (dx * dx + dy * dy).sqrt();
            let outer_cov = (outer_r + 0.5 - d).clamp(0.0, 1.0);
            if outer_cov <= 0.0 {
                rgba.extend_from_slice(&[0, 0, 0, 0]);
                continue;
            }
            let ring_cov = (d - (ring_r - 0.5)).clamp(0.0, 1.0);
            let dot_cov = (dot_r + 0.5 - d).clamp(0.0, 1.0);
            let accent_cov = ring_cov.max(dot_cov);
            let mut px = mix(bg, accent, accent_cov);
            px[3] = (outer_cov * 255.0).round() as u8;
            rgba.extend_from_slice(&px);
        }
    }

    window::icon::from_rgba(rgba, ICON_SIZE, ICON_SIZE).ok()
}

fn main() -> Result<()> {
    let mut auto_mode = false;
    for arg in std::env::args().skip(1) {
        match arg.as_str() {
            "--auto" => auto_mode = true,
            "-h" | "--help" => {
                println!("Usage: caelestia-recovery [--auto]");
                return Ok(());
            }
            other => {
                anyhow::bail!("unknown option: {other}");
            }
        }
    }

    let paths = RecoveryPaths::from_env().context("failed to resolve recovery paths")?;
    let _instance_lock = if auto_mode {
        match try_acquire_instance_lock(&paths.private_runtime_dir())
            .context("failed to acquire single-instance recovery lock")?
        {
            Some(lock) => Some(lock),
            None => return Ok(()),
        }
    } else {
        None
    };

    let theme = UiTheme::load(
        &paths.scheme_json,
        &paths.kdeglobals,
        &paths.shell_json,
        &paths.tokens_json,
    );
    let default_font = theme.sans_font();
    let default_text_size = theme.body_size_px();

    let window_icon = build_window_icon(theme.primary(), theme.background());

    iced::application(
        move || RecoveryApp::boot(paths.clone(), theme.clone()),
        RecoveryApp::update,
        RecoveryApp::view,
    )
    .title(RecoveryApp::title)
    .theme(RecoveryApp::iced_theme)
    .subscription(RecoveryApp::subscription)
    .settings(Settings {
        default_font,
        default_text_size: Pixels(default_text_size),
        ..Default::default()
    })
    .window(window::Settings {
        size: Size::new(DEFAULT_WINDOW_WIDTH, DEFAULT_WINDOW_HEIGHT),
        min_size: Some(Size::new(960.0, 560.0)),
        icon: window_icon,
        platform_specific: window::settings::PlatformSpecific {
            application_id: APP_ID.to_owned(),
            ..Default::default()
        },
        ..Default::default()
    })
    .run()
    .map_err(|err| anyhow::anyhow!("recovery window failed: {err}"))
}
