/*
    TwilightOS top bar, centre: date and time. Click for the calendar.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import QtCore

import org.kde.plasma.plasmoid
import org.kde.plasma.clock as PlasmaClock
import org.kde.plasma.workspace.calendar as PlasmaCalendar
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color subtext: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.66)

    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: Qt.formatDate(now, Qt.locale().dateFormat(Locale.LongFormat))
    toolTipSubText: ""

    property date now: new Date()

    // Settings > Time & language > Date & time writes ~/.config/twilightosrc [Clock]
    property bool use24: true
    property bool seconds: false
    function readPrefs() {
        const x = new XMLHttpRequest();   // file reads allowed by QML_XHR_ALLOW_FILE_READ (plasma env)
        x.open("GET", StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/twilightosrc", false);
        try { x.send(); } catch (e) { return; }
        const t = x.responseText || "";
        const get = (k, d) => { const m = t.match(new RegExp("^" + k + "=(true|false)", "m")); return m ? m[1] === "true" : d; };
        use24 = get("Use24Hour", true);
        seconds = get("ShowSeconds", false);
    }
    readonly property string timeFormat: (use24 ? "HH:mm" : "h:mm AP") .replace("mm", seconds ? "mm:ss" : "mm")

    // Wake once a minute, right after the minute turns (every second only if the
    // user asked for seconds).
    // Plasma's clock: ticks on the minute (or second) and also right after waking from sleep,
    // a time change or a new time zone, which a plain timer sleeps through.
    PlasmaClock.Clock {
        id: clock
        trackSeconds: root.seconds
        onTimeChanged: root.now = new Date()
        onTimeZoneChanged: { Date.timeZoneUpdated(); root.now = new Date(); }
    }
    Component.onCompleted: readPrefs()
    // Settings bumps this after changing the clock options
    readonly property string revision: Plasmoid.configuration.revision || ""
    onRevisionChanged: { readPrefs(); now = new Date(); }

    compactRepresentation: MouseArea {
        id: area
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded
        Layout.minimumWidth: row.implicitWidth + 20
        Layout.preferredWidth: row.implicitWidth + 20
        Layout.fillHeight: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 6
            color: area.containsMouse || root.expanded ? Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 0.07) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10
            Text {
                text: Qt.formatDate(root.now, "ddd d MMM")
                color: root.subtext
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.Medium
            }
            Text {
                text: Qt.formatTime(root.now, root.timeFormat)
                color: root.textColor
                font.family: "Inter"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    fullRepresentation: PlasmaCalendar.MonthView {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 22
        today: root.now
        showWeekNumbers: false
    }
}
