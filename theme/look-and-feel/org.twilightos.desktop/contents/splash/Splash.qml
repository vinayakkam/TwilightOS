/*
    TwilightOS splash: carries the sign-in screen's look over to the desktop.
    Shown by ksplashqml, which counts "stage" up from 1 to 6 while the desktop starts.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

Rectangle {
    id: root
    color: "#0d1428"

    property int stage

    Image {
        anchors.fill: parent
        source: "file:///usr/share/wallpapers/Twilight/contents/images/2560x1440.jpg"
        sourceSize: Qt.size(root.width, root.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 0.45 : 0
        Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    }

    Image {
        id: logo
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -30
        source: "file:///usr/share/pixmaps/twilightos-logo.svg"
        width: 112; height: 112
        sourceSize: Qt.size(224, 224)
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: logo.bottom
        anchors.topMargin: 44
        width: 180; height: 4; radius: 2
        color: Qt.rgba(1, 1, 1, 0.14)
        Rectangle {
            height: parent.height
            radius: 2
            color: "#f2683a"
            width: parent.width * Math.min(1, Math.max(0.08, root.stage / 6))
            Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
        }
    }
}
