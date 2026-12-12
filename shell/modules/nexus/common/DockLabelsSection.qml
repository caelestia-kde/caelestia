pragma ComponentBehavior: Bound

import QtQuick.Layouts
import qs.components.controls
import qs.modules.nexus.common

SettingsSection {
    id: root

    required property var config
    required property var globalConfig

    readonly property list<MenuItem> labelModeItems: DockSharedSettings.labelModeItems

    title: qsTr("Labels")

    SelectRow {
        Layout.fillWidth: true
        label: qsTr("Show labels")
        subtext: qsTr("Display text label next to each dock application icon")
        menuItems: root.labelModeItems
        active: {
            for (let i = 0; i < root.labelModeItems.length; i++) {
                if (root.labelModeItems[i].value === root.config.labelMode)
                    return root.labelModeItems[i];
            }
            return root.labelModeItems[0];
        }
        fallbackIcon: "label"
        onSelected: item => root.globalConfig.labelMode = item.value
    }

    StepperRow {
        Layout.fillWidth: true
        visible: root.config.labelMode !== "none"
        label: qsTr("Label size")
        subtext: qsTr("Font size in pixels for application labels")
        reset: ({ node: root.globalConfig, setting: "labelSize" })
        value: root.config.labelSize
        from: 8
        to: 32
        stepSize: 1
        onMoved: v => root.globalConfig.labelSize = Math.round(v)
    }

    ToggleRow {
        Layout.fillWidth: true
        enabled: root.config.labelMode !== "none"
        opacity: enabled ? 1.0 : 0.5
        text: qsTr("Fixed label width")
        subtext: qsTr("Use a uniform fixed width instead of adapting to text length")
        reset: ({ node: root.globalConfig, setting: "fixedLabelWidth" })
        checked: root.config.fixedLabelWidth
        onToggled: root.globalConfig.fixedLabelWidth = checked
    }

    StepperRow {
        Layout.fillWidth: true
        visible: root.config.labelMode !== "none" && root.config.fixedLabelWidth
        label: qsTr("Label width")
        subtext: qsTr("Fixed width in pixels for application labels")
        reset: ({ node: root.globalConfig, setting: "labelWidth" })
        value: root.config.labelWidth
        from: 40
        to: 300
        stepSize: 10
        onMoved: v => root.globalConfig.labelWidth = Math.round(v)
    }

    StepperRow {
        Layout.fillWidth: true
        visible: root.config.labelMode !== "none" && !root.config.fixedLabelWidth
        label: qsTr("Maximum label width")
        subtext: qsTr("Maximum width cap in pixels before truncating with ellipsis")
        reset: ({ node: root.globalConfig, setting: "maxLabelWidth" })
        value: root.config.maxLabelWidth
        from: 40
        to: 400
        stepSize: 10
        onMoved: v => root.globalConfig.maxLabelWidth = Math.round(v)
    }
}
