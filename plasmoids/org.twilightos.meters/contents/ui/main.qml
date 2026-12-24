/*
    TwilightOS top bar: CPU and RAM as thin labelled bars. Click opens a monitor box:
    two-minute graphs, an exact memory breakdown, the busiest apps, and a button for
    Task Manager.

    Readings come straight from the kernel (/proc), so the bar needs no helper
    process or daemon and costs almost no CPU itself.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.ksysguard.process as Process
import org.kde.kitemmodels as KItemModels
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color accent: Kirigami.Theme.focusColor
    // text on the accent colour: dark on pale accents (light mode, yellow, mint)
    readonly property color accentText: {
        const f = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(accent.r) + 0.7152 * f(accent.g) + 0.0722 * f(accent.b) > 0.18 ? "#10131f" : "#ffffff";
    }
    readonly property color memColor: "#a46bff"
    readonly property color hot: "#ff6b81"
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)

    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: i18n("CPU %1% · Memory %2 of %3", Math.round(cpuPct), gb(mem.used), gb(mem.total))
    toolTipSubText: i18n("Click for details")

    // ---------------- Readings ----------------
    // CPU: busy share of all cores since the previous reading (/proc/stat).
    // Memory: "in use" = MemTotal - MemAvailable, the same figure Windows Task Manager
    // shows. File cache the kernel can drop at once is not counted as used.
    property real cpuPct: 0
    property var mem: ({ total: 0, used: 0, avail: 0, cached: 0, shared: 0, swapUsed: 0, swapTotal: 0, zramOrig: 0, zramCompr: 0 })
    readonly property real ramPct: mem.total > 0 ? 100 * mem.used / mem.total : 0
    property var lastCpu: null

    function readFile(path) {
        // needs QML_XHR_ALLOW_FILE_READ=1 (set in /etc/xdg/plasma-workspace/env)
        const x = new XMLHttpRequest();
        x.open("GET", "file://" + path, false);
        try { x.send(); } catch (e) { return ""; }
        return x.responseText || "";
    }
    function sample() {
        const f = ((readFile("/proc/stat").split("\n")[0]) || "").trim().split(/\s+/).slice(1).map(Number);
        if (f.length >= 8) {
            // idle + iowait + steal (time a VM host took back is not work done here)
            const idle = f[3] + f[4] + (f[7] || 0);
            const total = f.slice(0, 8).reduce((a, b) => a + b, 0);
            if (lastCpu && total > lastCpu.total)
                cpuPct = Math.max(0, Math.min(100, 100 * (1 - (idle - lastCpu.idle) / (total - lastCpu.total))));
            lastCpu = { idle: idle, total: total };
        }
        const mi = {};
        readFile("/proc/meminfo").split("\n").forEach(l => {
            const m = l.match(/^(\w+):\s+(\d+)/);
            if (m) mi[m[1]] = Number(m[2]) * 1024;          // kB -> bytes
        });
        if (mi.MemTotal) {
            const z = readFile("/sys/block/zram0/mm_stat").trim().split(/\s+/).map(Number);
            mem = {
                total: mi.MemTotal,
                used: mi.MemTotal - mi.MemAvailable,
                avail: mi.MemAvailable,
                cached: Math.max(0, (mi.Cached || 0) + (mi.Buffers || 0) + (mi.SReclaimable || 0) - (mi.Shmem || 0)),
                shared: mi.Shmem || 0,
                swapUsed: (mi.SwapTotal || 0) - (mi.SwapFree || 0),
                swapTotal: mi.SwapTotal || 0,
                zramOrig: z.length > 2 ? z[0] : 0,
                zramCompr: z.length > 2 ? z[1] : 0
            };
        }
    }
    function gb(bytes) {
        if (!bytes) return "0 MB";
        if (bytes >= 1073741824) return (bytes / 1073741824).toFixed(2) + " GB";
        return Math.round(bytes / 1048576) + " MB";
    }

    // Every 3 s in the bar, every second while the box is open; 60 points of history.
    property var cpuHist: []
    property var ramHist: []
    Timer {
        interval: root.expanded ? 1000 : 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.sample();
            root.cpuHist = root.cpuHist.slice(-59).concat([root.cpuPct]);
            root.ramHist = root.ramHist.slice(-59).concat([root.ramPct]);
            if (root.expanded) root.refreshTop();
        }
    }

    // Busiest processes by live CPU. The process model exists only while the box is
    // open (created fresh each time: a model switched on later never filled).
    Loader {
        id: procLoader
        active: root.expanded
        sourceComponent: Component {
            Process.ProcessDataModel {
                enabled: true
                flatList: true
                // vmURSS: memory of its own, readable for every process (vmPSS isn't). vmRSS (hidden)
                // tells kernel threads apart: they have none
                enabledAttributes: ["name", "usage", "vmURSS", "vmRSS"]
            }
        }
    }
    KItemModels.KSortFilterProxyModel {
        id: busiest
        sourceModel: procLoader.item
        sortColumn: 1
        sortRoleName: "Value"
        sortOrder: Qt.DescendingOrder
        filterRowCallback: (row, parent) => sourceModel.data(sourceModel.index(row, 3, parent), Process.ProcessDataModel.Value) > 0
    }
    property var busiestRows: []      // ("top" is a built-in property)
    function refreshTop() {
        const rows = [];
        if (!procLoader.item) { busiestRows = rows; return; }
        // most are at 0% on an idle PC: the ones with the most memory come first among those
        const val = (r, c) => busiest.data(busiest.index(r, c), Process.ProcessDataModel.Value) || 0;
        const order = [];
        for (let r = 0; r < busiest.rowCount(); r++) order.push([r, Math.round(val(r, 1)), val(r, 2)]);
        order.sort((a, b) => b[1] - a[1] || b[2] - a[2]);
        for (const [r] of order.slice(0, 5)) {
            rows.push({
                name: busiest.data(busiest.index(r, 0), Qt.DisplayRole) || "",
                cpu: busiest.data(busiest.index(r, 1), Qt.DisplayRole) || "0%",
                mem: busiest.data(busiest.index(r, 2), Qt.DisplayRole) || ""
            });
        }
        busiestRows = rows;
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source) => disconnectSource(source)
        function run(cmd) { connectSource("setsid -f " + cmd + " >/dev/null 2>&1"); root.expanded = false; }
    }

    // A bar that jumps to new values: an animation on every reading kept the top bar
    // redrawing for half of each second.
    component Meter: RowLayout {
        id: m
        property string label
        property real value: 0
        spacing: 6
        Text { text: m.label; color: root.subtext; font.family: "Inter"; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 0.4 }
        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 4
            Layout.alignment: Qt.AlignVCenter
            radius: 2
            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.12)
            Rectangle {
                height: parent.height
                radius: 2
                width: Math.max(3, Math.round(parent.width * Math.min(100, m.value) / 100))
                color: m.value > 85 ? root.hot : root.accent
            }
        }
        Text { text: Math.round(m.value) + "%"; color: root.textColor; font.family: "Inter"; font.pixelSize: 11; font.weight: Font.Medium; font.features: { "tnum": 1 }; Layout.preferredWidth: 28 }
    }

    compactRepresentation: MouseArea {
        id: area
        hoverEnabled: true
        Layout.minimumWidth: row.implicitWidth + 16
        Layout.preferredWidth: row.implicitWidth + 16
        Layout.fillHeight: true
        onClicked: root.expanded = !root.expanded

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 6
            color: area.containsMouse || root.expanded ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07) : "transparent"
        }
        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 14
            Meter { label: "CPU"; value: root.cpuPct }
            Meter { label: "RAM"; value: root.ramPct }
        }
    }


    // ---------------- The monitor box ----------------
    component Graph: Canvas {
        id: g
        property var values: []
        property color tint: root.accent
        // only draw while the box is open: the history keeps updating in the background
        onValuesChanged: if (visible && root.expanded) requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = width, h = height;
            if (values.length < 2) return;
            const step = w / (values.length - 1);
            const x = i => i * step;
            const y = v => h - Math.min(1, Math.max(0, v) / 100) * (h - 3) - 1.5;
            ctx.beginPath();
            ctx.moveTo(0, h);
            for (let i = 0; i < values.length; i++) ctx.lineTo(x(i), y(values[i]));
            ctx.lineTo(w, h);
            ctx.closePath();
            ctx.fillStyle = Qt.rgba(g.tint.r, g.tint.g, g.tint.b, 0.18);
            ctx.fill();
            ctx.beginPath();
            for (let i = 0; i < values.length; i++) i === 0 ? ctx.moveTo(x(i), y(values[i])) : ctx.lineTo(x(i), y(values[i]));
            ctx.strokeStyle = g.tint;
            ctx.lineWidth = 2;
            ctx.stroke();
        }
    }

    component Card: Rectangle {
        id: card
        property string title
        property string value
        property string detail
        property color tint      // not "color": that would replace the card's background
        property var history: []
        Layout.fillWidth: true
        Layout.preferredHeight: 116
        radius: 10
        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.05)
        border.color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.08)
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Rectangle { width: 8; height: 8; radius: 4; color: card.tint }
                Text { text: card.title; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Text { text: card.value; color: card.tint; font.family: "Inter"; font.pixelSize: 14; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
            }
            Graph { Layout.fillWidth: true; Layout.fillHeight: true; tint: card.tint; values: card.history }
            Text { text: card.detail; visible: text !== ""; color: root.subtext; font.family: "Inter"; font.pixelSize: 11 }
        }
    }

    // one line of the memory breakdown
    component MemRow: RowLayout {
        property string label
        property string value
        property color dot: "transparent"
        Layout.fillWidth: true
        spacing: 8
        Rectangle { width: 6; height: 6; radius: 3; color: parent.dot }
        Text { text: parent.label; color: root.subtext; font.family: "Inter"; font.pixelSize: 12; Layout.fillWidth: true }
        Text { text: parent.value; color: root.textColor; font.family: "Inter"; font.pixelSize: 12; font.features: { "tnum": 1 } }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 21 + 20
        Layout.minimumWidth: Layout.preferredWidth
        Layout.preferredHeight: boxCol.implicitHeight + 20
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
        id: boxCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 10

        Card {
            title: "CPU"
            value: Math.round(root.cpuPct) + "%"
            detail: "Recent activity"
            tint: root.accent
            history: root.cpuHist
        }
        Card {
            title: "Memory"
            value: root.gb(root.mem.used) + "  ·  " + Math.round(root.ramPct) + "%"
            detail: "In use of " + root.gb(root.mem.total)
            tint: root.memColor
            history: root.ramHist
        }

        // exact breakdown: used + cache + free adds up to the total
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 8
            radius: 4
            color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.1)
            Row {
                anchors.fill: parent
                Rectangle { height: parent.height; radius: 4; color: root.memColor; width: root.mem.total ? parent.width * root.mem.used / root.mem.total : 0 }
                Rectangle { height: parent.height; color: Qt.rgba(root.memColor.r, root.memColor.g, root.memColor.b, 0.4); width: root.mem.total ? parent.width * Math.min(root.mem.cached, root.mem.avail) / root.mem.total : 0 }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            MemRow { label: "In use (apps and system)"; value: root.gb(root.mem.used); dot: root.memColor }
            MemRow { label: "Cache (freed when needed)"; value: root.gb(root.mem.cached); dot: Qt.rgba(root.memColor.r, root.memColor.g, root.memColor.b, 0.4) }
            MemRow { label: "Available"; value: root.gb(root.mem.avail) }
            MemRow { label: "Compressed (zram)"; visible: root.mem.zramOrig > 0; value: root.gb(root.mem.zramOrig) + " in " + root.gb(root.mem.zramCompr) }
            MemRow { label: "Swap used"; visible: root.mem.swapTotal > 0; value: root.gb(root.mem.swapUsed) + " of " + root.gb(root.mem.swapTotal) }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Text { text: "Busiest processes"; color: root.textColor; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Text { text: "CPU"; color: root.subtext; font.family: "Inter"; font.pixelSize: 11; Layout.preferredWidth: 48; horizontalAlignment: Text.AlignRight }
            Text { text: "Memory"; color: root.subtext; font.family: "Inter"; font.pixelSize: 11; Layout.preferredWidth: 70; horizontalAlignment: Text.AlignRight }
        }
        Repeater {
            model: root.busiestRows
            delegate: RowLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 10
                Rectangle { width: 6; height: 6; radius: 3; color: index === 0 ? root.accent : Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.3) }
                Text { text: modelData.name; textFormat: Text.PlainText; color: root.textColor; font.family: "Inter"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { text: modelData.cpu; color: root.textColor; font.family: "Inter"; font.pixelSize: 12; font.features: { "tnum": 1 }; Layout.preferredWidth: 48; horizontalAlignment: Text.AlignRight }
                Text { text: modelData.mem; color: root.subtext; font.family: "Inter"; font.pixelSize: 12; font.features: { "tnum": 1 }; Layout.preferredWidth: 70; horizontalAlignment: Text.AlignRight }
            }
        }
        Text { visible: root.busiestRows.length === 0; text: "Reading processes…"; color: root.subtext; font.family: "Inter"; font.pixelSize: 12 }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.preferredHeight: 34
            radius: 8
            color: tmArea.containsMouse ? Qt.lighter(root.accent, 1.08) : root.accent
            Text { anchors.centerIn: parent; text: "Open Task Manager"; color: root.accentText; font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold }
            MouseArea { id: tmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: exec.run("twilightos-taskmanager") }
        }
        }
    }
}
