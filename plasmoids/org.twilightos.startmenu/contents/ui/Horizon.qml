/*
    The launcher's living horizon: a small landscape whose sky follows the real time of day.
    The sun crosses it from 6:00 to 18:00, the moon from 18:00 to 6:00, stars come out at
    night, the moon shows its real phase, and the nearest hills take the menu's own colour so the scene melts into it.

    Nothing here moves on its own: it is redrawn when the time changes and plays one short
    rise when the menu opens, so it costs nothing while idle.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

Item {
    id: sky

    property date now: new Date()
    property color ground: "#0d1428"
    property real corner: 5
    property int riseTime: 700          // 0 turns the opening animation off

    readonly property real hour: now.getHours() + now.getMinutes() / 60
    readonly property bool day: hour >= 6 && hour < 18
    // 0 at rising, 1 at setting
    readonly property real travel: day ? (hour - 6) / 12 : ((hour + 6) % 24) / 12
    // 0 by day, 1 in the middle of the night
    readonly property real night: hour < 4.5 || hour > 20.5 ? 1 : hour < 6.5 ? (6.5 - hour) / 2 : hour > 18 ? (hour - 18) / 2.5 : 0

    // hour, top of the sky, middle, just above the horizon
    readonly property var palette: [
        [0,    "#060a1c", "#111a3c", "#27365f"],
        [4.5,  "#0d1433", "#2c2c5c", "#6d4a72"],
        [6,    "#263a78", "#a0618a", "#ff9e6b"],
        [7.5,  "#3b6fb5", "#9fb3d9", "#ffd3a1"],
        [10,   "#2a6cb8", "#6aa9e0", "#c6e2f3"],
        [15,   "#2a68b0", "#74aadb", "#e3e6df"],
        [17,   "#3a4f93", "#c97f86", "#ffbe74"],
        [18.2, "#23245c", "#a3456f", "#ff8348"],
        [19.5, "#131741", "#53305f", "#c2554f"],
        [21,   "#080d26", "#1a2149", "#3d3c68"],
        [24,   "#060a1c", "#111a3c", "#27365f"]]
    // 0 new moon, 0.5 full, counted from the new moon of 6 January 2000
    readonly property real phase: {
        const days = (now.getTime() - Date.UTC(2000, 0, 6, 18, 14)) / 86400000;
        return (days / 29.530588853) % 1;
    }
    function mix(a, b, t) {
        const p = Qt.color(a), q = Qt.color(b);
        return Qt.rgba(p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t, 1);
    }
    function tone(i) {
        for (let k = 1; k < palette.length; k++) {
            const a = palette[k - 1], b = palette[k];
            if (hour <= b[0]) return mix(a[i], b[i], (hour - a[0]) / (b[0] - a[0]));
        }
        return palette[0][i];
    }
    readonly property color high: tone(1)
    readonly property color middle: tone(2)
    readonly property color low: tone(3)

    // played when the menu opens
    property real rise: 1
    function play() { if (riseTime > 0) rising.restart(); else rise = 1; }
    NumberAnimation { id: rising; target: sky; property: "rise"; from: 0; to: 1; duration: sky.riseTime; easing.type: Easing.OutCubic }

    clip: true

    Rectangle {
        anchors.fill: parent
        topLeftRadius: sky.corner
        topRightRadius: sky.corner
        gradient: Gradient {
            GradientStop { position: 0.0; color: sky.high }
            GradientStop { position: 0.5; color: sky.middle }
            GradientStop { position: 0.92; color: sky.low }
        }
    }

    // stars, always in the same places
    Canvas {
        anchors.fill: parent
        visible: sky.night > 0
        opacity: sky.night * sky.rise
        onPaint: {
            const c = getContext("2d");
            c.reset();
            let seed = 7;
            const next = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
            for (let i = 0; i < 95; i++) {
                const x = next() * width, y = Math.pow(next(), 1.4) * height * 0.72, r = 0.4 + next() * next() * 1.5;
                c.globalAlpha = 0.25 + next() * 0.65;
                c.fillStyle = i % 9 === 0 ? "#ffd9b0" : "#ffffff";
                c.beginPath();
                c.arc(x, y, r, 0, 2 * Math.PI);
                c.fill();
            }
        }
    }

    // sun or moon
    Canvas {
        id: orb
        width: 280; height: 280
        readonly property real arc: Math.sin(Math.PI * sky.travel)
        x: sky.width * (0.31 + 0.60 * sky.travel) - width / 2
        y: sky.height * (0.68 - 0.40 * arc) - height / 2 + (1 - sky.rise) * 70
        property bool sun: sky.day
        // white at noon, deep orange near the horizon
        property color warm: sky.mix("#ff8a45", "#fff3d2", Math.min(1, arc * 1.5))
        property int moonDay: Math.round(sky.phase * 60)
        onSunChanged: requestPaint()
        onMoonDayChanged: requestPaint()
        onWarmChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), m = width / 2;
            c.reset();
            const tint = sun ? warm : Qt.color("#dfe6ff");
            const glow = c.createRadialGradient(m, m, 14, m, m, m);
            glow.addColorStop(0, Qt.rgba(tint.r, tint.g, tint.b, sun ? 0.60 : 0.30));
            glow.addColorStop(0.18, Qt.rgba(tint.r, tint.g, tint.b, sun ? 0.30 : 0.14));
            glow.addColorStop(0.40, Qt.rgba(tint.r, tint.g, tint.b, sun ? 0.12 : 0.05));
            glow.addColorStop(0.70, Qt.rgba(tint.r, tint.g, tint.b, sun ? 0.03 : 0.012));
            glow.addColorStop(1, Qt.rgba(tint.r, tint.g, tint.b, 0));
            c.fillStyle = glow;
            c.fillRect(0, 0, width, height);
            c.fillStyle = sun ? sky.mix(warm, "#ffffff", 0.45) : "#f3f1e6";
            c.beginPath();
            if (sun) {
                c.arc(m, m, 21, 0, 2 * Math.PI);
            } else {
                // the lit side: down the outer edge, back up the line between light and dark
                const r = 20, p = Math.min(0.95, Math.max(0.05, sky.phase)), side = p < 0.5 ? 1 : -1, bulge = Math.cos(2 * Math.PI * p);
                for (let a = -90; a <= 90; a += 5) c.lineTo(m + side * r * Math.cos(a * Math.PI / 180), m + r * Math.sin(a * Math.PI / 180));
                for (let a = 90; a >= -90; a -= 5) c.lineTo(m + side * bulge * r * Math.cos(a * Math.PI / 180), m + r * Math.sin(a * Math.PI / 180));
                c.closePath();
            }
            c.fill();
            if (!sun) {
                c.clip();
                c.fillStyle = "rgba(120, 125, 160, 0.20)";
                for (const [x, y, r] of [[-6, -5, 5.5], [5, -9, 3], [6, 4, 4.5], [-4, 8, 3.2], [-12, 3, 2.2]]) {
                    c.beginPath();
                    c.arc(m + x, m + y, r, 0, 2 * Math.PI);
                    c.fill();
                }
            }
        }
    }

    // three ranges of hills; nearer ones are closer to the menu's colour
    component Hills: Canvas {
        property color tint
        property real base          // height of the range, as a share of the scene
        property real jag           // how rough its outline is
        property int seed
        property real slide         // how far it moves while the menu opens
        width: sky.width
        height: sky.height + 2
        y: (1 - sky.rise) * slide
        onTintChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            // midpoint displacement: the same seed always gives the same mountains
            let s = seed;
            const next = () => { s = (s * 16807) % 2147483647; return s / 2147483647 - 0.5; };
            let p = [0.1, 0.75, 0.25, 0.95, 0.35, 0.6, 0.15].map(v => v + next() * 0.35);
            let rough = 0.42;
            while (p.length < 260) {
                const q = [];
                for (let i = 0; i < p.length - 1; i++) q.push(p[i], (p[i] + p[i + 1]) / 2 + next() * rough);
                q.push(p[p.length - 1]);
                p = q;
                rough *= 0.47;
            }
            c.fillStyle = tint;
            c.beginPath();
            c.moveTo(0, height);
            for (let i = 0; i < p.length; i++) c.lineTo(width * i / (p.length - 1), height * (1 - base - p[i] * jag));
            c.lineTo(width, height);
            c.closePath();
            c.fill();
        }
    }
    Hills { seed: 4242; base: 0.20; jag: 0.30; slide: 10; tint: sky.mix(sky.mix(sky.middle, sky.high, 0.45), sky.ground, 0.10) }
    Hills { seed: 977;  base: 0.12; jag: 0.20; slide: 22; tint: sky.mix(sky.mix(sky.middle, sky.high, 0.70), sky.ground, 0.45) }
    Hills { seed: 31337; base: 0.04; jag: 0.11; slide: 36; tint: sky.ground }
}
