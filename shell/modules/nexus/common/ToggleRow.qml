pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common

SettingsRow {
    id: root

    property alias text: root.label
    property bool beta: false
    property alias checked: toggle.checked
    readonly property alias indicator: toggle

    signal toggled

    function toggle(): void {
        toggle.toggle();
        toggle.toggled();
    }

    function activate(): void {
        root.toggle();
    }

    rowClickable: true
    badge: root.beta ? qsTr("Beta") : ""

    onClicked: root.toggle()
    onResetChanged: {
        if (root.reset && root.reset.node && root.reset.setting)
            toggle.checked = Boolean(root.reset.node[root.reset.setting]);
    }

    Connections {
        function onOverridesChanged(): void {
            if (root.reset && root.reset.node && root.reset.setting)
                toggle.checked = Boolean(root.reset.node[root.reset.setting]);
        }

        target: root.reset?.node ?? null
        ignoreUnknownSignals: true
    }

    StyledSwitch {
        id: toggle

        text: root.label

        onToggled: root.toggled()
    }
}
