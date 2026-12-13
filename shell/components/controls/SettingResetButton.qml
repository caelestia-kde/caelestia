pragma ComponentBehavior: Bound

import QtQuick
import qs.components.controls

IconButton {
    id: root

    property var options

    readonly property bool active: root.options !== null && root.options !== undefined
    readonly property bool isCustom: root.active && root.options.customGet !== undefined
    readonly property var current: {
        if (!root.active)
            return null;
        if (root.isCustom)
            return root.options.customGet();
        return root.options.node[root.options.setting];
    }
    readonly property var fallback: {
        if (!root.active)
            return null;
        if (root.isCustom)
            return root.options.customDef;
        return root.options.node.descriptorFor(root.options.setting).defaultValue;
    }
    readonly property bool dirty: {
        if (!root.active)
            return false;
        if (!root.isCustom && root.options.perScreen)
            return Boolean(root.options.node.overrides && root.options.node.overrides.includes(root.options.setting));
        if (typeof root.current === "number" && typeof root.fallback === "number")
            return Math.abs(root.current - root.fallback) > 0.005;
        return root.current !== root.fallback;
    }

    property bool latched: false

    function reset(): void {
        if (!root.active)
            return;
        if (root.isCustom) {
            root.options.customSet(root.options.customDef);
        } else {
            root.options.node.resetOption(root.options.setting);
        }
        root.latched = false;
    }

    onOptionsChanged: root.latched = root.dirty
    onDirtyChanged: {
        if (root.dirty)
            root.latched = true;
    }

    visible: root.active
    opacity: root.dirty || root.latched ? 1 : 0
    activeFocusOnTab: root.dirty || root.latched
    disabled: !(root.dirty || root.latched)
    icon: "restore"
    Accessible.name: qsTr("Reset to default")
    type: IconButton.Text
    onClicked: root.reset()

    Connections {
        function onOverridesChanged(): void {
            if (!root.dirty)
                root.latched = false;
        }

        target: (!root.isCustom && root.options?.node) ? root.options.node : null
        ignoreUnknownSignals: true
    }
}
