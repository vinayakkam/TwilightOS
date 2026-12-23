/*
    TwilightOS login screen (SDDM, Qt 6, Theme API 2.0). 
    Idle: the person's desktop picture with a large clock on the left. Any key or click darkens
    the left side and brings in the account and password field under the clock.
    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: config.base || "#0d1428"

    // What the person signing in has chosen: their desktop picture, accent and clock, written by
    // `twilightos-settings-helper signin-sync`. Empty until their first sign-in.
    readonly property string lookDir: "file:///var/lib/twilightos/signin/"
    readonly property var look: {
        const o = {};
        if (!currentUser) return o;
        try {
            const x = new XMLHttpRequest();
            x.open("GET", lookDir + currentUser.login + ".look", false);
            x.send();
            for (const l of String(x.responseText || "").split("\n")) {
                const i = l.indexOf("=");
                if (i > 0) o[l.slice(0, i)] = l.slice(i + 1);
            }
        } catch (e) {}
        return o;
    }
    readonly property color accent: /^#[0-9a-f]{6}$/.test(look.accent || "") ? look.accent : (config.accent || "#f2683a")
    readonly property color text: "#f6f3ec"
    readonly property color subtext: "#c9cde0"
    // the Neutral Light picture is too pale for light text: what sits right on it is dark then
    readonly property bool pale: look.look === "picture" && look.tone === "pale"
    readonly property color ink: pale ? "#1c2130" : text
    readonly property color subink: pale ? "#4a5163" : subtext
    // dark or white, whichever reads better on the accent colour
    readonly property color accentInk: 0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b > 0.62 ? "#14192b" : "#ffffff"
    readonly property int edge: Math.round(Math.max(40, width * 0.065))
    property string problem: ""
    property bool open: false

    // Caps Lock, worked out from what is typed: SDDM's keyboard.capsLock is always off on Wayland
    property bool capsOn: false
    function noteCaps(e) {
        if (e.key === Qt.Key_CapsLock) { capsOn = !capsOn; return; }
        const t = e.text;
        if (t.length === 1 && t.toLowerCase() !== t.toUpperCase())
            capsOn = (t === t.toUpperCase()) !== !!(e.modifiers & Qt.ShiftModifier);
    }

    function show(first) {
        open = true;
        password.forceActiveFocus();
        if (first) password.text += first;
        idle.restart();
    }
    function hide() {
        if (busy) return;
        open = false;
        password.text = "";
        problem = "";
        keys.forceActiveFocus();
    }
    Timer { id: idle; interval: 30000; onTriggered: if (password.text === "") root.hide(); else restart() }

    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property bool busy: false

    // Pull one user's data out of the model through a hidden delegate.
    Repeater {
        id: users
        model: userModel
        delegate: Item {
            required property int index
            required property string name
            required property string realName
            required property string icon
            readonly property string login: name
            readonly property string display: realName !== "" ? realName : name
            readonly property string face: icon
        }
    }
    readonly property Item currentUser: users.count > 0 ? users.itemAt(Math.min(userIndex, users.count - 1)) : null

    function login() {
        if (!currentUser || busy) return;
        busy = true;
        problem = "";
        sddm.login(currentUser.login, password.text, sessionIndex);
    }

    function pick(i) {
        userIndex = i;
        problem = "";
        password.text = "";
        password.forceActiveFocus();
    }
    readonly property string fallbackFace: "file:///usr/share/pixmaps/twilightos-avatar.png"
    function picture(user) {
        const f = user ? String(user.face || "") : "";
        // no picture, or SDDM's own stock face: use the TwilightOS default
        if (f === "" || f.includes("/sddm/faces/")) return fallbackFace;
        return f.startsWith("file:") ? f : "file://" + f;
    }

    component Face: Item {
        id: fc
        property string source
        Image {
            id: faceImage
            anchors.fill: parent
            source: fc.source
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            visible: false
            onStatusChanged: if (status === Image.Error && String(source) !== root.fallbackFace) source = root.fallbackFace
        }
        Rectangle { id: faceMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect { anchors.fill: parent; source: faceImage; maskEnabled: true; maskSource: faceMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            password.text = "";
            password.forceActiveFocus();
            root.problem = "That password didn't work. Try again.";
            shake.restart();
        }
        function onLoginSucceeded() { root.problem = ""; }
    }

    // ---------- Background ----------
    Image {
        id: wallpaper
        anchors.fill: parent
        // a picture that can't be read falls back to the default one
        property string broken: ""
        readonly property string wanted: root.look.look === "picture" ? root.lookDir + root.currentUser.login + ".picture"
                                       : root.look.look === "logo" ? Qt.resolvedUrl("logo.png") : Qt.resolvedUrl(config.background)
        source: wanted === broken ? Qt.resolvedUrl("background.jpg") : wanted
        onStatusChanged: if (status === Image.Error) broken = wanted
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
    }
    // a quiet left side for the text: light under the clock, darker while signing in
    component Veil: Rectangle {
        property real strength
        anchors.fill: parent
        visible: opacity > 0 && root.look.look !== "logo" && !root.pale      // dark there already
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.00; color: Qt.rgba(0.04, 0.06, 0.13, strength) }
            GradientStop { position: 0.22; color: Qt.rgba(0.04, 0.06, 0.13, strength * 0.84) }
            GradientStop { position: 0.42; color: Qt.rgba(0.04, 0.06, 0.13, strength * 0.38) }
            GradientStop { position: 0.62; color: Qt.rgba(0.04, 0.06, 0.13, strength * 0.07) }
            GradientStop { position: 1.00; color: Qt.rgba(0.04, 0.06, 0.13, 0) }
        }
    }
    Veil { strength: 0.62 }
    Veil { strength: 0.72; opacity: root.open ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 380 } } }

    // any key or click
    Item {
        id: keys
        focus: true
        Keys.onPressed: (e) => {
            root.noteCaps(e);
            // a letter is already the start of the password; Space and Enter only open
            root.show(e.text.length === 1 && e.text > " " && e.text !== "\u007f" ? e.text : "");
            e.accepted = true;
        }
        Component.onCompleted: forceActiveFocus()
    }
    MouseArea { anchors.fill: parent; onClicked: root.open ? password.forceActiveFocus() : root.show("") }

    Item {
        id: stage
        anchors.fill: parent
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

        // ---------- Clock ----------
        Column {
            x: root.edge
            y: Math.round(root.height * 0.1)
            Text {
                id: clockTime
                x: -4
                style: Text.Raised
                styleColor: root.pale ? "transparent" : Qt.rgba(0, 0, 0, 0.25)
                color: root.ink
                font.family: "Inter"
                font.pixelSize: Math.round(root.height * 0.115)
                font.weight: Font.DemiBold
            }
            Text {
                id: clockDate
                color: root.ink
                font.weight: Font.Medium
                style: Text.Raised
                styleColor: root.pale ? "transparent" : Qt.rgba(0, 0, 0, 0.25)
                font.family: "Inter"
                font.pixelSize: Math.round(root.height * 0.022)
            }
            Timer {
                interval: 1000; running: true; repeat: true; triggeredOnStart: true
                onTriggered: {
                    const now = new Date();
                    clockTime.text = Qt.formatTime(now, root.look.clock === "12" ? "h:mm AP" : "HH:mm");
                    clockDate.text = Qt.formatDate(now, "dddd, d MMMM");
                }
            }
        }

        // ---------- Sign in ----------
        ColumnLayout {
            id: card
            property real nudge: 0
            x: root.edge + nudge
            y: Math.round(Math.min(root.height * 0.47, root.height - height - 96)) + (root.open ? 0 : 60)
            width: Math.min(380, root.width - 2 * root.edge)
            opacity: root.open ? 1 : 0
            visible: opacity > 0
            enabled: root.open
            Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 300 } }
            spacing: 0

            SequentialAnimation {
                id: shake
                NumberAnimation { target: card; property: "nudge"; to: -12; duration: 50 }
                NumberAnimation { target: card; property: "nudge"; to: 12; duration: 70 }
                NumberAnimation { target: card; property: "nudge"; to: -6; duration: 60 }
                NumberAnimation { target: card; property: "nudge"; to: 0; duration: 50 }
            }

            Face {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                source: root.picture(root.currentUser)
            }
            Text {
                Layout.topMargin: 18
                Layout.fillWidth: true
                text: root.currentUser ? root.currentUser.display : ""
                color: root.ink
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: 30
                font.weight: Font.DemiBold
            }

            TextField {
                id: password
                Layout.topMargin: 18
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                property bool reveal: false
                echoMode: reveal ? TextInput.Normal : TextInput.Password
                placeholderText: "Password"
                placeholderTextColor: Qt.rgba(1, 1, 1, 0.6)
                color: "#ffffff"
                selectionColor: root.accent
                font.family: "Inter"
                font.pixelSize: 16
                leftPadding: 20
                rightPadding: 96
                verticalAlignment: TextInput.AlignVCenter
                readOnly: root.busy
                background: Rectangle {
                    radius: 26
                    color: Qt.rgba(0.05, 0.08, 0.16, 0.62)
                    border.width: password.activeFocus ? 2 : 1
                    border.color: password.activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.3)
                }
                onTextEdited: root.problem = ""
                onTextChanged: { idle.restart(); if (!text.length) reveal = false; }
                Keys.onPressed: (e) => { root.noteCaps(e); e.accepted = false; }
                Keys.onReturnPressed: root.login()
                Keys.onEnterPressed: root.login()
                Keys.onEscapePressed: if (text !== "") text = ""; else root.hide()

                // show / hide the password
                Item {
                    visible: password.text.length > 0 && !root.busy
                    anchors.right: go.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34
                    Rectangle { anchors.fill: parent; radius: 17; color: Qt.rgba(1, 1, 1, eyeArea.containsMouse ? 0.14 : 0) }
                    Image {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        sourceSize: Qt.size(36, 36)
                        source: Qt.resolvedUrl("icons/" + (password.reveal ? "view-hidden" : "view-visible") + ".svg")
                    }
                    MouseArea {
                        id: eyeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { password.reveal = !password.reveal; password.forceActiveFocus(); }
                    }
                }
                Rectangle {
                    id: go
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40; height: 40; radius: 20
                    color: goArea.pressed ? Qt.darker(root.accent, 1.12) : goArea.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        visible: !root.busy
                        source: Qt.resolvedUrl("icons/go-next.svg")
                        color: root.accentInk
                        isMask: true
                    }
                    Item {   // a turning dot while the password is checked
                        anchors.fill: parent
                        visible: root.busy
                        Rectangle { width: 6; height: 6; radius: 3; color: root.accentInk; x: 17; y: 7 }
                        RotationAnimator on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: root.busy }
                    }
                    MouseArea {
                        id: goArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.login()
                    }
                }
            }

            Text {
                Layout.topMargin: 12
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.preferredHeight: 20
                color: root.problem !== "" ? (root.pale ? "#b3261e" : "#ffb3a1") : root.subink
                font.family: "Inter"
                font.pixelSize: 14
                text: [root.problem, root.capsOn ? "Caps Lock is on" : ""].filter(t => t !== "").join("  •  ")
            }

            // ---------- Other people on this PC ----------
            Flow {
                visible: users.count > 1
                Layout.topMargin: 14
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: users.count > 1 ? users.count : 0
                    delegate: Rectangle {
                        id: person
                        required property int index
                        readonly property Item user: users.itemAt(index)
                        visible: index !== root.userIndex
                        activeFocusOnTab: true
                        width: Math.min(personName.implicitWidth, 150) + 64; height: 44; radius: 22
                        color: Qt.alpha(root.pale ? "#1c2130" : "#ffffff", personArea.containsMouse || activeFocus ? 0.22 : 0.12)
                        Keys.onReturnPressed: root.pick(index)
                        Keys.onSpacePressed: root.pick(index)
                        Face { x: 6; y: 6; width: 32; height: 32; source: root.picture(person.user) }
                        Text {
                            id: personName
                            x: 47
                            width: Math.min(implicitWidth, 150)
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: person.user ? person.user.display : ""
                            color: root.ink
                            font.family: "Inter"
                            font.pixelSize: 14
                        }
                        MouseArea { id: personArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pick(person.index) }
                    }
                }
            }
        }

        // ---------- Bottom left: the logo ----------
        Row {
            id: brand
            x: root.edge
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 42
            spacing: 11
            Image { width: 24; height: 24; sourceSize: Qt.size(48, 48); source: Qt.resolvedUrl(root.pale ? "icons/mark-dark.svg" : "icons/mark.svg") }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "TwilightOS"; color: root.ink; font.family: "Inter"; font.pixelSize: 17; font.weight: Font.DemiBold }
        }

        // ---------- Next to it: which desktop to start, only when there is a choice ----------
        Row {
            anchors.left: brand.right
            anchors.leftMargin: 28
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 35
            spacing: 8
            visible: sessions.count > 1 && root.open
            Repeater {
                id: sessions
                model: sessionModel
                delegate: Rectangle {
                    id: desk
                    required property int index
                    required property string name
                    readonly property bool on: index === root.sessionIndex
                    width: deskName.implicitWidth + 32; height: 38; radius: 19
                    color: Qt.alpha(root.pale ? "#1c2130" : "#ffffff", on ? 0.2 : deskArea.containsMouse ? 0.12 : 0.05)
                    Text { id: deskName; anchors.centerIn: parent; text: desk.name; color: desk.on ? root.ink : root.subink; font.family: "Inter"; font.pixelSize: 13 }
                    MouseArea { id: deskArea; anchors.fill: parent; hoverEnabled: true; onClicked: { root.sessionIndex = desk.index; password.forceActiveFocus(); } }
                }
            }
        }

        // ---------- Bottom right: power ----------
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 32
            spacing: 10
            opacity: root.open ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
            Repeater {
                model: [
                    { icon: "system-suspend",  label: "Sleep",     ok: sddm.canSuspend,  act: () => sddm.suspend() },
                    { icon: "system-reboot",   label: "Restart",   ok: sddm.canReboot,   act: () => sddm.reboot() },
                    { icon: "system-shutdown", label: "Shut down", ok: sddm.canPowerOff, act: () => sddm.powerOff() }
                ]
                delegate: Rectangle {
                    id: power
                    required property var modelData
                    visible: modelData.ok
                    activeFocusOnTab: true
                    width: powerRow.implicitWidth + 32; height: 44; radius: 22
                    color: Qt.rgba(0.05, 0.08, 0.16, powerArea.containsMouse || activeFocus ? 0.88 : 0.6)
                    border.width: activeFocus ? 2 : 1
                    border.color: powerArea.containsMouse || activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.2)
                    Keys.onReturnPressed: modelData.act()
                    Keys.onSpacePressed: modelData.act()
                    Row {
                        id: powerRow
                        anchors.centerIn: parent
                        spacing: 9
                        // bundled: the greeter user has no icon theme to look names up in
                        Image { width: 18; height: 18; sourceSize: Qt.size(36, 36); anchors.verticalCenter: parent.verticalCenter; source: Qt.resolvedUrl("icons/" + power.modelData.icon + ".svg") }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: power.modelData.label; color: root.text; font.family: "Inter"; font.pixelSize: 14 }
                    }
                    MouseArea { id: powerArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: power.modelData.act() }
                }
            }
        }
    }
}
