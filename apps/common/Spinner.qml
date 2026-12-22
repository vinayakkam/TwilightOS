/*
    TwilightOS spinner: a quiet arc instead of the stock gear.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

Item {
    id: sp
    property color color: "white"
    implicitWidth: 18
    implicitHeight: 18
    Canvas {
        id: arc
        anchors.fill: parent
        property color ink: sp.color
        onInkChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.lineWidth = 2;
            c.lineCap = "round";
            c.strokeStyle = ink;
            c.beginPath();
            c.arc(width / 2, height / 2, Math.min(width, height) / 2 - 1.5, 0, Math.PI * 1.4);
            c.stroke();
        }
        // runs only while it can be seen
        RotationAnimator on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: sp.visible }
    }
}
