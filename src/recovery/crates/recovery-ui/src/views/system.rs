use std::borrow::Cow;

use iced::widget::{Column, Row, container, mouse_area, scrollable, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::actions::InstallOrigin;

use crate::app::{Message, RecoveryApp, SystemDialog};
use crate::components::buttons::{ButtonVariant, text_button};
use crate::components::common::page_header;
use crate::components::icons::IconKind;
use crate::components::rows::{ConnectedRow, connected_section};

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let busy = app.system_busy;

    let header = page_header(t, "System", app.system_status.as_deref(), None);

    let mut content = Column::new().spacing(20).width(Length::Fill);

    if let Some(cmd) = &app.system_manual_cmd {
        let cmd_bg = t.surface_container_high();
        content = content.push(
            container(
                text(cmd.as_str())
                    .font(t.mono_font())
                    .size(t.small_size_px())
                    .color(t.on_surface()),
            )
            .width(Length::Fill)
            .padding(Padding::from([12.0, 16.0]))
            .style(move |_| container::Style {
                background: Some(cmd_bg.into()),
                border: Border {
                    radius: 14.0.into(),
                    ..Default::default()
                },
                ..Default::default()
            }),
        );
    }

    let mut shell_rows = vec![
        ConnectedRow {
            icon: Some(IconKind::Restart),
            icon_color: None,
            title: Cow::Borrowed("Restart"),
            subtitle: Some(Cow::Borrowed("Restart caelestia-shell.service")),
            danger: false,
            on_press: (!busy).then_some(Message::RestartShell),
        },
        ConnectedRow {
            icon: Some(IconKind::Stop),
            icon_color: None,
            title: Cow::Borrowed("Stop"),
            subtitle: Some(Cow::Borrowed("Stop the shell service")),
            danger: false,
            on_press: (!busy).then_some(Message::StopShell),
        },
        ConnectedRow {
            icon: Some(IconKind::Kill),
            icon_color: None,
            title: Cow::Borrowed("Kill"),
            subtitle: Some(Cow::Borrowed("Force-kill the running shell process")),
            danger: true,
            on_press: (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Kill)),
        },
    ];
    if app.ledger.safe_mode {
        shell_rows.push(ConnectedRow {
            icon: Some(IconKind::Extension),
            icon_color: None,
            title: Cow::Borrowed("Turn plugins back on"),
            subtitle: Some(Cow::Borrowed("Disable safe mode and re-enable plugins")),
            danger: false,
            on_press: (!busy).then_some(Message::TurnPluginsOn),
        });
    }
    content = content.push(connected_section(t, "Shell", None, shell_rows));

    content = content.push(connected_section(
        t,
        "Updates & Install",
        None,
        vec![
            ConnectedRow {
                icon: Some(IconKind::Upgrade),
                icon_color: None,
                title: Cow::Borrowed("Update"),
                subtitle: Some(Cow::Borrowed("Rebuild and update Caelestia in a terminal")),
                danger: false,
                on_press: (!busy).then_some(Message::LaunchUpdate),
            },
            ConnectedRow {
                icon: Some(IconKind::Install),
                icon_color: None,
                title: Cow::Borrowed("Reinstall"),
                subtitle: Some(Cow::Borrowed("Run the installer again")),
                danger: false,
                on_press: (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Reinstall)),
            },
            ConnectedRow {
                icon: Some(IconKind::Delete),
                icon_color: None,
                title: Cow::Borrowed("Uninstall"),
                subtitle: Some(Cow::Borrowed("Remove Caelestia from this system")),
                danger: true,
                on_press: (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Uninstall)),
            },
        ],
    ));

    content = content.push(connected_section(
        t,
        "Support",
        None,
        vec![
            ConnectedRow {
                icon: Some(IconKind::Copy),
                icon_color: None,
                title: Cow::Borrowed("Copy crash report"),
                subtitle: Some(Cow::Borrowed("Generate and copy a diagnostic report")),
                danger: false,
                on_press: (!busy).then_some(Message::CopyCrashReport),
            },
            ConnectedRow {
                icon: Some(IconKind::Bug),
                icon_color: None,
                title: Cow::Borrowed("Open an issue"),
                subtitle: Some(Cow::Borrowed("Report a bug on GitHub")),
                danger: false,
                on_press: Some(Message::OpenIssueUrl),
            },
        ],
    ));

    let body = scrollable(content)
        .width(Length::Fill)
        .height(Length::Fill)
        .spacing(12.0);

    Column::new()
        .spacing(20)
        .padding(Padding::from([26.0, 28.0]))
        .width(Length::Fill)
        .height(Length::Fill)
        .push(header)
        .push(body)
        .into()
}

