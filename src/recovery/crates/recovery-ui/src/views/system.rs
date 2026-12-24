use iced::widget::{Column, Row, container, mouse_area, scrollable, text};
use iced::{Alignment, Border, Color, Element, Length, Padding};
use recovery_core::actions::InstallOrigin;

use crate::app::{Message, RecoveryApp, SystemDialog};
use crate::components::buttons::{ButtonVariant, text_button};
use crate::theme::UiTheme;

pub fn view<'a>(app: &'a RecoveryApp) -> Element<'a, Message> {
    let t = &app.theme;
    let busy = app.system_busy;

    let mut header = Row::new().spacing(16).align_y(Alignment::Center).push(
        text("System")
            .font(t.title_font())
            .size(t.title_size_px() * 1.15)
            .color(t.on_surface()),
    );
    if let Some(status) = &app.system_status {
        header = header.push(
            text(status.as_str())
                .font(t.sans_font())
                .size(t.small_size_px())
                .color(t.on_surface_variant()),
        );
    }

    let mut content = Column::new()
        .spacing(20)
        .width(Length::Fill)
        .push(header.wrap().vertical_spacing(8.0));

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

    let mut shell_actions = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Restart",
            (!busy).then_some(Message::RestartShell),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Stop",
            (!busy).then_some(Message::StopShell),
        ))
        .push(text_button(
            t,
            ButtonVariant::Danger,
            "Kill",
            (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Kill)),
        ));
    if app.ledger.safe_mode {
        shell_actions = shell_actions.push(text_button(
            t,
            ButtonVariant::Tonal,
            "Turn plugins back on",
            (!busy).then_some(Message::TurnPluginsOn),
        ));
    }
    content = content.push(section_card(
        t,
        "Shell",
        shell_actions.wrap().vertical_spacing(10.0).into(),
    ));

    let install_actions = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Update",
            (!busy).then_some(Message::LaunchUpdate),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Reinstall",
            (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Reinstall)),
        ))
        .push(text_button(
            t,
            ButtonVariant::Danger,
            "Uninstall",
            (!busy).then_some(Message::OpenSystemDialog(SystemDialog::Uninstall)),
        ));
    content = content.push(section_card(
        t,
        "Updates & Install",
        install_actions.wrap().vertical_spacing(10.0).into(),
    ));

    let support_actions = Row::new()
        .spacing(12)
        .align_y(Alignment::Center)
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Copy crash report",
            (!busy).then_some(Message::CopyCrashReport),
        ))
        .push(text_button(
            t,
            ButtonVariant::Tonal,
            "Open an issue",
            Some(Message::OpenIssueUrl),
        ));
    content = content.push(section_card(
        t,
        "Support",
        support_actions.wrap().vertical_spacing(10.0).into(),
    ));

    scrollable(
        container(content)
            .width(Length::Fill)
            .padding(Padding::from([
                if app.sidebar_open() { 26.0 } else { 58.0 },
                28.0,
            ])),
    )
    .width(Length::Fill)
    .height(Length::Fill)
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

fn section_card<'a>(
    t: &UiTheme,
    heading: &'static str,
    actions: Element<'a, Message>,
) -> Element<'a, Message> {
    let bg = t.surface_container();
    let border = t.outline_variant();
    let body = Column::new()
        .spacing(14)
        .width(Length::Fill)
        .push(
            text(heading)
                .font(t.title_font())
                .size(t.body_size_px())
                .color(t.on_surface()),
        )
        .push(actions);

    container(body)
        .width(Length::Fill)
        .padding(Padding::from([20.0, 22.0]))
        .style(move |_| container::Style {
            background: Some(bg.into()),
            border: Border {
                color: Color { a: 0.45, ..border },
                width: 1.0,
                radius: 20.0.into(),
            },
            ..Default::default()
        })
        .into()
}
