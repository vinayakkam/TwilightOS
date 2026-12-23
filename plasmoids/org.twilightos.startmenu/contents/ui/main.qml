/*
    TwilightOS "Horizon" launcher.
      Top    - the background: a landscape at the current time of day, or your own picture.
      Middle - search on the horizon line; below it Favourites / All apps / Recent,
               replaced by the results while you type.
      Bottom - you, your folders, lock/settings/power.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtCore
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.kicker as Kicker
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons

PlasmoidItem {
    id: root

    // ---------- Twilight tokens ----------
    // Follows the system accent colour (Settings > Personalisation)
    readonly property color accent: Kirigami.Theme.focusColor
    // text on the accent colour: dark on pale accents (light mode, yellow, mint)
    readonly property color accentText: {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(accent.r) + 0.7152 * f(accent.g) + 0.0722 * f(accent.b) > 0.18 ? "#10131f" : "#ffffff";
    }
    readonly property color accent2: Qt.lighter(accent, 1.3)
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)
    readonly property color dim: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.45)
    readonly property color card: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.055)
    readonly property color hover: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.09)
    readonly property color border: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.09)

    preferredRepresentation: compactRepresentation
    activationTogglesExpanded: true
    hideOnWindowDeactivate: true
    Plasmoid.icon: Plasmoid.configuration.icon || "twilightos-start"
    toolTipMainText: i18n("Start")
    toolTipSubText: ""

    property int shelf: -1          // -2 recent, -1 favourites, 0 all apps, n>0 a category row of rootModel
    property string query: ""

    // ---------- Personalisation ----------
    readonly property var scenes: [
        ["mountains", i18n("Mountains")], ["dunes", i18n("Dunes")], ["ocean", i18n("Ocean")], ["forest", i18n("Forest")], ["city", i18n("City")]
    ]
    readonly property bool showsPicture: Plasmoid.configuration.scene === "picture" && Plasmoid.configuration.image !== ""
    readonly property string helper: "/usr/local/bin/twilightos-settings-helper"
    readonly property string denali: "file:///usr/share/wallpapers/Twilight/contents/images/2560x1440.jpg"
    // the same times as scene_file in twilightos-settings-helper, so menu and desktop agree
    readonly property string partOfDay: {
        const m = now.getHours() * 60 + now.getMinutes();
        return m < 330 ? "night" : m < 510 ? "dawn" : m < 990 ? "day" : m < 1170 ? "sunset" : "night";
    }
    function sceneUrl(scene, time) { return "file:///usr/share/twilightos/scenes/" + scene + "-" + time + ".jpg"; }
    // The logo pictures have a header of their own, with the whole logo above the search bar
    readonly property string logoHeader: {
        const m = showsPicture ? /^\/usr\/share\/twilightos\/scenes\/logo-(light|dark)\.png$/.exec(Plasmoid.configuration.image) : null;
        return m ? m[1] : "";
    }
    // clock and greeting: dark only on the light logo
    readonly property color headerInk: logoHeader === "light" ? "#1c2130" : "#ffffff"
    readonly property string backgroundUrl: logoHeader ? "file:///usr/share/twilightos/scenes/logo-menu-" + logoHeader + ".png" : showsPicture
        ? "file://" + encodeURI(Plasmoid.configuration.image).replace(/#/g, "%23").replace(/\?/g, "%3F")
        : Plasmoid.configuration.scene === "picture" ? denali
        : sceneUrl(Plasmoid.configuration.scene, Plasmoid.configuration.skyTime === "auto" ? partOfDay : Plasmoid.configuration.skyTime)
    // The helper also puts the background on the desktop when the two are matched
    function setScene(id) {
        Plasmoid.configuration.scene = id;
        exec.connectSource(helper + " background " + id + "  # " + Date.now());
    }
    function setSky(id) {
        Plasmoid.configuration.skyTime = id;
        if (!showsPicture) exec.connectSource(helper + " background " + Plasmoid.configuration.scene + " " + id + "  # " + Date.now());
    }
    function setPicture(path) {
        Plasmoid.configuration.image = path;
        Plasmoid.configuration.scene = "picture";
        exec.connectSource(helper + " background '" + path.replace(/'/g, "'\\''") + "'  # " + Date.now());
    }
    Dialogs.FileDialog {
        id: pictureDialog
        title: i18n("Choose a background")
        currentFolder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp)")]
        onAccepted: root.setPicture(decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }
    // A matched scene follows the clock on the desktop too: dawn, day, sunset, night
    Timer {
        interval: 600000
        running: Plasmoid.configuration.match && Plasmoid.configuration.skyTime === "auto" && !root.showsPicture
        repeat: true
        triggeredOnStart: true
        onTriggered: exec.connectSource(root.helper + " background-tick  # " + Date.now())
    }

    readonly property var allPlaces: [
        { id: "home", icon: "user-home", name: i18n("Home"), sub: "" },
        { id: "documents", icon: "folder-documents", name: i18n("Documents"), sub: "Documents" },
        { id: "downloads", icon: "folder-download", name: i18n("Downloads"), sub: "Downloads" },
        { id: "pictures", icon: "folder-pictures", name: i18n("Pictures"), sub: "Pictures" },
        { id: "music", icon: "folder-music", name: i18n("Music"), sub: "Music" },
        { id: "videos", icon: "folder-videos", name: i18n("Videos"), sub: "Videos" }
    ]
    readonly property var places: allPlaces.filter(p => Array.from(Plasmoid.configuration.places || []).includes(p.id))
    readonly property int firstShelf: ({ all: 0, recent: -2 })[Plasmoid.configuration.firstTab] ?? -1
    // columns, icon size, height of a row
    readonly property var grid: ({ small: [8, 52, 98], large: [6, 84, 132] })[Plasmoid.configuration.iconSize] || [7, 68, 116]

    onExpandedChanged: () => {
        if (root.expanded) {
            root.query = "";
            root.shelf = root.firstShelf;
            readPrefs();
        }
    }
    // the same 24-hour choice as the top-bar clock
    property bool use24: true
    // what Settings > Taskbar > Search leaves on
    property var runners: allRunners
    readonly property var allRunners: [
        "krunner_services", "krunner_systemsettings", "calculator", "unitconverter",
        "krunner_recentdocuments", "locations", "krunner_sessions", "krunner_powerdevil"
    ]
    function readRunners() {
        const x = new XMLHttpRequest();
        x.open("GET", StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/krunnerrc", false);
        try { x.send(); } catch (e) { return; }
        const t = x.responseText || "";
        const on = allRunners.filter(r => !new RegExp("^" + r + "Enabled=false", "m").test(t));
        if (JSON.stringify(on) !== JSON.stringify(runners)) runners = on;
    }
    function readPrefs() {
        readRunners();
        const x = new XMLHttpRequest();
        x.open("GET", StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/twilightosrc", false);
        try { x.send(); } catch (e) { return; }
        use24 = !/^Use24Hour=false/m.test(x.responseText || "");
    }

    // ---------- Data (the same models Kickoff uses) ----------
    // RootModel row 0 is the flat, sorted "All applications" list; its
    // favoritesModel stores the pins (Plasma's activity-aware favourites).
    Kicker.RootModel {
        id: rootModel
        autoPopulate: false
        appletInterface: root
        flat: true
        sorted: true
        showSeparators: false
        showAllApps: true
        showAllAppsCategorized: false   // true would list the letters A-Z here, not the apps
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        Component.onCompleted: refresh()
    }
    readonly property var appsModel: rootModel.count > 0 ? rootModel.modelForRow(0) : null

    // Pins: a plain list in this widget's config (defaults in config/main.xml),
    // shown through Kicker's simple favourites model (no activity service needed).
    function pinId(id) {
        const s = String(id || "").replace(/^applications:/, "").replace(/^.*\//, "");
        return s.endsWith(".desktop") ? s : s + ".desktop";
    }
    readonly property var pinList: (Plasmoid.configuration.pinned || []).map(p => "applications:" + pinId(p))
    Kicker.SimpleFavoritesModel {
        id: pinsModel
        favorites: root.pinList
    }

    function isPinned(id) { return (Plasmoid.configuration.pinned || []).some(p => pinId(p) === pinId(id)); }
    function togglePin(id) {
        if (!id) return;
        const want = pinId(id);
        const cur = (Plasmoid.configuration.pinned || []).map(p => pinId(p));
        const i = cur.indexOf(want);
        if (i >= 0) cur.splice(i, 1); else cur.push(want);
        Plasmoid.configuration.pinned = cur;
    }
    // after dragging: keep the order the grid shows (and any pinned app that isn't installed)
    function savePinOrder() {
        const shown = Array.from(pinsModel.favorites).map(p => pinId(p));
        const rest = (Plasmoid.configuration.pinned || []).map(p => pinId(p)).filter(p => !shown.includes(p));
        Plasmoid.configuration.pinned = shown.concat(rest);
    }

    Kicker.RecentUsageModel {
        id: recentModel
    }

    // A new model for every new list of providers: changing "runners" on a live one leaves it
    // without results.
    Instantiator {
        id: runnerHost
        model: [JSON.stringify(root.runners)]
        delegate: Kicker.RunnerModel {
            required property string modelData
            appletInterface: root
            mergeResults: true
            query: root.query
            runners: JSON.parse(modelData)
        }
    }
    readonly property var runnerModel: runnerHost.object
    readonly property var results: runnerModel && runnerModel.count > 0 ? runnerModel.modelForRow(0) : null

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source) => disconnectSource(source)
        function run(cmd) { connectSource(cmd); root.expanded = false; }
    }

    KCoreAddons.KUser { id: kuser }

    // ---------- Panel button: the Twilight start mark ----------
    // Three rounded tiles and an "orbit" dot; spreads on hover, turns 45° while open.
    compactRepresentation: MouseArea {
        id: compact
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        readonly property real thickness: vertical ? width : height
        Layout.minimumWidth: vertical ? -1 : thickness
        Layout.preferredWidth: vertical ? -1 : thickness
        Layout.maximumWidth: vertical ? -1 : thickness
        Layout.minimumHeight: vertical ? thickness : -1
        Layout.preferredHeight: vertical ? thickness : -1
        Layout.maximumHeight: vertical ? thickness : -1

        Rectangle {
            anchors.centerIn: parent
            width: compact.thickness * 0.86
            height: width
            radius: width * 0.28
            color: compact.containsMouse || root.expanded ? root.hover : "transparent"
            Behavior on color { ColorAnimation { duration: 140 } }
        }

        Item {
            id: mark
            anchors.centerIn: parent
            readonly property real size: Math.round(compact.thickness * 0.5)
            property real gap: root.expanded ? size * 0.16 : (compact.containsMouse ? size * 0.13 : size * 0.09)
            readonly property real tile: (size - gap) / 2
            width: size
            height: size
            rotation: root.expanded ? 45 : 0
            scale: compact.pressed ? 0.86 : (compact.containsMouse ? 1.06 : 1)
            Behavior on rotation { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on gap { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            Rectangle {
                x: 0; y: 0
                width: mark.tile; height: width; radius: width * 0.32
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.lighter(root.accent, 1.15) }
                    GradientStop { position: 1; color: root.accent }
                }
            }
            Rectangle {
                property real d: mark.tile * (compact.containsMouse || root.expanded ? 0.92 : 0.8)
                width: d; height: d; radius: d / 2
                x: mark.size - mark.tile + (mark.tile - d) / 2
                y: (mark.tile - d) / 2
                color: Qt.lighter(root.accent2, 1.1)
                Behavior on d { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
            }
            Rectangle {
                x: 0; y: mark.size - mark.tile
                width: mark.tile; height: width; radius: width * 0.32
                gradient: Gradient {
                    GradientStop { position: 0; color: root.accent }
                    GradientStop { position: 1; color: Qt.darker(root.accent, 1.15) }
                }
            }
            Rectangle {
                x: mark.size - mark.tile; y: mark.size - mark.tile
                width: mark.tile; height: width; radius: width * 0.32
                gradient: Gradient {
                    GradientStop { position: 0; color: root.accent2 }
                    GradientStop { position: 1; color: Qt.darker(root.accent2, 1.1) }
                }
            }
        }
    }



    // ---------- Popup ----------
    // the command runs through a shell, so $HOME expands there (KUser has no home folder property)
    function openPath(sub) { exec.run("dolphin \"$HOME" + (sub ? "/" + sub : "") + "\""); }
    function logoutPrompt(kind) {
        exec.run("dbus-send --session --type=method_call --dest=org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt." + kind);
    }
    readonly property var shelfModel: shelf === -2 ? recentModel : shelf < 0 ? pinsModel : (rootModel.count > shelf ? rootModel.modelForRow(shelf) : null)
    property date now: new Date()
    Timer { interval: 10000; running: root.expanded; repeat: true; triggeredOnStart: true; onTriggered: root.now = new Date() }

    fullRepresentation: Item {
        id: menu
        Layout.preferredWidth: Kirigami.Units.gridUnit * 46
        // one fixed size: Plasma would otherwise keep whatever size an older version had
        Layout.preferredHeight: Math.min(Kirigami.Units.gridUnit * 32 + 8, Screen.height - 130)
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        property int selected: 0
        property bool powerOpen: false
        property bool personal: false       // the Personalise panel is showing
        property var app: null              // app whose right-click menu is open: { index, id, name, x, y }
        property int dragging: -1           // position of the favourite being moved
        function openAppMenu(item, index, id, name) {
            const p = item.mapToItem(menu, item.width / 2, item.height * 0.55);
            app = { index: index, id: id, name: name, x: p.x, y: p.y };
        }
        property bool pendingRun: false
        // The search model doesn't say when it has finished: call it done when the text and the
        // number of results have been still for a moment (longer while there are none).
        property bool searching: false
        property int waited: 0
        function searchChanged() { searching = root.query !== ""; waited = 0; if (searching) settle.restart(); else settle.stop(); }
        Timer {
            id: settle
            interval: 220
            onTriggered: {
                if ((!root.results || root.results.count === 0) && ++menu.waited < 5) { restart(); return; }
                menu.searching = false;
                if (menu.pendingRun) menu.runResult(0);
            }
        }
        Connections {
            target: root.results
            ignoreUnknownSignals: true
            function onCountChanged() { if (menu.searching) settle.restart(); }
        }
        // arrow keys: the result list while searching, otherwise the app grid
        function move(dx, dy) {
            if (root.query !== "") {
                if (dy) selected = Math.max(0, Math.min(selected + dy, (root.results ? root.results.count : 1) - 1));
                return dy !== 0;
            }
            if (!shelfGrid.keyed) { if (dy <= 0) return false; shelfGrid.keyed = true; shelfGrid.currentIndex = 0; return true; }
            const to = shelfGrid.currentIndex + dx + dy * shelfGrid.columns;
            if (to < 0 && dy < 0) { shelfGrid.keyed = false; return true; }
            if (to >= 0 && to < shelfGrid.count) shelfGrid.currentIndex = to;
            return true;
        }

        Connections {
            target: root
            function onClosePersonal() { menu.personal = false; search.forceActiveFocus(); }
            function onExpandedChanged() {
                if (root.expanded) {
                    search.text = "";
                    menu.powerOpen = false;
                    shelfGrid.keyed = false;
                    menu.personal = false;
                    menu.app = null;
                    root.shelf = root.firstShelf;
                    root.now = new Date();
                    settleIn.restart();
                    search.forceActiveFocus();
                }
            }
        }
        function runResult(i) {
            pendingRun = false;
            if (root.query === "") {
                // Enter on the app grid starts the highlighted app
                if (shelfGrid.keyed && shelfGrid.currentIndex >= 0) { root.shelfModel.trigger(shelfGrid.currentIndex, "", null); root.expanded = false; }
                return;
            }
            // typed fast: what is listed may still belong to the last few letters, so wait
            if (searching) { pendingRun = true; return; }
            if (i >= 0 && i < root.results.count) {
                root.results.trigger(i, "", null);
                root.expanded = false;
            }
        }

        // no blur by default (memory), so keep windows behind the menu from showing through the text
        // (it reaches over the popup's own margin, so there is no lighter rim around it)
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 5
            color: Kirigami.Theme.backgroundColor
            opacity: 0.97
        }

        // ================= Background =================
        // It reaches well below the search bar and thins out all the way down, so it has no edge.
        Item {
            id: pictureArea
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: -4 }
            height: 330
            clip: true
            Image {
                id: picture
                property string broken: ""      // deleted or unreadable: show Denali instead
                source: broken === root.backgroundUrl ? root.denali : root.backgroundUrl
                onStatusChanged: if (status === Image.Error && broken !== root.backgroundUrl) broken = root.backgroundUrl
                fillMode: Image.PreserveAspectCrop
                width: parent.width
                height: Math.max(parent.height, status === Image.Ready ? width * implicitHeight / Math.max(1, implicitWidth) : 0)
                // the part of the view that belongs above the search bar
                y: (parent.height - height) * (root.showsPicture ? 0.3 : 0.55)
                sourceSize.width: width * Screen.devicePixelRatio      // no need to keep a huge photo in memory
                asynchronous: true
                NumberAnimation on scale { id: settleIn; running: false; from: 1.05; to: 1; duration: Kirigami.Units.longDuration * 3; easing.type: Easing.OutCubic }
            }
            // keeps the clock and the greeting readable on bright pictures
            Rectangle {
                visible: !root.logoHeader
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0.06, 0.42) }
                    GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0.06, 0.06) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0.06, 0.30) }
                }
            }
            Rectangle {
                id: melt
                anchors.fill: parent
                readonly property color c: Kirigami.Theme.backgroundColor
                function a(v) { return Qt.rgba(c.r, c.g, c.b, v); }
                gradient: Gradient {        // eased at both ends: a straight ramp would show where it starts
                    GradientStop { position: 0.26; color: melt.a(0) }
                    GradientStop { position: 0.36; color: melt.a(0.06) }
                    GradientStop { position: 0.46; color: melt.a(0.22) }
                    GradientStop { position: 0.56; color: melt.a(0.45) }
                    GradientStop { position: 0.66; color: melt.a(0.68) }
                    GradientStop { position: 0.76; color: melt.a(0.86) }
                    GradientStop { position: 0.88; color: melt.a(0.97) }
                    GradientStop { position: 1.00; color: melt.a(1) }
                }
            }
        }
        // light text, except on the light logo
        Column {
            x: 26; y: 18
            spacing: 0
            Text {
                text: Qt.formatTime(root.now, root.use24 ? "HH:mm" : "h:mm AP")
                color: root.headerInk
                font.family: "Inter"
                font.pixelSize: 54
                font.weight: Font.Light
                font.features: { "tnum": 1 }
                style: Text.Raised
                styleColor: root.logoHeader === "light" ? "transparent" : Qt.rgba(0, 0, 0, 0.18)
            }
            Text {
                text: Qt.formatDate(root.now, "dddd, d MMMM")
                color: Qt.alpha(root.headerInk, 0.92)
                font.family: "Inter"
                font.pixelSize: 14
                font.weight: Font.Medium
                style: Text.Raised
                styleColor: root.logoHeader === "light" ? "transparent" : Qt.rgba(0, 0, 0, 0.18)
            }
        }
        Text {
            anchors { right: parent.right; rightMargin: 26; top: parent.top; topMargin: 32 }
            visible: Plasmoid.configuration.greeting
            readonly property int h: root.now.getHours()
            readonly property string name: (kuser.fullName || kuser.loginName).split(" ")[0]
            text: h < 5 ? i18n("Good night, %1", name) : h < 12 ? i18n("Good morning, %1", name)
                : h < 17 ? i18n("Good afternoon, %1", name) : i18n("Good evening, %1", name)
            color: Qt.alpha(root.headerInk, 0.92)
            font.family: "Inter"
            font.pixelSize: 14
            font.weight: Font.Medium
            style: Text.Raised
            styleColor: root.logoHeader === "light" ? "transparent" : Qt.rgba(0, 0, 0, 0.18)
        }

        // search rests on the horizon
        Rectangle {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            y: 180
            width: Math.min(parent.width - 120, 520)
            height: 48
            radius: 24
            color: Qt.tint(Kirigami.Theme.backgroundColor, Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08))
            border.width: 2
            border.color: search.activeFocus ? root.accent : root.border
            Kirigami.Icon {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18
                source: "system-search"
                color: search.activeFocus ? root.accent : root.subtext
                isMask: true
            }
            TextInput {
                id: search
                anchors.left: searchIcon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                color: root.textColor
                selectionColor: root.accent
                font.family: "Inter"
                font.pixelSize: 14
                clip: true
                onTextChanged: { if (text) menu.personal = false; menu.app = null; root.query = text.trim(); menu.selected = 0; menu.pendingRun = false; shelfGrid.keyed = false; menu.searchChanged(); }
                Keys.onEscapePressed: menu.app ? menu.app = null : menu.powerOpen ? menu.powerOpen = false : menu.personal ? menu.personal = false : text ? text = "" : root.expanded = false
                Keys.onDownPressed: menu.move(0, 1)
                Keys.onUpPressed: menu.move(0, -1)
                Keys.onLeftPressed: (e) => e.accepted = root.query === "" && menu.move(-1, 0)
                Keys.onRightPressed: (e) => e.accepted = root.query === "" && menu.move(1, 0)
                // Tab goes through Favourites, All apps and Recent
                Keys.onTabPressed: { root.shelf = root.shelf === -1 ? 0 : root.shelf === 0 ? -2 : -1; }
                Keys.onReturnPressed: menu.runResult(menu.selected)
                Keys.onEnterPressed: menu.runResult(menu.selected)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !search.text
                    text: i18n("Search or calculate")
                    color: root.dim
                    font: search.font
                }
            }
        }

        // ================= App shelf =================
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; top: pill.bottom; bottom: foot.top
                      leftMargin: 22; rightMargin: 22; topMargin: 14; bottomMargin: 6 }
            spacing: 8

            // Three shelves: Favourites, All apps and Recent (search finds everything else)
            Item {
                visible: root.query === "" && !menu.personal
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Row {
                    id: tabRow
                    spacing: 4
                    ShelfTab { id: favTab; text: i18n("Favourites"); row: -1 }
                    ShelfTab { id: allTab; text: i18n("All apps"); row: 0 }
                    ShelfTab { id: recentTab; text: i18n("Recent"); row: -2 }
                }
                // slides under the chosen name
                Rectangle {
                    readonly property Item tab: root.shelf === -2 ? recentTab : root.shelf < 0 ? favTab : allTab
                    x: tab.x + 12
                    y: 29
                    width: tab.width - 24
                    height: 3
                    radius: 1.5
                    color: root.accent
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: tabRow.verticalCenter }
                    visible: root.shelf !== 0 && shelfGrid.count > 0
                    text: root.shelf === -2 ? i18n("Clear") : i18n("Drag to rearrange")
                    color: root.shelf === -2 ? (clearArea.containsMouse ? root.accent : root.subtext) : root.dim
                    font.family: "Inter"
                    font.pixelSize: 11
                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        anchors.margins: -6
                        enabled: root.shelf === -2
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: exec.run("/usr/local/bin/twilightos-settings-helper recent-clear")
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // ---- shelf grid ----
                GridView {
                    id: shelfGrid
                    property bool keyed: false      // moved into with the arrow keys
                    currentIndex: 0
                    onModelChanged: { if (keyed) currentIndex = 0; }
                    anchors.fill: parent
                    visible: root.query === "" && !menu.personal
                    clip: true
                    interactive: menu.dragging < 0
                    moveDisplaced: Transition { NumberAnimation { properties: "x,y"; duration: 180; easing.type: Easing.OutCubic } }
                    readonly property int columns: root.grid[0]
                    cellWidth: Math.floor(width / columns)
                    cellHeight: root.grid[2]
                    model: root.shelfModel
                    boundsBehavior: Flickable.StopAtBounds
                    // thin, and in the margin beside the grid instead of over the last column
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                        id: shelfBar
                        parent: menu
                        x: menu.width - 9
                        y: foot.y - 6 - height
                        height: shelfGrid.height
                        width: 6
                        padding: 0
                        background: null
                        opacity: shelfGrid.visible && size < 1 ? 1 : 0
                        enabled: opacity > 0
                        contentItem: Rectangle {
                            radius: 3
                            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, shelfBar.hovered || shelfBar.pressed ? 0.45 : 0.22)
                        }
                    }
                    delegate: Bubble {
                        required property int index
                        required property var model
                        width: shelfGrid.cellWidth
                        height: shelfGrid.cellHeight
                        iconSource: model.decoration
                        label: model.display
                        focused: shelfGrid.keyed && GridView.isCurrentItem
                        pinned: root.shelf >= 0 && root.isPinned(model.favoriteId)
                        onActivated: { root.shelfModel.trigger(index, "", null); root.expanded = false; }
                        onContext: menu.openAppMenu(this, index, root.shelf === -2 ? "" : model.favoriteId, model.display)
                        movable: root.shelf === -1
                        opacity: menu.dragging === index ? 0.25 : 1
                        onDragMoved: (x, y) => {
                            if (menu.dragging < 0) menu.dragging = index;
                            const p = mapToItem(menu, x, y), g = mapToItem(shelfGrid.contentItem, x, y);
                            ghost.source = model.decoration;
                            ghost.x = p.x - ghost.width / 2;
                            ghost.y = p.y - ghost.height / 2;
                            const col = Math.max(0, Math.min(shelfGrid.columns - 1, Math.floor(g.x / shelfGrid.cellWidth)));
                            const row = Math.max(0, Math.floor(g.y / shelfGrid.cellHeight));
                            const to = Math.min(shelfGrid.count - 1, row * shelfGrid.columns + col);
                            if (to !== menu.dragging) { const from = menu.dragging; menu.dragging = to; pinsModel.moveRow(from, to); }
                        }
                        onDragDone: { menu.dragging = -1; root.savePinOrder(); }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: shelfGrid.count === 0
                        text: root.shelf === -2 ? i18n("Apps and files you open show up here.") : root.shelf < 0 ? i18n("Right-click any app in “All apps” to add it here.") : ""
                        color: root.subtext
                        font.family: "Inter"
                    }
                }
                // ---- personalise ----
                Loader {
                    anchors.fill: parent
                    active: menu.personal
                    visible: active
                    sourceComponent: personalise
                }
                // ---- search results ----
                ListView {
                    id: resultsView
                    anchors.fill: parent
                    visible: root.query !== ""
                    model: root.results
                    currentIndex: menu.selected
                    spacing: 2
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    header: Text {
                        width: resultsView.width
                        bottomPadding: 8
                        text: i18n("Results for “%1”", root.query)
                        color: root.subtext
                        font.family: "Inter"
                        font.pixelSize: 12
                    }
                    delegate: HoverCard {
                        required property int index
                        required property var model
                        width: resultsView.width
                        height: 52
                        active: index === menu.selected
                        onActivated: { root.results.trigger(index, "", null); root.expanded = false; }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 14
                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 10
                                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.06)
                                Kirigami.Icon { anchors.centerIn: parent; source: model.decoration; width: 26; height: 26 }
                            }
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                Text { text: model.display; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: model.description || ""; visible: text !== ""; color: root.subtext; font.family: "Inter"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            Rectangle {
                                visible: index === menu.selected
                                Layout.preferredWidth: enterText.implicitWidth + 14
                                Layout.preferredHeight: 22
                                radius: 6
                                color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
                                Text { id: enterText; anchors.centerIn: parent; text: i18n("Enter"); color: root.subtext; font.family: "Inter"; font.pixelSize: 10 }
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !root.results || root.results.count === 0
                        text: menu.searching ? i18n("Searching…") : i18n("Nothing found")
                        color: root.subtext
                        font.family: "Inter"
                    }
                }
            }
        }

        // ================= You, folders, session =================
        Item {
            id: foot
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 22; rightMargin: 18; bottomMargin: 6 }
            height: 50
            Rectangle { width: parent.width; height: 1; color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.09) }
            RowLayout {
                anchors.fill: parent
                anchors.topMargin: 6
                spacing: 4
                HoverCard {
                    id: you
                    readonly property string who: kuser.fullName || kuser.loginName
                    Layout.preferredWidth: youRow.implicitWidth + 16
                    Layout.preferredHeight: 40
                    Layout.leftMargin: -6
                    radius: 20
                    onActivated: { exec.run("twilightos-settings accounts/you"); root.expanded = false; }
                    QQC2.ToolTip.visible: containsMouse
                    QQC2.ToolTip.text: i18n("Your picture, name and password")
                    QQC2.ToolTip.delay: 500
                    Row {
                        id: youRow
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Kirigami.Avatar {
                            width: 32; height: 32
                            source: kuser.faceIconUrl.toString() !== "" ? kuser.faceIconUrl : "file:///usr/share/pixmaps/twilightos-avatar.png"
                            name: you.who
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 190)
                            text: you.who
                            color: root.textColor
                            font.family: "Inter"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Repeater {
                    model: root.places
                    delegate: HoverCard {
                        id: place
                        required property var modelData
                        readonly property bool named: root.places.length <= 4     // more than that only fit as icons
                        Layout.preferredWidth: placeRow.implicitWidth + 20
                        QQC2.ToolTip.visible: containsMouse && !named
                        QQC2.ToolTip.text: modelData.name
                        QQC2.ToolTip.delay: 500
                        Layout.preferredHeight: 36
                        radius: 10
                        onActivated: { root.openPath(modelData.sub); root.expanded = false; }
                        Row {
                            id: placeRow
                            anchors.centerIn: parent
                            spacing: 7
                            Kirigami.Icon { source: place.modelData.icon; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter }
                            Text { visible: place.named; text: place.modelData.name; color: root.textColor; font.family: "Inter"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                Rectangle { visible: root.places.length > 0; Layout.leftMargin: 8; Layout.rightMargin: 8; Layout.preferredWidth: 1; Layout.preferredHeight: 20; color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12) }
                RoundButton { iconName: "preferences-desktop-theme-global"; tip: i18n("Personalise"); lit: menu.personal; onClicked: { search.text = ""; menu.personal = !menu.personal; search.forceActiveFocus(); } }
                RoundButton { iconName: "system-lock-screen"; tip: i18n("Lock"); onClicked: exec.run("loginctl lock-session") }
                RoundButton { iconName: "configure"; tip: i18n("Settings"); onClicked: { exec.run("twilightos-settings"); root.expanded = false; } }
                RoundButton { iconName: "system-shutdown"; tip: i18n("Power"); lit: menu.powerOpen; onClicked: menu.powerOpen = !menu.powerOpen }
            }
        }

        // the favourite being dragged
        Kirigami.Icon {
            id: ghost
            visible: menu.dragging >= 0
            width: root.grid[1] * 1.1; height: width
        }

        // ================= Right-click menu of an app =================
        MouseArea {
            anchors.fill: parent
            visible: menu.app !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: menu.app = null
        }
        Rectangle {
            visible: menu.app !== null
            x: menu.app ? Math.min(menu.app.x, menu.width - width - 14) : 0
            y: menu.app ? Math.min(menu.app.y, foot.y - height) : 0
            width: 214
            height: appCol.implicitHeight + 12
            radius: 12
            color: Kirigami.Theme.backgroundColor
            border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.16)
            ColumnLayout {
                id: appCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2
                Repeater {
                    model: {
                        const a = menu.app;
                        if (!a) return [];
                        const items = [{ icon: "system-run", label: i18n("Open"), run: () => { root.shelfModel.trigger(a.index, "", null); root.expanded = false; } }];
                        if (!a.id) return items;
                        const pinned = root.isPinned(a.id);
                        if (root.shelf === -1 && a.index > 0)
                            items.push({ icon: "go-previous", label: i18n("Move to front"), run: () => { pinsModel.moveRow(a.index, 0); root.savePinOrder(); } });
                        items.push({ icon: pinned ? "dialog-cancel" : "list-add", label: pinned ? i18n("Remove from Favourites") : i18n("Add to Favourites"), run: () => root.togglePin(a.id) });
                        return items;
                    }
                    delegate: HoverCard {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: 8
                        onActivated: { const run = modelData.run; menu.app = null; run(); }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            spacing: 12
                            Kirigami.Icon { source: modelData.icon; isMask: true; color: root.textColor; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
                            Text { text: modelData.label; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; Layout.fillWidth: true }
                        }
                    }
                }
            }
        }

        // ================= Power flyout =================
        MouseArea {
            anchors.fill: parent
            visible: menu.powerOpen
            onClicked: menu.powerOpen = false
        }
        Rectangle {
            visible: menu.powerOpen
            x: parent.width - width - 14
            y: foot.y - height - 4
            width: 190
            height: powerCol.implicitHeight + 12
            radius: 12
            color: Kirigami.Theme.backgroundColor
            border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
            ColumnLayout {
                id: powerCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2
                Repeater {
                    model: [
                        { icon: "system-suspend", label: i18n("Sleep"), run: () => exec.run("systemctl suspend") },
                        { icon: "system-reboot", label: i18n("Restart"), run: () => root.logoutPrompt("promptReboot") },
                        { icon: "system-shutdown", label: i18n("Shut down"), run: () => root.logoutPrompt("promptShutDown") },
                        { icon: "system-log-out", label: i18n("Sign out"), run: () => root.logoutPrompt("promptLogout") }
                    ]
                    delegate: HoverCard {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        onActivated: { menu.powerOpen = false; modelData.run(); }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            spacing: 12
                            Kirigami.Icon { source: modelData.icon; isMask: true; color: root.textColor; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                            Text { text: modelData.label; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; Layout.fillWidth: true }
                        }
                    }
                }
            }
        }
    }

    // ---------- Personalise panel ----------
    // Every choice shows at once: the sky above is the preview.
    Component {
        id: personalise
        ColumnLayout {
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                spacing: 8
                Text { text: i18n("Personalise"); color: root.textColor; font.family: "Inter"; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Chip { text: i18n("Match desktop"); on: Plasmoid.configuration.match; onChosen: {
                    Plasmoid.configuration.match = !Plasmoid.configuration.match;
                    if (!Plasmoid.configuration.match) return;
                    // turning it on puts this background on the desktop
                    exec.connectSource(root.helper + " start-set match true; " + root.helper + " background " + (root.showsPicture ? "'" + Plasmoid.configuration.image.replace(/'/g, "'\\''") + "'" : Plasmoid.configuration.scene) + "  # " + Date.now());
                } }
                Chip { text: i18n("Your picture…"); on: root.showsPicture; onChosen: { pictureDialog.open(); root.expanded = false; } }
                Chip { text: i18n("More in Settings"); onChosen: { exec.run("twilightos-settings personalisation/start"); root.expanded = false; } }
                Chip { text: i18n("Done"); onChosen: root.closePersonal() }
            }
            Row {
                Layout.leftMargin: 6
                spacing: 13
                Repeater {
                    model: root.scenes
                    delegate: Column {
                        id: st
                        required property var modelData
                        readonly property bool on: Plasmoid.configuration.scene === modelData[0]
                        spacing: 7
                        Item {
                            width: 144; height: 76
                            Image {
                                anchors.fill: parent
                                // following the clock: sunset shows the scenes best
                                source: root.sceneUrl(st.modelData[0], Plasmoid.configuration.skyTime === "auto" ? "sunset" : Plasmoid.configuration.skyTime)
                                sourceSize.width: 288
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            // rounds the picture's corners; the ring marks the chosen one
                            Rectangle { anchors.fill: parent; anchors.margins: -5; radius: 14; color: "transparent"; border.width: 5; border.color: Kirigami.Theme.backgroundColor }
                            Rectangle { anchors.fill: parent; anchors.margins: -4; radius: 13; color: "transparent"; border.width: 2; border.color: st.on ? root.accent : sceneArea.containsMouse ? root.subtext : "transparent" }
                            MouseArea { id: sceneArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.setScene(st.modelData[0]) }
                        }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: st.modelData[1]; color: st.on ? root.textColor : root.subtext; font.family: "Inter"; font.pixelSize: 12; font.weight: st.on ? Font.DemiBold : Font.Normal }
                    }
                }
            }
            GridLayout {
                Layout.leftMargin: 6
                Layout.topMargin: 2
                columns: 2
                columnSpacing: 18
                rowSpacing: 8
                Text { text: i18n("Time of day"); color: root.subtext; font.family: "Inter"; font.pixelSize: 12 }
                Chips { key: "skyTime"; options: [["auto", i18n("Follow the clock")], ["dawn", i18n("Dawn")], ["day", i18n("Day")], ["sunset", i18n("Sunset")], ["night", i18n("Night")]] }
                Text { text: i18n("App icons"); color: root.subtext; font.family: "Inter"; font.pixelSize: 12 }
                Chips { key: "iconSize"; options: [["small", i18n("Small")], ["medium", i18n("Medium")], ["large", i18n("Large")]] }
                Text { text: i18n("Opens on"); color: root.subtext; font.family: "Inter"; font.pixelSize: 12 }
                Chips { key: "firstTab"; options: [["favourites", i18n("Favourites")], ["all", i18n("All apps")], ["recent", i18n("Recent")]] }
            }
            Item { Layout.fillHeight: true }
        }
    }
    signal closePersonal()

    // ---------- Components ----------
    component Chip: Rectangle {
        id: chip
        property string text
        property bool on: false
        signal chosen()
        implicitWidth: chipText.implicitWidth + 24
        implicitHeight: 28
        radius: 14
        color: on ? root.accent : chipArea.containsMouse ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14) : root.hover
        Behavior on color { ColorAnimation { duration: 120 } }
        Text { id: chipText; anchors.centerIn: parent; text: chip.text; color: chip.on ? root.accentText : root.textColor; font.family: "Inter"; font.pixelSize: 12; font.weight: chip.on ? Font.DemiBold : Font.Normal }
        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.chosen() }
    }
    // a row of choices for one setting
    component Chips: Row {
        id: chips
        property string key
        property var options: []
        spacing: 6
        Repeater {
            model: chips.options
            delegate: Chip {
                required property var modelData
                text: modelData[1]
                on: Plasmoid.configuration[chips.key] === modelData[0]
                onChosen: chips.key === "skyTime" ? root.setSky(modelData[0]) : Plasmoid.configuration[chips.key] = modelData[0]
            }
        }
    }

    component HoverCard: Rectangle {
        id: hc
        property bool active: false
        property color rest: "transparent"      // colour while nothing points at it
        readonly property bool containsMouse: hcArea.containsMouse
        signal activated()
        signal context()
        radius: 12
        color: hcArea.pressed ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.14) : (hcArea.containsMouse || active ? root.hover : rest)
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: hcArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => m.button === Qt.RightButton ? hc.context() : hc.activated()
        }
    }

    component ShelfTab: Item {
        id: st
        property string text
        property int row
        readonly property bool current: root.shelf === row
        width: stText.implicitWidth + 24
        height: 32
        Text {
            id: stText
            anchors.centerIn: parent
            text: st.text
            color: st.current ? root.textColor : stArea.containsMouse ? root.textColor : root.subtext
            font.family: "Inter"
            font.pixelSize: 13
            font.weight: Font.DemiBold
            Behavior on color { ColorAnimation { duration: 140 } }
        }
        MouseArea { id: stArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.shelf = st.row }
    }

    // An app: a large icon and its name on a tile that lights up in the accent colour.
    component Bubble: Item {
        id: bb
        property var iconSource
        property string label
        property bool pinned: false
        property bool movable: false        // can be dragged to another place
        signal activated()
        signal context()
        signal dragMoved(real x, real y)
        signal dragDone()
        property bool focused: false
        readonly property bool hot: bbArea.containsMouse || focused
        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: 14
            // lit from below, like the hills at dusk
            opacity: bb.hot ? 1 : 0
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.02) }
                GradientStop { position: 1; color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.34) }
            }
            border.width: bb.focused ? 2 : 1
            border.color: bb.focused ? root.accent : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        Kirigami.Icon {
            id: appIcon
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            width: root.grid[1]; height: width
            source: bb.iconSource
            scale: bbArea.pressed ? 0.92 : (bb.hot ? 1.06 : 1)
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            visible: bb.pinned
            width: 12; height: 12; radius: 6
            color: root.accent
            border.width: 2
            border.color: Kirigami.Theme.backgroundColor
            anchors.right: appIcon.right
            anchors.top: appIcon.top
            anchors.margins: 4
        }
        Text {
            anchors.top: appIcon.bottom
            anchors.topMargin: 4
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 14
            horizontalAlignment: Text.AlignHCenter
            text: bb.label
            color: root.textColor
            font.family: "Inter"
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        MouseArea {
            id: bbArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: moving ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            preventStealing: bb.movable
            property bool moving: false
            property point from
            onPressed: (m) => { from = Qt.point(m.x, m.y); moving = false; }
            onPositionChanged: (m) => {
                if (!bb.movable || !(pressedButtons & Qt.LeftButton)) return;
                if (!moving && Math.abs(m.x - from.x) + Math.abs(m.y - from.y) < 12) return;
                moving = true;
                bb.dragMoved(m.x, m.y);
            }
            onReleased: if (moving) bb.dragDone()
            onCanceled: if (moving) { moving = false; bb.dragDone(); }
            onClicked: (m) => { if (moving) { moving = false; return; } m.button === Qt.RightButton ? bb.context() : bb.activated(); }
        }
    }

    component RoundButton: Rectangle {
        id: rb
        property string iconName
        property string tip
        property bool lit: false
        signal clicked()
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        radius: 16
        color: rb.lit ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.3) : (rbArea.containsMouse ? root.hover : "transparent")
        Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: rb.iconName; isMask: true; color: root.textColor }
        MouseArea { id: rbArea; anchors.fill: parent; hoverEnabled: true; onClicked: rb.clicked() }
        QQC2.ToolTip.visible: rbArea.containsMouse
        QQC2.ToolTip.text: rb.tip
        QQC2.ToolTip.delay: 500
    }
}