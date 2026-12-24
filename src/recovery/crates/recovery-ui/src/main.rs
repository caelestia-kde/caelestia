mod app;
mod components;
mod theme;
mod views;

use anyhow::{Context, Result};
use iced::{Pixels, Settings, Size, window};
use recovery_core::context::{RecoveryPaths, try_acquire_instance_lock};

use crate::app::{DEFAULT_WINDOW_HEIGHT, DEFAULT_WINDOW_WIDTH, RecoveryApp};
use crate::theme::UiTheme;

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
        min_size: Some(Size::new(360.0, 300.0)),
        ..Default::default()
    })
    .run()
    .map_err(|err| anyhow::anyhow!("recovery window failed: {err}"))
}
