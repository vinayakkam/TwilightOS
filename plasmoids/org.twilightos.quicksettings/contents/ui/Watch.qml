/*
    TwilightOS Quick Settings: live volume, network and battery changes, so the top-bar icons
    follow the volume keys, a dropped network or the charger at once. Event-driven: nothing is
    polled. Loaded separately, so the panel still works if one of these modules changes.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import org.kde.plasma.networkmanagement as NM
import org.kde.plasma.private.volume as Volume
import org.kde.plasma.private.battery as Battery

Item {
    id: w
    signal volume(int percent, bool muted)
    signal other()

    readonly property var sink: Volume.PreferredDevice.sink
    readonly property int level: sink ? Math.round(sink.volume / 65536 * 100) : -1
    readonly property bool muted: sink ? sink.muted : false
    onLevelChanged: if (level >= 0) volume(level, muted)
    onMutedChanged: if (level >= 0) volume(level, muted)

    NM.NetworkStatus { onActiveConnectionsChanged: w.other() }
    NM.ConnectionIcon { id: icon; onConnectionIconChanged: w.other() }
    Battery.BatteryControlModel {
        id: bat
        readonly property string key: hasBatteries + "/" + percent + "/" + pluggedIn
        onKeyChanged: w.other()
    }
}
