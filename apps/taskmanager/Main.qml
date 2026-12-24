/*
    TwilightOS Task Manager: a Windows-style task manager.
      Processes   - apps and background processes with live CPU / memory, End task
      Performance - CPU, memory, disk and network graphs
      Startup     - apps that start at sign-in (opens Settings)
    Uses KDE's ksystemstats sensors and the ksysguard process model (the same data
    as System Monitor), so numbers are real-time and accurate.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.ksysguard.sensors as Sensors
import org.kde.ksysguard.process as Process
import org.kde.ksysguard.formatter as Formatter
import org.kde.plasma.plasma5support as P5Support

QQC2.ApplicationWindow {
    id: app
    width: 1060
    height: 700
    minimumWidth: 760
    minimumHeight: 480
    visible: true

    // Wayland app id = reversed organisation domain + executable name ("qml" for both
    // TwilightOS apps), so each app sets its own domain before its window is shown:
    // org.twilightos.taskmanager.qml
    readonly property bool appIdentity: { Qt.application.domain = "taskmanager.twilightos.org"; Qt.application.name = "TwilightOS Task Manager"; return true; }
    title: "Task Manager"
    color: base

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
    readonly property color side: Qt.darker(pal.window, 1.06)
    readonly property color card: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.045)
    readonly property color border: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.07)
    readonly property color textColor: pal.windowText
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)
    readonly property color dim: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.45)
    readonly property color accent: unmix(pal.highlight, pal.base)
    readonly property color hotText: luminance(base) > 0.4 ? "#b3401f" : "#ffd0c2"
    readonly property color cpuColor: accent
    readonly property color memColor: "#a46bff"
    readonly property color diskColor: "#5fd39b"
    readonly property color netColor: "#5eb7d0"

    // optional first argument: processes | performance | startup
    property string page: {
        const a = Qt.application.arguments;
        for (let i = 0; i < a.length; i++) if (["processes", "performance", "startup"].includes(a[i])) return a[i];
        return "processes";
    }
    property var selectedPids: []
    property string selectedName: ""
    property string filter: ""

    // ---------------- Data ----------------
    Sensors.Sensor { id: cpuSensor; sensorId: "cpu/all/usage"; updateRateLimit: 1000 }
    Sensors.Sensor { id: memUsed; sensorId: "memory/physical/used"; updateRateLimit: 1000 }
    Sensors.Sensor { id: memTotal; sensorId: "memory/physical/total" }
    Sensors.Sensor { id: memPct; sensorId: "memory/physical/usedPercent"; updateRateLimit: 1000 }
    Sensors.Sensor { id: diskRead; sensorId: "disk/all/read"; updateRateLimit: 1000 }
    Sensors.Sensor { id: diskWrite; sensorId: "disk/all/write"; updateRateLimit: 1000 }
    Sensors.Sensor { id: netDown; sensorId: "network/all/download"; updateRateLimit: 1000 }
    Sensors.Sensor { id: netUp; sensorId: "network/all/upload"; updateRateLimit: 1000 }

    property var cpuHist: []
    property var memHist: []
    property var diskHist: []
    property var netHist: []
    function push(arr, v) { const a = arr.slice(-59); a.push(v || 0); return a; }
    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            app.cpuHist = app.push(app.cpuHist, cpuSensor.value);
            app.memHist = app.push(app.memHist, memPct.value);
            app.diskHist = app.push(app.diskHist, (diskRead.value || 0) + (diskWrite.value || 0));
            app.netHist = app.push(app.netHist, (netDown.value || 0) + (netUp.value || 0));
        }
    }
    function bytes(v) { return Formatter.Formatter.formatValueShowNull(v || 0, Formatter.Units.UnitByte); }
    function rate(v) { return Formatter.Formatter.formatValueShowNull(v || 0, Formatter.Units.UnitByteRate); }

    // Every running process with live CPU and memory (the app-grouped model only
    // lists sandboxed/launched apps and missed Plasma, KWin and services).
    Process.ProcessDataModel {
        id: appsModel
        enabled: app.page === "processes"
        flatList: true
        // columns: 0 name, 1 CPU, 2 memory
        // vmURSS is the memory only that process uses; unlike vmPSS it is readable for all of
        // them. vmRSS (column 3, hidden) tells kernel threads apart: they have none.
        enabledAttributes: ["name", "usage", "vmURSS", "vmRSS"]
    }
    Process.ProcessController { id: controller; window: app }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source) => disconnectSource(source)
        function run(cmd) { connectSource("setsid -f " + cmd + " >/dev/null 2>&1"); }
    }

    function endTask() {
        if (app.selectedPids.length === 0) return;
        // ask first; the same task again (it is still there) is forced to stop
        controller.sendSignal(app.selectedPids, app.stuck ? 5 : 4);   // KillSignal : TerminateSignal
        app.askedPids = app.selectedPids;
    }
    property var askedPids: []
    readonly property bool stuck: selectedPids.length > 0 && JSON.stringify(askedPids) === JSON.stringify(selectedPids)
    // forget the selection once the task is gone
    Timer {
        interval: 700; repeat: true
        running: app.selectedPids.length > 0 && app.page === "processes"
        onTriggered: {
            const x = new XMLHttpRequest();
            x.open("GET", "file:///proc/" + app.selectedPids[0] + "/stat", false);
            try { x.send(); } catch (e) { return; }
            if (!x.responseText || /\) Z /.test(x.responseText)) { app.selectedPids = []; app.askedPids = []; app.selectedName = ""; }
        }
    }
    // click a column to sort by it; again to reverse
    property int sortCol: 2
    property bool sortDown: true
    function sortBy(c) { if (sortCol === c) sortDown = !sortDown; else { sortCol = c; sortDown = c !== 0; } }
    component SortArea: MouseArea { property int col; cursorShape: Qt.PointingHandCursor; onClicked: app.sortBy(col) }
    function arrow(c) { return sortCol === c ? (sortDown ? "  ↓" : "  ↑") : ""; }

    // ================= Components =================
    component Label: Text {
        textFormat: Text.PlainText      // names come from files, networks and other programs
        color: app.textColor
        font.family: "Inter"
        font.pixelSize: 13
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Sub: Label { color: app.subtext; font.pixelSize: 12 }

    component Button: Rectangle {
        id: b
        property string text
        property string iconName
        property bool primary: false
        property bool enabledState: true
        signal clicked()
        implicitWidth: br.implicitWidth + 24
        implicitHeight: 32
        radius: 6
        opacity: enabledState ? 1 : 0.45
        color: b.primary ? (ba.containsMouse ? Qt.lighter(app.accent, 1.08) : app.accent)
                         : (ba.containsMouse ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.1) : Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06))
        border.color: b.primary ? "transparent" : app.border
        RowLayout {
            id: br
            anchors.centerIn: parent
            spacing: 8
            Kirigami.Icon { visible: b.iconName !== ""; source: b.iconName; isMask: true; color: b.primary ? app.accentText : app.textColor; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
            Label { text: b.text; color: b.primary ? app.accentText : app.textColor }
        }
        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; enabled: b.enabledState; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    // Line graph over the last 60 samples
    component Graph: Canvas {
        id: g
        property var values: []
        property color color: app.accent
        property real maximum: 100   // 0 = auto
        onValuesChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height, n = 60;
            ctx.strokeStyle = Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06);
            ctx.lineWidth = 1;
            for (let i = 1; i < 4; i++) { ctx.beginPath(); ctx.moveTo(0, h * i / 4); ctx.lineTo(w, h * i / 4); ctx.stroke(); }
            if (values.length < 2) return;
            const max = maximum > 0 ? maximum : Math.max(1, ...values) * 1.15;
            const x = i => i * (w / (values.length - 1));   // stretch history across the full width
            const y = v => h - Math.min(1, v / max) * (h - 2) - 1;
            ctx.beginPath();
            ctx.moveTo(x(0), h);
            for (let i = 0; i < values.length; i++) ctx.lineTo(x(i), y(values[i]));
            ctx.lineTo(x(values.length - 1), h);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(g.color.r, g.color.g, g.color.b, 0.18);
            ctx.fill();
            ctx.beginPath();
            for (let i = 0; i < values.length; i++) i === 0 ? ctx.moveTo(x(i), y(values[i])) : ctx.lineTo(x(i), y(values[i]));
            ctx.strokeStyle = g.color;
            ctx.lineWidth = 2;
            ctx.stroke();
        }
    }

    // ================= Layout =================
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---------- Sidebar ----------
        Rectangle {
            Layout.preferredWidth: 220
            Layout.fillHeight: true
            color: app.side
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4
                RowLayout {
                    Layout.bottomMargin: 14
                    Layout.leftMargin: 6
                    Layout.topMargin: 6
                    spacing: 10
                    Kirigami.Icon { source: "utilities-system-monitor"; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
                    Label { text: "Task Manager"; font.pixelSize: 15; font.weight: Font.DemiBold }
                }
                Repeater {
                    model: [
                        { id: "processes", title: "Processes", icon: "view-app-grid" },
                        { id: "performance", title: "Performance", icon: "office-chart-line" },
                        { id: "startup", title: "Startup apps", icon: "system-run" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool current: app.page === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 6
                        color: current ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.07) : (na.containsMouse ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.04) : "transparent")
                        Rectangle { visible: parent.current; width: 3; height: 16; radius: 1.5; color: app.accent; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            spacing: 12
                            Kirigami.Icon { source: modelData.icon; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                            Label { text: modelData.title; Layout.fillWidth: true }
                        }
                        MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; onClicked: app.page = modelData.id }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // ---------- Content ----------
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: ["processes", "performance", "startup"].indexOf(app.page)

            // ===== Processes =====
            ColumnLayout {
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 20
                    Layout.bottomMargin: 12
                    spacing: 10
                    Label { text: "Processes"; font.pixelSize: 24; font.weight: Font.DemiBold; Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredWidth: 240
                        Layout.preferredHeight: 32
                        radius: 6
                        color: Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.06)
                        border.color: search.activeFocus ? app.accent : app.border
                        TextInput {
                            id: search
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: app.textColor
                            font.family: "Inter"
                            font.pixelSize: 13
                            clip: true
                            onTextChanged: app.filter = text
                            Text { visible: !search.text; text: "Type a name to search"; color: app.dim; font: search.font; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    Button { text: "Run new task"; iconName: "list-add"; onClicked: exec.run("krunner") }
                    Button { text: app.stuck ? "Force stop" : "End task"; iconName: "dialog-cancel"; primary: true; enabledState: app.selectedPids.length > 0; onClicked: app.endTask() }
                }

                // Totals header (Windows-style column headers with live totals)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    color: "transparent"
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: app.border }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        spacing: 0
                        Sub { text: "Name" + app.arrow(0); Layout.fillWidth: true; SortArea { anchors.fill: parent; col: 0 } }
                        ColumnLayout {
                            Layout.preferredWidth: 110
                            spacing: 0
                            Label { text: Math.round(cpuSensor.value || 0) + "%"; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignRight }
                            Sub { text: "CPU" + app.arrow(1); Layout.alignment: Qt.AlignRight; SortArea { anchors.fill: parent; anchors.margins: -10; anchors.topMargin: -26; col: 1 } }
                        }
                        ColumnLayout {
                            Layout.preferredWidth: 140
                            spacing: 0
                            Label { text: Math.round(memPct.value || 0) + "%"; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignRight }
                            Sub { text: "Memory" + app.arrow(2); Layout.alignment: Qt.AlignRight; SortArea { anchors.fill: parent; anchors.margins: -10; anchors.topMargin: -26; col: 2 } }
                        }
                    }
                }

                KItemModels.KSortFilterProxyModel {
                    id: sortedApps
                    sourceModel: appsModel
                    sortColumn: app.sortCol
                    sortRoleName: app.sortCol === 0 ? "display" : "Value"
                    sortCaseSensitivity: Qt.CaseInsensitive
                    sortOrder: app.sortDown ? Qt.DescendingOrder : Qt.AscendingOrder
                    filterKeyColumn: -1         // re-check a row when any column changes (memory arrives late)
                    // Hide kernel threads (they have no memory of their own) and apply
                    // the search box.
                    filterRowCallback: function(row, parent) {
                        const m = appsModel;
                        if (!m.data(m.index(row, 3, parent), Qt.DisplayRole)) return false;
                        if (!app.filter) return true;
                        return String(m.data(m.index(row, 0, parent), Qt.DisplayRole)).toLowerCase().includes(app.filter.toLowerCase());
                    }
                }
                Connections { target: app; function onFilterChanged() { sortedApps.invalidate(); } }

                TableView {
                    id: table
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: sortedApps
                    columnWidthProvider: (c) => c === 0 ? Math.max(200, table.width - 250 - 40) : (c === 1 ? 110 : (c === 2 ? 140 : 0))
                    rowHeightProvider: () => 38
                    leftMargin: 20
                    rightMargin: 20
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

                    delegate: Rectangle {
                        id: cell
                        required property int row
                        required property int column
                        required property var model
                        readonly property bool selected: app.selectedPids.length > 0 && JSON.stringify(app.selectedPids) === JSON.stringify(model.PIDs || [])
                        color: selected ? Qt.rgba(app.accent.r, app.accent.g, app.accent.b, 0.22)
                                        : (row % 2 ? Qt.rgba(app.textColor.r, app.textColor.g, app.textColor.b, 0.02) : "transparent")
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: cell.column === 0 ? 8 : 0
                            anchors.rightMargin: 8
                            spacing: 10
                            Kirigami.Icon {
                                visible: cell.column === 0
                                // a process name usually matches its app icon (firefox, konsole, dolphin...)
                                source: cell.column === 0 ? String(cell.model.display || "").toLowerCase() : ""
                                fallback: "application-x-executable"
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: cell.column === 0 ? Text.AlignLeft : Text.AlignRight
                                text: cell.model.display || ""
                                // heat the CPU / memory cells like Windows does
                                color: cell.column === 1 && (cell.model.Value || 0) > 25 ? app.hotText : app.textColor
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: { app.selectedPids = cell.model.PIDs || []; app.selectedName = sortedApps.data(sortedApps.index(cell.row, 0), Qt.DisplayRole) || ""; }
                            onDoubleClicked: app.page = "performance"
                        }
                    }
                }
            }

            // ===== Performance =====
            Flickable {
                contentHeight: perf.implicitHeight + 40
                clip: true
                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                ColumnLayout {
                    id: perf
                    x: 20
                    y: 20
                    width: parent.width - 40
                    spacing: 14
                    Label { text: "Performance"; font.pixelSize: 24; font.weight: Font.DemiBold }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: width > 760 ? 2 : 1
                        columnSpacing: 14
                        rowSpacing: 14

                        Repeater {
                            model: [
                                { title: "CPU", color: app.cpuColor, kind: "cpu" },
                                { title: "Memory", color: app.memColor, kind: "mem" },
                                { title: "Disk", color: app.diskColor, kind: "disk" },
                                { title: "Network", color: app.netColor, kind: "net" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 230
                                radius: 10
                                color: app.card
                                border.color: app.border
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    spacing: 8
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Rectangle { width: 10; height: 10; radius: 5; color: modelData.color }
                                        Label { text: modelData.title; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                        Label {
                                            font.pixelSize: 15
                                            color: modelData.color
                                            text: modelData.kind === "cpu" ? Math.round(cpuSensor.value || 0) + "%"
                                                : modelData.kind === "mem" ? Math.round(memPct.value || 0) + "%"
                                                : modelData.kind === "disk" ? app.rate((diskRead.value || 0) + (diskWrite.value || 0))
                                                : app.rate((netDown.value || 0) + (netUp.value || 0))
                                        }
                                    }
                                    Graph {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        color: modelData.color
                                        maximum: modelData.kind === "cpu" || modelData.kind === "mem" ? 100 : 0
                                        values: modelData.kind === "cpu" ? app.cpuHist : modelData.kind === "mem" ? app.memHist
                                              : modelData.kind === "disk" ? app.diskHist : app.netHist
                                    }
                                    Sub {
                                        text: modelData.kind === "cpu" ? "Utilisation over the last 60 seconds"
                                            : modelData.kind === "mem" ? app.bytes(memUsed.value) + " in use of " + app.bytes(memTotal.value)
                                            : modelData.kind === "disk" ? "Read " + app.rate(diskRead.value) + "  ·  Write " + app.rate(diskWrite.value)
                                            : "Receive " + app.rate(netDown.value) + "  ·  Send " + app.rate(netUp.value)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ===== Startup apps =====
            ColumnLayout {
                spacing: 14
                Label { text: "Startup apps"; font.pixelSize: 24; font.weight: Font.DemiBold; Layout.margins: 20; Layout.bottomMargin: 0 }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 20
                    Layout.rightMargin: 20
                    Layout.preferredHeight: 84
                    radius: 10
                    color: app.card
                    border.color: app.border
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 16
                        Kirigami.Icon { source: "system-run"; Layout.preferredWidth: 32; Layout.preferredHeight: 32 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Label { text: "Apps that start when you sign in"; font.weight: Font.DemiBold }
                            Sub { text: "Fewer startup apps means a faster sign-in and more free memory." }
                        }
                        Button { text: "Manage"; primary: true; onClicked: exec.run("twilightos-settings apps/startup") }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }

    // Ctrl+Shift+Esc opens this window; Delete ends the selected task, like Windows
    Shortcut { sequence: "Delete"; enabled: !search.activeFocus; onActivated: app.endTask() }
    Shortcut { sequence: StandardKey.Find; onActivated: { app.page = "processes"; search.forceActiveFocus(); } }
}
