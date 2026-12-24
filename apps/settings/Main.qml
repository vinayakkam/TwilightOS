/*
    TwilightOS Settings: a Windows-style settings app for TwilightOS (Plasma).
    Common settings are handled here directly through twilightos-settings-helper;
    deeper options open the matching KDE settings module.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtCore
import QtQuick.Window

import org.kde.kirigami as Kirigami
import "../common"
import org.kde.coreaddons as KCoreAddons
import org.kde.plasma.plasma5support as P5Support
import QtQuick.Dialogs as Dialogs

QQC2.ApplicationWindow {
    id: app
    width: 1120
    height: 740
    minimumWidth: 860
    minimumHeight: 560
    visible: true

    // Wayland app id = reversed organisation domain + executable name ("qml" for both
    // TwilightOS apps), so each app sets its own domain before its window is shown:
    // org.twilightos.settings.qml
    readonly property bool appIdentity: { Qt.application.domain = "settings.twilightos.org"; Qt.application.name = "TwilightOS Settings"; return true; }
    title: "Settings"
    color: base

    // ---------------- Twilight tokens ----------------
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
    function inkOn(c) { return luminance(Qt.color(c)) > 0.18 ? "#10131f" : "#ffffff"; }
    readonly property color base: pal.window
    readonly property color side: Qt.darker(pal.window, 1.06)
    readonly property color card: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.045)
    readonly property color cardHover: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.075)
    readonly property color border: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.07)
    readonly property color textColor: pal.windowText
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)
    readonly property color dim: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.45)
    // Follows the system accent colour, so changes show up immediately
    readonly property color accent: unmix(pal.highlight, pal.base)
    readonly property color accent2: Qt.lighter(accent, 1.3)
    readonly property string helper: "/usr/local/bin/twilightos-settings-helper"

    readonly property string pagesHelper: "/usr/local/bin/twilightos-settings-pages"
    readonly property string runDir: {
        const a = Qt.application.arguments;
        for (let i = 0; i < a.length; i++) if (a[i].startsWith("--rundir=")) return a[i].slice(9);
        return "/tmp";
    }
    // detail page inside the current page ("" = the page itself), e.g. "display"
    property string sub: ""
    property string subArg: ""
    onPageChanged: { sub = ""; subArg = ""; }
    function go(id, arg) { subArg = arg || ""; sub = id; }

    property string page: {
        const a = Qt.application.arguments;
        const known = ["home", "system", "bluetooth", "network", "personalisation", "taskbar", "apps", "accounts", "privacy", "time", "update"];
        // "system" or a deep link like "system/display"
        for (let i = 0; i < a.length; i++) { const p = a[i].split("/")[0]; if (known.includes(p)) return p; }
        return "home";
    }

    // ---------------- State (filled from the helper) ----------------
    property var sys: ({})
    property var net: ({})
    property string bt: "none"
    property var btDevices: []
    property int volume: 0
    property bool muted: false
    property string sink: ""
    property var display: ({})
    property bool night: false
    property var theme: ({})
    property var wallpapers: []
    property var time: ({})
    property var power: ({})
    property var qs: ({})        // dnd etc. (qs-status)
    property var mic: ({})
    property var privacy: ({})
    property var storage: ({})
    property var panel: ({})
    property var start: ({})     // start menu options

    KCoreAddons.KUser { id: kuser }

    // ---------------- Shell runner ----------------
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
            const src = app.helper + " " + args + "  # " + (++seq);
            callbacks[src] = cb || null;
            connectSource(src);
        }
    }
    P5Support.DataSource {
        id: ph      // back ends that answer in JSON
        engine: "executable"
        property int seq: 0
        property var callbacks: ({})
        onNewData: (source, data) => {
            const cb = callbacks[source];
            delete callbacks[source];
            disconnectSource(source);
            let j = {};
            try { j = JSON.parse(String(data.stdout || "{}")); } catch (e) { j = { ok: false, msg: "Something went wrong" }; }
            if (cb) cb(j);
        }
        function run(args, cb) { runCmd(app.pagesHelper + " " + args, cb); }
        function runCmd(cmd, cb) {
            const src = cmd + "  # " + (++seq);
            callbacks[src] = cb || null;
            connectSource(src);
        }
    }
    function pget(pageId, arg, cb) { ph.run("get " + pageId + (arg ? " " + q(arg) : ""), cb); }
    // set: shows the message (if any) and calls back so the page can reload
    function pset(pageId, key, args, cb) {
        ph.run("set " + pageId + " " + key + " " + (args || []).map(a => q(a)).join(" "), j => {
            if (j.msg) app.toast(j.msg, !j.ok);
            else if (!j.ok) app.toast("Couldn't change that setting", true);
            if (cb) cb(j);
        });
    }
    // Hand a password to the back end through a private file (never a command line).
    // A synchronous XHR PUT to file:// silently writes nothing, so wait for the async one.
    function withSecret(text, cb) {
        const f = runDir + "/twilightos-settings-" + Date.now() + ".pw";
        const x = new XMLHttpRequest();
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) cb(f); };
        x.open("PUT", "file://" + f);
        x.send(text);
    }

    // ---------------- Wi-Fi (shared with Quick Settings) ----------------
    WifiControl {
        id: wifi
        scanning: app.active && app.page === "network" && app.sub === "" && app.net.wifi === "enabled"
        onChanged: app.refresh("net")
        onNotice: (text, isError) => app.toast(text, isError)
        onEnterprise: app.open("kcmshell6 kcm_networkmanagement")
    }

    // Sliders fire many times a second: send the newest value, one command at a time
    QtObject {
        id: level
        property var next: ({})
        property bool busy: false
        function send(cmd, v) { next[cmd] = v; pump(); }
        function pump() {
            const cmd = Object.keys(next)[0];
            if (busy || cmd === undefined) return;
            const v = next[cmd];
            delete next[cmd];
            busy = true;
            sh.run(cmd + " " + v, () => { level.busy = false; level.pump(); });
        }
    }

    // ---------------- keep these display settings? ----------------
    // A mode the screen can't show would leave you with a black screen, so changes undo
    // themselves unless they are confirmed.
    property var undoDisplay: null      // function that restores the old setting
    property int undoLeft: 0
    function askKeep(undo) { undoDisplay = undo; undoLeft = 15; }
    function revertDisplay() { const f = undoDisplay; undoDisplay = null; if (f) f(); }
    Timer { interval: 1000; repeat: true; running: app.undoDisplay !== null; onTriggered: if (--app.undoLeft <= 0) app.revertDisplay() }

    // ---------------- toast ----------------
    property string toastText: ""
    property bool toastError: false
    function toast(t, err) { toastText = t; toastError = !!err; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 3500; onTriggered: app.toastText = "" }

    function kv(text) {
        const o = {};
        text.split("\n").forEach(l => { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1); });
        return o;
    }
    function q(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }
    // kdeglobals stores the accent as "r,g,b"
    function accentHex() { return rgbHex(theme.accent); }
    function rgbHex(v) {
        const p = String(v || "242,104,58").split(",").map(v => Math.max(0, Math.min(255, parseInt(v) || 0)));
        return "#" + p.map(v => v.toString(16).padStart(2, "0")).join("");
    }
    // changed somewhere else (Quick Settings): show the right theme and swatch here too
    onAccentChanged: themeSync.restart()
    onBaseChanged: themeSync.restart()
    Timer { id: themeSync; interval: 600; onTriggered: app.refresh("theme") }
    // mark the choice at once; the colours follow a moment later
    function setAccent(hex) {
        const n = parseInt(hex.slice(1), 16);
        theme = Object.assign({}, theme, { accent: (n >> 16) + "," + ((n >> 8) & 255) + "," + (n & 255) });
        sh.run("accent-set " + q(hex), () => app.refresh("theme"));
    }
    function setScheme(name) {
        theme = Object.assign({}, theme, { scheme: name });
        sh.run("theme-set " + name, () => app.refresh("theme"));
    }
    // Themes set light or dark, the accent and one background everywhere (icons stay as they are)
    readonly property var themes: [
        { id: "denali",   name: "Denali",   scheme: "Twilight",      accent: "#f2683a", wall: "/usr/share/wallpapers/Twilight/contents/images/2560x1440.jpg", scene: "picture", time: "auto" },
        { id: "dusk",     name: "Dusk",     scheme: "Twilight",      accent: "#ff8f5c", wall: "mountains-sunset", scene: "mountains", time: "sunset" },
        { id: "daylight", name: "Daylight", scheme: "TwilightLight", accent: "#4a7ce8", wall: "mountains-day", scene: "mountains", time: "day" },
        { id: "desert",   name: "Desert",   scheme: "TwilightLight", accent: "#e06a3a", wall: "dunes-dawn", scene: "dunes", time: "dawn" },
        { id: "tide",     name: "Tide",     scheme: "Twilight",      accent: "#5eb7d0", wall: "ocean-sunset", scene: "ocean", time: "sunset" },
        { id: "pine",     name: "Pine",     scheme: "Twilight",      accent: "#5fd39b", wall: "forest-dawn", scene: "forest", time: "dawn" },
        { id: "neon",     name: "Neon",     scheme: "Twilight",      accent: "#a46bff", wall: "city-night", scene: "city", time: "night" },
        { id: "neutral-light", name: "Neutral Light", scheme: "NeutralLight", accent: "#5f6b82", wall: "/usr/share/twilightos/scenes/logo-light.png", scene: "picture", time: "auto" },
        { id: "neutral-dark",  name: "Neutral Dark",  scheme: "NeutralDark",  accent: "#aeb8cc", wall: "/usr/share/twilightos/scenes/logo-dark.png", scene: "picture", time: "auto" }
    ]
    // light or dark, and the surface colour a scheme gives windows (for the previews)
    function isDark(scheme) { return !/Light$/.test(scheme || ""); }
    function isNeutral(scheme) { return /^Neutral/.test(scheme || ""); }
    function surface(scheme) { return isNeutral(scheme) ? (isDark(scheme) ? "#191b1f" : "#f4f5f7") : isDark(scheme) ? "#0d1428" : "#f6f4f0"; }
    function fileName(p) { return String(p || "").split("/").pop(); }
    function wallFile(w) { return w.startsWith("/") ? w : "/usr/share/twilightos/scenes/" + w + ".jpg"; }
    function fileUrl(p) { return "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F"); }
    // a scene as it looks at a time of day ("auto" = now; same times as the helper)
    function sceneFile(scene, time) {
        const d = new Date(), m = d.getHours() * 60 + d.getMinutes();
        return wallFile(scene + "-" + (time !== "auto" ? time : m < 330 ? "night" : m < 510 ? "dawn" : m < 990 ? "day" : m < 1170 ? "sunset" : "night"));
    }
    // themes made on the "Your theme" page
    property var customThemes: []
    function loadThemes() {
        sh.run("themes", t => app.customThemes = !t ? [] : t.split("\n").map(l => {
            const p = l.split("\t"), pic = String(p[4]).startsWith("/");
            return { id: p[0], name: p[1], scheme: p[2], accent: rgbHex(p[3]), scene: pic ? "picture" : p[4], time: p[5], wall: pic ? p[4] : sceneFile(p[4], p[5]) };
        }));
    }
    function isCurrent(l) {
        return theme.scheme === l.scheme && accentHex() === l.accent && start.match === "true" && start.scene === l.scene
            && (l.scene === "picture" ? start.image === l.wall : start.skyTime === l.time);
    }
    function hexRgb(h) { const n = parseInt(h.slice(1), 16); return (n >> 16) + "," + ((n >> 8) & 255) + "," + (n & 255); }
    function setTheme(l) {
        theme = { scheme: l.scheme, accent: hexRgb(l.accent) };
        start = Object.assign({}, start, { scene: l.scene, match: "true", skyTime: l.time, image: l.scene === "picture" ? l.wall : start.image });
        sh.run("theme " + l.id, () => app.refresh("theme"));
    }
    // a scene's name or a picture's path; goes on the desktop too when they are matched
    function setBackground(b) {
        const pic = b.startsWith("/");
        start = Object.assign({}, start, pic ? { scene: "picture", image: b } : { scene: b });
        sh.run("background " + q(b), () => app.refresh("start"));
    }
    function setStart(key, value) {
        const o = {}; o[key] = String(value);
        start = Object.assign({}, start, o);
        sh.run("start-set " + key + " " + q(value));
    }
    function open(cmd) { sh.run("open " + cmd); }

    function refresh(which) {
        if (which === "all" || which === "sys") sh.run("sysinfo", t => app.sys = kv(t));
        if (which === "all" || which === "net") {
            sh.run("net-status", t => app.net = kv(t));
        }
        if (which === "all" || which === "bt") {
            sh.run("bt-status", t => app.bt = kv(t).bt || "none");
            sh.run("bt-devices", t => app.btDevices = t ? t.split("\n") : []);
        }
        if (which === "all" || which === "sound") sh.run("vol-get", t => { const o = kv(t); app.volume = +o.vol || 0; app.muted = o.muted === "yes"; app.sink = o.sink || ""; });
        if (which === "all" || which === "display") {
            sh.run("display-get", t => app.display = kv(t));
            sh.run("night-get", t => app.night = kv(t).night === "true");
        }
        if (which === "all" || which === "theme") { sh.run("theme-get", t => app.theme = kv(t)); loadThemes(); }
        if (which === "all" || which === "wall") sh.run("wallpapers", t => app.wallpapers = t ? t.split("\n") : []);
        if (which === "all" || which === "time") sh.run("time-get", t => app.time = kv(t));
        if (which === "all" || which === "power") sh.run("power-get", t => app.power = kv(t));
        if (which === "all" || which === "qs") sh.run("qs-status", t => app.qs = kv(t));
        if (which === "all" || which === "sound") sh.run("mic-get", t => app.mic = kv(t));
        if (which === "all" || which === "privacy") sh.run("privacy-get", t => app.privacy = kv(t));
        if (which === "all" || which === "storage") sh.run("storage-get", t => app.storage = kv(t));
        if (which === "all" || which === "theme" || which === "start") sh.run("start-get", t => app.start = kv(t));
        if (which === "all" || which === "panel") sh.run("panel-get", t => app.panel = kv(t));
    }
    Component.onCompleted: {
        refresh("all");
        const link = Qt.application.arguments.find(x => /^[a-z]+\/[a-z]+$/.test(x));
        if (link && subTitles[link.split("/")[1]]) go(link.split("/")[1]);
    }
    Timer { interval: 8000; running: app.active; repeat: true; onTriggered: { refresh("net"); refresh("bt"); } }
    // ---------------- Navigation model ----------------
    readonly property var pages: [
        { id: "home",            title: "Home",                  icon: "go-home" },
        { id: "system",          title: "System",                icon: "computer" },
        { id: "bluetooth",       title: "Bluetooth & devices",   icon: "preferences-system-bluetooth" },
        { id: "network",         title: "Network & internet",    icon: "network-wireless" },
        { id: "personalisation", title: "Personalisation",       icon: "preferences-desktop-theme-global" },
        { id: "taskbar",         title: "Taskbar",               icon: "preferences-desktop-taskbar" },
        { id: "apps",            title: "Apps",                  icon: "view-app-grid" },
        { id: "accounts",        title: "Accounts",              icon: "system-switch-user" },
        { id: "privacy",         title: "Privacy & security",    icon: "security-high" },
        { id: "time",            title: "Time & language",       icon: "preferences-system-time" },
        { id: "update",          title: "Update",                icon: "system-software-update" }
    ]
    function pageTitle(id) { const p = pages.find(x => x.id === id); return p ? p.title : ""; }

    // ================= Components =================
    component Label: Text {
        textFormat: Text.PlainText      // names come from files, networks and other programs
        color: app.textColor
        font.family: "Inter"
        font.pixelSize: 14
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Sub: Label { color: app.subtext; font.pixelSize: 12 }
    component Heading: Label { font.pixelSize: 15; font.weight: Font.DemiBold; Layout.topMargin: 14; Layout.bottomMargin: 2 }

    // A Windows-style settings row: icon, title/subtitle, control on the right.
    component Setting: Rectangle {
        id: row
        property string icon
        property string title
        property string subtitle
        property bool chevron: false
        property bool first: true
        property bool last: true
        default property alias control: slot.data
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: Math.max(64, col.implicitHeight + 24)
        radius: 8
        color: area.containsMouse && row.chevron ? app.cardHover : app.card
        border.color: row.activeFocus ? app.accent : app.border
        activeFocusOnTab: chevron
        Keys.onSpacePressed: if (chevron) clicked()
        Keys.onReturnPressed: if (chevron) clicked()
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: row.chevron ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: row.clicked()
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 16
            // icon chip: TwilightOS line icon in the accent colour on a soft accent tile
            Rectangle {
                visible: row.icon !== ""
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 10
                color: Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.16)
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 20; height: 20
                    source: row.icon + "-symbolic"
                    fallback: row.icon
                    isMask: true
                    color: app.accent
                }
            }
            ColumnLayout {
                id: col
                spacing: 2
                Layout.fillWidth: true
                Label { text: row.title; Layout.fillWidth: true }
                Sub { text: row.subtitle; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 2 }
            }
            RowLayout { id: slot; spacing: 10 }
            Kirigami.Icon { visible: row.chevron; source: "go-next"; isMask: true; color: app.subtext; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
        }
    }

    // "on" stays bound to the real state; "shown" flips instantly on click and
    // re-syncs whenever the real state is refreshed.
    component Toggle: RowLayout {
        id: tg
        property bool on: false
        property bool shown: on
        onOnChanged: shown = on
        signal toggled(bool on)
        function flip() { shown = !shown; toggled(shown); }
        activeFocusOnTab: true
        Keys.onSpacePressed: flip()
        Keys.onReturnPressed: flip()
        spacing: 10
        Sub { text: tg.shown ? "On" : "Off" }
        Rectangle {
            implicitWidth: 42; implicitHeight: 22; radius: 11
            color: tg.shown ? app.accent : "transparent"
            border.color: tg.activeFocus ? app.textColor : tg.shown ? app.accent : app.subtext
            border.width: tg.activeFocus ? 2 : 1.5
            Behavior on color { ColorAnimation { duration: 140 } }
            Rectangle {
                width: 14; height: 14; radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: tg.shown ? parent.width - width - 4 : 4
                color: tg.shown ? app.accentText : app.subtext
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.flip() }
        }
    }

    component Button: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        activeFocusOnTab: true
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        implicitWidth: bl.implicitWidth + 28
        implicitHeight: 32
        radius: 6
        color: b.primary ? (ba.containsMouse ? Qt.lighter(app.accent, 1.08) : app.accent) : (ba.containsMouse ? app.cardHover : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.07))
        border.color: b.activeFocus ? app.textColor : b.primary ? "transparent" : app.border
        Label { id: bl; anchors.centerIn: parent; text: b.text; font.pixelSize: 13; color: b.primary ? app.accentText : app.textColor }
        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    // Two clicks for things that can't be undone
    component DangerButton: Button {
        id: db
        property string label
        property string confirm
        property bool armed: false
        signal confirmed()
        text: armed ? confirm : label
        onClicked: if (armed) { armed = false; confirmed(); } else armed = true
        Timer { running: db.armed; interval: 5000; onTriggered: db.armed = false }
    }

    // One network. Click: connect, or open the row to type the password / disconnect.
    component WifiRow: Rectangle {
        id: wr
        required property string netId
        required property string ssid
        required property int level
        required property bool secure
        required property bool known
        required property bool current
        readonly property bool open: wifi.openId === netId
        readonly property bool busy: wifi.busyId === netId
        readonly property bool asking: open && wifi.asking
        function submit() { if (pw.text.length >= 5) wifi.connectTo(netId, pw.text); }
        onAskingChanged: { if (asking) Qt.callLater(focusField); else { pw.text = ""; eye.shown = false; } }
        onBusyChanged: if (!busy && asking) { Qt.callLater(focusField); pw.selectAll(); }
        function focusField() {
            if (!asking) return;
            pw.forceActiveFocus();
            // bring the whole row into view
            let f = wr.parent;
            while (f && f.contentY === undefined) f = f.parent;
            if (!f) return;
            const y = wr.mapToItem(f.contentItem, 0, 0).y;
            if (y + wr.implicitHeight + 16 > f.contentY + f.height) f.contentY = Math.min(y - 8, y + wr.implicitHeight + 16 - f.height);
            else if (y < f.contentY) f.contentY = Math.max(0, y - 8);
        }
        function click() { wifi.click(netId, secure, known, current); }
        activeFocusOnTab: true
        Keys.onReturnPressed: click()
        Keys.onEnterPressed: click()
        Keys.onSpacePressed: click()
        Layout.fillWidth: true
        implicitHeight: wcol.implicitHeight
        radius: 8
        color: wa.containsMouse || open ? app.cardHover : app.card
        border.color: open || activeFocus ? app.accent : app.border

        ColumnLayout {
            id: wcol
            width: parent.width
            spacing: 0
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                MouseArea {
                    id: wa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wr.click()
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 16
                    Rectangle {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 10
                        color: Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.16)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 20; height: 20
                            source: wr.level > 75 ? "network-wireless-signal-excellent" : wr.level > 50 ? "network-wireless-signal-good" : wr.level > 25 ? "network-wireless-signal-ok" : "network-wireless-signal-low"
                            isMask: true
                            color: app.accent
                        }
                    }
                    ColumnLayout {
                        spacing: 2
                        Layout.fillWidth: true
                        Label { text: wr.ssid; textFormat: Text.PlainText; Layout.fillWidth: true }
                        Sub { text: wr.busy ? "Connecting…" : wr.current ? "Connected" : (wr.known ? "Saved  ·  " : "") + (wr.secure ? "Secured" : "Open"); Layout.fillWidth: true }
                    }
                    Spinner { visible: wr.busy; color: app.accent; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                }
            }
            RowLayout {
                visible: wr.asking
                Layout.leftMargin: 70
                Layout.rightMargin: 18
                Layout.bottomMargin: 6
                spacing: 8
                Field {
                    id: pw
                    Layout.fillWidth: true
                    Layout.maximumWidth: 360
                    enabled: !wr.busy
                    rightPadding: 38
                    placeholderText: "Password"
                    echoMode: eye.shown ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    maximumLength: 64
                    onTextEdited: wifi.error = ""
                    onAccepted: wr.submit()
                    Keys.onEscapePressed: wifi.close()
                    MouseArea {
                        id: eye
                        property bool shown: false
                        anchors.right: parent.right
                        width: 36; height: parent.height
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shown = !shown
                        Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: eye.shown ? "password-show-off" : "password-show-on"; isMask: true; color: app.subtext }
                    }
                }
                Button { text: "Connect"; primary: true; opacity: pw.text.length >= 5 && !wr.busy ? 1 : 0.45; onClicked: wr.submit() }
                Button { text: "Cancel"; visible: !wr.busy; onClicked: wifi.close() }
            }
            Label {
                visible: wr.open && wifi.error !== "" && !wr.busy
                text: wifi.error
                color: app.luminance(app.base) > 0.4 ? "#b3261e" : "#ff8a9b"
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.leftMargin: 70
                Layout.rightMargin: 18
                Layout.bottomMargin: 10
            }
            RowLayout {
                visible: wr.open && !wr.busy && (wr.current || wr.known) && !wr.asking
                Layout.leftMargin: 70
                Layout.bottomMargin: 12
                spacing: 8
                Button { text: "Disconnect"; visible: wr.current; onClicked: wifi.disconnect() }
                Button { text: "Connect"; primary: true; visible: !wr.current; onClicked: wifi.connectTo(wr.netId, "") }
                Button { text: "Forget"; visible: wr.known; onClicked: wifi.forget(wr.netId) }
            }
            Item { visible: wr.asking && (wifi.error === "" || wr.busy); Layout.preferredHeight: 6 }
        }
    }

    component Choice: Rectangle {
        id: ch
        property string text
        property bool selected: false
        signal clicked()
        activeFocusOnTab: true
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        implicitWidth: chl.implicitWidth + 24
        implicitHeight: 32
        radius: 16
        color: ch.selected ? Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.22) : (cha.containsMouse ? app.cardHover : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06))
        border.color: ch.activeFocus ? app.textColor : ch.selected ? app.accent : app.border
        Label { id: chl; anchors.centerIn: parent; text: ch.text; font.pixelSize: 13 }
        MouseArea { id: cha; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ch.clicked() }
    }

    component Page: Flickable {
        default property alias content: pageCol.data
        contentHeight: pageCol.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        ColumnLayout {
            id: pageCol
            width: Math.min(parent.width - 56, 980)
            x: 28
            y: 4
            spacing: 4
        }
    }

    // ================= Layout =================
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---------- Sidebar ----------
        Rectangle {
            Layout.preferredWidth: 300
            Layout.fillHeight: true
            color: app.side

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 6

                // Account card
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 14
                    Kirigami.Avatar {
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 64
                        source: kuser.faceIconUrl.toString() !== "" ? kuser.faceIconUrl : "file:///usr/share/pixmaps/twilightos-avatar.png"
                        name: kuser.fullName || kuser.loginName
                    }
                    ColumnLayout {
                        spacing: 2
                        Label { text: kuser.fullName || kuser.loginName; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
                        Sub { text: "Local account"; Layout.fillWidth: true }
                    }
                }

                // Search
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    Layout.bottomMargin: 8
                    radius: 6
                    color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06)
                    border.color: findField.activeFocus ? app.accent : app.border
                    Kirigami.Icon { id: findIcon; source: "edit-find"; isMask: true; color: app.subtext; width: 16; height: 16; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter }
                    TextInput {
                        id: findField
                        anchors.left: parent.left; anchors.leftMargin: 12
                        anchors.right: findIcon.left; anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: app.textColor; font.family: "Inter"; font.pixelSize: 13; clip: true
                        selectionColor: app.accent
                        // Enter jumps to the first page whose title or keywords match
                        readonly property var keywords: ({
                            network: "wifi wi-fi internet ethernet vpn proxy airplane",
                            system: "display screen scale night sound volume audio power battery sleep notifications about storage",
                            bluetooth: "bluetooth mouse touchpad keyboard printer phone devices",
                            personalisation: "theme dark light accent colour color wallpaper background fonts icons effects themes preset",
                            apps: "apps default startup wine windows programs",
                            accounts: "account user password sign-in lock",
                            time: "time date clock language region typing accessibility",
                            update: "update upgrade snapshot"
                        })
                        property int pick: 0
                        onTextChanged: pick = 0
                        onAccepted: if (hits.length) openHit(hits[Math.min(pick, hits.length - 1)])
                        Keys.onDownPressed: pick = Math.min(pick + 1, hits.length - 1)
                        Keys.onUpPressed: pick = Math.max(pick - 1, 0)
                        Keys.onEscapePressed: text = ""
                        function openHit(h) { text = ""; app.page = h.page; if (h.sub) app.go(h.sub); }
                        // [detail page, page it belongs to, extra words]
                        readonly property var details: [
                            ["display", "system", "screen resolution refresh rate hz rotate monitor scale"], ["sound", "system", "volume speaker headphones microphone output input audio"],
                            ["notifications", "system", "pop-ups bell do not disturb"], ["power", "system", "sleep suspend lid battery screen off"], ["about", "system", "device name rename hostname version"],
                            ["bluetooth", "bluetooth", "pair headphones"], ["mouse", "bluetooth", "pointer speed scrolling cursor"], ["touchpad", "bluetooth", "tap scrolling gestures"],
                            ["keyboard", "bluetooth", "layout language typing repeat num lock"], ["printers", "bluetooth", "print scanner"], ["phone", "bluetooth", "android iphone kde connect"],
                            ["network", "network", "ip address dns metered static mac"], ["vpn", "network", "wireguard openvpn"], ["proxy", "network", ""],
                            ["theme", "personalisation", "custom make create own colours look"], ["start", "personalisation", "launcher scene sky favourites folders icon size greeting"], ["fonts", "personalisation", "text size"], ["icons", "personalisation", ""], ["effects", "personalisation", "animation blur transparency wobbly"],
                            ["windows", "personalisation", "snap title bar buttons lamps traffic light focus maximise"], ["terminal", "personalisation", "konsole console command line shell greeting logo font size"], ["search", "taskbar", "krunner find"], ["corners", "taskbar", "overview hot corner gestures"],
                            ["defaults", "apps", "browser email player file types association open with"], ["startup", "apps", "autostart sign in boot"],
                            ["you", "accounts", "password picture name change"], ["signin", "accounts", "lock automatic login"], ["users", "accounts", "add person family account"],
                            ["firewall", "privacy", "security ufw"], ["wallet", "privacy", "kwallet keys saved passwords"], ["permissions", "privacy", "flatpak camera files"],
                            ["datetime", "time", "clock time zone 24-hour seconds"], ["language", "time", "region format translation"], ["access", "time", "magnifier zoom screen reader sticky keys reduce motion"]]
                        readonly property var hits: {
                            const words = text.trim().toLowerCase().split(/\s+/).filter(w => w);
                            if (!words.length) return [];
                            const score = (title, extra) => {
                                const t = title.toLowerCase(), all = (t + " " + extra).split(/[\s&]+/);
                                if (!words.every(w => t.includes(w) || all.some(x => x.startsWith(w)))) return 0;
                                return t.startsWith(words[0]) ? 3 : t.includes(words[0]) ? 2 : 1;
                            };
                            const r = [];
                            for (const d of details) r.push({ s: score(app.subTitles[d[0]], d[2]), title: app.subTitles[d[0]], place: app.pageTitle(d[1]), page: d[1], sub: d[0] });
                            for (const p of app.pages) r.push({ s: score(p.title, keywords[p.id] || ""), title: p.title, place: "", page: p.id, sub: "" });
                            return r.filter(x => x.s > 0).sort((a, b) => b.s - a.s).slice(0, 9);
                        }
                        Text { visible: !findField.text; text: "Find a setting"; color: app.dim; font: findField.font; anchors.verticalCenter: parent.verticalCenter }
                    }
                }

                Sub { visible: findField.text.trim() !== "" && findField.hits.length === 0; text: "No settings found"; Layout.leftMargin: 14; Layout.topMargin: 6 }
                Repeater {
                    model: findField.hits
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: 6
                        color: hitArea.containsMouse || index === findField.pick ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.08) : "transparent"
                        ColumnLayout {
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: 14; anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0
                            Label { text: modelData.title; font.pixelSize: 13; Layout.fillWidth: true }
                            Sub { visible: text !== ""; text: modelData.place; font.pixelSize: 11; Layout.fillWidth: true }
                        }
                        MouseArea { id: hitArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: findField.openHit(modelData) }
                    }
                }
                Repeater {
                    model: findField.text.trim() === "" ? app.pages : []
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool current: app.page === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 6
                        color: current ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.07) : (navArea.containsMouse ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.04) : "transparent")
                        Rectangle {
                            visible: parent.current
                            width: 3; height: 16; radius: 1.5
                            color: app.accent
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            spacing: 14
                            Kirigami.Icon {
                                source: modelData.icon + "-symbolic"
                                fallback: modelData.icon
                                isMask: true
                                color: parent.parent.current ? app.accent : app.textColor
                                Layout.preferredWidth: 18; Layout.preferredHeight: 18
                            }
                            Label { text: modelData.title; font.pixelSize: 13; Layout.fillWidth: true }
                        }
                        MouseArea { id: navArea; anchors.fill: parent; hoverEnabled: true; onClicked: app.page = modelData.id }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // ---------- Content ----------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Title, or "Page  ›  Detail" with a back arrow (like Windows Settings)
            RowLayout {
                Layout.leftMargin: 20
                Layout.topMargin: 26
                Layout.bottomMargin: 8
                spacing: 6
                Rectangle {
                    visible: app.sub !== ""
                    Layout.preferredWidth: 36; Layout.preferredHeight: 36
                    radius: 8
                    color: backArea.containsMouse ? app.cardHover : "transparent"
                    Kirigami.Icon { anchors.centerIn: parent; source: "go-previous"; isMask: true; color: app.textColor; width: 18; height: 18 }
                    MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.sub = "" }
                }
                Label {
                    text: app.pageTitle(app.page)
                    font.pixelSize: 28
                    font.weight: Font.DemiBold
                    color: app.sub ? app.subtext : app.textColor
                    Layout.leftMargin: app.sub ? 0 : 8
                    MouseArea { anchors.fill: parent; enabled: app.sub !== ""; cursorShape: Qt.PointingHandCursor; onClicked: app.sub = "" }
                }
                Label { visible: app.sub !== ""; text: "›"; font.pixelSize: 28; color: app.subtext }
                Label { visible: app.sub !== ""; text: app.subTitles[app.sub] || ""; font.pixelSize: 28; font.weight: Font.DemiBold }
            }

            // Detail pages (all in this window; nothing opens KDE's settings)
            Loader {
                id: subLoader
                visible: app.sub !== ""
                active: app.sub !== ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: app.subComponents[app.sub] || null
            }

            StackLayout {
                visible: app.sub === ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: app.pages.findIndex(p => p.id === app.page)

                // ===== Home =====
                Page {
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 150
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "#1d2a4d" }
                            GradientStop { position: 1; color: "#3a2234" }
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 22
                            Image { source: "file:///usr/share/pixmaps/twilightos-avatar.png"; Layout.preferredWidth: 96; Layout.preferredHeight: 96; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(192, 192) }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Label { Layout.fillWidth: true; text: app.sys.hostname || "twilightos"; color: "#f1eee6"; font.pixelSize: 22; font.weight: Font.DemiBold }
                                Sub { color: "#b9bdcc"; text: (app.sys.product || "TwilightOS") + " " + (app.sys.version || "") + "  ·  Plasma " + (app.sys.plasma || "") }
                                Sub { color: "#b9bdcc"; text: (app.sys.cpu || "") }
                                Button { text: "Rename"; primary: true; Layout.topMargin: 6; onClicked: app.go("about") }
                            }
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 14
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10
                        Setting {
                            icon: "network-wireless"; title: "Network"
                            subtitle: app.net.connection ? "Connected to " + app.net.connection : "Not connected"
                            chevron: true; onClicked: app.page = "network"
                        }
                        Setting {
                            icon: "preferences-system-bluetooth"; title: "Bluetooth"
                            subtitle: app.bt === "none" ? "No adapter" : (app.bt === "on" ? "On" : "Off")
                            chevron: true; onClicked: app.page = "bluetooth"
                        }
                        Setting {
                            icon: "preferences-desktop-theme-global"; title: "Personalisation"
                            subtitle: "Theme, accent colour, wallpaper"
                            chevron: true; onClicked: app.page = "personalisation"
                        }
                        Setting {
                            icon: "audio-volume-high"; title: "Volume"
                            subtitle: app.muted ? "Muted" : app.volume + "%"
                            chevron: true; onClicked: app.page = "system"
                        }
                    }
                }

                // ===== System =====
                Page {
                    Heading { text: "Display" }
                    Setting {
                        icon: "preferences-desktop-display"; title: "Scale"
                        subtitle: (app.display.output || "") + (app.display.mode ? "  ·  " + app.display.mode + " Hz" : "")
                        Repeater {
                            model: [1, 1.25, 1.5, 1.75, 2]
                            delegate: Choice {
                                required property var modelData
                                text: Math.round(modelData * 100) + "%"
                                selected: Math.abs((+app.display.scale || 1) - modelData) < 0.01
                                onClicked: sh.run("scale-set " + modelData, () => app.refresh("display"))
                            }
                        }
                    }
                    Setting {
                        icon: "redshift-status-on"; title: "Night light"; subtitle: "Warmer colours to help you sleep"
                        Toggle { on: app.night; onToggled: (v) => sh.run("night-set " + v, () => app.refresh("display")) }
                    }
                    Setting { icon: "preferences-desktop-display"; title: "Advanced display settings"; subtitle: "Resolution, refresh rate, multiple displays"; chevron: true; onClicked: app.go("display") }

                    Heading { text: "Sound" }
                    Setting {
                        icon: app.muted ? "audio-volume-muted" : "audio-volume-high"
                        title: "Volume"; subtitle: app.sink || "Output device"
                        Slide {
                            from: 0; to: 100; stepSize: 1
                            value: app.volume
                            Layout.preferredWidth: 220
                            onMoved: { app.volume = Math.round(value); level.send("vol-set", Math.round(value)); }
                        }
                        Label { text: app.volume + "%"; Layout.preferredWidth: 42; font.pixelSize: 13 }
                        Button { text: app.muted ? "Unmute" : "Mute"; onClicked: sh.run("mute-toggle", () => app.refresh("sound")) }
                    }
                    Setting {
                        icon: app.mic.micmuted === "yes" ? "microphone-sensitivity-muted" : "microphone-sensitivity-high"
                        title: "Microphone"; subtitle: "Input volume"
                        Slide {
                            from: 0; to: 100; stepSize: 1
                            value: +app.mic.mic || 0
                            Layout.preferredWidth: 220
                            onMoved: { app.mic = Object.assign({}, app.mic, { mic: Math.round(value) }); level.send("mic-set", Math.round(value)); }
                        }
                        Label { text: (+app.mic.mic || 0) + "%"; Layout.preferredWidth: 42; font.pixelSize: 13 }
                    }
                    Setting { icon: "audio-card"; title: "More sound settings"; subtitle: "Devices, per-app volume"; chevron: true; onClicked: app.go("sound") }

                    Heading { text: "Notifications" }
                    Setting {
                        icon: app.qs.dnd === "on" ? "notifications-disabled" : "preferences-desktop-notification-bell"
                        title: "Do not disturb"; subtitle: "Silence pop-up notifications (they still go to the bell)"
                        Toggle { on: app.qs.dnd === "on"; onToggled: (v) => sh.run("dnd-set " + (v ? "on" : "off"), () => app.refresh("qs")) }
                    }
                    Setting { icon: "preferences-desktop-notification-bell"; title: "Notification settings"; subtitle: "Which apps can notify, sounds, pop-up position"; chevron: true; onClicked: app.go("notifications") }

                    Heading { text: "Storage" }
                    Setting {
                        icon: "drive-harddisk"
                        title: "System drive"
                        subtitle: (app.storage.root_used || "?") + " used of " + (app.storage.root_size || "?")
                        Rectangle {
                            Layout.preferredWidth: 200
                            Layout.preferredHeight: 8
                            radius: 4
                            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.1)
                            Rectangle {
                                height: parent.height
                                radius: 4
                                width: parent.width * Math.min(1, (parseInt(app.storage.root_pct) || 0) / 100)
                                color: (parseInt(app.storage.root_pct) || 0) > 85 ? "#ff6b81" : app.accent
                            }
                        }
                        Label { text: app.storage.root_pct || ""; font.pixelSize: 13; Layout.preferredWidth: 42 }
                    }
                    Setting {
                        icon: "edit-clear-history"
                        title: "Clean up"
                        subtitle: "Picture previews " + (app.storage.cache || "0") + " · Trash " + (app.storage.trash || "0")
                        Button { text: "Clean now"; onClicked: sh.run("storage-clean", () => app.refresh("storage")) }
                    }

                    Heading { text: "Power" }
                    Setting {
                        icon: "battery-full"; title: "Power mode"
                        subtitle: app.power.battery ? "Battery " + app.power.battery : "Plugged in"
                        visible: app.power.profile !== undefined && app.power.profile !== "none"
                        Repeater {
                            model: [["power-saver", "Efficiency"], ["balanced", "Balanced"], ["performance", "Performance"]]
                            delegate: Choice {
                                required property var modelData
                                text: modelData[1]
                                selected: app.power.profile === modelData[0]
                                onClicked: sh.run("power-set " + modelData[0], () => app.refresh("power"))
                            }
                        }
                    }
                    Setting { icon: "preferences-system-power-management"; title: "Screen and sleep"; subtitle: "When to turn off the screen and sleep"; chevron: true; onClicked: app.go("power") }

                    Heading { text: "About" }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: aboutGrid.implicitHeight + 32
                        radius: 8
                        color: app.card
                        border.color: app.border
                        GridLayout {
                            id: aboutGrid
                            anchors.fill: parent
                            anchors.margins: 16
                            columns: 2
                            columnSpacing: 30
                            rowSpacing: 8
                            Repeater {
                                model: [["Device name", "hostname"], ["Processor", "cpu"], ["Cores", "cores"], ["Memory", "ram"], ["Graphics", "gpu"],
                                        ["Storage", "disk"], ["Edition", "product"], ["Version", "version"], ["Kernel", "kernel"], ["Up for", "uptime"]]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.columnSpan: 2
                                    Sub { text: modelData[0]; Layout.preferredWidth: 140 }
                                    Label { text: app.sys[modelData[1]] || "—"; font.pixelSize: 13; Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }

                // ===== Bluetooth & devices =====
                Page {
                    Setting {
                        icon: "preferences-system-bluetooth"; title: "Bluetooth"
                        subtitle: app.bt === "none" ? "No Bluetooth adapter found" : "Discoverable as \"" + (app.sys.hostname || "twilightos") + "\""
                        Toggle { visible: app.bt !== "none"; on: app.bt === "on"; onToggled: (v) => sh.run("bt-set " + (v ? "on" : "off"), () => app.refresh("bt")) }
                    }
                    Setting { icon: "list-add"; title: "Add device"; subtitle: "Headphones, keyboards, phones and more"; chevron: true; visible: app.bt === "on"; onClicked: app.go("bluetooth", "scan") }
                    Heading { text: "Paired devices"; visible: app.btDevices.length > 0 }
                    Repeater {
                        model: app.btDevices
                        delegate: Setting { required property string modelData; icon: "preferences-system-bluetooth"; title: modelData; chevron: true; onClicked: app.go("bluetooth") }
                    }
                    Heading { text: "Devices" }
                    Setting { icon: "input-mouse"; title: "Mouse"; subtitle: "Pointer speed, buttons, scrolling"; chevron: true; onClicked: app.go("mouse") }
                    Setting { icon: "input-touchpad"; title: "Touchpad"; subtitle: "Tap to click, gestures, natural scrolling"; chevron: true; onClicked: app.go("touchpad") }
                    Setting { icon: "input-keyboard"; title: "Keyboard"; subtitle: "Layouts, repeat rate"; chevron: true; onClicked: app.go("keyboard") }
                    Setting { icon: "printer"; title: "Printers & scanners"; chevron: true; onClicked: app.go("printers") }
                    Setting { icon: "smartphone"; title: "Phone link (KDE Connect)"; subtitle: "Share files, notifications and clipboard with your phone"; chevron: true; onClicked: app.go("phone") }
                }

                // ===== Network & internet =====
                Page {
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 96
                        radius: 10
                        color: app.card
                        border.color: app.border
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 18
                            Kirigami.Icon { source: app.net.type === "ethernet" ? "network-wired" : "network-wireless"; Layout.preferredWidth: 48; Layout.preferredHeight: 48 }
                            ColumnLayout {
                                spacing: 2
                                Label { text: app.net.connection || "Not connected"; font.pixelSize: 18; font.weight: Font.DemiBold }
                                Sub { text: app.net.connection ? (app.net.type === "ethernet" ? "Ethernet  ·  Connected" : "Wi-Fi  ·  Connected") : "Choose a network below" }
                            }
                            Item { Layout.fillWidth: true }
                            Button { text: "Properties"; onClicked: app.go("network") }
                        }
                    }
                    Setting {
                        icon: "network-wireless"; title: "Wi-Fi"; subtitle: "Connect, manage known networks"
                        Toggle { on: app.net.wifi === "enabled"; onToggled: (v) => sh.run("wifi-set " + (v ? "on" : "off"), () => app.refresh("net")) }
                    }
                    Setting {
                        icon: "airplane-mode"; title: "Airplane mode"; subtitle: "Stop all wireless communication"
                        Toggle { on: app.net.airplane === "on"; onToggled: (v) => sh.run("airplane-set " + (v ? "on" : "off"), () => { app.refresh("net"); app.refresh("bt"); }) }
                    }
                    Heading { text: "Available networks"; visible: app.net.wifi === "enabled" }
                    Sub {
                        visible: app.net.wifi === "enabled" && wifi.networks.count === 0
                        text: wifi.hasDevice ? "Looking for networks…" : "This PC has no Wi-Fi adapter, or it isn't ready yet."
                    }
                    Repeater {
                        model: app.net.wifi === "enabled" ? wifi.networks : null
                        delegate: WifiRow {}
                    }
                    Heading { text: "More" }
                    Setting { icon: "network-vpn"; title: "VPN"; subtitle: "Add and connect to VPNs (WireGuard, OpenVPN)"; chevron: true; onClicked: app.go("vpn") }
                    Setting { icon: "preferences-system-network-proxy"; title: "Proxy"; chevron: true; onClicked: app.go("proxy") }
                }

                // ===== Personalisation =====
                Page {
                    Heading { text: "Themes" }
                    Sub { text: "Colours and a matching background for the desktop, start menu and lock screen. Your icons stay as they are."; Layout.bottomMargin: 4 }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 12
                        Repeater {
                            model: app.themes.concat(app.customThemes)
                            delegate: Rectangle {
                                id: look
                                required property var modelData
                                readonly property bool current: app.isCurrent(modelData)
                                readonly property bool dark: app.isDark(modelData.scheme)
                                activeFocusOnTab: true
                                Keys.onSpacePressed: app.setTheme(modelData)
                                Keys.onReturnPressed: app.setTheme(modelData)
                                width: 208; height: 148; radius: 12
                                color: app.card
                                border.width: current || activeFocus ? 2 : 1
                                border.color: current ? app.accent : activeFocus ? app.textColor : lookArea.containsMouse ? app.subtext : app.border
                                Image {
                                    x: 6; y: 6; width: parent.width - 12; height: 104
                                    source: app.fileUrl(app.wallFile(look.modelData.wall))
                                    fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(400, 225); asynchronous: true
                                    // a little window in the look's own colours
                                    Rectangle {
                                        x: 14; y: 22; width: 104; height: 62; radius: 6
                                        color: app.surface(look.modelData.scheme)
                                        Rectangle { x: 9; y: 10; width: 40; height: 7; radius: 3.5; color: look.modelData.accent }
                                        Rectangle { x: 9; y: 25; width: 82; height: 5; radius: 2.5; color: look.dark ? "#3a4568" : "#cfcbc3" }
                                        Rectangle { x: 9; y: 36; width: 64; height: 5; radius: 2.5; color: look.dark ? "#2b3556" : "#dedad2" }
                                    }
                                }
                                Label { x: 12; y: 118; width: parent.width - (look.modelData.id.startsWith("custom-") ? 84 : 46); elide: Text.ElideRight; textFormat: Text.PlainText; text: look.modelData.name; font.pixelSize: 13; font.weight: look.current ? Font.DemiBold : Font.Normal }
                                Rectangle { anchors.right: parent.right; anchors.rightMargin: 12; y: 119; width: 16; height: 16; radius: 8; color: look.modelData.accent }
                                MouseArea { id: lookArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.setTheme(look.modelData) }
                                Label {
                                    visible: look.modelData.id.startsWith("custom-")
                                    anchors.right: parent.right; anchors.rightMargin: 38; y: 119
                                    text: "Edit"; font.pixelSize: 12
                                    color: editArea.containsMouse || activeFocus ? app.accent : app.subtext
                                    activeFocusOnTab: visible
                                    Keys.onReturnPressed: app.go("theme", look.modelData.id)
                                    Keys.onSpacePressed: app.go("theme", look.modelData.id)
                                    MouseArea { id: editArea; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.go("theme", look.modelData.id) }
                                }
                            }
                        }
                        // starts from the way things look now
                        Rectangle {
                            width: 208; height: 148; radius: 12
                            color: newArea.containsMouse ? app.cardHover : app.card
                            border.width: activeFocus ? 2 : 1
                            border.color: activeFocus || newArea.containsMouse ? app.accent : app.border
                            activeFocusOnTab: true
                            Keys.onReturnPressed: app.go("theme")
                            Keys.onSpacePressed: app.go("theme")
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter; y: 34; width: 44; height: 44; radius: 22
                                color: Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.18)
                                Rectangle { anchors.centerIn: parent; width: 18; height: 2; radius: 1; color: app.accent }
                                Rectangle { anchors.centerIn: parent; width: 2; height: 18; radius: 1; color: app.accent }
                            }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; y: 92; text: "Make your own"; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Sub { anchors.horizontalCenter: parent.horizontalCenter; y: 112; text: "Colours, background and light" }
                            MouseArea { id: newArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: app.go("theme") }
                        }
                    }
                    Heading { text: "Light or dark" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Repeater {
                            model: app.isNeutral(app.theme.scheme) ? [["NeutralDark", "Dark", "#191b1f", "#2b2e35"], ["NeutralLight", "Light", "#f4f5f7", "#ffffff"]]
                                                                     : [["Twilight", "Dark", "#0d1428", "#1d2a4d"], ["TwilightLight", "Light", "#f6f4f0", "#ffffff"]]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool current: (app.theme.scheme || "Twilight") === modelData[0]
                                Layout.preferredWidth: 220
                                Layout.preferredHeight: 140
                                radius: 10
                                color: modelData[2]
                                border.width: current ? 2 : 1
                                border.color: current ? app.accent : app.border
                                Rectangle { x: 18; y: 18; width: parent.width - 36; height: 72; radius: 6; color: modelData[3]; border.color: Qt.rgba(0.5, 0.5, 0.5, 0.25)
                                    Rectangle { x: 10; y: 10; width: 60; height: 8; radius: 4; color: app.accent }
                                    Rectangle { x: 10; y: 26; width: 110; height: 6; radius: 3; color: Qt.rgba(0.5, 0.5, 0.6, 0.5) }
                                    Rectangle { x: 10; y: 38; width: 90; height: 6; radius: 3; color: Qt.rgba(0.5, 0.5, 0.6, 0.35) } }
                                Text { text: modelData[1]; x: 18; y: 104; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.Medium; color: app.isDark(modelData[0]) ? "#f1eee6" : "#1b1b1f" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: app.setScheme(modelData[0]) }
                            }
                        }
                    }

                    Heading { text: "Accent colour" }
                    Setting {
                        icon: "preferences-desktop-color"; title: "Accent colour"; subtitle: "Used for highlights, selections and toggles"
                        Repeater {
                            model: ["#f2683a", "#f3b651", "#6c8cff", "#5eb7d0", "#5fd39b", "#a46bff", "#ff6b81"]
                            delegate: Rectangle {
                                required property string modelData
                                width: 26; height: 26; radius: 13
                                color: modelData
                                border.width: 2
                                border.color: app.accentHex() === modelData ? app.textColor : "transparent"
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: app.setAccent(modelData) }
                            }
                        }
                        Button { text: "Custom…"; onClicked: app.pickColour(app.accentHex(), c => app.setAccent(c)) }
                    }

                    Heading { text: "Background" }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 10
                        Repeater {
                            model: app.wallpapers
                            delegate: Rectangle {
                                required property string modelData
                                width: 176; height: 100; radius: 8
                                color: app.card
                                clip: true
                                border.color: wpArea.containsMouse ? app.accent : app.border
                                border.width: wpArea.containsMouse ? 2 : 1
                                Image { anchors.fill: parent; anchors.margins: 2; source: "file://" + modelData; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(352, 200); asynchronous: true }
                                MouseArea { id: wpArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sh.run("wallpaper-set " + app.q(modelData), () => app.refresh("start")) }
                            }
                        }
                    }
                    Setting { icon: "preferences-desktop-wallpaper"; title: "Browse for a picture"; subtitle: "Use any picture as your background"; chevron: true; onClicked: wallpaperDialog.open() }

                    Heading { text: "More" }
                    Setting { icon: "view-app-grid"; title: "Start menu"; subtitle: "Scene, icon size, folders, what it opens on"; chevron: true; onClicked: app.go("start") }
                    Setting { icon: "preferences-desktop-font"; title: "Fonts"; chevron: true; onClicked: app.go("fonts") }
                    Setting { icon: "preferences-desktop-icons"; title: "Icons"; subtitle: "Colourful, or in the accent colour"; chevron: true; onClicked: app.go("icons") }
                    Setting { icon: "preferences-desktop-effects"; title: "Effects and animations"; subtitle: "Blur, window animations"; chevron: true; onClicked: app.go("effects") }
                    Setting { icon: "preferences-system-windows"; title: "Window behaviour"; subtitle: "Snapping, focus, title bar buttons"; chevron: true; onClicked: app.go("windows") }
                    Setting { icon: "utilities-terminal"; title: "Terminal"; subtitle: "Greeting, text size"; chevron: true; onClicked: app.go("terminal") }
                }

                // ===== Taskbar =====
                Page {
                    Heading { text: "Top bar" }
                    Setting {
                        icon: "preferences-desktop-panel"
                        title: "Floating top bar"
                        subtitle: "Float with a small gap over the desktop; snaps to the edge when a window is maximised"
                        Toggle { on: app.panel.topfloating === "true"; onToggled: (v) => sh.run("panel top-floating " + (v ? "on" : "off"), () => app.refresh("panel")) }
                    }
                    Heading { text: "Dock" }
                    Setting {
                        icon: "preferences-desktop-taskbar"
                        title: "Dock behaviour"
                        subtitle: "How the dock reacts to windows"
                        Repeater {
                            model: [["always", "none", "Always show"], ["autohide", "autohide", "Auto-hide"], ["dodge", "dodgewindows", "Move out of the way"]]
                            delegate: Choice {
                                required property var modelData
                                text: modelData[2]
                                selected: app.panel.dock === modelData[1]
                                onClicked: sh.run("panel dock " + modelData[0], () => app.refresh("panel"))
                            }
                        }
                    }
                    Setting { icon: "view-app-grid"; title: "Pinned apps"; subtitle: "Drag apps onto the dock to pin them; right-click a dock icon to unpin"; chevron: false }
                    Heading { text: "Search" }
                    Setting { icon: "system-search"; title: "Search shortcut"; subtitle: "Meta+Space, or start typing on the desktop. Choose what search finds"; chevron: true; onClicked: app.go("search") }
                    Setting { icon: "preferences-desktop-effects"; title: "Hot corners and gestures"; subtitle: "Top-left corner opens Overview"; chevron: true; onClicked: app.go("corners") }
                }

                // ===== Apps =====
                Page {
                    Setting { icon: "system-software-install"; title: "Installed apps"; subtitle: "Install, update and remove apps"; chevron: true; onClicked: app.open("plasma-discover --mode installed") }
                    Setting { icon: "preferences-desktop-default-applications"; title: "Default apps"; subtitle: "Browser, email, file manager, terminal"; chevron: true; onClicked: app.go("defaults") }
                    Setting { icon: "system-run"; title: "Startup"; subtitle: "Apps that start when you sign in"; chevron: true; onClicked: app.go("startup") }
                    Setting {
                        id: wineRow
                        property bool installed: false
                        property bool busy: false
                        Component.onCompleted: app.pget("wine", "", j => wineRow.installed = !!j.installed)
                        icon: "application-x-ms-dos-executable"; title: "Windows apps"
                        subtitle: installed ? "Configure Wine for .exe and .msi programs"
                                  : busy ? "Installing… this downloads about 300 MB and can take a few minutes"
                                  : "Run .exe and .msi programs with Wine. Needs an internet connection to install."
                        chevron: installed
                        onClicked: if (installed) app.open("winecfg")
                        Button {
                            visible: !wineRow.installed
                            text: wineRow.busy ? "Installing…" : "Install"
                            primary: true
                            onClicked: if (!wineRow.busy) { wineRow.busy = true; app.pset("wine", "install", [], j => { wineRow.busy = false; wineRow.installed = !!j.ok; }); }
                        }
                    }
                }

                // ===== Accounts =====
                Page {
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 120
                        radius: 10
                        color: app.card
                        border.color: app.border
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 20
                            Kirigami.Avatar { Layout.preferredWidth: 80; Layout.preferredHeight: 80; source: kuser.faceIconUrl.toString() !== "" ? kuser.faceIconUrl : "file:///usr/share/pixmaps/twilightos-avatar.png"; name: kuser.fullName || kuser.loginName }
                            ColumnLayout {
                                spacing: 2
                                Label { text: kuser.fullName || kuser.loginName; font.pixelSize: 18; font.weight: Font.DemiBold }
                                Sub { text: kuser.loginName + "  ·  Local account" }
                            }
                        }
                    }
                    Setting { icon: "user-identity"; title: "Your info"; subtitle: "Name, picture, password"; chevron: true; onClicked: app.go("you") }
                    Setting { icon: "system-lock-screen"; title: "Sign-in options"; subtitle: "Lock screen, automatic locking"; chevron: true; onClicked: app.go("signin") }
                    Setting { icon: "system-users"; title: "Other users"; subtitle: "Add people who use this PC"; chevron: true; onClicked: app.go("users") }
                }

                // ===== Privacy & security =====
                Page {
                    Heading { text: "Screen lock" }
                    Setting {
                        icon: "system-lock-screen"
                        title: "Lock automatically"
                        subtitle: "After this many minutes without activity"
                        Repeater {
                            model: [[0, "Never"], [5, "5 min"], [10, "10 min"], [30, "30 min"]]
                            delegate: Choice {
                                required property var modelData
                                text: modelData[1]
                                selected: modelData[0] === 0 ? app.privacy.autolock === "false"
                                                             : (app.privacy.autolock !== "false" && +app.privacy.locktimeout === modelData[0])
                                onClicked: sh.run("locktimeout-set " + modelData[0], () => app.refresh("privacy"))
                            }
                        }
                    }
                    Heading { text: "Activity" }
                    Setting {
                        icon: "preferences-system-time"
                        title: "Remember recent files and apps"
                        subtitle: "Used by Start › Jump back in"
                        Toggle { on: app.privacy.recent !== "2"; onToggled: (v) => sh.run("recent-set " + (v ? "on" : "off"), () => app.refresh("privacy")) }
                    }
                    Setting {
                        icon: "edit-clear-history"
                        title: "Clear activity history"
                        subtitle: "Forget recent files and app usage"
                        Button { text: "Clear"; onClicked: sh.run("recent-clear") }
                    }
                    Heading { text: "Search" }
                    Setting {
                        icon: "system-search"
                        title: "Index file contents"
                        subtitle: "Faster file search, but uses memory and disk in the background"
                        Toggle { on: app.privacy.indexing === "true"; onToggled: (v) => sh.run("indexing-set " + (v ? "on" : "off"), () => app.refresh("privacy")) }
                    }
                    Heading { text: "Security" }
                    Setting { icon: "network-vpn"; title: "Firewall"; subtitle: "Allow or block network connections"; chevron: true; onClicked: app.go("firewall") }
                    Setting { icon: "security-high"; title: "Passwords and keys"; subtitle: "Saved passwords (KWallet)"; chevron: true; onClicked: app.go("wallet") }
                    Setting { icon: "preferences-system-windows"; title: "App permissions"; subtitle: "Flatpak app access to files, devices and network"; chevron: true; onClicked: app.go("permissions") }
                }

                // ===== Time & language =====
                Page {
                    Setting { icon: "preferences-system-time"; title: "Date & time"; subtitle: (app.time.tz || "") + (app.time.ntp === "yes" ? "  ·  Set automatically" : ""); chevron: true; onClicked: app.go("datetime") }
                    Setting { icon: "preferences-desktop-locale"; title: "Language & region"; subtitle: "Display language, formats"; chevron: true; onClicked: app.go("language") }
                    Setting { icon: "input-keyboard"; title: "Typing"; subtitle: "Keyboard layouts, spell checking"; chevron: true; onClicked: app.go("keyboard") }
                    Setting { icon: "preferences-desktop-accessibility"; title: "Accessibility"; subtitle: "Screen reader, sticky keys, zoom"; chevron: true; onClicked: app.go("access") }
                }

                // ===== Update =====
                Page {
                    QtObject {
                        id: upd
                        property var s: ({})
                        property string state: ""       // "", "checking", "installing"
                        property var packages: []
                        property var apps: []
                        property bool checked: false
                        readonly property bool busy: state !== ""
                        readonly property bool restart: !!s.restart
                        readonly property int count: packages.length + apps.length
                        // a new version of TwilightOS itself, as opposed to the apps and system under it
                        readonly property string release: { const p = packages.find(p => p.name === "twilightos-desktop"); return p ? p.new.replace(/-[^-]*$/, "") : ""; }
                        readonly property string title: state === "installing" ? "Installing updates…" : state === "checking" ? "Checking for updates…"
                                                      : release ? "TwilightOS " + release + " is ready"
                                                      : count > 0 ? count + (count === 1 ? " update available" : " updates available")
                                                      : restart ? "Restart to finish updating" : checked ? "You're up to date" : "TwilightOS Update"
                        readonly property string detail: state === "installing" ? (s.step || "Starting") + ". You can keep using the PC, but don't turn it off."
                                                       : s.error ? s.error : s.live ? "This is the live session. Updates are kept once TwilightOS is installed."
                                                       : release ? "A new version of TwilightOS" + (count > 1 ? ", and " + (count - 1) + (count === 2 ? " more update" : " more updates") : "") + ". Your files, apps and settings stay as they are."
                                                       : s.last ? "Last updated " + s.last : "The system and your apps, straight from Arch Linux and Flathub"
                        function check() {
                            state = "checking";
                            app.pget("updates", "check", j => { state = j.running ? "installing" : ""; s = j; packages = j.packages || []; apps = j.apps || []; checked = !j.error && !j.running; });
                        }
                        function install() {
                            state = "installing"; s = Object.assign({}, s, { step: "" });
                            app.pset("updates", "install", [], j => {
                                state = "";
                                if (j.ok) { packages = []; apps = []; checked = true; app.refresh("all"); }
                                app.pget("updates", "", r => s = r);
                            });
                        }
                    }
                    // also picks up an update that was started before this window was opened
                    Timer {
                        interval: 1500; repeat: true; triggeredOnStart: true
                        running: app.page === "update" && upd.state !== "checking" && (upd.state === "installing" || upd.s.last === undefined)
                        onTriggered: app.pget("updates", upd.state === "installing" ? "progress" : "", j => {
                            if (upd.state === "installing" && !j.running && !upd.s.running) return;     // password prompt still open
                            const was = upd.state === "installing" && upd.s.running && !j.running;
                            upd.s = Object.assign({ last: "" }, upd.s, j);
                            if (j.running) upd.state = "installing"; else if (was) { upd.state = ""; upd.packages = []; upd.apps = []; }
                            // opening the page looks for updates by itself, once
                            else if (upd.state === "" && !upd.checked && !j.live && !j.restart) upd.check();
                        })
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 110
                        radius: 10
                        color: app.card
                        border.color: app.border
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 18
                            Kirigami.Icon { source: "system-software-update"; Layout.preferredWidth: 52; Layout.preferredHeight: 52 }
                            ColumnLayout {
                                spacing: 2
                                Layout.fillWidth: true
                                Label { text: upd.title; font.pixelSize: 18; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                Sub { text: upd.detail; Layout.fillWidth: true; wrapMode: Text.WordWrap; maximumLineCount: 2 }
                            }
                            Spinner { visible: upd.busy; color: app.accent; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
                            // one button, so the keyboard stays on it from checking to installing
                            Button {
                                enabled: !upd.busy
                                opacity: enabled ? 1 : 0.45
                                text: upd.count > 0 ? "Update now" : "Check for updates"
                                primary: upd.count > 0 || !upd.restart
                                onClicked: if (upd.busy) return; else if (upd.count > 0) upd.install(); else upd.check()
                            }
                            Button { visible: !upd.busy && upd.restart && upd.count === 0; text: "Restart"; primary: upd.count === 0; onClicked: app.open("qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptReboot") }
                        }
                    }
                    Setting { icon: "edit-undo"; title: "Snapshots"; subtitle: "A snapshot of the system is kept from before each update (the last 10)"; chevron: false }
                    Setting { icon: "system-software-install"; title: "Get apps"; subtitle: "Browse and install apps in Discover"; chevron: true; onClicked: app.open("plasma-discover") }
                    Setting { icon: "help-about"; title: "About TwilightOS"; subtitle: (app.sys.product || "TwilightOS") + " " + (app.sys.version || ""); chevron: true; onClicked: app.page = "system" }
                    Heading { text: "What's new"; visible: upd.count > 0 }
                    Repeater {
                        model: upd.apps
                        delegate: Setting { required property var modelData; icon: "view-app-grid"; title: modelData; subtitle: "App"; chevron: false }
                    }
                    Repeater {
                        model: upd.packages
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.leftMargin: 18; Layout.rightMargin: 18
                            Label { text: modelData.name === "twilightos-desktop" ? "TwilightOS" : modelData.name; font.pixelSize: 13; Layout.fillWidth: true }
                            Sub { text: modelData.old + "  →  " + modelData.new }
                        }
                    }
                }
            }
        }
    }

    // =====================================================================
    // Detail pages. Each one loads its state from twilightos-settings-pages
    // and writes changes back through it, then reloads.
    // =====================================================================
    component SubPage: Page {
        id: spg
        property string pageId
        property string arg: app.subArg
        property var d: ({})
        property bool loaded: false
        function reload() { app.pget(pageId, arg, j => { spg.d = j; spg.loaded = true; }); }
        function set(key, args, after) { app.pset(pageId, key, args, j => { spg.reload(); if (after) after(j); }); }
        Component.onCompleted: reload()
    }
    // drop-down for long lists: options = [[value, text], ...]
    component Pick: QQC2.ComboBox {
        id: pk
        property var options: []
        property var current
        signal picked(var value)
        model: options.map(o => o[1])
        readonly property int found: options.findIndex(o => String(o[0]) === String(current))
        currentIndex: found >= 0 ? found : (current === "" || current === undefined ? 0 : -1)
        displayText: currentIndex >= 0 ? currentText : String(current)
        onActivated: (i) => { if (String(options[i][0]) !== String(current)) picked(options[i][0]); }
        Layout.preferredWidth: 240
        font.family: "Inter"
        // drawn here: the stock look keeps the colours it started with
        leftPadding: 12
        rightPadding: 34
        contentItem: Text { text: pk.displayText; color: app.textColor; font.family: "Inter"; font.pixelSize: 13; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
        indicator: Kirigami.Icon { x: pk.width - width - 10; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; source: "go-down"; isMask: true; color: app.subtext }
        background: Rectangle {
            implicitHeight: 34
            radius: 6
            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, pk.hovered ? 0.1 : 0.06)
            border.color: pk.activeFocus ? app.accent : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2)
            border.width: pk.activeFocus ? 2 : 1
        }
        delegate: QQC2.ItemDelegate {
            id: opt
            required property string modelData
            required property int index
            width: ListView.view ? ListView.view.width : implicitWidth
            height: 34
            highlighted: pk.highlightedIndex === index
            contentItem: Text {
                text: opt.modelData
                color: opt.highlighted ? app.accentText : app.textColor
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: opt.index === pk.currentIndex ? Font.DemiBold : Font.Normal
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            background: Rectangle { radius: 5; color: opt.highlighted ? app.accent : "transparent" }
        }
        popup: QQC2.Popup {
            y: pk.height + 2
            width: pk.width
            height: Math.min(contentItem.implicitHeight + 8, 320)
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: pk.popup.visible ? pk.delegateModel : null
                currentIndex: pk.highlightedIndex
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            }
            background: Rectangle { radius: 8; color: pal.window; border.color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2) }
        }
    }
    // a speaker or microphone row on the Sound page
    component DeviceRow: Setting {
        id: dr
        property var dev
        property string kind      // output | input
        property var pg           // the Sound page
        icon: kind === "output" ? (dev.muted ? "audio-volume-muted" : "audio-speakers") : (dev.muted ? "microphone-sensitivity-muted" : "audio-input-microphone")
        title: dev.desc
        subtitle: dev.default ? (kind === "output" ? "Sound plays here" : "Recording from here") : ""
        Button { visible: !dr.dev.default; text: "Use this"; onClicked: dr.pg.set("default-" + dr.kind, [dr.dev.name], () => app.refresh("sound")) }
        Slide {
            id: sl
            from: 0; to: 100; stepSize: 1
            value: dr.dev.vol
            Layout.preferredWidth: 180
            onPressedChanged: if (!pressed) dr.pg.set(dr.kind + "-volume", [dr.dev.name, Math.round(value)])
        }
        Label { text: Math.round(sl.value) + "%"; Layout.preferredWidth: 40; font.pixelSize: 13 }
        Button { text: dr.dev.muted ? "Unmute" : "Mute"; onClicked: dr.pg.set(dr.kind + "-mute", [dr.dev.name, !dr.dev.muted]) }
    }
    component Note: Sub { Layout.fillWidth: true; wrapMode: Text.WordWrap; Layout.topMargin: 4; Layout.bottomMargin: 4 }
    component Loading: Sub { text: "Loading…"; Layout.topMargin: 8 }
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
        Layout.preferredWidth: 220
        font.family: "Inter"
        leftPadding: 10
        rightPadding: 10
        color: enabled ? app.textColor : app.dim
        placeholderTextColor: app.dim
        selectionColor: app.accent
        selectedTextColor: app.accentText
        background: Rectangle {
            implicitHeight: 34
            radius: 6
            color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06)
            border.color: fld.activeFocus ? app.accent : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.2)
            border.width: fld.activeFocus ? 2 : 1
        }
    }

    readonly property var subTitles: ({
        about: "About", display: "Display", sound: "Sound", notifications: "Notifications", power: "Screen and sleep",
        bluetooth: "Bluetooth devices", mouse: "Mouse", touchpad: "Touchpad", keyboard: "Keyboard", printers: "Printers",
        phone: "Phone link", network: "Network properties", vpn: "VPN", proxy: "Proxy", start: "Start menu", theme: "Your theme", fonts: "Fonts", icons: "Icons",
        effects: "Effects and animations", windows: "Window behaviour", terminal: "Terminal", search: "Search", corners: "Hot corners",
        defaults: "Default apps", startup: "Startup apps", you: "Your info", signin: "Sign-in options", users: "Other users",
        firewall: "Firewall", wallet: "Passwords and keys", permissions: "App permissions", datetime: "Date & time",
        language: "Language & region", access: "Accessibility"
    })
    readonly property var subComponents: ({
        about: aboutPage, display: displayPage, sound: soundPage, notifications: notifyPage, power: powerPage,
        bluetooth: btPage, mouse: mousePage, touchpad: touchpadPage, keyboard: keyboardPage, printers: printersPage,
        phone: phonePage, network: networkPage, vpn: vpnPage, proxy: proxyPage, start: startPage, theme: themePage, fonts: fontsPage, icons: iconsPage,
        effects: effectsPage, windows: windowsPage, terminal: terminalPage, search: searchPage, corners: cornersPage, defaults: defaultsPage,
        startup: startupPage, you: youPage, signin: signinPage, users: usersPage, firewall: firewallPage,
        wallet: walletPage, permissions: permissionsPage, datetime: datetimePage, language: languagePage, access: accessPage
    })
    readonly property var minuteChoices: [[60, "1 minute"], [120, "2 minutes"], [300, "5 minutes"], [600, "10 minutes"],
                                          [900, "15 minutes"], [1800, "30 minutes"], [3600, "1 hour"], [0, "Never"]]
    function fileOf(url) { return decodeURIComponent(String(url).replace(/^file:\/\//, "")); }

    // ---------------- System ----------------
    Component {
        id: aboutPage
        SubPage {
            id: about
            pageId: "about"
            Setting {
                icon: "computer"; title: "Device name"; subtitle: "How this PC shows up on networks and to Bluetooth devices"
                Field { id: hostField; text: about.d.hostname || ""; onAccepted: renameBtn.clicked() }
                Button { id: renameBtn; text: "Rename"; primary: true; onClicked: about.set("rename", [hostField.text], () => app.refresh("sys")) }
            }
            Heading { text: "Device specifications" }
            Repeater {
                model: [["Processor", "cpu"], ["Cores", "cores"], ["Memory", "ram"], ["Graphics", "gpu"], ["Storage", "disk"],
                        ["Edition", "product"], ["Version", "version"], ["Kernel", "kernel"], ["Plasma", "plasma"]]
                delegate: Setting { required property var modelData; icon: ""; title: modelData[0]; Label { text: app.sys[modelData[1]] || "—"; font.pixelSize: 13 } }
            }
        }
    }

    Component {
        id: displayPage
        SubPage {
            id: disp
            pageId: "display"
            function change(key, name, value, old) {
                set(key, [name, value], j => { if (j.ok) app.askKeep(() => disp ? disp.set(key, [name, old]) : app.pset("display", key, [name, old])); });
            }
            Loading { visible: !disp.loaded }
            Note { visible: disp.loaded && (disp.d.outputs || []).length === 0; text: "No display information is available." }
            Repeater {
                model: disp.d.outputs || []
                delegate: ColumnLayout {
                    required property var modelData
                    readonly property var o: modelData
                    readonly property var cur: (o.sizes || []).find(s => s.size === o.size) || { rates: [] }
                    Layout.fillWidth: true
                    spacing: 4
                    Heading { text: o.name + (o.primary && (disp.d.outputs || []).length > 1 ? "  ·  Main display" : "") }
                    Setting {
                        icon: "preferences-desktop-display"; title: "Display resolution"; subtitle: "Bigger numbers fit more on screen"
                        Pick {
                            options: (o.sizes || []).map(s => [s.size, s.size.replace("x", " × ")])
                            current: o.size
                            onPicked: (v) => { const s = o.sizes.find(x => x.size === v); if (s) disp.change("mode", o.name, s.rates[0].id, o.modeId); }
                        }
                    }
                    Setting {
                        icon: "preferences-desktop-display"; title: "Refresh rate"; subtitle: "Higher is smoother"
                        Pick {
                            options: cur.rates.map(r => [r.id, r.hz.toFixed(r.hz % 1 ? 2 : 0) + " Hz"])
                            current: o.modeId
                            onPicked: (v) => disp.change("mode", o.name, v, o.modeId)
                        }
                    }
                    Setting {
                        icon: "zoom-in"; title: "Scale"; subtitle: "Size of text, apps and other items"
                        Repeater {
                            model: [1, 1.25, 1.5, 1.75, 2]
                            delegate: Choice {
                                required property var modelData
                                text: Math.round(modelData * 100) + "%"
                                selected: Math.abs(o.scale - modelData) < 0.01
                                onClicked: disp.set("scale", [o.name, modelData], () => app.refresh("display"))
                            }
                        }
                    }
                    Setting {
                        icon: "object-rotate-right"; title: "Display orientation"
                        Pick {
                            options: [["normal", "Landscape"], ["left", "Portrait"], ["right", "Portrait (flipped)"], ["inverted", "Landscape (flipped)"]]
                            current: o.rotation
                            onPicked: (v) => disp.change("rotation", o.name, v, o.rotation)
                        }
                    }
                    Setting {
                        visible: (disp.d.outputs || []).length > 1
                        icon: "video-display"; title: "Use this display"
                        Button { visible: !o.primary && o.enabled; text: "Make main display"; onClicked: disp.set("primary", [o.name, "1"]) }
                        Toggle { on: o.enabled; onToggled: (v) => disp.set("enabled", [o.name, v]) }
                    }
                }
            }
            Heading { text: "Night light" }
            Setting {
                icon: "redshift-status-on"; title: "Night light"; subtitle: "Warmer colours to help you sleep"
                Toggle { on: app.night; onToggled: (v) => sh.run("night-set " + v, () => app.refresh("display")) }
            }
        }
    }

    Component {
        id: soundPage
        SubPage {
            id: snd
            pageId: "sound"
            Heading { text: "Output" }
            Loading { visible: !snd.loaded }
            Repeater { model: snd.d.outputs || []; delegate: DeviceRow { required property var modelData; pg: snd; dev: modelData; kind: "output" } }
            Note { visible: snd.loaded && (snd.d.outputs || []).length === 0; text: "No speakers or headphones found." }
            Heading { text: "Input" }
            Repeater { model: snd.d.inputs || []; delegate: DeviceRow { required property var modelData; pg: snd; dev: modelData; kind: "input" } }
            Note { visible: snd.loaded && (snd.d.inputs || []).length === 0; text: "No microphone found." }
            Heading { text: "Apps" }
            Note { visible: (snd.d.apps || []).length === 0; text: "Apps playing sound show up here with their own volume." }
            Repeater {
                model: snd.d.apps || []
                delegate: Setting {
                    required property var modelData
                    icon: modelData.icon; title: modelData.name
                    Slide {
                        id: asl
                        from: 0; to: 100; stepSize: 1; value: modelData.vol
                        Layout.preferredWidth: 180
                        onPressedChanged: if (!pressed) snd.set("app-volume", [modelData.index, Math.round(value)])
                    }
                    Label { text: Math.round(asl.value) + "%"; Layout.preferredWidth: 40; font.pixelSize: 13 }
                    Button { text: modelData.muted ? "Unmute" : "Mute"; onClicked: snd.set("app-mute", [modelData.index, !modelData.muted]) }
                }
            }
            Button { text: "Refresh"; Layout.topMargin: 8; onClicked: snd.reload() }
        }
    }

    Component {
        id: notifyPage
        SubPage {
            id: nt
            pageId: "notifications"
            Setting {
                icon: "notifications-disabled"; title: "Do not disturb"; subtitle: "Silence pop-ups (they still go to the bell)"
                Toggle { on: !!nt.d.dnd; onToggled: (v) => nt.set("dnd", [v], () => app.refresh("qs")) }
            }
            Setting {
                icon: "preferences-desktop-notification-bell"; title: "Where pop-ups appear"
                Pick {
                    options: [["CloseToWidget", "Under the bell"], ["TopRight", "Top right"], ["BottomRight", "Bottom right"],
                              ["TopLeft", "Top left"], ["BottomLeft", "Bottom left"], ["TopCenter", "Top centre"], ["BottomCenter", "Bottom centre"]]
                    current: nt.d.position || "CloseToWidget"
                    onPicked: (v) => nt.set("position", [v])
                }
            }
            Setting {
                icon: "chronometer"; title: "Show pop-ups for"
                Repeater {
                    model: [[3000, "3 s"], [5000, "5 s"], [10000, "10 s"], [20000, "20 s"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: nt.d.timeout === modelData[0]; onClicked: nt.set("timeout", [modelData[0]]) }
                }
            }
            Setting { icon: "dialog-information"; title: "Low-priority notifications"; subtitle: "Show pop-ups for less important messages"
                Toggle { on: !!nt.d.lowPriority; onToggled: (v) => nt.set("lowPriority", [v]) } }
            Setting { icon: "dialog-warning"; title: "Urgent notifications over full-screen apps"
                Toggle { on: !!nt.d.critical; onToggled: (v) => nt.set("critical", [v]) } }
            Setting { icon: "document-save"; title: "Keep file transfer progress on screen"
                Toggle { on: !!nt.d.jobs; onToggled: (v) => nt.set("jobs", [v]) } }
            Setting { icon: "view-app-grid"; title: "Show counts on dock icons"
                Toggle { on: !!nt.d.badges; onToggled: (v) => nt.set("badges", [v]) } }
        }
    }

    Component {
        id: powerPage
        SubPage {
            id: pw
            pageId: "power"
            Loading { visible: !pw.loaded }
            Repeater {
                model: pw.loaded ? (pw.d.battery ? [["AC", "When plugged in"], ["Battery", "On battery"]] : [["AC", "Screen and sleep"]]) : []
                delegate: ColumnLayout {
                    required property var modelData
                    readonly property var p: (pw.d.profiles || {})[modelData[0]] || {}
                    Layout.fillWidth: true
                    spacing: 4
                    Heading { text: modelData[1] }
                    Setting { icon: "video-display"; title: "Turn off the screen after"
                        Pick { options: app.minuteChoices; current: p.screenOff; onPicked: (v) => pw.set("screenOff", [modelData[0], v]) } }
                    Setting { icon: "system-suspend"; title: "Put the PC to sleep after"
                        Pick { options: app.minuteChoices; current: p.sleep; onPicked: (v) => pw.set("sleep", [modelData[0], v]) } }
                    Setting { visible: !!pw.d.battery; icon: "computer-laptop"; title: "When I close the lid"
                        Pick { options: [[1, "Sleep"], [64, "Turn off the screen"], [8, "Shut down"], [0, "Do nothing"]]; current: p.lid
                               onPicked: (v) => pw.set("lid", [modelData[0], v]) } }
                    Setting { icon: "system-shutdown"; title: "When I press the power button"
                        Pick { options: [[16, "Ask what to do"], [1, "Sleep"], [8, "Shut down"], [64, "Turn off the screen"], [0, "Do nothing"]]
                               current: p.powerButton; onPicked: (v) => pw.set("powerButton", [modelData[0], v]) } }
                }
            }
        }
    }

    // ---------------- Devices ----------------
    Component {
        id: btPage
        SubPage {
            id: btp
            pageId: "bluetooth"
            property bool scanning: arg === "scan"
            Loading { visible: !btp.loaded; text: btp.scanning ? "Looking for devices…" : "Loading…" }
            Note { visible: btp.loaded && !btp.d.adapter; text: "No Bluetooth adapter was found on this PC." }
            Heading { visible: (btp.d.devices || []).length > 0; text: "Your devices" }
            Repeater {
                model: btp.d.devices || []
                delegate: Setting {
                    required property var modelData
                    icon: modelData.icon; title: modelData.name
                    subtitle: modelData.connected ? "Connected" : "Paired"
                    Button { text: modelData.connected ? "Disconnect" : "Connect"; onClicked: btp.set(modelData.connected ? "disconnect" : "connect", [modelData.mac]) }
                    Button { text: "Remove"; onClicked: btp.set("remove", [modelData.mac]) }
                }
            }
            Heading { visible: !!btp.d.adapter; text: "Add a device" }
            Setting {
                visible: !!btp.d.adapter
                icon: "list-add"; title: btp.scanning && !btp.loaded ? "Searching…" : "Find devices nearby"
                subtitle: btp.d.powered ? "Put your device in pairing mode first" : "Turn Bluetooth on first"
                Button { text: "Search"; primary: true; onClicked: { btp.scanning = true; btp.loaded = false; btp.arg = "scan"; btp.reload(); } }
            }
            Repeater {
                model: btp.d.found || []
                delegate: Setting {
                    required property var modelData
                    icon: "preferences-system-bluetooth"; title: modelData.name; subtitle: modelData.mac
                    Button { text: "Pair"; primary: true; onClicked: btp.set("pair", [modelData.mac]) }
                }
            }
        }
    }

    component InputPage: SubPage {
        id: inp
        property bool touchpad: pageId === "touchpad"
        Loading { visible: !inp.loaded }
        Note { visible: inp.loaded && (inp.d.devices || []).length === 0; text: inp.touchpad ? "No touchpad found." : "No mouse found." }
        Repeater {
            model: inp.d.devices || []
            delegate: ColumnLayout {
                required property var modelData
                readonly property var dv: modelData
                Layout.fillWidth: true
                spacing: 4
                Heading { text: dv.name }
                Setting {
                    icon: "input-mouse"; title: "Pointer speed"
                    Sub { text: "Slow" }
                    Slide { from: -1; to: 1; stepSize: 0.05; value: dv.speed; Layout.preferredWidth: 200
                                  onPressedChanged: if (!pressed) inp.set("speed", [dv.sysName, value.toFixed(2)]) }
                    Sub { text: "Fast" }
                }
                Setting { icon: "input-mouse"; title: "Enhance pointer precision"; subtitle: "Moving faster moves the pointer further"
                    Toggle { on: !dv.flat; onToggled: (v) => inp.set("flat", [dv.sysName, !v]) } }
                Setting {
                    visible: !inp.touchpad
                    icon: "input-mouse"; title: "Primary mouse button"
                    Choice { text: "Left"; selected: !dv.leftHanded; onClicked: inp.set("leftHanded", [dv.sysName, false]) }
                    Choice { text: "Right"; selected: dv.leftHanded; onClicked: inp.set("leftHanded", [dv.sysName, true]) }
                }
                Setting { visible: inp.touchpad; icon: "input-touchpad"; title: "Tap to click"
                    Toggle { on: dv.tap; onToggled: (v) => inp.set("tap", [dv.sysName, v]) } }
                Setting { visible: inp.touchpad && dv.supportsDwt; icon: "input-keyboard"; title: "Ignore the touchpad while typing"
                    Toggle { on: dv.dwt; onToggled: (v) => inp.set("dwt", [dv.sysName, v]) } }
                Setting { icon: "transform-move-vertical"; title: "Natural scrolling"; subtitle: "Content moves with your fingers, like on a phone"
                    Toggle { on: dv.natural; onToggled: (v) => inp.set("natural", [dv.sysName, v]) } }
                Setting {
                    icon: "transform-move-vertical"; title: "Scrolling speed"
                    Slide { from: 0.2; to: 3; stepSize: 0.1; value: dv.scroll; Layout.preferredWidth: 200
                                  onPressedChanged: if (!pressed) inp.set("scroll", [dv.sysName, value.toFixed(1)]) }
                }
            }
        }
        Heading { visible: !inp.touchpad; text: "Pointer" }
        Setting {
            visible: !inp.touchpad
            icon: "edit-select"; title: "Pointer size"
            Repeater {
                model: [[24, "Normal"], [32, "Large"], [48, "Larger"], [64, "Largest"]]
                delegate: Choice { required property var modelData; text: modelData[1]; selected: inp.d.cursorSize === modelData[0]; onClicked: inp.set("cursorSize", [modelData[0]]) }
            }
        }
    }
    Component { id: mousePage; InputPage { pageId: "mouse" } }
    Component { id: touchpadPage; InputPage { pageId: "touchpad" } }

    Component {
        id: keyboardPage
        SubPage {
            id: kb
            pageId: "keyboard"
            function nameOf(code) { const l = (kb.d.available || []).find(x => x.code === code); return l ? l.name : code; }
            Heading { text: "Keyboard layouts" }
            Note { text: "Switch between layouts with Meta+Alt+K." }
            Repeater {
                model: kb.d.layouts || []
                delegate: Setting {
                    required property var modelData
                    required property int index
                    icon: "input-keyboard"; title: kb.nameOf(modelData); subtitle: index === 0 ? "Default" : ""
                    Button { visible: index > 0; text: "Make default"; onClicked: { const l = kb.d.layouts.slice(); l.splice(index, 1); l.unshift(modelData); kb.set("layouts", [l.join(",")]); } }
                    Button { visible: (kb.d.layouts || []).length > 1; text: "Remove"; onClicked: kb.set("layouts", [kb.d.layouts.filter(x => x !== modelData).join(",")]) }
                }
            }
            Setting {
                icon: "list-add"; title: "Add a layout"
                Pick { id: addLayout; options: (kb.d.available || []).map(l => [l.code, l.name]); current: ""; Layout.preferredWidth: 280 }
                Button { text: "Add"; primary: true
                         onClicked: { const c = kb.d.available[addLayout.currentIndex].code; if (!kb.d.layouts.includes(c)) kb.set("layouts", [kb.d.layouts.concat([c]).join(",")]); } }
            }
            Heading { text: "Typing" }
            Setting {
                icon: "chronometer"; title: "Repeat delay"; subtitle: "How long to hold a key before it repeats"
                Sub { text: "Short" }
                Slide { from: 150; to: 1000; stepSize: 25; value: kb.d.delay || 600; Layout.preferredWidth: 200
                              onPressedChanged: if (!pressed) kb.set("delay", [Math.round(value)]) }
                Sub { text: "Long" }
            }
            Setting {
                icon: "chronometer"; title: "Repeat rate"
                Sub { text: "Slow" }
                Slide { from: 5; to: 60; stepSize: 1; value: kb.d.rate || 25; Layout.preferredWidth: 200
                              onPressedChanged: if (!pressed) kb.set("rate", [Math.round(value)]) }
                Sub { text: "Fast" }
            }
            Setting {
                icon: "input-keyboard"; title: "Num Lock when signing in"
                Repeater {
                    model: [["0", "On"], ["1", "Off"], ["2", "Leave as is"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: String(kb.d.numlock) === modelData[0]; onClicked: kb.set("numlock", [modelData[0]]) }
                }
            }
        }
    }

    Component {
        id: printersPage
        SubPage {
            id: pr
            pageId: "printers"
            Loading { visible: !pr.loaded }
            Note { visible: pr.loaded && !pr.d.installed; text: "Printing support isn't installed on this PC." }
            Note { visible: !!pr.d.installed && (pr.d.printers || []).length === 0; text: "No printers yet. Printers on your network show up below." }
            Repeater {
                model: pr.d.printers || []
                delegate: Setting {
                    required property var modelData
                    icon: "printer"; title: modelData.name
                    subtitle: (modelData.default ? "Default  ·  " : "") + (modelData.state === "idle" ? "Ready" : modelData.state === "printing" ? "Printing" : "Stopped")
                    Button { visible: !modelData.default; text: "Set as default"; onClicked: pr.set("default", [modelData.name]) }
                    Button { text: "Print test page"; onClicked: pr.set("test", [modelData.name]) }
                    Button { text: "Remove"; onClicked: pr.set("remove", [modelData.name]) }
                }
            }
            Heading { visible: (pr.d.found || []).length > 0; text: "Found on your network" }
            Repeater {
                model: pr.d.found || []
                delegate: Setting {
                    required property var modelData
                    icon: "printer-network"; title: modelData.name
                    Button { text: "Add"; primary: true; onClicked: pr.set("add", [modelData.name]) }
                }
            }
            Button { visible: !!pr.d.installed; text: "Refresh"; Layout.topMargin: 8; onClicked: pr.reload() }
        }
    }

    Component {
        id: phonePage
        SubPage {
            id: ph2
            pageId: "phone"
            Note { text: "Install KDE Connect on your phone (Android or iPhone) and connect both to the same Wi-Fi. Your phone then shows up here." }
            Loading { visible: !ph2.loaded }
            Note { visible: ph2.loaded && !ph2.d.installed; text: "Phone link isn't installed on this PC." }
            Repeater {
                model: ph2.d.devices || []
                delegate: Setting {
                    required property var modelData
                    icon: "smartphone"; title: modelData.name
                    subtitle: (modelData.paired ? "Paired" : "Not paired") + (modelData.reachable ? "  ·  Nearby" : "  ·  Not nearby")
                    Button { visible: modelData.paired && modelData.reachable; text: "Ring"; onClicked: ph2.set("ring", [modelData.id]) }
                    Button { text: modelData.paired ? "Unpair" : "Pair"; primary: !modelData.paired; onClicked: ph2.set(modelData.paired ? "unpair" : "pair", [modelData.id]) }
                }
            }
            Button { text: "Refresh"; Layout.topMargin: 8; onClicked: ph2.reload() }
        }
    }

    // ---------------- Network ----------------
    Component {
        id: networkPage
        SubPage {
            id: net
            pageId: "network"
            property bool picked: false
            onDChanged: {   // opened from "Properties": show the connection in use
                if (!picked && !arg && d.connections) {
                    picked = true;
                    const a = d.connections.find(c => c.active);
                    if (a) { arg = a.uuid; reload(); }
                }
            }
            readonly property var det: d.detail || null
            Heading { text: "Saved connections" }
            Repeater {
                model: net.d.connections || []
                delegate: Setting {
                    required property var modelData
                    icon: modelData.type.indexOf("wireless") >= 0 ? "network-wireless" : modelData.type === "ethernet" || modelData.type.indexOf("ethernet") >= 0 ? "network-wired" : "network-vpn"
                    title: modelData.name
                    subtitle: (modelData.active ? "Connected" : "Saved") + (net.arg === modelData.uuid ? "  ·  Shown below" : "")
                    chevron: true
                    onClicked: { net.arg = modelData.uuid; net.reload(); }
                }
            }
            ColumnLayout {
                visible: !!net.det
                Layout.fillWidth: true
                spacing: 4
                Heading { text: net.det ? net.det.name : "" }
                Setting { icon: "network-connect"; title: "Connect automatically when in range"
                    Toggle { on: !!(net.det && net.det.autoconnect); onToggled: (v) => net.set("autoconnect", [net.arg, v ? "yes" : "no"]) } }
                Setting {
                    icon: "network-limited"; title: "Metered connection"; subtitle: "Apps may use less data on this network"
                    Repeater {
                        model: [["yes", "On"], ["no", "Off"], ["unknown", "Automatic"]]
                        delegate: Choice { required property var modelData; text: modelData[1]
                                           selected: !!net.det && String(net.det.metered).indexOf(modelData[0]) === 0
                                           onClicked: net.set("metered", [net.arg, modelData[0]]) }
                    }
                }
                Setting {
                    icon: "network-server"; title: "IP assignment"
                    Choice { text: "Automatic (DHCP)"; selected: !!net.det && net.det.method !== "manual"; onClicked: net.set("ip", [net.arg, "auto"]) }
                    Choice { text: "Manual"; selected: !!net.det && net.det.method === "manual"; onClicked: manualIp.visible = true }
                }
                Setting {
                    id: manualIp
                    visible: !!net.det && net.det.method === "manual"
                    icon: ""; title: "Address and gateway"
                    Field { id: ipAddr; placeholderText: "192.168.1.20/24"; text: net.det ? net.det.address : ""; Layout.preferredWidth: 160 }
                    Field { id: ipGw; placeholderText: "192.168.1.1"; text: net.det ? net.det.gateway : ""; Layout.preferredWidth: 140 }
                    Button { text: "Save"; primary: true; onClicked: net.set("ip", [net.arg, "manual", ipAddr.text, ipGw.text]) }
                }
                Setting {
                    icon: "network-server-database"; title: "DNS servers"; subtitle: "Leave empty to use the network's own"
                    Field { id: dnsField; placeholderText: "1.1.1.1 8.8.8.8"; text: net.det ? net.det.dns : "" }
                    Button { text: "Save"; onClicked: net.set("dns", [net.arg, dnsField.text]) }
                }
                Heading { text: "Properties" }
                Repeater {
                    model: [["IPv4 address", "liveAddress"], ["Gateway", "liveGateway"], ["DNS", "liveDns"], ["Physical address (MAC)", "mac"]]
                    delegate: Setting { required property var modelData; icon: ""; title: modelData[0]; Label { text: (net.det && net.det[modelData[1]]) || "—"; font.pixelSize: 13 } }
                }
                RowLayout {
                    Layout.topMargin: 8
                    spacing: 8
                    Button { text: "Connect"; onClicked: net.set("up", [net.arg], () => app.refresh("net")) }
                    Button { text: "Disconnect"; onClicked: net.set("down", [net.arg], () => app.refresh("net")) }
                    Button { text: "Forget"; onClicked: net.set("forget", [net.arg], () => { net.arg = ""; app.refresh("net"); }) }
                }
            }
        }
    }

    Component {
        id: vpnPage
        SubPage {
            id: vpn
            pageId: "vpn"
            Note { visible: vpn.loaded && (vpn.d.vpns || []).length === 0; text: "No VPNs yet. Add one from a WireGuard (.conf) or OpenVPN (.ovpn) file from your VPN provider." }
            Repeater {
                model: vpn.d.vpns || []
                delegate: Setting {
                    required property var modelData
                    icon: "network-vpn"; title: modelData.name
                    subtitle: (modelData.type === "wireguard" ? "WireGuard" : "OpenVPN") + (modelData.active ? "  ·  Connected" : "")
                    Toggle { on: modelData.active; onToggled: (v) => vpn.set(v ? "up" : "down", [modelData.uuid], () => app.refresh("net")) }
                    Button { text: "Remove"; onClicked: vpn.set("forget", [modelData.uuid]) }
                }
            }
            Setting {
                icon: "list-add"; title: "Add a VPN"; subtitle: "Choose the configuration file from your VPN provider"
                Button { text: "Choose file…"; primary: true; onClicked: vpnFile.open() }
            }
            Dialogs.FileDialog {
                id: vpnFile
                nameFilters: ["VPN configuration (*.conf *.ovpn)"]
                onAccepted: vpn.set("import", [app.fileOf(selectedFile)])
            }
        }
    }

    Component {
        id: proxyPage
        SubPage {
            id: px
            pageId: "proxy"
            Setting {
                icon: "preferences-system-network-proxy"; title: "Use a proxy server"
                Repeater {
                    model: [["0", "Off"], ["1", "Manual"], ["2", "Setup script"], ["4", "From environment"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: String(px.d.type) === modelData[0]; onClicked: px.set("type", [modelData[0]]) }
                }
            }
            Setting {
                visible: String(px.d.type) === "1"
                icon: "network-server"; title: "Proxy server"; subtitle: "Address and port, e.g. proxy.example.com 8080"
                Field { id: pxHost; text: px.d.http || ""; placeholderText: "proxy.example.com 8080" }
                Field { id: pxNo; text: px.d.noProxy || ""; placeholderText: "Don't use for: localhost,.local"; Layout.preferredWidth: 200 }
                Button { text: "Save"; primary: true; onClicked: px.set("manual", [pxHost.text, pxNo.text]) }
            }
            Setting {
                visible: String(px.d.type) === "2"
                icon: "text-x-script"; title: "Script address"
                Field { id: pxPac; text: px.d.pac || ""; placeholderText: "http://example.com/proxy.pac"; Layout.preferredWidth: 300 }
                Button { text: "Save"; primary: true; onClicked: px.set("pac", [pxPac.text]) }
            }
            Note { text: "KDE apps use this setting. Firefox has its own proxy setting under Settings › Network Settings (\"Use system proxy settings\")." }
        }
    }

    // ---------------- Personalisation ----------------
    // Make or change a theme. Nothing on the desktop changes until it is saved.
    Component {
        id: themePage
        Page {
            id: thp
            readonly property var old: app.customThemes.find(t => t.id === app.subArg) || null
            property string scheme: "Twilight"
            property string accent: "#f2683a"
            property string scene: "mountains"
            property string time: "sunset"
            property string image: ""
            property string error: ""
            property bool saving: false
            readonly property bool dark: app.isDark(scheme)
            readonly property string file: scene === "picture" ? image : app.sceneFile(scene, time)
            // opened by a link, the page can be here before the current look is known
            property bool filled: false
            readonly property bool known: app.start.scene !== undefined && app.theme.scheme !== undefined && (app.subArg === "" || old !== null)
            onKnownChanged: fill()
            Component.onCompleted: { fill(); thName.forceActiveFocus(); }
            function fill() {
                if (filled || !known) return;
                filled = true;
                const from = old || { name: "", scheme: app.theme.scheme || "Twilight", accent: app.accentHex(), scene: app.start.scene || "picture", time: app.start.skyTime || "auto", wall: app.start.image || app.themes[0].wall };
                scheme = ["TwilightLight", "NeutralDark", "NeutralLight"].includes(from.scheme) ? from.scheme : "Twilight";
                accent = from.accent; scene = from.scene; time = from.time;
                if (from.scene === "picture") image = from.wall;
                thName.text = from.name;
            }
            function save() {
                if (saving) return;
                saving = true; error = "";
                const name = thName.text.trim() || "My theme";
                const look = { name: name, scheme: scheme, accent: accent, scene: scene, time: time };
                sh.run("theme-save " + [old ? old.id : "", name, scheme, app.hexRgb(accent), scene === "picture" ? image : scene, time].map(app.q).join(" "), id => {
                    saving = false;
                    if (!/^custom-[0-9]+$/.test(id)) { error = "The theme couldn't be saved. Check that the picture still exists."; return; }
                    look.id = id;
                    look.wall = scene === "picture" ? image : app.sceneFile(scene, time);
                    app.setTheme(look);
                    app.refresh("start");
                    app.sub = "";
                });
            }
            // what it will look like: desktop, a window and the dock
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 270
                radius: 10
                color: app.card
                clip: true
                Image { anchors.fill: parent; anchors.margins: 1; source: thp.file ? app.fileUrl(thp.file) : ""; fillMode: Image.PreserveAspectCrop; sourceSize.width: 1000; asynchronous: true }
                Rectangle {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -14
                    width: 330; height: 164; radius: 9
                    color: app.surface(thp.scheme)
                    border.color: Qt.rgba(0.5, 0.5, 0.5, 0.3)
                    readonly property color ink: thp.dark ? "#f1eee6" : "#1b1b1f"
                    id: win
                    Label { x: 18; y: 14; width: 290; elide: Text.ElideRight; textFormat: Text.PlainText; text: thName.text.trim() || "My theme"; color: win.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Rectangle { x: 18; y: 46; width: 200; height: 7; radius: 3.5; color: win.ink; opacity: 0.35 }
                    Rectangle { x: 18; y: 62; width: 256; height: 7; radius: 3.5; color: win.ink; opacity: 0.2 }
                    Rectangle { x: 18; y: 86; width: 294; height: 26; radius: 6; color: thp.accent; opacity: 0.22 }
                    Rectangle { x: 26; y: 96; width: 120; height: 7; radius: 3.5; color: thp.accent }
                    Rectangle { x: 18; y: 124; width: 78; height: 26; radius: 6; color: thp.accent
                        Rectangle { anchors.centerIn: parent; width: 40; height: 6; radius: 3; color: app.inkOn(thp.accent) } }
                    Rectangle { x: 104; y: 124; width: 78; height: 26; radius: 6; color: "transparent"; border.color: win.ink; opacity: 0.35 }
                }
                Rectangle {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
                    width: 172; height: 30; radius: 9
                    color: app.surface(thp.scheme)
                    Row {
                        anchors.centerIn: parent; spacing: 12
                        Repeater { model: 5; Rectangle { required property int index; width: 18; height: 18; radius: 5; color: index === 0 ? thp.accent : win.ink; opacity: index === 0 ? 1 : 0.25 } }
                    }
                }
            }
            Setting {
                icon: "document-edit"; title: "Name"
                Field { id: thName; Layout.preferredWidth: 280; maximumLength: 40; placeholderText: "My theme"; onAccepted: thp.save() }
            }
            Setting {
                icon: "weather-clear-night"; title: "Light or dark"
                Choice { text: "Dark"; selected: thp.dark; onClicked: thp.scheme = app.isNeutral(thp.scheme) ? "NeutralDark" : "Twilight" }
                Choice { text: "Light"; selected: !thp.dark; onClicked: thp.scheme = app.isNeutral(thp.scheme) ? "NeutralLight" : "TwilightLight" }
            }
            Setting {
                icon: "preferences-desktop-color"; title: "Accent colour"
                Repeater {
                    id: swatches
                    model: ["#f2683a", "#f3b651", "#6c8cff", "#5eb7d0", "#5fd39b", "#a46bff", "#ff6b81"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 26; height: 26; radius: 13
                        color: modelData
                        border.width: 2
                        border.color: thp.accent === modelData || activeFocus ? app.textColor : "transparent"
                        activeFocusOnTab: true
                        Keys.onSpacePressed: thp.accent = modelData
                        Keys.onReturnPressed: thp.accent = modelData
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: thp.accent = modelData }
                    }
                }
                Rectangle { visible: swatches.model.indexOf(thp.accent) < 0; width: 26; height: 26; radius: 13; color: thp.accent; border.width: 2; border.color: app.textColor }
                Button { text: "Custom…"; onClicked: app.pickColour(thp.accent, c => thp.accent = c) }
            }
            Heading { text: "Background" }
            Flow {
                Layout.fillWidth: true
                spacing: 10
                Repeater {
                    model: [["mountains", "Mountains"], ["dunes", "Dunes"], ["ocean", "Ocean"], ["forest", "Forest"], ["city", "City"], ["picture", "Your picture…"]]
                    delegate: Rectangle {
                        id: bgc
                        required property var modelData
                        readonly property bool on: thp.scene === modelData[0]
                        function choose() { if (modelData[0] === "picture") app.pickPicture(p => { thp.image = p; thp.scene = "picture"; }); else thp.scene = modelData[0]; }
                        width: 150; height: 112; radius: 10
                        color: app.card
                        border.width: on || activeFocus ? 2 : 1
                        border.color: on ? app.accent : activeFocus ? app.textColor : bgArea.containsMouse ? app.subtext : app.border
                        activeFocusOnTab: true
                        Keys.onSpacePressed: choose()
                        Keys.onReturnPressed: choose()
                        Image {
                            x: 5; y: 5; width: parent.width - 10; height: 76
                            source: bgc.modelData[0] !== "picture" ? app.fileUrl(app.sceneFile(bgc.modelData[0], thp.time)) : thp.image ? app.fileUrl(thp.image) : ""
                            fillMode: Image.PreserveAspectCrop; sourceSize.width: 300; asynchronous: true
                        }
                        Kirigami.Icon { visible: bgc.modelData[0] === "picture" && !thp.image; x: (parent.width - width) / 2; y: 29; width: 28; height: 28; source: "preferences-desktop-wallpaper"; isMask: true; color: app.subtext }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; y: 87; text: bgc.modelData[1]; font.pixelSize: 12; font.weight: bgc.on ? Font.DemiBold : Font.Normal }
                        MouseArea { id: bgArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bgc.choose() }
                    }
                }
            }
            Setting {
                visible: thp.scene !== "picture"
                icon: "preferences-system-time"; title: "Time of day"; subtitle: thp.time === "auto" ? "Changes through the day" : ""
                Repeater {
                    model: [["auto", "Follow the clock"], ["dawn", "Dawn"], ["day", "Day"], ["sunset", "Sunset"], ["night", "Night"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: thp.time === modelData[0]; onClicked: thp.time = modelData[0] }
                }
            }
            Label { visible: thp.error !== ""; text: thp.error; color: "#e5484d"; font.pixelSize: 13; Layout.fillWidth: true; wrapMode: Text.WordWrap }
            RowLayout {
                Layout.topMargin: 10
                spacing: 8
                Button { text: thp.saving ? "Saving…" : thp.old ? "Save and use" : "Create and use"; primary: true; onClicked: thp.save() }
                Button { text: "Cancel"; onClicked: app.sub = "" }
                Item { Layout.fillWidth: true }
                DangerButton { visible: thp.old !== null; label: "Delete theme"; confirm: "Click again to delete"; onConfirmed: sh.run("theme-delete " + thp.old.id, () => { app.loadThemes(); app.sub = ""; }) }
            }
        }
    }
    Component {
        id: startPage
        Page {
            id: stp
            readonly property string scene: app.start.scene || "mountains"
            readonly property string sky: app.start.skyTime || "auto"
            readonly property var places: String(app.start.places || "").split(",").filter(p => p)
            Component.onCompleted: app.refresh("start")
            // the background as the menu shows it
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 190
                clip: true
                Image {
                    source: app.fileUrl(stp.scene !== "picture" ? app.sceneFile(stp.scene, stp.sky) : app.start.image || app.themes[0].wall)
                    fillMode: Image.PreserveAspectCrop
                    width: parent.width
                    height: Math.max(parent.height, status === Image.Ready ? width * implicitHeight / Math.max(1, implicitWidth) : 0)
                    y: (parent.height - height) * (stp.scene === "picture" ? 0.3 : 0.55)
                    sourceSize.width: 1000
                    asynchronous: true
                }
            }
            Setting {
                icon: "computer"; title: "Match the desktop background"; subtitle: "The start menu, desktop and lock screen share one background"
                Toggle {
                    on: app.start.match !== "false"
                    onToggled: (v) => {
                        app.setStart("match", v);
                        if (v) app.setBackground(stp.scene === "picture" && app.start.image ? app.start.image : stp.scene);
                    }
                }
            }
            Setting {
                icon: "preferences-desktop-wallpaper"; title: "Your own picture"; subtitle: stp.scene === "picture" ? app.fileName(app.start.image) : "Use any picture instead of a scene"
                Button { text: "Choose…"; onClicked: app.pickPicture(p => app.setBackground(p)) }
            }
            Setting {
                icon: "preferences-desktop-wallpaper"; title: "Scene"
                Repeater {
                    model: [["mountains", "Mountains"], ["dunes", "Dunes"], ["ocean", "Ocean"], ["forest", "Forest"], ["city", "City"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: stp.scene === modelData[0]; onClicked: app.setBackground(modelData[0]) }
                }
            }
            Setting {
                icon: "preferences-system-time"; title: "Time of day"
                Repeater {
                    model: [["auto", "Follow the clock"], ["dawn", "Dawn"], ["day", "Day"], ["sunset", "Sunset"], ["night", "Night"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: stp.sky === modelData[0]; onClicked: { app.start = Object.assign({}, app.start, { skyTime: modelData[0] }); if (stp.scene === "picture") app.setStart("skyTime", modelData[0]); else sh.run("background " + stp.scene + " " + modelData[0]); } }
                }
            }
            Setting {
                icon: "view-app-grid"; title: "App icon size"
                Repeater {
                    model: [["small", "Small"], ["medium", "Medium"], ["large", "Large"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: (app.start.iconSize || "medium") === modelData[0]; onClicked: app.setStart("iconSize", modelData[0]) }
                }
            }
            Setting {
                icon: "go-home"; title: "Opens on"
                Repeater {
                    model: [["favourites", "Favourites"], ["all", "All apps"], ["recent", "Recent"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: (app.start.firstTab || "favourites") === modelData[0]; onClicked: app.setStart("firstTab", modelData[0]) }
                }
            }
            Setting {
                icon: "user-identity"; title: "Greeting"; subtitle: "Good morning, with your first name"
                Toggle { on: app.start.greeting !== "false"; onToggled: (v) => app.setStart("greeting", v) }
            }
            Heading { text: "Folders in the menu" }
            Repeater {
                model: [["home", "Home"], ["documents", "Documents"], ["downloads", "Downloads"], ["pictures", "Pictures"], ["music", "Music"], ["videos", "Videos"]]
                delegate: Setting {
                    required property var modelData
                    title: modelData[1]
                    Toggle {
                        on: stp.places.includes(modelData[0])
                        onToggled: (v) => app.setStart("places", v ? stp.places.concat([modelData[0]]).join(",") : stp.places.filter(p => p !== modelData[0]).join(","))
                    }
                }
            }
            Note { text: "Drag favourites in the menu to rearrange them, and right-click an app for more." }
        }
    }

    Component {
        id: fontsPage
        SubPage {
            id: fn
            pageId: "fonts"
            Setting {
                icon: "preferences-desktop-font"; title: "Interface font"
                Pick { id: uiFam; options: (fn.d.families || []).map(f => [f, f]); current: fn.d.ui; onPicked: (v) => fn.set("ui", [v, fn.d.uiSize]) }
                Pick { options: [8, 9, 10, 11, 12, 13, 14, 16].map(s => [s, s + " pt"]); current: fn.d.uiSize; Layout.preferredWidth: 90; onPicked: (v) => fn.set("ui", [fn.d.ui, v]) }
            }
            Setting {
                icon: "utilities-terminal"; title: "Fixed-width font"; subtitle: "Terminal and code"
                Pick { options: (fn.d.monoFamilies || []).map(f => [f, f]); current: fn.d.mono; onPicked: (v) => fn.set("mono", [v, fn.d.monoSize]) }
                Pick { options: [8, 9, 10, 11, 12, 13, 14, 16].map(s => [s, s + " pt"]); current: fn.d.monoSize; Layout.preferredWidth: 90; onPicked: (v) => fn.set("mono", [fn.d.mono, v]) }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 8
                implicitHeight: 90
                radius: 8
                color: app.card
                border.color: app.border
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    Text { text: "The quick brown fox jumps over the lazy dog"; color: app.textColor; font.family: fn.d.ui || "Inter"; font.pointSize: fn.d.uiSize || 10 }
                    Text { text: "0123456789  {}  =>  // fixed width"; color: app.subtext; font.family: fn.d.mono || "monospace"; font.pointSize: fn.d.monoSize || 10 }
                }
            }
        }
    }

    Component {
        id: iconsPage
        SubPage {
            id: ic
            pageId: "icons"
            Repeater {
                model: ic.d.themes || []
                delegate: Setting {
                    required property var modelData
                    icon: "preferences-desktop-icons"; title: modelData.name
                    subtitle: modelData.id === "TwilightOS" ? "Every app in the accent colour" : modelData.id === "TwilightOS-Colour" ? "Every app in a colour of its own" : ""
                    chevron: modelData.id !== ic.d.current
                    Kirigami.Icon { visible: modelData.id === ic.d.current; source: "checkmark"; isMask: true; color: app.accent; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                    onClicked: if (modelData.id !== ic.d.current) ic.set("theme", [modelData.id])
                }
            }
        }
    }

    Component {
        id: effectsPage
        SubPage {
            id: fx
            pageId: "effects"
            Setting {
                icon: "preferences-desktop-effects"; title: "Animations"
                Repeater {
                    model: [[0, "Off"], [0.4, "Fast"], [0.7, "Normal"], [1.5, "Slow"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: {
                        const a = fx.d.animation ?? 0.7;      // the choice closest to the real value
                        return modelData[0] === (a <= 0 ? 0 : a < 0.55 ? 0.4 : a <= 1.1 ? 0.7 : 1.5);
                    } onClicked: fx.set("animation", [modelData[0]]) }
                }
            }
            Repeater {
                model: [["blur", "Blur behind panels and menus", "Looks nicer, uses more memory and graphics power"],
                        ["translucency", "Translucent windows while moving", ""],
                        ["magiclamp", "Magic lamp when minimising", "macOS-style"],
                        ["wobbly", "Wobbly windows", "Windows wobble while you drag them"],
                        ["dim", "Dim the screen for password prompts", ""],
                        ["shake", "Shake the pointer to find it", "The pointer grows while you shake the mouse"]]
                delegate: Setting {
                    required property var modelData
                    icon: "preferences-desktop-effects"; title: modelData[1]; subtitle: modelData[2]
                    Toggle { on: !!fx.d[modelData[0]]; onToggled: (v) => fx.set(modelData[0], [v]) }
                }
            }
        }
    }

    Component {
        id: terminalPage
        SubPage {
            id: term
            pageId: "terminal"
            Setting { icon: "utilities-terminal"; title: "Show the system summary"; subtitle: "The logo and PC details when a terminal opens"
                Toggle { on: !!term.d.greeting; onToggled: (v) => term.set("greeting", [v]) } }
            Setting { icon: "preferences-desktop-font"; title: "Text size"; subtitle: "For terminals you open from now on"
                Repeater {
                    model: [10, 11, 12, 14, 16]
                    delegate: Choice { required property int modelData; text: String(modelData); selected: term.d.size === modelData
                                       onClicked: term.set("size", [modelData]) }
                } }
            Sub { text: "Colours follow your theme and accent colour." ; Layout.leftMargin: 4 }
        }
    }
    Component {
        id: windowsPage
        SubPage {
            id: wn
            pageId: "windows"
            Setting { icon: "window"; title: "Activate windows"
                Choice { text: "On click"; selected: wn.d.focus === "ClickToFocus"; onClicked: wn.set("focus", ["ClickToFocus"]) }
                Choice { text: "On hover"; selected: wn.d.focus === "FocusFollowsMouse"; onClicked: wn.set("focus", ["FocusFollowsMouse"]) } }
            Setting { icon: "window-maximize"; title: "Drag a window to the top to maximise it"
                Toggle { on: !!wn.d.dragMax; onToggled: (v) => wn.set("dragMax", [v]) } }
            Setting { icon: "view-split-left-right"; title: "Snap windows"; subtitle: "Drag a window to a side or corner to fill that part of the screen (also Meta+arrow keys)"
                Toggle { on: !!wn.d.snap; onToggled: (v) => wn.set("snap", [v]) } }
            Setting { icon: "window"; title: "Double-click a title bar to"
                Pick { options: [["Maximize", "Maximise"], ["Minimize", "Minimise"], ["Shade", "Roll up"], ["Nothing", "Do nothing"]]
                       current: wn.d.doubleClick; onPicked: (v) => wn.set("doubleClick", [v]) } }
            Setting { icon: "window-close"; title: "Window buttons"
                Choice { text: "Lines"; selected: wn.d.lamps === false; onClicked: wn.set("lamps", [false]) }
                Choice { text: "Lamps"; selected: !!wn.d.lamps; onClicked: wn.set("lamps", [true]) } }
            Setting { icon: "window-close"; title: "Window buttons on the left"; subtitle: "Close, minimise and maximise on the left, like macOS"
                Toggle { on: !!wn.d.buttonsLeft; onToggled: (v) => wn.set("buttonsLeft", [v]) } }
            Setting { icon: "window-maximize"; title: "Hide title bars of maximised windows"
                Toggle { on: !!wn.d.borderless; onToggled: (v) => wn.set("borderless", [v]) } }
        }
    }

    Component {
        id: searchPage
        SubPage {
            id: se
            pageId: "search"
            Setting { icon: "system-search"; title: "Start typing on the desktop to search"; subtitle: "Or press Meta+Space anywhere"
                Toggle { on: !!se.d.typeToSearch; onToggled: (v) => se.set("typeToSearch", [v]) } }
            Heading { text: "What search finds" }
            Repeater {
                model: se.d.runners || []
                delegate: Setting {
                    required property var modelData
                    icon: "system-search"; title: modelData.name
                    Toggle { on: modelData.on; onToggled: (v) => se.set("runner", [modelData.id, v]) }
                }
            }
        }
    }

    Component {
        id: cornersPage
        SubPage {
            id: hc
            pageId: "corners"
            Note { text: "Push the pointer into a corner of the screen to trigger an action." }
            Repeater {
                model: [["TopLeft", "Top-left corner"], ["TopRight", "Top-right corner"], ["BottomLeft", "Bottom-left corner"], ["BottomRight", "Bottom-right corner"]]
                delegate: Setting {
                    required property var modelData
                    icon: "preferences-desktop-effects"; title: modelData[1]
                    Pick {
                        options: [["none", "Nothing"], ["overview", "Overview (all windows)"], ["desktop", "Show desktop"], ["lock", "Lock screen"]]
                        current: (hc.d.corners || {})[modelData[0]] || "none"
                        onPicked: (v) => hc.set("corner", [modelData[0], v])
                    }
                }
            }
            Heading { text: "Touchpad gestures" }
            Note { text: "Three-finger swipe left/right switches desktops; four-finger swipe up opens Overview; three-finger swipe down shows all windows." }
        }
    }

    // ---------------- Apps ----------------
    Component {
        id: defaultsPage
        SubPage {
            id: df
            pageId: "defaults"
            Loading { visible: !df.loaded }
            Repeater {
                model: df.d.kinds || []
                delegate: Setting {
                    required property var modelData
                    icon: modelData.id === "browser" ? "internet-web-browser" : modelData.id === "mail" ? "internet-mail" : modelData.id === "files" ? "system-file-manager"
                        : modelData.id === "terminal" ? "utilities-terminal" : modelData.id === "images" ? "image-x-generic" : modelData.id === "pdf" ? "application-pdf"
                        : modelData.id === "music" ? "audio-x-generic" : modelData.id === "video" ? "video-x-generic" : modelData.id === "archives" ? "package-x-generic"
                        : modelData.id === "office" ? "x-office-document" : "text-x-generic"
                    title: modelData.title
                    subtitle: modelData.candidates.length === 0 ? "No app installed for this" : ""
                    Pick {
                        visible: modelData.candidates.length > 0
                        options: modelData.candidates.map(c => [c.id, c.name])
                        current: modelData.current
                        onPicked: (v) => df.set(modelData.id, [v])
                    }
                }
            }
        }
    }

    Component {
        id: startupPage
        SubPage {
            id: st
            pageId: "startup"
            Note { text: "Apps that start when you sign in. Fewer startup apps means a faster start and more free memory." }
            Loading { visible: !st.loaded }
            Repeater {
                model: st.d.entries || []
                delegate: Setting {
                    required property var modelData
                    icon: modelData.icon; title: modelData.name
                    subtitle: modelData.system ? "" : "Added by you"
                    Button { visible: !modelData.system; text: "Remove"; onClicked: st.set("remove", [modelData.id]) }
                    Toggle { on: modelData.enabled; onToggled: (v) => st.set("toggle", [modelData.id, v]) }
                }
            }
            Setting {
                icon: "list-add"; title: "Add an app"
                Pick { id: startApp; options: (st.d.apps || []).map(a => [a.id, a.name]); current: ""; Layout.preferredWidth: 260 }
                Button { text: "Add"; primary: true; onClicked: st.set("add", [st.d.apps[startApp.currentIndex].id]) }
            }
        }
    }

    // ---------------- Accounts ----------------
    Component {
        id: youPage
        SubPage {
            id: you
            pageId: "accounts"
            readonly property var me: d.me || {}
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 120
                radius: 10
                color: app.card
                border.color: app.border
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 20
                    Kirigami.Avatar { Layout.preferredWidth: 80; Layout.preferredHeight: 80
                        source: you.me.icon ? "file://" + you.me.icon : "file:///usr/share/pixmaps/twilightos-avatar.png"; name: you.me.name || "" }
                    ColumnLayout {
                        spacing: 2
                        Label { text: you.me.name || kuser.loginName; font.pixelSize: 18; font.weight: Font.DemiBold }
                        Sub { text: (you.me.user || kuser.loginName) + "  ·  " + (you.me.admin ? "Administrator" : "Standard user") }
                    }
                    Item { Layout.fillWidth: true }
                    Button { text: "Change picture…"; onClicked: picDialog.open() }
                }
            }
            Setting {
                icon: "user-identity"; title: "Your name"
                Field { id: realName; text: you.me.name || "" }
                Button { text: "Save"; primary: true; onClicked: you.set("realname", [realName.text]) }
            }
            Heading { text: "Password" }
            Setting {
                icon: "lock"; title: "Change your password"; subtitle: "You'll be asked for your current password"
                Field { id: newPw; echoMode: TextInput.Password; placeholderText: "New password"; Layout.preferredWidth: 170 }
                Field { id: newPw2; echoMode: TextInput.Password; placeholderText: "Confirm"; Layout.preferredWidth: 170 }
                Button {
                    text: "Change"; primary: true
                    onClicked: {
                        if (newPw.text.length < 4) { app.toast("Use at least 4 characters", true); return; }
                        if (newPw.text !== newPw2.text) { app.toast("The passwords don't match", true); return; }
                        app.withSecret(newPw.text, f => you.set("password", [f], () => { newPw.text = ""; newPw2.text = ""; }));
                    }
                }
            }
            Dialogs.FileDialog {
                id: picDialog
                nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp)"]
                onAccepted: you.set("picture", [app.fileOf(selectedFile)])
            }
        }
    }

    Component {
        id: signinPage
        SubPage {
            id: si
            pageId: "accounts"
            readonly property var lk: d.lock || {}
            Setting {
                icon: "system-lock-screen"; title: "Lock the screen after"
                Pick {
                    options: [[1, "1 minute"], [5, "5 minutes"], [10, "10 minutes"], [15, "15 minutes"], [30, "30 minutes"], [0, "Never"]]
                    current: si.lk.autolock === false ? 0 : si.lk.timeout
                    onPicked: (v) => { if (v === 0) si.set("autolock", [false]); else { si.set("timeout", [v], () => si.set("autolock", [true])); } }
                }
            }
            Setting { icon: "system-suspend"; title: "Ask for my password after sleep"
                Toggle { on: !!si.lk.onResume; onToggled: (v) => si.set("onResume", [v]) } }
            Setting {
                icon: "preferences-desktop-wallpaper"; title: "Sign-in screen background"; subtitle: "My desktop follows your background and accent colour"
                Pick {
                    options: [["desktop", "My desktop"], ["logo", "TwilightOS logo"]]
                    current: si.d.signinLook || "desktop"
                    onPicked: (v) => si.set("signinLook", [v])
                }
            }
            Setting {
                icon: "user-identity"; title: "Sign in automatically"; subtitle: "Skip the sign-in screen when the PC starts (anyone at the PC gets in)"
                Toggle { on: !!si.d.autologin && si.d.autologin === (si.d.me || {}).user
                         onToggled: (v) => si.set("autologin", [v ? (si.d.me || {}).user : "off"]) }
            }
        }
    }

    Component {
        id: usersPage
        SubPage {
            id: us
            pageId: "accounts"
            Note { visible: us.loaded && (us.d.others || []).length === 0; text: "Only you use this PC so far." }
            Repeater {
                model: us.d.others || []
                delegate: Setting {
                    required property var modelData
                    icon: "user-identity"; title: modelData.name; subtitle: modelData.user + "  ·  " + (modelData.admin ? "Administrator" : "Standard user")
                    Button { text: modelData.admin ? "Make standard user" : "Make administrator"; onClicked: us.set("admin", [modelData.path, !modelData.admin]) }
                    DangerButton { label: "Remove"; confirm: "Delete account and files?"; onConfirmed: us.set("remove", [modelData.uid]) }
                }
            }
            Heading { text: "Add someone" }
            Setting {
                icon: "list-add-user"; title: "Name"
                Field { id: auReal; placeholderText: "Full name"; onTextEdited: if (!auUser.touched) auUser.text = text.trim().split(/\s+/)[0].toLowerCase().replace(/[^a-z0-9_-]/g, "") }
                Field { id: auUser; property bool touched: false; placeholderText: "User name"; onTextEdited: touched = true; Layout.preferredWidth: 160 }
            }
            Setting {
                icon: "lock"; title: "Password"
                Field { id: auPw; echoMode: TextInput.Password; placeholderText: "Password"; Layout.preferredWidth: 170 }
                Sub { text: "Administrator" }
                Toggle { id: auAdmin; on: false }
                Button {
                    text: "Add"; primary: true
                    onClicked: app.withSecret(auPw.text, f => us.set("add", [auUser.text, auReal.text, auAdmin.shown, f], j => { if (j.ok) { auReal.text = ""; auUser.text = ""; auPw.text = ""; } }))
                }
            }
        }
    }

    // ---------------- Privacy & security ----------------
    Component {
        id: firewallPage
        SubPage {
            id: fw
            pageId: "firewall"
            Note { visible: fw.loaded && !fw.d.installed; text: "The firewall isn't installed on this PC." }
            Setting {
                visible: !!fw.d.installed
                icon: fw.d.enabled ? "security-high" : "security-low"; title: "Firewall"
                subtitle: fw.d.enabled ? "Blocking incoming connections. Apps can still reach the internet." : "Off. Other devices on the network can reach open services on this PC."
                Toggle { on: !!fw.d.enabled; onToggled: (v) => fw.set("enabled", [v]) }
            }
        }
    }

    Component {
        id: walletPage
        SubPage {
            id: wl
            pageId: "wallet"
            Note { text: "Wi-Fi passwords and passwords saved by KDE apps are kept in an encrypted wallet that opens when you sign in." }
            Setting { icon: "security-high"; title: "Save passwords in the wallet"
                Toggle { on: !!wl.d.enabled; onToggled: (v) => wl.set("enabled", [v]) } }
            Setting { icon: "lock"; title: "Lock the wallet when it isn't used"
                Toggle { on: !!wl.d.closeIdle; onToggled: (v) => wl.set("closeIdle", [v]) } }
        }
    }

    Component {
        id: permissionsPage
        SubPage {
            id: pm
            pageId: "permissions"
            Note { text: "Apps installed from Flathub run in a sandbox. Choose what each one can use." }
            Note { visible: pm.loaded && (!pm.d.installed || (pm.d.apps || []).length === 0); text: "No sandboxed apps are installed." }
            Setting {
                visible: (pm.d.apps || []).length > 0
                icon: "view-app-grid"; title: "App"
                Pick { options: (pm.d.apps || []).map(a => [a.id, a.name]); current: pm.arg; Layout.preferredWidth: 260
                       onPicked: (v) => { pm.arg = v; pm.reload(); } }
            }
            Repeater {
                model: pm.d.perms ? [["network", "Network and internet", "network-wireless"], ["home", "Your files (home folder)", "user-home"],
                                     ["devices", "Devices (camera, game controllers)", "camera-web"], ["sound", "Sound", "audio-volume-high"]] : []
                delegate: Setting {
                    required property var modelData
                    icon: modelData[2]; title: modelData[1]
                    Toggle { on: !!pm.d.perms[modelData[0]]; onToggled: (v) => pm.set(modelData[0], [pm.arg, v]) }
                }
            }
        }
    }

    // ---------------- Time & language ----------------
    Component {
        id: datetimePage
        SubPage {
            id: dt
            pageId: "datetime"
            Setting { icon: "preferences-system-time"; title: "Set the time automatically"; subtitle: "Uses internet time servers"
                Toggle { on: !!dt.d.ntp; onToggled: (v) => dt.set("ntp", [v], () => app.refresh("time")) } }
            Setting {
                visible: dt.loaded && !dt.d.ntp
                icon: "preferences-system-time"; title: "Date and time"; subtitle: "YYYY-MM-DD HH:MM"
                Field { id: dtNow; text: dt.d.now || "" }
                Button { text: "Set"; primary: true; onClicked: dt.set("time", [dtNow.text]) }
            }
            Setting {
                icon: "preferences-system-time"; title: "Time zone"
                Pick { options: (dt.d.zones || []).map(z => [z, z.replace(/_/g, " ")]); current: dt.d.tz; Layout.preferredWidth: 280
                       onPicked: (v) => dt.set("tz", [v], () => app.refresh("time")) }
            }
            Heading { text: "Clock" }
            Setting { icon: "chronometer"; title: "24-hour clock"
                Toggle { on: !!dt.d.clock24; onToggled: (v) => dt.set("clock24", [v]) } }
            Setting { icon: "chronometer"; title: "Show seconds in the top bar"; subtitle: "Updates the bar every second"
                Toggle { on: !!dt.d.seconds; onToggled: (v) => dt.set("seconds", [v]) } }
        }
    }

    Component {
        id: languagePage
        SubPage {
            id: lg
            pageId: "language"
            Setting {
                icon: "preferences-desktop-locale"; title: "Display language"; subtitle: "Menus and apps"
                Pick { options: (lg.d.options || []).map(o => [o.code, o.name]); current: lg.d.language; Layout.preferredWidth: 260
                       onPicked: (v) => lg.set("language", [v]) }
            }
            Setting {
                icon: "preferences-desktop-locale"; title: "Regional format"; subtitle: "Dates, times, numbers and currency"
                Pick { options: (lg.d.options || []).map(o => [o.code, o.name]); current: lg.d.formats
                       Layout.preferredWidth: 260; onPicked: (v) => lg.set("formats", [v]) }
            }
            Note { text: "Changes apply the next time you sign in." }
            Heading { text: "Typing" }
            Setting { icon: "input-keyboard"; title: "Keyboard layouts and repeat"; chevron: true; onClicked: app.go("keyboard") }
        }
    }

    Component {
        id: accessPage
        SubPage {
            id: ac
            pageId: "access"
            Heading { text: "Vision" }
            Setting { icon: "zoom-in"; title: "Magnifier"; subtitle: "Meta+= zooms in, Meta+- zooms out, Meta+0 resets"
                Toggle { on: !!ac.d.zoom; onToggled: (v) => ac.set("zoom", [v]) } }
            Setting {
                icon: "edit-select"; title: "Pointer size"
                Repeater {
                    model: [[24, "Normal"], [32, "Large"], [48, "Larger"], [64, "Largest"]]
                    delegate: Choice { required property var modelData; text: modelData[1]; selected: ac.d.cursorSize === modelData[0]; onClicked: ac.set("cursorSize", [modelData[0]]) }
                }
            }
            Setting { icon: "preferences-desktop-font"; title: "Text size"; subtitle: "Change the font size"; chevron: true; onClicked: app.go("fonts") }
            Setting { icon: "preferences-desktop-effects"; title: "Reduce motion"; subtitle: "Turn off animations"
                Toggle { on: !!ac.d.reduceMotion; onToggled: (v) => ac.set("reduceMotion", [v]) } }
            Setting {
                icon: "preferences-desktop-text-to-speech"; title: "Screen reader"
                subtitle: ac.d.orca ? "Reads out what's on the screen" : "No screen reader is installed (start TwilightOS with \"screen reader\" from the boot menu for spoken help)"
                Toggle { visible: !!ac.d.orca; on: !!ac.d.screenReader; onToggled: (v) => ac.set("screenReader", [v]) }
            }
            Heading { text: "Keyboard" }
            Setting { icon: "input-keyboard"; title: "Sticky keys"; subtitle: "Press Ctrl, Shift or Alt one at a time for shortcuts"
                Toggle { on: !!ac.d.sticky; onToggled: (v) => ac.set("sticky", [v]) } }
            Setting { icon: "input-keyboard"; title: "Slow keys"; subtitle: "Keys must be held briefly before they count"
                Toggle { on: !!ac.d.slow; onToggled: (v) => ac.set("slow", [v]) } }
            Setting { icon: "input-keyboard"; title: "Bounce keys"; subtitle: "Ignore quick repeated presses of the same key"
                Toggle { on: !!ac.d.bounce; onToggled: (v) => ac.set("bounce", [v]) } }
        }
    }

    // wallpaper from any picture
    // ---------------- keep these display settings? ----------------
    Rectangle {
        anchors.fill: parent
        visible: app.undoDisplay !== null
        color: Qt.rgba(0, 0, 0, 0.5)
        z: 50
        onVisibleChanged: if (visible) keepBtn.forceActiveFocus()
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Rectangle {
            anchors.centerIn: parent
            width: 420
            implicitHeight: keepCol.implicitHeight + 44
            radius: 12
            color: app.base
            border.color: app.border
            ColumnLayout {
                id: keepCol
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 22
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Label { text: "Keep these display settings?"; font.pixelSize: 17; font.weight: Font.DemiBold }
                Sub { text: "Going back to the old ones in " + app.undoLeft + " seconds."; font.pixelSize: 13 }
                RowLayout {
                    Layout.topMargin: 8
                    Layout.alignment: Qt.AlignRight
                    spacing: 8
                    Button { text: "Revert"; onClicked: app.revertDisplay() }
                    Button { id: keepBtn; text: "Keep changes"; primary: true; onClicked: app.undoDisplay = null }
                }
            }
        }
    }
    // Ctrl+F finds a setting; Esc or Alt+Left goes back
    Shortcut { sequence: StandardKey.Find; onActivated: findField.forceActiveFocus() }
    Shortcut { sequences: ["Escape", "Alt+Left"]; enabled: app.sub !== "" && app.undoDisplay === null; onActivated: app.sub = "" }
    Shortcut { sequence: "Escape"; enabled: app.undoDisplay !== null; onActivated: app.revertDisplay() }

    // one dialog each for colours and pictures; whoever opens it says what to do with the answer
    property var colourDone: null
    function pickColour(from, done) { colourDone = done; accentDialog.selectedColor = from; accentDialog.open(); }
    property var pictureDone: null
    function pickPicture(done) { pictureDone = done; startPicture.open(); }
    Dialogs.ColorDialog {
        id: accentDialog
        title: "Accent colour"
        onAccepted: app.colourDone("#" + [selectedColor.r, selectedColor.g, selectedColor.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join(""))
    }
    Dialogs.FileDialog {
        id: startPicture
        title: "Choose a picture"
        currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        nameFilters: ["Pictures (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: app.pictureDone(app.fileOf(selectedFile))
    }
    Dialogs.FileDialog {
        id: wallpaperDialog
        title: "Choose a background"
        currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        nameFilters: ["Pictures (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: sh.run("wallpaper-set " + app.q(app.fileOf(selectedFile)), () => { app.refresh("wall"); app.refresh("start"); })
    }

    // toast
    Rectangle {
        visible: app.toastText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        z: 100
        radius: 8
        width: toastLabel.implicitWidth + 36
        height: 40
        color: app.toastError ? "#7a2735" : Qt.darker(app.base, 1.35)
        border.color: app.toastError ? "#ff6b81" : app.border
        Label { id: toastLabel; anchors.centerIn: parent; text: app.toastText; color: "#ffffff"; font.pixelSize: 13 }
    }
}