pub fn confirm_overlay<'a>(app: &'a RecoveryApp, dialog: SystemDialog) -> Element<'a, Message> {
    let t = &app.theme;
    let (title, body, confirm_label, copy_cmd) = dialog_content(app, dialog);

    let mut card_col = Column::new()
        .spacing(16)
        .width(Length::Fill)
        .push(
            text(title)
                .font(t.title_font())
                .size(t.title_size_px())
                .color(t.on_surface()),
        )
        .push(
            text(body)
                .font(t.sans_font())
                .size(t.body_size_px())
                .color(t.on_surface_variant()),
        );

    let mut btn_row = Row::new().spacing(12).align_y(Alignment::Center);

    if let Some(cmd) = copy_cmd {
        btn_row = btn_row.push(text_button(
            t,
            ButtonVariant::Tonal,
            "Copy command",
            Some(Message::CopySystemCommand(cmd)),
        ));
    }

    btn_row = btn_row.push(text_button(
        t,
        ButtonVariant::Text,
        "Cancel",
        Some(Message::CloseSystemDialog),
    ));

    if let Some(label) = confirm_label {
        btn_row = btn_row.push(text_button(
            t,
            ButtonVariant::Danger,
            label,
            (!app.system_busy).then_some(Message::ConfirmSystemDialog(dialog)),
        ));
    }

    card_col = card_col.push(btn_row.wrap().vertical_spacing(8.0));

    let card_bg = t.surface_container_high();
    let card_border = t.outline_variant();
    let card = mouse_area(
        container(card_col)
            .max_width(480.0)
            .width(Length::Fill)
            .padding(Padding::from([24.0, 26.0]))
            .style(move |_| container::Style {
                background: Some(card_bg.into()),
                border: Border {
                    color: card_border,
                    width: 1.0,
                    radius: 24.0.into(),
                },
                ..Default::default()
            }),
    )
    .on_press(Message::Noop);

    let scrim_t = app.modal_scrim.value().clamp(0.0, 1.0);
    let slide_t = app.modal_progress.value();
    let scrim_alpha = 0.55 * scrim_t;
    let top_pad = (24.0 + (1.0 - slide_t) * 20.0).max(0.0);
    let scrim_bg = Color {
        a: scrim_alpha,
        ..t.scrim()
    };
    mouse_area(
        container(card)
            .width(Length::Fill)
            .height(Length::Fill)
            .padding(Padding {
                top: top_pad,
                right: 24.0,
                bottom: 24.0,
                left: 24.0,
            })
            .align_x(Alignment::Center)
            .align_y(Alignment::Center)
            .style(move |_| container::Style {
                background: Some(scrim_bg.into()),
                ..Default::default()
            }),
    )
    .on_press(Message::CloseSystemDialog)
    .into()
}

fn dialog_content(
    app: &RecoveryApp,
    dialog: SystemDialog,
) -> (&'static str, String, Option<&'static str>, Option<String>) {
    match dialog {
        SystemDialog::Kill => (
            "Kill Caelestia Shell?",
            "Force-stop the shell with SIGKILL? Unsaved state may be lost.".into(),
            Some("Kill"),
            None,
        ),
        SystemDialog::Reinstall => match &app.install_origin {
            None => (
                "Reinstall Caelestia?",
                "Still looking for the installer. Try again in a moment.".into(),
                None,
                None,
            ),
            Some(InstallOrigin::Script {
                install_path: Some(_),
                ..
            }) if !app.terminal_available => (
                "Reinstall Caelestia?",
                "No terminal was found to run the installer. Install Konsole or pick a terminal in the shell settings, then try again.".into(),
                None,
                None,
            ),
            Some(InstallOrigin::Script {
                install_path: Some(_),
                ..
            }) => (
                "Reinstall Caelestia?",
                "This opens the installer in a terminal to reinstall Caelestia.".into(),
                Some("Reinstall"),
                None,
            ),
            Some(InstallOrigin::Package { .. }) => (
                "Reinstall Caelestia?",
                "This install belongs to a package, so the package manager owns its files. Reinstall it through your package manager.".into(),
                None,
                None,
            ),
            Some(_) => (
                "Reinstall Caelestia?",
                "No installer script was found in a verified checkout. Run 'caelestia update' or reinstall the same way you installed it.".into(),
                None,
                None,
            ),
        },
        SystemDialog::Uninstall => match &app.install_origin {
            None => (
                "Uninstall Caelestia?",
                "Still looking for the uninstaller. Try again in a moment.".into(),
                None,
                None,
            ),
            Some(InstallOrigin::Script { .. }) if !app.terminal_available => (
                "Uninstall Caelestia?",
                "No terminal was found to run the uninstaller. Install Konsole or pick a terminal in the shell settings, then try again.".into(),
                None,
                None,
            ),
            Some(InstallOrigin::Script { .. }) => (
                "Uninstall Caelestia?",
                "This opens the uninstaller in a terminal, where it asks for confirmation of its own. It removes the shell, its config files and its services, and can restore your pre-install configuration from a backup.\n\nThe bar disappears while it runs: Plasma's own desktop and panel come back first, so the session stays usable, and a log out afterwards finishes the job.".into(),
                Some("Uninstall"),
                None,
            ),
            Some(InstallOrigin::Package { command, .. }) => (
                "Uninstall Caelestia?",
                format!(
                    "This install belongs to a package, so the package manager owns its files. Remove it with:\n\n{command}"
                ),
                None,
                Some(command.clone()),
            ),
            Some(InstallOrigin::Unknown) => (
                "Uninstall Caelestia?",
                "No uninstaller script was found and no known package manager owns this install. Remove it the same way you installed it.".into(),
                None,
                None,
            ),
        },
    }
}
