/*
    TwilightOS Wi-Fi: state and actions shared by Settings and Quick Settings.
    Drives /usr/local/bin/twilightos-wifi; the two windows only draw it.

    SPDX-FileCopyrightText: 2026 TwilightOS Project
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtCore
import org.kde.plasma.plasma5support as P5Support

Item {
    id: ctl
    visible: false

    // look for networks while this is true (the list is on screen and Wi-Fi is on)
    property bool scanning: false

    // Networks {netId, ssid, level, secure, known, current}. Updated in place, so a refresh
    // never rebuilds the row you're typing a password into. Ids are the name in hex.
    readonly property ListModel networks: ListModel {}
    property bool hasDevice: true
    property string openId: ""      // the expanded row
    property string busyId: ""      // the network being connected to
    property bool asking: false     // the expanded row asks for a password
    property string error: ""

    signal changed()                // connected, disconnected or forgotten
    signal notice(string text, bool isError)
    signal enterprise()             // needs a work or school sign-in

    readonly property string helper: "/usr/local/bin/twilightos-wifi"
    property bool listing: false

    P5Support.DataSource {
        id: sh
        engine: "executable"
        property int seq: 0
        property var callbacks: ({})
        onNewData: (source, data) => {
            const cb = callbacks[source];
            delete callbacks[source];
            disconnectSource(source);
            let j;
            try { j = JSON.parse(String(data.stdout || "")); } catch (e) { j = { ok: false, msg: "Something went wrong. Try again." }; }
            if (cb) cb(j);
        }
        function run(args, cb) {
            const src = ctl.helper + " " + args + "  # " + (++seq);
            callbacks[src] = cb;
            connectSource(src);
        }
    }

    // often until the first networks show up, then calmly
    Timer {
        interval: ctl.networks.count === 0 ? 2500 : 10000
        running: ctl.scanning && ctl.busyId === ""
        repeat: true
        onTriggered: ctl.refresh(true)
    }
    // show what NetworkManager already knows at once, then scan for the rest
    onScanningChanged: if (scanning) refresh(false, () => { if (ctl.scanning && ctl.busyId === "") ctl.refresh(true); })

    function refresh(scan, then) {
        if (listing) return;
        listing = true;
        sh.run("list" + (scan ? " --scan" : ""), j => {
            ctl.listing = false;
            if (!j.networks) return;
            ctl.hasDevice = j.device !== false;
            ctl.sync(j.networks);
            if (then) then();
        });
    }
    function indexOf(id) {
        for (let i = 0; i < networks.count; i++) if (networks.get(i).netId === id) return i;
        return -1;
    }
    function sync(list) {
        const rows = list.map(n => ({ netId: n.id, ssid: n.ssid, level: n.signal, secure: n.secure, known: n.saved, current: n.active }));
        const ids = rows.map(r => r.netId);
        for (let i = networks.count - 1; i >= 0; i--) {
            const id = networks.get(i).netId;
            if (!ids.includes(id) && id !== openId) networks.remove(i);
        }
        rows.forEach((r, i) => {
            const at = indexOf(r.netId);
            if (at < 0) { networks.insert(openId === "" ? Math.min(i, networks.count) : networks.count, r); return; }
            networks.set(at, r);
            // keep rows where they are while one is open
            if (openId === "" && at !== i && i < networks.count) networks.move(at, i, 1);
        });
    }

    // a click on a network: connect, ask for the password, or show what can be done with it
    function click(id, secure, known, current) {
        if (busyId !== "") return;
        if (openId === id) { close(); return; }
        error = "";
        asking = secure && !known && !current;
        openId = id;
        if (!current && !asking) connectTo(id, "");
    }
    function close() { openId = ""; asking = false; error = ""; }

    function connectTo(id, password) {
        if (busyId !== "") return;
        busyId = id;
        error = "";
        const done = j => {
            ctl.busyId = "";
            if (j.ok) { ctl.close(); ctl.notice(j.msg, false); }
            else {
                // keep what was typed on screen, whatever went wrong
                ctl.asking = !!j.needPassword || password !== "";
                ctl.error = j.msg || "";
                if (j.enterprise) ctl.enterprise();
            }
            ctl.changed();
            ctl.refresh(false);
        };
        if (password === "") { sh.run("connect " + id, done); return; }
        // The password travels in a private file (the per-user run folder), never on a command
        // line. A synchronous PUT to file:// silently writes nothing, so wait for the async one.
        const url = StandardPaths.writableLocation(StandardPaths.RuntimeLocation) + "/twilightos-wifi-" + Date.now() + ".pw";
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState === XMLHttpRequest.DONE)
                sh.run("connect " + id + " '" + decodeURIComponent(String(url).replace(/^file:\/\//, "")) + "'", done);
        };
        x.open("PUT", url);
        x.send(password);
    }
    function disconnect() { act("disconnect"); }
    function forget(id) { act("forget " + id); }
    function act(args) {
        close();
        sh.run(args, j => { if (j.msg) ctl.notice(j.msg, !j.ok); ctl.changed(); ctl.refresh(false); });
    }
}
