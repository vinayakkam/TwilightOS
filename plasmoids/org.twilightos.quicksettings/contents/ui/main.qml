/*
    TwilightOS Quick Settings.
    Top bar: network, volume and battery icons in one button. Click: a panel with
    toggle tiles, volume / brightness sliders, battery, Settings and power.
    State comes from twilightos-settings-helper (one process per refresh).

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import "file:///usr/share/twilightos/common"

PlasmoidItem {
    id: root

    readonly property color accent: Kirigami.Theme.focusColor
    // text on the accent colour: dark on pale accents (light mode, yellow, mint)
    readonly property color accentText: {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(accent.r) + 0.7152 * f(accent.g) + 0.0722 * f(accent.b) > 0.18 ? "#10131f" : "#ffffff";
    }
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)
    readonly property string helper: "/usr/local/bin/twilightos-settings-helper"

    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: i18n("Quick Settings")
    toolTipSubText: (st.conn ? st.conn : i18n("Not connected")) + " · " + i18n("Volume %1%", st.vol || 0)
                    + (st.battery ? " · " + i18n("Battery %1%", st.battery) : "")

    // ---------------- state ----------------
    property var st: ({})
    function kv(text) {
        const o = {};
        text.split("\n").forEach(l => { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1); });
        return o;
    }
    function set(key, value) { const o = Object.assign({}, st); o[key] = value; st = o; }   // optimistic update

    P5Support.DataSource {
        id: sh
        engine: "executable"
        property int seq: 0
        property var callbacks: ({})
        onNewData: (source, data) => {
            const cb = callbacks[source];
            delete callbacks[source];
            disconnectSource(source);
            if (cb) cb(String(data.stdout || "").trim());
        }
        function run(args, cb) {
            const src = root.helper + " " + args + "  # " + (++seq);
            callbacks[src] = cb || null;
            connectSource(src);
        }
    }
    function refresh() { sh.run("qs-status", t => root.st = root.kv(t)); }
    function act(args) { sh.run(args, () => refreshLater.restart()); }
    function open(cmd) { sh.run("open " + cmd); root.expanded = false; }
    Timer { id: refreshLater; interval: 700; onTriggered: root.refresh() }
    onExpandedChanged: {
        if (root.expanded) refresh();
        else if (wifi.busyId === "") { page = "main"; wifi.close(); }
    }

    // "main" or "wifi" (networks and their password box, right in this panel)
    property string page: "main"
    WifiControl {
        id: wifi
        scanning: root.expanded && root.page === "wifi" && root.st.wifi === "enabled"
        onChanged: root.refresh()
        onEnterprise: root.open("kcmshell6 kcm_networkmanagement")
    }
    // Win+A opens Quick Settings, like Windows (only if the user has not chosen another)
    Component.onCompleted: if (Plasmoid.globalShortcut.toString() === "") Plasmoid.globalShortcut = "Meta+A"
    // Win+N opens the notifications bell next to it; the bell is KDE's own widget and
    // layout scripts cannot give it a shortcut
    Timer {
        interval: 3000; running: true
        onTriggered: {
            const bell = Array.from(Plasmoid.containment.applets).find(a => a.pluginName === "org.kde.plasma.notifications");
            if (bell && bell.globalShortcut.toString() === "") bell.globalShortcut = "Meta+N";
        }
    }
    Timer {
        interval: root.expanded ? 3000 : 120000  // the status script spawns several tools; rare when closed (opening refreshes at once)
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // volume keys, network and charger changes show at once
    Loader { id: watch; source: "Watch.qml" }
    Connections {
        target: watch.item
        ignoreUnknownSignals: true
        function onVolume(percent, muted) {
            if (root.pendingVol >= 0) return;       // our own slider is moving
            const o = Object.assign({}, root.st);
            o.vol = percent; o.muted = muted ? "yes" : "no";
            root.st = o;
        }
        function onOther() { refreshLater.restart(); }
    }
    function stepVolume(d) {
        const v = Math.max(0, Math.min(100, (+st.vol || 0) + d));
        set("vol", v);
        sh_volume(v);
    }

    // ---------------- icons from state ----------------
    readonly property string netIcon: {
        if (st.type === "ethernet") return "network-wired-activated";
        if (st.type === "wifi") {
            const s = +st.signal || 0;
            return s > 75 ? "network-wireless-signal-excellent" : s > 50 ? "network-wireless-signal-good"
                 : s > 25 ? "network-wireless-signal-ok" : "network-wireless-signal-low";
        }
        if (st.wifi === "disabled") return "network-wireless-disconnected";
        return "network-offline";
    }
    readonly property string volIcon: {
        const v = +st.vol || 0;
        if (st.muted === "yes" || v === 0) return "audio-volume-muted";
        return v > 66 ? "audio-volume-high" : v > 33 ? "audio-volume-medium" : "audio-volume-low";
    }
    readonly property string batIcon: {
        if (st.battery === undefined) return "";
        const lvl = Math.max(0, Math.min(100, Math.round((+st.battery) / 10) * 10));
        const name = "battery-" + String(lvl).padStart(3, "0");
        return st.charging === "Charging" ? name + "-charging" : name;
    }

    // ---------------- top bar button ----------------
    compactRepresentation: MouseArea {
        id: compact
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: (m) => {
            if (m.button === Qt.MiddleButton) { root.set("muted", root.st.muted === "yes" ? "no" : "yes"); root.act("mute-toggle"); }
            else root.expanded = !root.expanded;
        }
        // scroll over the icons to change the volume, middle-click to mute
        property int wheelSum: 0
        onWheel: (w) => {
            wheelSum += w.angleDelta.y;
            const steps = Math.trunc(wheelSum / 120);
            if (steps !== 0) { wheelSum -= steps * 120; root.stepVolume(steps * 5); }
        }
        Layout.minimumWidth: icons.implicitWidth + 18
        Layout.preferredWidth: icons.implicitWidth + 18
        Layout.fillHeight: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 6
            color: compact.containsMouse || root.expanded ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        RowLayout {
            id: icons
            anchors.centerIn: parent
            spacing: 10
            Kirigami.Icon { source: root.netIcon; isMask: true; color: root.textColor; implicitWidth: 18; implicitHeight: 18; Layout.alignment: Qt.AlignVCenter }
            Kirigami.Icon { source: root.volIcon; isMask: true; color: root.textColor; implicitWidth: 18; implicitHeight: 18; Layout.alignment: Qt.AlignVCenter }
            Kirigami.Icon { visible: root.batIcon !== ""; source: root.batIcon; isMask: true; color: root.textColor; implicitWidth: 18; implicitHeight: 18; Layout.alignment: Qt.AlignVCenter }
        }
    }

    // ---------------- components ----------------
    component Tile: Rectangle {
        id: tile
        property string iconName
        property string label
        property string sub
        property bool on: false
        property string moreCmd: ""
        signal toggled(bool value)
        function more() { if (moreCmd === "page:wifi") root.page = "wifi"; else root.open(moreCmd); }
        activeFocusOnTab: true
        Keys.onSpacePressed: toggled(!on)
        Keys.onReturnPressed: toggled(!on)
        Keys.onRightPressed: if (moreCmd !== "") more()
        Layout.fillWidth: true
        Layout.preferredHeight: 62
        radius: 14
        color: tile.on ? root.accent : (tileArea.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.11) : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.065))
        border.color: tile.activeFocus ? root.textColor : tile.on ? "transparent" : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
        Behavior on color { ColorAnimation { duration: 160 } }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            anchors.rightMargin: tile.moreCmd !== "" ? 30 : 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.toggled(!tile.on)
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 8
            spacing: 10
            Kirigami.Icon {
                source: tile.iconName
                isMask: true
                color: tile.on ? root.accentText : root.textColor
                // Plasma paints symbolic icons in the theme's text colour, whatever "color" says
                Kirigami.Theme.inherit: false
                Kirigami.Theme.textColor: color
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Text { text: tile.label; color: tile.on ? root.accentText : root.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { text: tile.sub; textFormat: Text.PlainText; visible: text !== ""; color: tile.on ? Qt.rgba(root.accentText.r, root.accentText.g, root.accentText.b, 0.85) : root.subtext; font.family: "Inter"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
            }
            Rectangle {
                visible: tile.moreCmd !== ""
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 11
                color: moreArea.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.18) : "transparent"
                Kirigami.Icon { anchors.centerIn: parent; source: "go-next"; isMask: true; color: tile.on ? root.accentText : root.subtext; Kirigami.Theme.inherit: false; Kirigami.Theme.textColor: color; width: 14; height: 14 }
                MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; onClicked: tile.more() }
            }
        }
    }

    component SliderRow: RowLayout {
        id: sr
        property string iconName
        property real value: 0
        signal iconClicked()
        signal moved(real v)
        // dragging breaks the slider's binding; follow refreshes again when not dragging
        onValueChanged: if (!slider.pressed) slider.value = sr.value
        spacing: 10
        Layout.fillWidth: true
        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            radius: 17
            color: srIcon.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12) : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
            Kirigami.Icon { anchors.centerIn: parent; source: sr.iconName; isMask: true; color: root.textColor; width: 18; height: 18 }
            MouseArea { id: srIcon; anchors.fill: parent; hoverEnabled: true; onClicked: sr.iconClicked() }
        }
        QQC2.Slider {
            id: slider
            Layout.fillWidth: true
            from: 0; to: 100; stepSize: 1
            value: sr.value
            onMoved: sr.moved(value)
            implicitHeight: 24
            background: Rectangle {
                x: slider.leftPadding
                y: slider.topPadding + (slider.availableHeight - height) / 2
                width: slider.availableWidth; height: 4; radius: 2
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.2)
                Rectangle { width: slider.visualPosition * parent.width; height: 4; radius: 2; color: root.accent }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: slider.topPadding + (slider.availableHeight - height) / 2
                width: 16; height: 16; radius: 8
                color: root.accent
                border.width: slider.activeFocus ? 2 : 0
                border.color: root.textColor
            }
        }
        Text { text: Math.round(slider.value) + "%"; color: root.subtext; font.family: "Inter"; font.pixelSize: 12; font.features: { "tnum": 1 }; Layout.preferredWidth: 36; horizontalAlignment: Text.AlignRight }
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool primary: false
        property bool usable: true
        signal clicked()
        implicitWidth: pillText.implicitWidth + 24
        implicitHeight: 32
        radius: 8
        opacity: usable ? 1 : 0.45
        activeFocusOnTab: visible && usable
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        color: primary ? root.accent : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, pillArea.containsMouse ? 0.16 : 0.09)
        border.color: activeFocus ? root.textColor : "transparent"
        Text { id: pillText; anchors.centerIn: parent; text: pill.text; color: pill.primary ? root.accentText : root.textColor; font.family: "Inter"; font.pixelSize: 12; font.weight: Font.DemiBold }
        MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; enabled: pill.usable; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
    }

    // the Wi-Fi page: back, on/off, networks; a click asks for the password in place
    component WifiPage: ColumnLayout {
        id: wp
        spacing: 8
        onVisibleChanged: if (visible) { nets.forceActiveFocus(); fade.restart(); }
        NumberAnimation on opacity { id: fade; running: false; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                activeFocusOnTab: true
                Keys.onReturnPressed: root.page = "main"
                border.color: activeFocus ? root.textColor : "transparent"
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, backArea.containsMouse ? 0.14 : 0.06)
                Kirigami.Icon { anchors.centerIn: parent; source: "go-previous"; isMask: true; color: root.textColor; width: 16; height: 16 }
                MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.page = "main" }
            }
            Text { text: i18n("Wi-Fi"); color: root.textColor; font.family: "Inter"; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Pill {
                text: root.st.wifi === "enabled" ? i18n("Turn off") : i18n("Turn on")
                onClicked: { const on = root.st.wifi !== "enabled"; root.set("wifi", on ? "enabled" : "disabled"); root.act("wifi-set " + (on ? "on" : "off")); }
            }
        }
        Text {
            visible: root.st.wifi !== "enabled" || wifi.networks.count === 0
            text: root.st.wifi !== "enabled" ? i18n("Wi-Fi is off.") : wifi.hasDevice ? i18n("Looking for networks…") : i18n("No Wi-Fi adapter found.")
            color: root.subtext
            font.family: "Inter"; font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            Layout.topMargin: 24
            Layout.bottomMargin: 24
        }
        ListView {
            id: nets
            visible: root.st.wifi === "enabled" && count > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 340)
            Layout.minimumHeight: Math.min(contentHeight, 340)
            // arrow keys work as soon as the page opens, and Tab comes back to the list
            activeFocusOnTab: true
            readonly property bool ready: visible && wp.visible && root.page === "wifi"
            onReadyChanged: if (ready) takeFocus.restart()
            // after the tile that had the focus is gone; hiding it clears the focus once more
            Timer { id: takeFocus; interval: 60; onTriggered: if (nets.ready && wifi.openId === "") { nets.currentIndex = Math.max(0, nets.currentIndex); nets.forceActiveFocus(Qt.TabFocusReason); } }
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            model: wifi.networks
            QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: nets.contentHeight > nets.height ? QQC2.ScrollBar.AlwaysOn : QQC2.ScrollBar.AlwaysOff }
            delegate: Rectangle {
                id: wr
                required property int index
                required property string netId
                required property string ssid
                required property int level
                required property bool secure
                required property bool known
                required property bool current
                readonly property bool open: wifi.openId === netId
                readonly property bool busy: wifi.busyId === netId
                readonly property bool asking: open && wifi.asking
                function click() { nets.currentIndex = index; wifi.click(netId, secure, known, current); }
                function submit() { if (pw.text.length >= 5) wifi.connectTo(netId, pw.text); }
                function focusField() { if (asking) { pw.forceActiveFocus(); nets.positionViewAtIndex(index, ListView.Contain); } }
                onAskingChanged: { if (asking) Qt.callLater(focusField); else { pw.text = ""; eye.shown = false; } }
                onBusyChanged: if (!busy && asking) { Qt.callLater(focusField); pw.selectAll(); }
                Keys.onReturnPressed: click()
                Keys.onSpacePressed: click()
                width: nets.width - (nets.contentHeight > nets.height ? 12 : 0)
                height: col.implicitHeight
                radius: 10
                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, rowArea.containsMouse || open ? 0.1 : 0.05)
                border.color: open || (ListView.isCurrentItem && nets.activeFocus) ? root.accent : "transparent"
                ColumnLayout {
                    id: col
                    width: parent.width
                    spacing: 0
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wr.click() }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12
                            Kirigami.Icon {
                                source: wr.level > 75 ? "network-wireless-signal-excellent" : wr.level > 50 ? "network-wireless-signal-good" : wr.level > 25 ? "network-wireless-signal-ok" : "network-wireless-signal-low"
                                isMask: true
                                color: wr.current ? root.accent : root.textColor
                                Layout.preferredWidth: 20; Layout.preferredHeight: 20
                            }
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                Text { text: wr.ssid; textFormat: Text.PlainText; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: wr.busy ? i18n("Connecting…") : wr.current ? i18n("Connected") : (wr.known ? i18n("Saved") + " · " : "") + (wr.secure ? i18n("Secured") : i18n("Open")); color: root.subtext; font.family: "Inter"; font.pixelSize: 11 }
                            }
                            Spinner { visible: wr.busy; color: root.accent; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                        }
                    }
                    RowLayout {
                        visible: wr.asking
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.bottomMargin: 10
                        spacing: 8
                        QQC2.TextField {
                            id: pw
                            Layout.fillWidth: true
                            enabled: !wr.busy
                            font.family: "Inter"
                            leftPadding: 10
                            rightPadding: 34
                            color: root.textColor
                            placeholderText: i18n("Password")
                            placeholderTextColor: root.subtext
                            selectionColor: root.accent
                            selectedTextColor: root.accentText
                            echoMode: eye.shown ? TextInput.Normal : TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                            maximumLength: 64
                            onTextEdited: wifi.error = ""
                            // keep keys here: Return and Space would otherwise also reach the row
                            Keys.onReturnPressed: wr.submit()
                            Keys.onEnterPressed: wr.submit()
                            Keys.onEscapePressed: { wifi.close(); nets.forceActiveFocus(); }
                            background: Rectangle {
                                implicitHeight: 32
                                radius: 8
                                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07)
                                border.color: pw.activeFocus ? root.accent : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.25)
                                border.width: pw.activeFocus ? 2 : 1
                            }
                            MouseArea {
                                id: eye
                                property bool shown: false
                                anchors.right: parent.right
                                width: 32; height: parent.height
                                cursorShape: Qt.PointingHandCursor
                                onClicked: shown = !shown
                                Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: eye.shown ? "password-show-off" : "password-show-on"; isMask: true; color: root.subtext }
                            }
                        }
                        Pill { text: i18n("Connect"); primary: true; usable: pw.text.length >= 5 && !wr.busy; onClicked: wr.submit() }
                    }
                    Text {
                        visible: wr.open && !wr.busy && wifi.error !== ""
                        text: wifi.error
                        color: Kirigami.Theme.negativeTextColor
                        font.family: "Inter"; font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.bottomMargin: 10
                    }
                    RowLayout {
                        visible: wr.open && !wr.busy && !wr.asking && (wr.current || wr.known)
                        Layout.leftMargin: 12
                        Layout.bottomMargin: 10
                        spacing: 8
                        Pill { visible: wr.current; text: i18n("Disconnect"); onClicked: wifi.disconnect() }
                        Pill { visible: !wr.current; primary: true; text: i18n("Connect"); onClicked: wifi.connectTo(wr.netId, "") }
                        Pill { visible: wr.known; text: i18n("Forget"); onClicked: wifi.forget(wr.netId) }
                    }
                }
            }
        }
        // keeps the panel from jumping in height while the list fills
        Item { Layout.preferredHeight: Math.max(0, 150 - (nets.visible ? nets.height : 75)) }
        Pill { Layout.alignment: Qt.AlignRight; text: i18n("Network settings"); onClicked: root.open("twilightos-settings network") }
    }

    // ---------------- panel ----------------
    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22 + 20
        Layout.minimumWidth: Layout.preferredWidth
        Layout.preferredHeight: panelCol.implicitHeight + 20
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight
        // no blur by default (memory), so keep what is behind the box from showing through the text
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 5
            color: Kirigami.Theme.backgroundColor
            opacity: 0.97
        }
        ColumnLayout {
        id: panelCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 12

        WifiPage {
            visible: root.page === "wifi"
            Layout.fillWidth: true
        }

        GridLayout {
            visible: root.page === "main"
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 8
            columnSpacing: 8

            Tile {
                iconName: root.st.type === "ethernet" ? "network-wired-activated" : root.st.wifi === "enabled" ? "network-wireless" : "network-wireless-disconnected"
                label: root.st.type === "ethernet" ? i18n("Network") : i18n("Wi-Fi")
                sub: root.st.type === "wifi" ? root.st.conn : (root.st.type === "ethernet" ? i18n("Ethernet connected") : (root.st.wifi === "enabled" ? i18n("Not connected") : i18n("Off")))
                on: root.st.wifi === "enabled"
                moreCmd: "page:wifi"
                onToggled: (value) => { root.set("wifi", value ? "enabled" : "disabled"); root.act("wifi-set " + (value ? "on" : "off")); }
            }
            Tile {
                visible: root.st.bt !== "none"
                iconName: root.st.bt === "on" ? "bluetooth-active" : "bluetooth-disabled"
                label: i18n("Bluetooth")
                sub: root.st.bt === "on" ? i18n("On") : i18n("Off")
                on: root.st.bt === "on"
                moreCmd: "twilightos-settings bluetooth"
                onToggled: (value) => { root.set("bt", value ? "on" : "off"); root.act("bt-set " + (value ? "on" : "off")); }
            }
            Tile {
                iconName: "airplane-mode"
                label: i18n("Airplane mode")
                on: root.st.airplane === "on"
                onToggled: (value) => { root.set("airplane", value ? "on" : "off"); root.set("wifi", value ? "disabled" : "enabled"); root.act("airplane-set " + (value ? "on" : "off")); }
            }
            Tile {
                iconName: "weather-clear-night"
                label: i18n("Night light")
                sub: on ? i18n("Warm") : ""
                on: root.st.night === "true"
                moreCmd: "twilightos-settings system"
                onToggled: (value) => { root.set("night", value ? "true" : "false"); root.act("night-set " + (value ? "true" : "false")); }
            }
            Tile {
                iconName: root.st.dnd === "on" ? "notifications-disabled" : "notifications"
                label: i18n("Do not disturb")
                sub: on ? i18n("Notifications silenced") : ""
                on: root.st.dnd === "on"
                onToggled: (value) => { root.set("dnd", value ? "on" : "off"); root.act("dnd-set " + (value ? "on" : "off")); }
            }
            Tile {
                iconName: "contrast"
                label: i18n("Dark mode")
                on: !/Light$/.test(root.st.scheme || "")
                moreCmd: "twilightos-settings personalisation"
                onToggled: (value) => { root.set("scheme", /^Neutral/.test(root.st.scheme || "") ? (value ? "NeutralDark" : "NeutralLight") : (value ? "Twilight" : "TwilightLight")); root.act("dark-set " + (value ? "on" : "off")); }
            }
            Tile {
                iconName: "brightness-high"
                label: i18n("Keep awake")
                sub: on ? i18n("Screen and PC stay on") : ""
                on: root.st.awake === "on"
                Layout.columnSpan: root.st.bt !== "none" ? 2 : 1
                onToggled: (value) => { root.set("awake", value ? "on" : "off"); root.act("awake-set " + (value ? "on" : "off")); }
            }
        }

        SliderRow {
            visible: root.page === "main"
            Layout.topMargin: 4
            iconName: root.volIcon
            value: +root.st.vol || 0
            onIconClicked: { root.set("muted", root.st.muted === "yes" ? "no" : "yes"); root.act("mute-toggle"); }
            onMoved: (v) => { root.set("vol", Math.round(v)); root.sh_volume(Math.round(v)); }
        }
        SliderRow {
            visible: root.page === "main" && root.st.bright !== undefined
            iconName: "brightness-high"
            value: +root.st.bright || 0
            onMoved: (v) => { root.set("bright", Math.round(v)); root.sh_bright(Math.round(v)); }
        }

        Rectangle { visible: root.page === "main"; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08) }

        RowLayout {
            visible: root.page === "main"
            Layout.fillWidth: true
            spacing: 6
            Kirigami.Icon { visible: root.batIcon !== ""; source: root.batIcon; isMask: true; color: root.textColor; Layout.preferredWidth: 20; Layout.preferredHeight: 20 }
            Text {
                visible: root.batIcon !== ""
                text: (root.st.battery || "") + "%" + (root.st.charging === "Charging" ? " · " + i18n("charging") : "")
                color: root.subtext
                font.family: "Inter"
                font.pixelSize: 12
            }
            Item { Layout.fillWidth: true }
            Repeater {
                model: [
                    { icon: "camera-photo", tip: i18n("Screenshot (Win+Shift+S)"), cmd: "sh -c 'sleep 0.4; exec spectacle -r'" },
                    { icon: "system-lock-screen", tip: i18n("Lock (Win+L)"), cmd: "loginctl lock-session" },
                    { icon: "configure", tip: i18n("All settings"), cmd: "twilightos-settings" },
                    { icon: "system-shutdown", tip: i18n("Power"), cmd: "dbus-send --session --type=method_call --dest=org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt.promptAll" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: fArea.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12) : "transparent"
                    Kirigami.Icon { anchors.centerIn: parent; source: modelData.icon; isMask: true; color: root.textColor; width: 18; height: 18 }
                    MouseArea { id: fArea; anchors.fill: parent; hoverEnabled: true; onClicked: root.open(modelData.cmd) }
                    QQC2.ToolTip.visible: fArea.containsMouse
                    QQC2.ToolTip.text: modelData.tip
                }
            }
        }
        }
    }

    // Slider drags fire many times a second; send at most every 120 ms.
    property int pendingVol: -1
    property int pendingBright: -1
    function sh_volume(v) { pendingVol = v; volThrottle.start(); }
    function sh_bright(v) { pendingBright = v; brightThrottle.start(); }
    Timer { id: volThrottle; interval: 120; onTriggered: if (root.pendingVol >= 0) { sh.run("vol-set " + root.pendingVol); root.pendingVol = -1; } }
    Timer { id: brightThrottle; interval: 120; onTriggered: if (root.pendingBright >= 0) { sh.run("bright-set " + root.pendingBright); root.pendingBright = -1; } }
}
