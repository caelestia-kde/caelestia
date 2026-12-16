
import QtQuick
import ".."
import QtQuick.Layouts
import M3Shapes
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.sessions
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.plasma5support as Plasma5Support

FocusScope {
    id: root

    property real centerScale: 1.0
    property real centerWidth: 600 * centerScale
    property real pillWidth: 0
    property bool pamTimeout: false
    property bool isAuthenticating: pamTimeout
    property bool graceLocked: pamTimeout
    property bool hasFingerprint: false
    property bool fprintDisabledDueToTries: false
    property bool lockoutActive: false
    property string lockoutText: ""

    property color clSurfaceContainer: "#131b1a"
    property color clSurfaceContainerHigh: "#192120"
    property color clSurfaceFg: "#dce8e6"
    property color clSurfaceVariantFg: "#a2adac"
    property color clPrimary: "#9bd0cc"
    property color clPrimaryFg: "#0d4845"
    property color clSecondary: "#b0ccc9"
    property color clError: "#fa746f"

    property alias text: passwordBox.text

    // Keyboard group shown in the pill; the badge switches it on click.
    property string layoutCode: ""

    function refreshLayout() {
        layoutSource.connectSource(layoutCommand());
    }

    function nextLayout() {
        layoutSwitcher.connectSource("qdbus6 org.kde.keyboard /Layouts org.kde.KeyboardLayouts.switchToNextLayout 2>/dev/null || true");
    }

    function layoutCommand() {
        return "i=$(qdbus6 org.kde.keyboard /Layouts org.kde.KeyboardLayouts.getLayout 2>/dev/null || echo 0); "
             + "qdbus6 --literal org.kde.keyboard /Layouts org.kde.KeyboardLayouts.getLayoutsList 2>/dev/null "
             + "| grep -o '\"[a-z][a-z][a-z_]*\"' | sed -n \"$((i+1))p\" | tr -d '\"'";
    }

    Plasma5Support.DataSource {
        id: layoutSource
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            const out = (data["stdout"] || "").trim();
            disconnectSource(source);
            if (out.length > 0)
                root.layoutCode = out;
        }
    }

    Plasma5Support.DataSource {
        id: layoutSwitcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            refreshTimer.restart();
        }
    }

    Timer {
        id: refreshTimer
        interval: 400
        repeat: true
        running: root.visible
        onTriggered: root.refreshLayout()
    }

    property real shakeX: 0

    // Shows the typed password as text instead of the shape-per-character drawing the
    // pill normally shows. Cleared whenever the field empties, so an attempt never
    // starts with the previous attempt's password on screen.
    property bool showPassword: false
    property bool editing: false
    readonly property bool canReveal: !root.pamTimeout

    signal loginRequested(string password)

    function focusInput() {
        if (passwordBox.enabled) {
            passwordBox.forceActiveFocus();
            passwordBox.cursorPosition = passwordBox.text.length;
        }
    }

    function activateInput() {
        root.editing = true;
        root.focusInput();
    }

    function collapseInput() {
        if (passwordBox.text.length > 0)
            return;
        root.showPassword = false;
        root.editing = false;
    }

    property bool isError: false

    Timer {
        id: errorResetTimer
        interval: 2000
        repeat: false
        onTriggered: root.isError = false
    }

    function shake() {
        root.isError = true;
        errorResetTimer.restart();
        rejectAnim.restart();
    }

    function clearPassword() {
        root.isError = false;
        errorResetTimer.stop();
        root.editing = false;
        root.showPassword = false;
        if (root.focus)
            root.focusInput();
        passwordBox.text = "";
        passwordBox.text = Qt.binding(() => PasswordSync.password);
    }

    onActiveFocusChanged: {
        if (activeFocus) {
            root.focusInput();
        } else {
            root.collapseInput();
        }
    }
    onVisibleChanged: if (visible && root.focus) root.focusInput()
    onShowPasswordChanged: {
        if (!showPassword)
            passwordBox.deselect();
    }

    Component.onCompleted: {
        if (root.focus)
            root.focusInput();
        root.refreshLayout();
    }

    // fprintd results arrive through the bridge service, because the lock screen never sees
    // them itself (kscreenlocker kills its fingerprint worker before reporting).
    property string fprintStateLine: ""
    property bool fprintPollPending: false
    property bool fprintStateInit: false
    property double lastTypeMs: 0

    Plasma5Support.DataSource {
        id: fprintStateSource
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            root.fprintPollPending = false;
            const line = (data["stdout"] || "").trim();
            if (line.length === 0 || line === root.fprintStateLine)
                return;
            root.fprintStateLine = line;
            // The first read only remembers where the bridge stands: a "failed" left over from
            // the previous lock must not shake the freshly opened lock screen.
            if (!root.fprintStateInit) {
                root.fprintStateInit = true;
                return;
            }
            const parts = line.split(" ");
            const state = parts[0];
            const stampMs = parseInt(parts[1] || "0", 10) / 1e6;
            const fresh = (Date.now() - stampMs) < 3000;
            if (state === "failed" && fresh) {
                // Do not yank the field away in the middle of typing; a real bad read while
                // the field is idle still morphs back to the sensor button.
                if (root.passwordMode && (Date.now() - root.lastTypeMs) < 800)
                    root.shake();
                else {
                    root.showFingerprint();
                    root.shake();
                }
            } else if (state === "matched") {
                root.showSuccess();
            }
        }
    }

    Timer {
        interval: 300
        repeat: true
        running: root.visible
        onTriggered: {
            if (root.fprintPollPending) return;
            root.fprintPollPending = true;
            fprintStateSource.connectSource("cat \"${XDG_CACHE_HOME:-$HOME/.cache}/caelestia/fprint-state\" 2>/dev/null");
        }
    }

    Connections {
        target: passwordBox
        function onTextChanged() {
            root.lastTypeMs = Date.now();
            if (passwordBox.text.length > 0 && !root.passwordMode)
                root.passwordMode = true;
        }
    }

    readonly property var shapeQueue: {
        var shapes = [
            MaterialShape.Slanted, MaterialShape.Arch, MaterialShape.Fan, MaterialShape.Arrow,
            MaterialShape.SemiCircle, MaterialShape.Triangle, MaterialShape.Diamond, MaterialShape.ClamShell,
            MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.Sunny, MaterialShape.VerySunny,
            MaterialShape.Cookie4Sided, MaterialShape.Ghostish, MaterialShape.SoftBurst
        ];
        for (var i = shapes.length - 1; i > 0; i--) {
            var j = Math.floor(Math.random() * (i + 1));
            var tmp = shapes[i];
            shapes[i] = shapes[j];
            shapes[j] = tmp;
        }
        return shapes;
    }

    TextMetrics {
        id: placeholderMetrics
        text: root.pamTimeout ? qsTr("Please wait...") : (root.lockoutActive && root.lockoutText.length > 0 ? root.lockoutText : qsTr("Enter your password"))
        font { pixelSize: Math.max(11, Math.round(13 * root.centerScale)); family: LockScreenConfig.fontHeading; weight: Font.Normal }
    }

    readonly property real nonInputWidth: {
        var leftM = Math.max(6, Math.round(10 * root.centerScale));
        var rightM = Math.max(4, Math.round(6 * root.centerScale));
        var sp = Math.max(3, Math.round(6 * root.centerScale));
        var iconW = Math.max(16, Math.round(22 * root.centerScale));
        var btnW = Math.max(20, Math.round(28 * root.centerScale));
        return leftM + iconW + (sp * 2) + btnW + rightM;
    }

    readonly property real collapsedWidth: nonInputWidth + placeholderMetrics.width
    readonly property real targetExpandedWidth: root.pillWidth > 0 ? root.pillWidth : root.centerWidth
    readonly property real expandedWidth: Math.max(collapsedWidth, targetExpandedWidth)

    // The field keeps the same width whether it is empty or filled, and the fingerprint
    // state uses a taller box for the big sensor button.
    property bool passwordMode: false
    property real rowHeight: Math.max(28, Math.round(42 * root.centerScale))
    // All three segments share the reference's accent surface and a rounded (not capsule) corner.
    readonly property real segmentRadius: Math.round(root.rowHeight * 0.30)
    readonly property real innerRadius: Math.max(3, Math.round(root.rowHeight * 0.16))
    readonly property bool segmentError: root.lockoutActive || root.graceLocked || root.isError || rejectAnim.running
    readonly property color segmentColor: root.segmentError
        ? Qt.tint(root.clSurfaceContainerHigh, Qt.rgba(root.clError.r, root.clError.g, root.clError.b, 0.55))
        : Qt.tint(root.clSurfaceContainerHigh, Qt.rgba(root.clPrimary.r, root.clPrimary.g, root.clPrimary.b, 0.45))
    property real bigHeight: Math.max(56, Math.round(94 * root.centerScale))
    property real morph: 0
    onPasswordModeChanged: root.morph = root.passwordMode ? 1 : 0
    property bool successMode: false

    implicitWidth: expandedWidth
    implicitHeight: root.bigHeight + (root.rowHeight - root.bigHeight) * root.morph
    transform: Translate { x: root.shakeX }

    function enterPasswordMode() {
        root.passwordMode = true;
        root.activateInput();
    }

    // A fingerprint attempt failed while the field was out: morph back to the sensor button.
    function showFingerprint() {
        root.successMode = false;
        root.passwordMode = false;
    }

    // A successful read (or password) morphs into a check mark before the session unlocks.
    function showSuccess() {
        root.successMode = true;
        root.passwordMode = false;
        successPop.restart();
    }

    // The availability probe lands asynchronously: while it is unknown the sensor button is
    // shown, and the field only appears once the probe says there is no usable fingerprint
    // (or the user starts typing).
    onHasFingerprintChanged: {
        if (root.hasFingerprint) {
            if (passwordBox.text.length === 0)
                root.passwordMode = false;
        } else {
            root.passwordMode = true;
            if (root.visible) root.focusInput();
        }
    }

    Behavior on implicitHeight { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }
    Behavior on morph { NumberAnimation { duration: 260; easing.type: Easing.InOutCubic } }

    SequentialAnimation {
        id: rejectAnim
        NumberAnimation { target: root; property: "shakeX"; to: -20; duration: 80; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "shakeX"; to: 16; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeX"; to: -10; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeX"; to: 0; duration: 120; easing.type: Easing.OutQuad }
    }

    Item {
        id: morphRoot
        anchors.fill: parent

        // Big sensor button shown while a fingerprint is usable and nobody typed yet.
        Item {
            id: fingerprintView
            anchors.fill: parent
            opacity: (1 - root.morph) * (root.successMode ? 0 : 1)
            scale: 0.82 + 0.18 * (1 - root.morph)
            visible: opacity > 0.01

            Rectangle {
                id: fprintCircle
                anchors.centerIn: parent
                width: Math.min(parent.width, Math.min(parent.height, root.bigHeight))
                height: width
                radius: width / 2
                color: root.clSurfaceContainer
                border.color: (root.lockoutActive || root.graceLocked || root.isError || rejectAnim.running) ? root.clError : "transparent"
                border.width: (root.lockoutActive || root.graceLocked || root.isError || rejectAnim.running) ? Math.max(1, Math.round(1.5 * root.centerScale)) : 0
                Behavior on border.color { ColorAnimation { duration: 250 } }

                Text {
                    id: fprintGlyph
                    anchors.centerIn: parent
                    text: root.fprintDisabledDueToTries ? "fingerprint_off" : "fingerprint"
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.round(44 * root.centerScale)
                    color: (root.graceLocked || root.lockoutActive || root.isError || rejectAnim.running) ? root.clError : (root.fprintDisabledDueToTries ? root.clError : root.clPrimary)
                    Behavior on color { ColorAnimation { duration: 250 } }
                }

                Rectangle {
                    id: readPulse
                    anchors.centerIn: parent
                    width: parent.width - Math.max(4, Math.round(6 * root.centerScale))
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: root.clPrimary
                    border.width: Math.max(1, Math.round(1.5 * root.centerScale))
                    visible: root.hasFingerprint && !root.passwordMode
                    opacity: 0
                    SequentialAnimation on opacity {
                        running: readPulse.visible
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.0; to: 0.55; duration: 750; easing.type: Easing.OutQuad }
                        NumberAnimation { from: 0.55; to: 0.0; duration: 750; easing.type: Easing.InQuad }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.passwordMode
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.enterPasswordMode()
                }
            }
        }

        // Success: a check mark in the same round button, popped in on every unlock.
        Item {
            id: successView
            anchors.fill: parent
            opacity: root.successMode ? 1 : 0
            scale: 0.8
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            SequentialAnimation {
                id: successPop
                NumberAnimation { target: successView; property: "scale"; from: 0.7; to: 1.08; duration: 180; easing.type: Easing.OutBack }
                NumberAnimation { target: successView; property: "scale"; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width, Math.min(parent.height, root.bigHeight))
                height: width
                radius: width / 2
                color: Qt.tint(root.clSurfaceContainerHigh, Qt.rgba(root.clPrimary.r, root.clPrimary.g, root.clPrimary.b, 0.55))
                border.color: root.clPrimary
                border.width: Math.max(1, Math.round(1.5 * root.centerScale))

                Text {
                    anchors.centerIn: parent
                    text: "check"
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.round(46 * root.centerScale)
                    color: root.clPrimaryFg
                }
            }
        }

        RowLayout {
            id: passwordRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: root.pillWidth > 0 ? root.pillWidth : root.centerWidth
            height: root.rowHeight
            opacity: root.morph * (root.successMode ? 0 : 1)
            visible: opacity > 0.01
            enabled: root.passwordMode
            scale: 0.94 + 0.06 * root.morph
            spacing: Math.max(4, Math.round(6 * root.centerScale))

            Item {
                id: iconWrapper
                Layout.preferredWidth: Math.max(32, Math.round(38 * root.centerScale))
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignVCenter

                SegmentShape {
                    anchors.fill: parent
                    fillColor: root.segmentColor
                    lineColor: root.segmentError ? root.clError : "transparent"
                    lineWidth: root.segmentError ? Math.max(1, Math.round(1.5 * root.centerScale)) : 0
                    radiusTopLeft: height / 2
                    radiusBottomLeft: height / 2
                    radiusTopRight: root.innerRadius
                    radiusBottomRight: root.innerRadius
                    Behavior on fillColor { ColorAnimation { duration: 200 } }
                }

                Text {
                    anchors.centerIn: parent
                    text: root.showPassword ? "visibility_off" : "visibility"
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.max(12, Math.round(16 * root.centerScale))
                    color: (root.graceLocked || root.lockoutActive || root.isError || rejectAnim.running) ? root.clError : (root.fprintDisabledDueToTries ? root.clError : root.clSurfaceVariantFg)
                    visible: !root.isAuthenticating
                    Behavior on color { ColorAnimation { duration: 250 } }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: root.canReveal ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (!root.canReveal)
                            return;
                        root.showPassword = !root.showPassword;
                        root.activateInput();
                    }
                }

                Item {
                    id: spinner
                    anchors.centerIn: parent
                    width: 18 * root.centerScale; height: width
                    visible: root.isAuthenticating
                    Rectangle {
                        width: parent.width * 0.3; height: width; radius: width / 2
                        color: root.clPrimary
                        x: parent.width / 2 - width / 2; y: 0
                    }
                    RotationAnimation on rotation {
                        from: 0; to: 360; duration: 1200
                        loops: Animation.Infinite; running: spinner.visible
                    }
                }
            }

            Item {
                id: inputContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                SegmentShape {
                    anchors.fill: parent
                    fillColor: root.segmentColor
                    lineColor: root.segmentError ? root.clError : "transparent"
                    lineWidth: root.segmentError ? Math.max(1, Math.round(1.5 * root.centerScale)) : 0
                    radiusTopLeft: root.innerRadius
                    radiusBottomLeft: root.innerRadius
                    radiusTopRight: root.innerRadius
                    radiusBottomRight: root.innerRadius
                    Behavior on fillColor { ColorAnimation { duration: 200 } }
                }

                Text {
                    id: placeholder
                    objectName: "placeholder"
                    anchors.centerIn: parent
                    text: placeholderMetrics.text
                    font: placeholderMetrics.font
                    color: (root.lockoutActive && !root.isAuthenticating && !root.graceLocked) ? root.clError : (root.isAuthenticating ? root.clSecondary : root.clSurfaceVariantFg)
                    opacity: (root.pamTimeout || root.lockoutActive) ? 1 : ((root.editing || passwordBox.text.length > 0) ? 0 : 1)
                    scale: (root.editing || passwordBox.text.length > 0) ? 0.92 : 1
                    Behavior on color { ColorAnimation { duration: 250 } }
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }

                ListModel {
                    id: charModel
                }

                ListView {
                    id: charList
                    anchors.centerIn: parent
                    orientation: Qt.Horizontal
                    spacing: 4 * root.centerScale
                    height: 14 * root.centerScale
                    width: Math.min(parent.width, (count * height) + Math.max(0, count - 1) * spacing)
                    model: charModel
                    interactive: false
                    visible: !root.showPassword

                    delegate: Item {
                        id: ch
                        required property int index
                        required property int shapeVal
                        property real nonAnimWidthScale: 1.0
                        width: charList.height * nonAnimWidthScale
                        height: charList.height

                        ListView.onRemove: {
                            initAnim.stop();
                            removeAnim.start();
                        }

                        MaterialShape {
                            id: charShape
                            anchors.centerIn: parent
                            implicitSize: charList.height * 1.4
                            shape: shapeVal
                            color: root.clSurfaceFg

                            SequentialAnimation {
                                id: initAnim
                                running: true
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: charShape; property: "scale"; from: 0; to: 1; duration: 180; easing.type: Easing.OutBack }
                                    NumberAnimation { target: ch; property: "nonAnimWidthScale"; from: 1.0; to: 1.3; duration: 150 }
                                }
                                PauseAnimation { duration: 180 }
                                PropertyAction { target: charShape; property: "shape"; value: MaterialShape.Circle }
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "scale"; to: 2 / 3; duration: 180; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: ch; property: "nonAnimWidthScale"; to: 1.0; duration: 150 }
                                }
                            }

                            SequentialAnimation {
                                id: removeAnim
                                PropertyAction { target: ch; property: "ListView.delayRemove"; value: true }
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "opacity"; to: 0; duration: 120 }
                                    NumberAnimation { target: charShape; property: "scale"; to: 0.5; duration: 120 }
                                }
                                PropertyAction { target: ch; property: "ListView.delayRemove"; value: false }
                            }
                        }
                    }
                }

                TextInput {
                    id: passwordBox
                    anchors.fill: parent
                    color: root.showPassword ? root.clSurfaceFg : "transparent"
                    selectionColor: Qt.alpha(root.clPrimary, 0.4)
                    selectedTextColor: root.clSurfaceFg
                    cursorVisible: root.showPassword && passwordBox.text.length > 0
                    echoMode: root.showPassword ? TextInput.Normal : TextInput.NoEcho
                    selectByMouse: true
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: LockScreenConfig.fontBody
                    font.pixelSize: Math.max(11, Math.round(14 * root.centerScale))
                    focus: true
                    enabled: !root.pamTimeout
                    text: PasswordSync.password

                    onTextChanged: {
                        if (text.length === 0) root.showPassword = false;
                        if (text.length > 0) root.editing = true;
                        var targetLen = text.length;
                        while (charModel.count < targetLen) {
                            var idx = charModel.count;
                            charModel.append({ shapeVal: root.shapeQueue[idx % root.shapeQueue.length] });
                        }
                        while (charModel.count > targetLen) {
                            charModel.remove(charModel.count - 1);
                        }
                    }

                    onTextEdited: {
                        if (root.isError) {
                            root.isError = false;
                            errorResetTimer.stop();
                        }
                    }

                    onAccepted: if (!root.pamTimeout) root.loginRequested(passwordBox.text)
                }

                Rectangle {
                    id: caret
                    objectName: "caret"

                    anchors.verticalCenter: parent.verticalCenter
                    x: charList.count > 0
                        ? (parent.width + charList.width) / 2 + Math.max(2, Math.round(4 * root.centerScale))
                        : (parent.width - width) / 2
                    width: Math.max(1.5, Math.round(2 * root.centerScale))
                    height: Math.max(16, Math.round(20 * root.centerScale))
                    radius: width / 2
                    color: root.clSurfaceFg
                    visible: root.editing && passwordBox.activeFocus && !root.showPassword && !root.pamTimeout && !root.lockoutActive
                    opacity: blinkTimer.blinkOn ? 1 : 0
                }

                Timer {
                    id: blinkTimer

                    interval: 520
                    repeat: true
                    running: caret.visible
                    property bool blinkOn: true
                    onRunningChanged: if (running) blinkOn = true
                    onTriggered: blinkOn = !blinkOn
                }

                MouseArea {
                    id: inputClickArea
                    anchors.fill: parent
                    visible: !root.showPassword
                    hoverEnabled: true
                    cursorShape: Qt.IBeamCursor
                    onClicked: root.activateInput()
                }

                Binding { target: PasswordSync; property: "password"; value: passwordBox.text }
            }

            Item {
                id: layoutBadge
                Layout.preferredWidth: Math.max(32, Math.round(38 * root.centerScale))
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignVCenter

                // Follows the keyboard group and Caps Lock, like the Windows sign-in screen
                // does with its layout hint. Clicking switches to the next layout.
                KeyboardIndicator.KeyState {
                    id: capsState
                    key: Qt.Key_CapsLock
                }

                SegmentShape {
                    anchors.fill: parent
                    fillColor: capsState.locked
                        ? Qt.tint(root.clSurfaceContainerHigh, Qt.rgba(root.clError.r, root.clError.g, root.clError.b, 0.55))
                        : root.segmentColor
                    lineColor: (capsState.locked || root.segmentError) ? root.clError : "transparent"
                    lineWidth: (capsState.locked || root.segmentError) ? Math.max(1, Math.round(1.5 * root.centerScale)) : 0
                    radiusTopLeft: root.innerRadius
                    radiusBottomLeft: root.innerRadius
                    radiusTopRight: height / 2
                    radiusBottomRight: height / 2
                    Behavior on fillColor { ColorAnimation { duration: 200 } }
                }

                Text {
                    id: layoutText
                    anchors.centerIn: parent
                    text: root.layoutCode.length > 0 ? root.layoutCode : "--"
                    color: capsState.locked ? root.clError : (root.showPassword ? root.clPrimary : root.clSurfaceVariantFg)
                    font {
                        family: LockScreenConfig.fontMetrics
                        pixelSize: Math.max(8, Math.round(11 * root.centerScale))
                        weight: Font.DemiBold
                        capitalization: Font.AllUppercase
                    }
                    Behavior on color { ColorAnimation { duration: 200 } }
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: Math.max(2, Math.round(3 * root.centerScale))
                    anchors.verticalCenter: parent.verticalCenter
                    visible: capsState.locked
                    text: "keyboard_capslock"
                    color: root.clError
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.max(7, Math.round(9 * root.centerScale))
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextLayout()
                }
            }
        }
    }
}
