/*
    TwilightOS Setup: installs TwilightOS from the live session to a disk.
    A step-by-step window (language, disk, account, summary, progress, done) that
    drives /usr/local/bin/twilightos-install (run as root through sudo).

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

QQC2.ApplicationWindow {
    id: app
    width: 1000
    height: 660
    minimumWidth: 860
    minimumHeight: 600
    visible: true
    readonly property bool appIdentity: { Qt.application.domain = "setup.twilightos.org"; Qt.application.name = "TwilightOS Setup"; return true; }
    title: "TwilightOS Setup"
    color: base

    // ---------------- tokens ----------------
    // Colours come from the Qt palette: in apps run by the qml tool, Kirigami.Theme reads the
    // colour scheme once at start and misses later changes; the palette follows them at once.
    SystemPalette { id: pal }
    // text on top of the accent colour: dark on pale accents (light mode, yellow, mint)
    function luminance(c) {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }
    // The palette's highlight is the accent mixed 70:30 with the page colour; undo that, so
    // the apps show exactly the colour picked in Settings (and it stays visible in light mode)
    function unmix(h, bg) {
        const c = (x, y) => Math.max(0, Math.min(1, (x - 0.3 * y) / 0.7));
        return Qt.rgba(c(h.r, bg.r), c(h.g, bg.g), c(h.b, bg.b), 1);
    }
    readonly property color accentText: luminance(accent) > 0.18 ? "#10131f" : "#ffffff"
    readonly property color base: pal.window
    readonly property color textColor: pal.windowText
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)
    readonly property color dim: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.45)
    readonly property color card: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.045)
    readonly property color border: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.09)
    readonly property color accent: unmix(pal.highlight, pal.base)
    readonly property color danger: luminance(base) > 0.4 ? "#b3261e" : "#ff6b81"
    readonly property string backend: "/usr/local/bin/twilightos-install"

    // the launcher passes --rundir=$XDG_RUNTIME_DIR (a private folder for the password hand-off)
    readonly property string runDir: {
        const a = Qt.application.arguments;
        for (let i = 0; i < a.length; i++) if (a[i].startsWith("--rundir=")) return a[i].slice(9);
        return "/tmp";
    }

    // ---------------- choices ----------------
    property int step: 0            // 0 welcome, 1 disk, 2 account, 3 ready, 4 installing, 5 done, 6 failed
    property string lang: "en_US.UTF-8"   // not "locale": the window already has one
    property string keymap: "us"
    property string timezone: "Asia/Kolkata"
    property var timezones: ["Asia/Kolkata"]
    property var disks: []
    property bool disksLoaded: false
    property string disk: ""
    readonly property var diskInfo: disks.find(d => d.path === disk) || null
    readonly property var options: diskInfo ? (diskInfo.alongside || []) : []
    // "erase", or the number of an entry in options (install next to what's there); "" = not chosen yet
    property string plan: ""
    readonly property var option: plan !== "" && plan !== "erase" ? options[+plan] || null : null
    property int giveGb: 60         // space taken from the other system when shrinking
    readonly property int maxGb: option && option.mode === "shrink" ? Math.floor(option.max / 1073741824) : 0
    readonly property string others: diskInfo ? (diskInfo.systems || []).join(", ") : ""
    onDiskChanged: choosePlan()
    function choosePlan() {
        // an empty disk has only one sensible choice; otherwise never preselect erasing
        const d = disks.find(x => x.path === disk);     // diskInfo may not have caught up yet
        plan = !d ? "" : (d.alongside || []).length > 0 ? "0" : (d.systems || []).length === 0 ? "erase" : "";
    }
    onMaxGbChanged: if (maxGb > 0) giveGb = Math.max(20, Math.round(maxGb / 2))
    property int percent: 0
    property string status: ""

    readonly property var steps: ["Language and region", "Where to install", "Your account", "Ready to install", "Installing"]
    readonly property var locales: [
        ["en_US.UTF-8", "English (United States)"], ["en_GB.UTF-8", "English (United Kingdom)"],
        ["en_IN.UTF-8", "English (India)"], ["hi_IN.UTF-8", "हिन्दी (भारत)"],
        ["de_DE.UTF-8", "Deutsch"], ["fr_FR.UTF-8", "Français"], ["es_ES.UTF-8", "Español"],
        ["pt_BR.UTF-8", "Português (Brasil)"], ["it_IT.UTF-8", "Italiano"], ["ja_JP.UTF-8", "日本語"]]
    readonly property var keymaps: [
        ["us", "US"], ["gb", "United Kingdom"], ["in:eng", "English (India)"], ["de", "German"], ["fr", "French"],
        ["es", "Spanish"], ["it", "Italian"], ["br", "Portuguese (Brazil)"], ["jp", "Japanese"]]

    // ---------------- shell runner ----------------
    P5Support.DataSource {
        id: sh
        engine: "executable"
        property int seq: 0
        property var callbacks: ({})
        onNewData: (source, data) => {
            const cb = callbacks[source];
            delete callbacks[source];
            disconnectSource(source);
            if (cb) cb(String(data.stdout || "").trim(), data["exit code"]);
        }
        function run(cmd, cb) {
            const src = cmd + "  # " + (++seq);
            callbacks[src] = cb || null;
            connectSource(src);
        }
    }
    function q(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }

    Component.onCompleted: {
        sh.run("timedatectl list-timezones", out => { if (out) app.timezones = out.split("\n"); });
        sh.run("cat /etc/vconsole.conf 2>/dev/null; readlink /etc/localtime", out => {
            const m = out.match(/zoneinfo\/(.+)$/m);
            if (m) app.timezone = m[1];
        });
        sh.run("findmnt -no SOURCE /run/archiso/bootmnt", out => app.fromDisc = /^\/dev\/sr/.test(out));
        loadDisks();
    }
    property bool fromDisc: false
    function loadDisks() {
        disksLoaded = false;
        sh.run("sudo -n " + backend + " --list-disks", out => {
            try { app.disks = JSON.parse(out || "[]"); } catch (e) { app.disks = []; }
            const before = app.disk;
            app.disk = "";
            if (app.disks.length === 1) app.disk = app.disks[0].path;
            else if (app.disks.some(d => d.path === before)) app.disk = before;
            app.disksLoaded = true;
        });
    }
    function size(bytes) {
        // binary units, like Windows: a "40 GB" disk is 40 x 1024^3 bytes
        const gb = bytes / 1073741824;
        return gb >= 1024 ? (gb / 1024).toFixed(1) + " TB" : Math.round(gb) + " GB";
    }

    // user name from the full name: "Vinayak Kamath" -> "vinayak"
    function suggestUser(full) {
        const first = String(full).trim().split(/\s+/)[0] || "";
        return first.toLowerCase().normalize("NFD").replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 31);
    }
    readonly property bool userOk: /^[a-z_][a-z0-9_-]{0,30}$/.test(userField.text) && userField.text !== "root"
    readonly property bool hostOk: /^[A-Za-z0-9-]{1,63}$/.test(hostField.text)
    readonly property bool passOk: passField.text.length >= 4 && passField.text === pass2Field.text
    readonly property bool accountOk: nameField.text.trim() !== "" && userOk && hostOk && passOk

    function startInstall() {
        step = 4;
        percent = 0;
        status = "Starting";
        // Hand the password over through a file in the private runtime folder, never on
        // a command line. (A synchronous XHR PUT to file:// silently writes nothing, so
        // the backend starts once the asynchronous write has finished.)
        const pw = runDir + "/twilightos-setup.pw";
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) app.runBackend(pw);
        };
        xhr.open("PUT", "file://" + pw);
        xhr.send(passField.text + "\n");
    }
    function planArgs() {
        if (!option) return " --mode erase";
        return option.mode === "free" ? " --mode free --start " + option.start + " --end " + option.end
                                      : " --mode shrink --part " + q(option.part) + " --give " + giveGb * 1073741824;
    }
    function runBackend(pw) {
        const cmd = "umask 077; sudo -n " + backend
            + " --disk " + q(disk) + planArgs() + " --user " + q(userField.text) + " --fullname " + q(nameField.text.trim())
            + " --hostname " + q(hostField.text) + " --timezone " + q(timezone)
            + " --locale " + q(lang) + " --keymap " + q(keymap)
            + " < " + q(pw) + " 2>&1; rc=$?; rm -f " + q(pw) + "; exit $rc";
        sh.run(cmd, (out, code) => {
            if (code !== 0) { app.status = out || "Setup could not start."; app.step = 6; }
            else poll.start();
        });
    }
    Timer {
        id: poll
        interval: 800
        repeat: true
        onTriggered: sh.run("cat /run/twilightos-install/progress 2>/dev/null", out => {
            const i = out.indexOf("|");
            if (i < 0) return;
            const p = parseInt(out.slice(0, i));
            app.status = out.slice(i + 1);
            if (p < 0) { poll.stop(); app.step = 6; return; }
            app.percent = p;
            if (p >= 100) { poll.stop(); app.step = 5; }
        })
    }

    // ---------------- building blocks ----------------
    component Heading: Text {
        color: app.textColor
        font.family: "Inter"
        font.pixelSize: 26
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
    component Body: Text {
        textFormat: Text.PlainText
        color: app.subtext
        font.family: "Inter"
        font.pixelSize: 14
        wrapMode: Text.WordWrap
        lineHeight: 1.15
        Layout.fillWidth: true
    }
    component FieldLabel: Text {
        color: app.textColor
        font.family: "Inter"
        font.pixelSize: 13
        font.weight: Font.Medium
        Layout.topMargin: 6
    }
    component Button: Rectangle {
        id: b
        property string text
        property bool primary: false
        property bool enabledState: true
        signal clicked()
        implicitWidth: Math.max(112, label.implicitWidth + 40)
        implicitHeight: 38
        radius: 8
        opacity: enabledState ? 1 : 0.45
        color: primary ? (ma.containsMouse && enabledState ? Qt.lighter(app.accent, 1.08) : app.accent)
                       : (ma.containsMouse && enabledState ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.1) : app.card)
        border.color: activeFocus ? app.textColor : primary ? "transparent" : app.border
        border.width: activeFocus ? 2 : 1
        activeFocusOnTab: visible && enabledState
        Keys.onReturnPressed: if (enabledState) clicked()
        Keys.onEnterPressed: if (enabledState) clicked()
        Keys.onSpacePressed: if (enabledState) clicked()
        Text { id: label; anchors.centerIn: parent; text: b.text; color: b.primary ? app.accentText : app.textColor; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.DemiBold }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: b.enabledState ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (b.enabledState) b.clicked() }
    }

    // ---------------- keyboard: Alt+N next / install, Alt+B back ----------------
    readonly property bool canNext: step === 0 || (step === 1 && disk !== "" && (plan === "erase" || option !== null)) || (step === 2 && accountOk) || step === 3
    function goNext() {
        if (step > 3 || !canNext) return;
        if (step === 3) startInstall(); else step++;
    }
    onStepChanged: if (step === 2) nameField.forceActiveFocus()
    Shortcut { sequence: "Alt+N"; enabled: app.step <= 3; onActivated: app.goNext() }
    Shortcut { sequence: "Alt+B"; enabled: app.step >= 1 && app.step <= 3; onActivated: app.step-- }
    component Choice: QQC2.ComboBox {
        id: cb
        Layout.fillWidth: true
        Layout.maximumWidth: 420
        font.family: "Inter"
        // drawn here: the stock look keeps the colours it started with
        leftPadding: 12
        rightPadding: 34
        contentItem: Text { text: cb.displayText; color: app.textColor; font.family: "Inter"; font.pixelSize: 13; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Kirigami.Icon { x: cb.width - width - 10; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; source: "go-down"; isMask: true; color: app.subtext }
        background: Rectangle {
            implicitHeight: 34
            radius: 6
            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, cb.hovered ? 0.1 : 0.06)
            border.color: cb.activeFocus ? app.accent : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2)
            border.width: cb.activeFocus ? 2 : 1
        }
        delegate: QQC2.ItemDelegate {
            id: opt
            required property string modelData
            required property int index
            width: ListView.view ? ListView.view.width : implicitWidth
            height: 34
            highlighted: cb.highlightedIndex === index
            contentItem: Text {
                text: opt.modelData
                color: opt.highlighted ? app.accentText : app.textColor
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: opt.index === cb.currentIndex ? Font.DemiBold : Font.Normal
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle { radius: 5; color: opt.highlighted ? app.accent : "transparent" }
        }
        popup: QQC2.Popup {
            y: cb.height + 2
            width: cb.width
            height: Math.min(contentItem.implicitHeight + 8, 320)
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: cb.popup.visible ? cb.delegateModel : null
                currentIndex: cb.highlightedIndex
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            }
            background: Rectangle { radius: 8; color: pal.window; border.color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2) }
        }
    }
    component Slide: QQC2.Slider {
        id: sld
        implicitHeight: 24
        background: Rectangle {
            x: sld.leftPadding
            y: sld.topPadding + (sld.availableHeight - height) / 2
            width: sld.availableWidth; height: 4; radius: 2
            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.18)
            Rectangle { width: sld.visualPosition * parent.width; height: 4; radius: 2; color: app.accent }
        }
        handle: Rectangle {
            x: sld.leftPadding + sld.visualPosition * (sld.availableWidth - width)
            y: sld.topPadding + (sld.availableHeight - height) / 2
            width: 18; height: 18; radius: 9
            color: app.accent
            border.width: 4
            border.color: sld.activeFocus ? app.textColor : pal.window
        }
    }
    component Field: QQC2.TextField {
        id: fld
        Layout.fillWidth: true
        font.family: "Inter"
        leftPadding: 10
        rightPadding: 10
        color: app.textColor
        placeholderTextColor: app.dim
        selectionColor: app.accent
        selectedTextColor: app.accentText
        background: Rectangle {
            implicitHeight: 36
            radius: 6
            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06)
            border.color: fld.activeFocus ? app.accent : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2)
            border.width: fld.activeFocus ? 2 : 1
        }
    }

    // ---------------- layout: brand rail + page ----------------
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // left rail: brand and the list of steps
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 300
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.darker(app.accent, 1.05) }
                GradientStop { position: 1; color: "#0d1428" }
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 32
                spacing: 0
                Kirigami.Icon { source: "distributor-logo"; Layout.preferredWidth: 56; Layout.preferredHeight: 56 }
                Text { text: "TwilightOS"; color: "#ffffff"; font.family: "Inter"; font.pixelSize: 24; font.weight: Font.Bold; Layout.topMargin: 14 }
                Text { text: "Setup"; color: Qt.rgba(1, 1, 1, 0.75); font.family: "Inter"; font.pixelSize: 15 }
                Item { Layout.preferredHeight: 36 }
                Repeater {
                    model: app.steps
                    delegate: RowLayout {
                        required property string modelData
                        required property int index
                        readonly property bool current: Math.min(app.step, 4) === index
                        readonly property bool done: app.step > index && app.step !== 6
                        Layout.fillWidth: true
                        Layout.bottomMargin: 16
                        spacing: 12
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: parent.current ? "#ffffff" : parent.done ? Qt.rgba(1, 1, 1, 0.35) : "transparent"
                            border.color: Qt.rgba(1, 1, 1, parent.current || parent.done ? 0 : 0.4)
                            Text {
                                anchors.centerIn: parent
                                text: parent.parent.done ? "✓" : parent.parent.index + 1
                                color: parent.parent.current ? "#0d1428" : "#ffffff"
                                font.family: "Inter"; font.pixelSize: 12; font.weight: Font.Bold
                            }
                        }
                        Text {
                            text: parent.modelData
                            color: Qt.rgba(1, 1, 1, parent.current ? 1 : 0.7)
                            font.family: "Inter"; font.pixelSize: 14
                            font.weight: parent.current ? Font.DemiBold : Font.Normal
                            Layout.fillWidth: true
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Text { text: "Your files on other disks are not touched."; color: Qt.rgba(1, 1, 1, 0.6); font.family: "Inter"; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            }
        }

        // right: the current page and the button row
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 40
            spacing: 0

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: app.step

                // 0 ---- language, region, keyboard
                ColumnLayout {
                    spacing: 10
                    Heading { text: "Let's set up TwilightOS" }
                    Body { text: "Pick your language, time zone and keyboard. You can change all of these later in Settings." }
                    Item { Layout.preferredHeight: 10 }
                    FieldLabel { text: "Language" }
                    Choice {
                        model: app.locales.map(l => l[1])
                        currentIndex: Math.max(0, app.locales.findIndex(l => l[0] === app.lang))
                        onActivated: (i) => app.lang = app.locales[i][0]
                    }
                    FieldLabel { text: "Time zone" }
                    Choice {
                        model: app.timezones
                        currentIndex: Math.max(0, app.timezones.indexOf(app.timezone))
                        onActivated: (i) => app.timezone = app.timezones[i]
                    }
                    FieldLabel { text: "Keyboard layout" }
                    Choice {
                        model: app.keymaps.map(k => k[1])
                        currentIndex: Math.max(0, app.keymaps.findIndex(k => k[0] === app.keymap))
                        // applied right away, so the password is typed the way it will be at sign-in
                        onActivated: (i) => {
                            app.keymap = app.keymaps[i][0];
                            sh.run("twilightos-settings-pages set keyboard layouts " + app.q(app.keymap));
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                // 1 ---- disk
                ColumnLayout {
                    spacing: 10
                    Heading { text: "Where do you want to install TwilightOS?" }
                    Body { text: "Pick a disk. You can keep the systems already on it and choose between them each time the PC starts." }
                    Item { Layout.preferredHeight: 6 }
                    Repeater {
                        model: app.disks
                        delegate: Rectangle {
                            id: dcard
                            required property var modelData
                            readonly property bool picked: app.disk === modelData.path
                            Layout.fillWidth: true
                            Layout.preferredHeight: 72
                            radius: 10
                            color: picked ? Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.14) : dma.containsMouse ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.07) : app.card
                            border.color: picked ? app.accent : app.border
                            border.width: picked ? 2 : 1
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                spacing: 16
                                Kirigami.Icon { source: dcard.modelData.removable ? "drive-removable-media" : "drive-harddisk"; Layout.preferredWidth: 36; Layout.preferredHeight: 36 }
                                ColumnLayout {
                                    spacing: 2
                                    Layout.fillWidth: true
                                    Text { text: dcard.modelData.model; color: app.textColor; font.family: "Inter"; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: (dcard.modelData.systems.length ? dcard.modelData.systems.join(", ") + "  ·  " : "") + dcard.modelData.path + (dcard.modelData.bus ? "  ·  " + dcard.modelData.bus.toUpperCase() : "") + (dcard.modelData.removable ? "  ·  removable" : ""); color: app.subtext; font.family: "Inter"; font.pixelSize: 12 }
                                }
                                Text { text: app.size(dcard.modelData.size); color: app.textColor; font.family: "Inter"; font.pixelSize: 15; font.weight: Font.Medium }
                            }
                            MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.disk = dcard.modelData.path }
                        }
                    }
                    Body {
                        visible: app.disksLoaded && app.disks.length === 0
                        color: app.danger
                        text: "No disk of 20 GB or more was found. Add a disk and click Refresh."
                    }
                    Body { visible: !app.disksLoaded; text: "Looking for disks…" }
                    // how to use the picked disk
                    FieldLabel { visible: app.disk !== ""; text: "How should TwilightOS use this disk?" }
                    Repeater {
                        model: app.disk === "" ? [] : app.options.map((o, i) => ({
                            plan: String(i), title: o.mode === "free" ? "Use the empty space (" + app.size(o.size) + ")" : "Install next to " + o.name,
                            text: o.mode === "free" ? (app.others ? app.others + " and all files stay as they are." : "Everything already on the disk stays as it is.")
                                                    : o.name + " keeps its files and gives up some free space." }))
                            .concat([{ plan: "erase", title: "Erase the whole disk", text: "Deletes everything on " + app.disk + (app.others ? ", including " + app.others : "") + "." }])
                        delegate: Rectangle {
                            id: pcard
                            required property var modelData
                            readonly property bool picked: app.plan === modelData.plan
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54
                            radius: 10
                            activeFocusOnTab: true
                            Keys.onSpacePressed: app.plan = modelData.plan
                            Keys.onReturnPressed: app.plan = modelData.plan
                            color: picked ? Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.14) : pma.containsMouse ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.07) : app.card
                            border.color: picked ? app.accent : activeFocus ? app.textColor : app.border
                            border.width: picked ? 2 : 1
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 18
                                spacing: 14
                                Rectangle {
                                    Layout.preferredWidth: 18; Layout.preferredHeight: 18; radius: 9
                                    color: "transparent"
                                    border.width: pcard.picked ? 5 : 1.5
                                    border.color: pcard.picked ? app.accent : app.subtext
                                }
                                ColumnLayout {
                                    spacing: 1
                                    Layout.fillWidth: true
                                    Text { text: pcard.modelData.title; color: app.textColor; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: pcard.modelData.text; color: pcard.modelData.plan === "erase" ? app.danger : app.subtext; font.family: "Inter"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }
                            MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.plan = pcard.modelData.plan }
                        }
                    }
                    RowLayout {
                        visible: app.maxGb > 0
                        spacing: 14
                        Layout.topMargin: 4
                        Text { text: "TwilightOS gets"; color: app.subtext; font.family: "Inter"; font.pixelSize: 13 }
                        Slide { Layout.fillWidth: true; from: 20; to: Math.max(21, app.maxGb); stepSize: 1; value: app.giveGb; onToChanged: value = app.giveGb; onMoved: app.giveGb = Math.round(value) }
                        Text { text: app.giveGb + " GB"; color: app.textColor; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.preferredWidth: 60; horizontalAlignment: Text.AlignRight }
                    }
                    Body { visible: app.diskInfo !== null && app.diskInfo.note !== ""; text: app.diskInfo ? app.diskInfo.note : ""; font.pixelSize: 12 }
                    Button { text: "Refresh"; Layout.topMargin: 4; onClicked: app.loadDisks() }
                    Item { Layout.fillHeight: true }
                }

                // 2 ---- account
                ColumnLayout {
                    spacing: 6
                    Heading { text: "Who's going to use this PC?" }
                    Body { text: "This account can install apps and change settings. Use a password you'll remember." }
                    Item { Layout.preferredHeight: 6 }
                    GridLayout {
                        columns: 2
                        columnSpacing: 18
                        rowSpacing: 4
                        Layout.fillWidth: true
                        FieldLabel { text: "Your name" }
                        FieldLabel { text: "User name" }
                        Field {
                            id: nameField
                            Layout.fillWidth: true
                            placeholderText: "e.g. Alex Doe"
                            onTextEdited: if (!userField.touched) userField.text = app.suggestUser(text)
                        }
                        Field {
                            id: userField
                            property bool touched: false
                            Layout.fillWidth: true
                            placeholderText: "lowercase, no spaces"
                            onTextEdited: touched = true
                            color: text === "" || app.userOk ? app.textColor : app.danger
                        }
                        FieldLabel { text: "Password" }
                        FieldLabel { text: "Confirm password" }
                        Field { id: passField; Layout.fillWidth: true; echoMode: TextInput.Password }
                        Field { id: pass2Field; Layout.fillWidth: true; echoMode: TextInput.Password }
                        FieldLabel { text: "Computer name" }
                        Item { width: 1; height: 1 }
                        Field {
                            id: hostField
                            Layout.fillWidth: true
                            text: "twilightos-pc"
                            color: app.hostOk ? app.textColor : app.danger
                        }
                    }
                    Body {
                        Layout.topMargin: 8
                        color: app.danger
                        text: pass2Field.text !== "" && passField.text !== pass2Field.text ? "The passwords don't match."
                            : passField.text !== "" && passField.text.length < 4 ? "Use at least 4 characters for the password."
                            : userField.text !== "" && !app.userOk ? "User names use lowercase letters, numbers, - and _, and start with a letter."
                            : !app.hostOk ? "Computer names use letters, numbers and -." : ""
                        visible: text !== ""
                    }
                    Item { Layout.fillHeight: true }
                }

                // 3 ---- summary
                ColumnLayout {
                    spacing: 10
                    Heading { text: "Ready to install" }
                    Body { text: "Check your choices. " + (app.option ? "Your other systems and their files are kept." : "When you click Install, the disk is erased.") + " This takes about 5–15 minutes." }
                    Item { Layout.preferredHeight: 6 }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: summary.implicitHeight + 32
                        radius: 10
                        color: app.card
                        border.color: app.border
                        GridLayout {
                            id: summary
                            anchors.fill: parent
                            anchors.margins: 16
                            columns: 2
                            columnSpacing: 24
                            rowSpacing: 10
                            Repeater {
                                model: [
                                    ["Install to", app.disk + "  (" + (app.disks.find(d => d.path === app.disk) || { model: "" }).model + ")"],
                                    ["Disk use", !app.option ? "Whole disk, everything on it is erased"
                                        : app.option.mode === "free" ? "Empty space, " + app.size(app.option.size) : app.giveGb + " GB taken from " + app.option.name],
                                    ["Account", nameField.text.trim() + "  (" + userField.text + ")"],
                                    ["Computer name", hostField.text],
                                    ["Language", (app.locales.find(l => l[0] === app.lang) || ["", app.lang])[1]],
                                    ["Time zone", app.timezone],
                                    ["Keyboard", (app.keymaps.find(k => k[0] === app.keymap) || ["", app.keymap])[1]],
                                    ["Boot menu", app.option ? "TwilightOS and " + (app.others || "your other systems") : "TwilightOS"]]
                                delegate: Item {
                                    required property var modelData
                                    Layout.columnSpan: 2
                                    Layout.fillWidth: true
                                    implicitHeight: 20
                                    Text { text: parent.modelData[0]; color: app.subtext; font.family: "Inter"; font.pixelSize: 13; width: 150 }
                                    Text { x: 160; width: parent.width - 160; text: parent.modelData[1]; color: app.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight }
                                }
                            }
                        }
                    }
                    RowLayout {
                        spacing: 10
                        Kirigami.Icon { source: "dialog-warning"; Layout.preferredWidth: 20; Layout.preferredHeight: 20; color: app.danger; isMask: true }
                        Body {
                            text: !app.option ? "Everything on " + app.disk + " will be erased."
                                : app.option.mode === "shrink" ? "Back up important files on " + app.option.name + " first, and keep the PC plugged in: its partition is being resized."
                                : "Nothing on the other partitions is changed."
                            color: app.option && app.option.mode === "free" ? app.subtext : app.danger
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                // 4 ---- installing
                ColumnLayout {
                    spacing: 14
                    Item { Layout.fillHeight: true }
                    Heading { text: "Installing TwilightOS"; horizontalAlignment: Text.AlignHCenter }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: app.percent + "%"
                        color: app.accent
                        font.family: "Inter"; font.pixelSize: 56; font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 420
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.1)
                        Rectangle {
                            height: parent.height
                            radius: 3
                            color: app.accent
                            width: parent.width * app.percent / 100
                            Behavior on width { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                        }
                    }
                    Body { text: app.status; horizontalAlignment: Text.AlignHCenter }
                    Body { text: "Your PC will be ready soon. Keep it plugged in and don't turn it off."; color: app.dim; horizontalAlignment: Text.AlignHCenter }
                    Item { Layout.fillHeight: true }
                }

                // 5 ---- done
                ColumnLayout {
                    spacing: 14
                    Item { Layout.fillHeight: true }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 72; height: 72; radius: 36
                        color: app.accent
                        Text { anchors.centerIn: parent; text: "✓"; color: app.accentText; font.pixelSize: 36; font.weight: Font.Bold }
                    }
                    Heading { text: "TwilightOS is installed"; horizontalAlignment: Text.AlignHCenter }
                    Body { text: (app.fromDisc ? "The disc comes out by itself when you restart." : "Restart, and take the USB stick out as soon as the screen goes dark, or Setup will start again.") + " Then sign in as " + userField.text + "."; horizontalAlignment: Text.AlignHCenter }
                    Body {
                        visible: app.option !== null
                        text: "Choose a system in the menu each time the PC starts."
                            + (app.option && app.option.fs === "ntfs" ? " Windows checks its disk the first time it starts; let it finish." : "")
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Item { Layout.fillHeight: true }
                }

                // 6 ---- failed
                ColumnLayout {
                    spacing: 12
                    Item { Layout.fillHeight: true }
                    Heading { text: "Setup couldn't finish"; horizontalAlignment: Text.AlignHCenter }
                    Body { text: app.status; color: app.danger; horizontalAlignment: Text.AlignHCenter }
                    Body { text: "The full log is in /run/twilightos-install/install.log."; horizontalAlignment: Text.AlignHCenter }
                    Item { Layout.fillHeight: true }
                }
            }

            // button row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Button {
                    text: "Back"
                    visible: app.step >= 1 && app.step <= 3
                    onClicked: app.step--
                }
                Item { Layout.fillWidth: true }
                Button {
                    text: "Cancel"
                    visible: app.step <= 3 || app.step === 6
                    onClicked: Qt.quit()
                }
                Button {
                    primary: true
                    visible: app.step <= 3
                    text: app.step === 3 ? "Install" : "Next"
                    enabledState: app.canNext
                    onClicked: app.goNext()
                }
                Button {
                    primary: true
                    visible: app.step === 5
                    text: "Restart now"
                    onClicked: sh.run("systemctl reboot")
                }
                Button {
                    visible: app.step === 5
                    text: "Keep exploring"
                    onClicked: Qt.quit()
                }
            }
        }
    }
}
