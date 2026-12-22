// TwilightOS icon theme generator.
//
//   node theme/icons/generate.mjs        -> writes theme/icons/TwilightOS/
//
// One design language for every icon:
//   apps     navy rounded tile, soft top highlight, glyph in a Twilight gradient
//   places   amber folder with a navy emblem
//   actions  2px-stroke symbolic glyphs that follow the colour scheme (currentColor)
// Unlisted icons fall back to Breeze Dark (see index.theme).

import { mkdirSync, writeFileSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const OUT = join(dirname(fileURLToPath(import.meta.url)), "TwilightOS");

const C = {
  navyTop: "#1d2a4d", navyBottom: "#0d1428",
  amber: "#f3b651", orange: "#f2683a", ember: "#cd4126",
  teal: "#5eb7d0", blue: "#4f8cff", violet: "#a46bff", green: "#5fd39b", pink: "#ff8fb1",
  text: "#f1eee6",
};

// glyph gradients per app (from -> to)
const G = {
  warm:   [C.amber, C.orange],
  ember:  [C.orange, C.ember],
  sky:    [C.teal, C.blue],
  dusk:   [C.blue, C.violet],
  meadow: [C.green, C.teal],
  rose:   [C.pink, C.orange],
};

const files = new Map();
const put = (rel, svg) => files.set(rel, svg.trim() + "\n");

// ---------------------------------------------------------------- app tiles
// The glyph is drawn in the system accent colour: KDE recolours anything with the
// "ColorScheme-Highlight" class from the current colour scheme, so changing the
// accent in Settings recolours every app tile and folder. The default below is
// only used outside KDE. A white sheen on top keeps the old gradient depth.
const ACCENT_STYLE = `<style id="current-color-scheme">.ColorScheme-Highlight{color:${C.orange};}.ColorScheme-Text{color:${C.text};}</style>`;
function tile(id, grad, glyph, brand = false) {
  return `
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
  ${ACCENT_STYLE}
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="${C.navyTop}"/><stop offset="1" stop-color="${C.navyBottom}"/>
    </linearGradient>
    <linearGradient id="sheen" gradientUnits="userSpaceOnUse" x1="12" y1="12" x2="36" y2="36">
      <stop offset="0" stop-color="#fff" stop-opacity=".38"/><stop offset=".55" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="hl" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".14"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <rect x="3" y="4" width="42" height="42" rx="11" fill="#000" opacity=".25"/>
  <rect x="3" y="3" width="42" height="42" rx="11" fill="url(#bg)"/>
  <rect x="3" y="3" width="42" height="42" rx="11" fill="url(#hl)"/>
  <rect x="3.5" y="3.5" width="41" height="41" rx="10.5" fill="none" stroke="#fff" stroke-opacity=".10"/>
  ${brand ? glyph : `<g class="ColorScheme-Highlight" fill="currentColor" stroke="currentColor">${glyph}</g>
  <g fill="url(#sheen)" stroke="url(#sheen)">${glyph}</g>`}
</svg>`;
}

// glyphs are drawn in a 48x48 box, roughly inside 13..35
const S = `stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"`;
const glyphs = {
  // The TwilightOS / Twilight start mark: three rounded tiles and an orbit dot.
  mark: `<rect stroke="none" x="13" y="13" width="10" height="10" rx="3.2" fill="#f58a5c"/>
         <circle stroke="none" cx="30" cy="18" r="4" fill="#f7c86a"/>
         <rect stroke="none" x="13" y="25" width="10" height="10" rx="3.2" fill="${C.orange}"/>
         <rect stroke="none" x="25" y="25" width="10" height="10" rx="3.2" fill="${C.amber}"/>`,
  star: `<path stroke="none" d="M24 11c1.3 7.6 3.9 10.4 13 13-9.1 2.6-11.7 5.4-13 13-1.3-7.6-3.9-10.4-13-13 9.1-2.6 11.7-5.4 13-13z"/>
         <circle stroke="none" cx="35" cy="14" r="2.2" opacity=".85"/>`,
  folder: `<path stroke="none" d="M12 16a3 3 0 0 1 3-3h6l3 3h9a3 3 0 0 1 3 3v12a3 3 0 0 1-3 3H15a3 3 0 0 1-3-3z"/>
           <path stroke="none" fill="${C.navyBottom}" opacity=".35" d="M12 20h24v2H12z"/>`,
  terminal: `<path fill="none" ${S} d="M15 18l6 6-6 6"/><path fill="none" ${S} d="M24 31h9"/>`,
  bag: `<path stroke="none" d="M14 19h20l-1.6 14.2A3 3 0 0 1 29.4 36H18.6a3 3 0 0 1-3-2.8z"/>
        <path fill="none" ${S} d="M19.5 19v-2a4.5 4.5 0 0 1 9 0v2"/>`,
  gear: (() => {
    let teeth = "";
    for (let i = 0; i < 8; i++) teeth += `<rect stroke="none" x="22" y="11" width="4" height="6" rx="1.2" transform="rotate(${i * 45} 24 24)"/>`;
    return `${teeth}<circle stroke="none" cx="24" cy="24" r="9"/><circle stroke="none" fill="${C.navyBottom}" cx="24" cy="24" r="3.6"/>`;
  })(),
  editor: `<path stroke="none" opacity=".45" d="M14 13h13l7 7v15H14z"/>
           <path fill="none" ${S} d="M18 22h9M18 27h12M18 32h6"/>
           <path stroke="none" d="M30.5 25.5l5-5 2.8 2.8-5 5-3.6.8z"/>`,
  picture: `<rect fill="none" ${S} x="12.5" y="14.5" width="23" height="19" rx="3"/>
            <path stroke="none" d="M14 31l6.5-7 4.5 4.5 3-3 6 5.5v1.5H14z"/><circle stroke="none" cx="29.5" cy="20.5" r="2.4"/>`,
  document: `<path fill="none" ${S} d="M16 12.5h11l6 6v17H16z"/><path fill="none" ${S} d="M27 12.5v6h6"/>
             <path fill="none" ${S} d="M20 25h9M20 30h7"/>`,
  capture: `<path fill="none" ${S} d="M13 19v-4a2 2 0 0 1 2-2h4M29 13h4a2 2 0 0 1 2 2v4M35 29v4a2 2 0 0 1-2 2h-4M19 35h-4a2 2 0 0 1-2-2v-4"/>
            <circle stroke="none" cx="24" cy="24" r="4.5"/>`,
  archive: `<rect stroke="none" x="12" y="13" width="24" height="7" rx="2"/>
            <path stroke="none" opacity=".75" d="M14 21h20v11a3 3 0 0 1-3 3H17a3 3 0 0 1-3-3z"/>
            <path fill="none" stroke="${C.navyBottom}" stroke-width="2.4" stroke-linecap="round" d="M21 26h6"/>`,
  disk: `<circle fill="none" ${S} cx="24" cy="24" r="11"/><path stroke="none" d="M24 13a11 11 0 0 1 11 11H24z"/>
         <circle stroke="none" cx="24" cy="24" r="2.2"/>`,
  pulse: `<path fill="none" ${S} d="M11 25h6l3-8 5 15 3.5-10 2 3H37"/>`,
  phone: `<rect fill="none" ${S} x="17" y="11.5" width="14" height="25" rx="3"/><path fill="none" ${S} d="M22 32.5h4"/>`,
  calc: `<rect fill="none" ${S} x="15" y="11.5" width="18" height="25" rx="3"/><rect stroke="none" x="18.5" y="15" width="11" height="5" rx="1"/>
         <g stroke="none"><circle cx="20" cy="25" r="1.6"/><circle cx="24" cy="25" r="1.6"/><circle cx="28" cy="25" r="1.6"/>
         <circle cx="20" cy="30" r="1.6"/><circle cx="24" cy="30" r="1.6"/><circle cx="28" cy="30" r="1.6"/></g>`,
  wine: `<path fill="none" ${S} d="M18 12h12l-1 7a5 5 0 0 1-10 0z"/><path fill="none" ${S} d="M24 24v10M19.5 35h9"/>`,
  help: `<circle fill="none" ${S} cx="24" cy="24" r="11"/><path fill="none" ${S} d="M20.5 21a3.5 3.5 0 1 1 5 3.2c-1 .5-1.5 1.2-1.5 2.3"/><circle stroke="none" cx="24" cy="30.5" r="1.5"/>`,
  film: `<rect fill="none" ${S} x="12" y="14" width="24" height="20" rx="3.5"/><path stroke="none" d="M21 19.5v9l7.5-4.5z"/>`,
  play: `<circle fill="none" ${S} cx="24" cy="24" r="11"/><path stroke="none" d="M21 18.8v10.4l8.4-5.2z"/>`,
  bars: `<path fill="none" stroke-width="4" stroke-linecap="round" d="M15.5 33v-6M24 33V16M32.5 33V22"/>`,
  info: `<circle fill="none" ${S} cx="24" cy="24" r="11"/><path fill="none" ${S} d="M24 23.5v6"/><circle stroke="none" cx="24" cy="18.7" r="1.7"/>`,
  note: `<path fill="none" ${S} d="M17 12.5h14a2.5 2.5 0 0 1 2.5 2.5v18a2.5 2.5 0 0 1-2.5 2.5H17a2.5 2.5 0 0 1-2.5-2.5V15a2.5 2.5 0 0 1 2.5-2.5z"/>
         <path fill="none" ${S} d="M19.5 19h9M19.5 24h9M19.5 29h5"/>`,
  smile: `<circle fill="none" ${S} cx="24" cy="24" r="11"/><path fill="none" ${S} d="M19 26.5a5.6 5.6 0 0 0 10 0"/>
          <circle stroke="none" cx="20" cy="20.8" r="1.7"/><circle stroke="none" cx="28" cy="20.8" r="1.7"/>`,
  list: `<path fill="none" ${S} d="M21 16.5h13M21 24h13M21 31.5h13"/>
         <g stroke="none"><circle cx="15.3" cy="16.5" r="1.9"/><circle cx="15.3" cy="24" r="1.9"/><circle cx="15.3" cy="31.5" r="1.9"/></g>`,
};

const apps = [
  // [names...], gradient, glyph
  [["twilightos-start", "start-here", "start-here-kde", "start-here-kde-plasma", "distributor-logo"], "warm", "mark"],
  [["org.twilightos.settings", "twilightos-settings"], "warm", "gear"],
  [["system-file-manager", "org.kde.dolphin"], "warm", "folder"],
  [["utilities-terminal", "org.kde.konsole", "konsole"], "sky", "terminal"],
  [["org.kde.discover", "plasmadiscover", "system-software-install"], "ember", "bag"],
  [["systemsettings", "preferences-system", "org.kde.systemsettings"], "dusk", "gear"],
  [["accessories-text-editor", "org.kde.kate", "kate"], "meadow", "editor"],
  [["org.kde.gwenview", "gwenview", "image-viewer"], "rose", "picture"],
  [["org.kde.okular", "okular", "document-viewer"], "ember", "document"],
  [["org.kde.spectacle", "spectacle", "applets-screenshooter"], "sky", "capture"],
  [["org.kde.ark", "ark", "utilities-file-archiver"], "warm", "archive"],
  [["org.kde.partitionmanager", "partitionmanager", "drive-harddisk"], "dusk", "disk"],
  [["org.kde.plasma-systemmonitor", "utilities-system-monitor", "ksysguard"], "meadow", "pulse"],
  [["org.kde.kdeconnect.app", "kdeconnect", "smartphone"], "sky", "phone"],
  [["accessories-calculator", "org.kde.kcalc"], "dusk", "calc"],
  [["wine", "wine-winecfg"], "ember", "wine"],
  [["help-browser", "help-about"], "sky", "help"],
  [["haruna", "org.kde.haruna"], "rose", "film"],
  [["mpv"], "dusk", "play"],
  [["htop"], "meadow", "bars"],
  [["hwinfo", "org.kde.kinfocenter"], "sky", "info"],
  [["kwrite", "org.kde.kwrite"], "meadow", "note"],
  [["preferences-desktop-emoticons"], "warm", "smile"],
  [["kmenuedit"], "dusk", "list"],
];
for (const [names, grad, glyph] of apps) {
  // the TwilightOS mark keeps its brand colours; every other glyph follows the accent
  const svg = tile(names[0], grad, glyphs[glyph], glyph === "mark");
  for (const n of names) put(`scalable/apps/${n}.svg`, svg);
}

// ---------------------------------------------------------------- places
// Folder body in the accent colour (back panel darkened, front lightened).
function folder(emblem) {
  const body = (d) => `<path class="ColorScheme-Highlight" fill="currentColor" d="${d}"/>`;
  const back = "M4 11a3 3 0 0 1 3-3h11l4 4h19a3 3 0 0 1 3 3v24a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3z";
  const front = "M4 19a3 3 0 0 1 3-3h34a3 3 0 0 1 3 3v20a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3z";
  return `
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
  ${ACCENT_STYLE}
  <defs>
    <linearGradient id="shade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#000" stop-opacity=".18"/><stop offset="1" stop-color="#000" stop-opacity=".38"/>
    </linearGradient>
    <linearGradient id="lift" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".42"/><stop offset="1" stop-color="#fff" stop-opacity=".12"/>
    </linearGradient>
  </defs>
  ${body(back)}<path fill="url(#shade)" d="${back}"/>
  <path fill="#fff" opacity=".9" d="M7 15h34v6H7z"/>
  ${body(front)}<path fill="url(#lift)" d="${front}"/>
  <path fill="#fff" opacity=".25" d="M4 19a3 3 0 0 1 3-3h34a3 3 0 0 1 3 3v1H4z"/>
  <g fill="none" stroke="${C.navyBottom}" stroke-opacity=".72" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">${emblem}</g>
</svg>`;
}
const emblems = {
  plain: ``,
  documents: `<path d="M19 25h10M19 29.5h10M19 34h6"/>`,
  download: `<path d="M24 23v11M19.5 29.5L24 34l4.5-4.5"/>`,
  pictures: `<path d="M18 35l4.5-5 3 3 2-2 3.5 4"/><circle cx="28" cy="25.5" r="1.6"/>`,
  music: `<path d="M22 33.5V24l7-1.5v9"/><circle cx="20.5" cy="33.5" r="1.8"/><circle cx="27.5" cy="31.5" r="1.8"/>`,
  videos: `<path d="M21.5 24.5v9l7.5-4.5z" fill="${C.navyBottom}" fill-opacity=".72"/>`,
  home: `<path d="M18 30l6-5.5 6 5.5M20 28.5V35h8v-6.5"/>`,
  desktop: `<rect x="17.5" y="23.5" width="13" height="9" rx="1.5"/><path d="M22 36h4"/>`,
  remote: `<circle cx="24" cy="29" r="5.5"/><path d="M18.5 29h11M24 23.5c2 2 2 9 0 11M24 23.5c-2 2-2 9 0 11"/>`,
  templates: `<path d="M19 24.5h10v10H19zM19 29.5h10"/>`,
  public: `<circle cx="24" cy="27" r="2.5"/><path d="M19 35a5 5 0 0 1 10 0"/>`,
};
const places = {
  plain: ["folder", "inode-directory", "folder-open"],
  documents: ["folder-documents", "folder-text"],
  download: ["folder-download", "folder-downloads"],
  pictures: ["folder-pictures", "folder-images"],
  music: ["folder-music", "folder-sound"],
  videos: ["folder-videos", "folder-video"],
  home: ["user-home", "folder-home"],
  desktop: ["user-desktop", "folder-desktop"],
  remote: ["folder-remote", "folder-network", "network-workgroup"],
  templates: ["folder-templates"],
  public: ["folder-publicshare", "folder-public"],
};
for (const [emblem, names] of Object.entries(places)) {
  const svg = folder(emblems[emblem]);
  for (const n of names) put(`scalable/places/${n}.svg`, svg);
}
put("scalable/places/user-trash.svg", `
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
  <defs><linearGradient id="t" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="${C.navyTop}"/><stop offset="1" stop-color="${C.navyBottom}"/></linearGradient></defs>
  <path fill="url(#t)" stroke="#fff" stroke-opacity=".12" d="M11 14h26l-2.4 26.2A3 3 0 0 1 31.6 43H16.4a3 3 0 0 1-3-2.8z"/>
  <rect x="8" y="9" width="32" height="6" rx="3" fill="${C.orange}"/>
  <path fill="none" stroke="${C.amber}" stroke-width="2.4" stroke-linecap="round" d="M20 21v15M28 21v15"/>
  <rect x="19" y="5.5" width="10" height="4" rx="2" fill="${C.orange}"/>
</svg>`);
for (const n of ["user-trash-full", "trash-empty"]) files.set(`scalable/places/${n}.svg`, files.get("scalable/places/user-trash.svg"));

// ---------------------------------------------------------------- symbolic actions
// 2px strokes in currentColor; Plasma recolours them via the ColorScheme-Text class.
function symbolic(body) {
  return `
<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22">
  <style id="current-color-scheme">.ColorScheme-Text{color:${C.text};}</style>
  <g class="ColorScheme-Text" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${body}</g>
</svg>`;
}
const actions = {
  "system-shutdown": `<path d="M11 3.5v7"/><path d="M6.8 6.2a6.5 6.5 0 1 0 8.4 0"/>`,
  "system-reboot": `<path d="M17.5 11a6.5 6.5 0 1 1-2-4.7"/><path d="M16.5 3.5v3.6h-3.6"/>`,
  "system-suspend": `<path d="M16.5 13.5A6.5 6.5 0 0 1 8.5 5.5a6.5 6.5 0 1 0 8 8z"/>`,
  "system-suspend-hibernate": `<path d="M6 5h10l-10 12h10"/>`,
  "system-log-out": `<path d="M9 4H5.5A1.5 1.5 0 0 0 4 5.5v11A1.5 1.5 0 0 0 5.5 18H9"/><path d="M13 7l4 4-4 4M17 11H8.5"/>`,
  "system-lock-screen": `<rect x="5" y="10" width="12" height="8.5" rx="2"/><path d="M7.5 10V7.5a3.5 3.5 0 0 1 7 0V10"/>`,
  "system-switch-user": `<circle cx="9" cy="8" r="3"/><path d="M3.5 18a5.5 5.5 0 0 1 11 0"/><path d="M16 6v6M13 9h6"/>`,
  "dialog-cancel": `<path d="M6 6l10 10M16 6L6 16"/>`,
  "edit-find": `<circle cx="9.5" cy="9.5" r="5.5"/><path d="M13.5 13.5L18 18"/>`,
  "go-next": `<path d="M8.5 5l6 6-6 6"/>`,
  "go-previous": `<path d="M13.5 5l-6 6 6 6"/>`,
  "view-app-grid": `<rect x="4" y="4" width="5" height="5" rx="1.2"/><rect x="13" y="4" width="5" height="5" rx="1.2"/><rect x="4" y="13" width="5" height="5" rx="1.2"/><rect x="13" y="13" width="5" height="5" rx="1.2"/>`,
};
for (const [n, body] of Object.entries(actions)) put(`symbolic/actions/${n}.svg`, symbolic(body));

// ---------------------------------------------------------------- symbolic settings / categories
// Used by TwilightOS Settings, Quick Settings, Task Manager and Dolphin's sidebar,
// so every small icon in the system shares one stroke style.
const monitor = `<rect x="3" y="4" width="16" height="11" rx="2"/><path d="M8 19h6M11 15v4"/>`;
const person = `<circle cx="11" cy="7.5" r="3.5"/><path d="M4 19a7 7 0 0 1 14 0"/>`;
const bt = `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5"/>`;
const settingsIcons = {
  "go-home": `<path d="M3.5 10.5L11 4l7.5 6.5"/><path d="M5.5 9v9h11V9M9 18v-5h4v5"/>`,
  "computer": monitor,
  "preferences-desktop-display": monitor,
  "preferences-system-bluetooth": bt,
  "network-wireless": `<path d="M3 8.5a11.5 11.5 0 0 1 16 0"/><path d="M5.5 11a8 8 0 0 1 11 0"/><path d="M8 13.5a4.5 4.5 0 0 1 6 0"/><circle cx="11" cy="16.5" r="1.2" fill="currentColor" stroke="none"/>`,
  "preferences-desktop-theme-global": `<path d="M11 3.5a7.5 7.5 0 1 0 0 15c1.2 0 1.6-1 1-1.8-.7-.9-.2-2.2 1-2.2h2a3.5 3.5 0 0 0 3.5-3.5c0-4-3.4-7.5-7.5-7.5z"/><circle cx="7.5" cy="10" r="1" fill="currentColor"/><circle cx="10" cy="7" r="1" fill="currentColor"/><circle cx="14" cy="7.5" r="1" fill="currentColor"/>`,
  "preferences-desktop-color": `<path d="M11 3.5s-5.5 6-5.5 9.5a5.5 5.5 0 0 0 11 0c0-3.5-5.5-9.5-5.5-9.5z"/>`,
  "contrast": `<circle cx="11" cy="11" r="7.5"/><path d="M11 3.5v15a7.5 7.5 0 0 0 0-15z" fill="currentColor"/>`,
  "preferences-system-time": `<circle cx="11" cy="11" r="7.5"/><path d="M11 6.5V11l3 2"/>`,
  "system-software-update": `<path d="M17.5 11a6.5 6.5 0 1 1-2-4.7"/><path d="M16.5 3.5v3.6h-3.6"/><path d="M11 8v5M8.8 11l2.2 2.2 2.2-2.2"/>`,
  "audio-card": `<path d="M3.5 8.5h3l4-3.5v12l-4-3.5h-3z"/><path d="M13.5 9a3 3 0 0 1 0 4"/><path d="M15.5 7a6 6 0 0 1 0 8"/>`,
  "preferences-system-power-management": `<path d="M8 3v4M14 3v4M6 7h10v3a5 5 0 0 1-10 0zM11 15v4"/>`,
  "preferences-desktop-notification-bell": `<path d="M6 15V10a5 5 0 0 1 10 0v5l1.5 2h-13z"/><path d="M9.5 19.5a1.8 1.8 0 0 0 3 0"/>`,
  "input-mouse": `<rect x="6" y="3" width="10" height="16" rx="5"/><path d="M11 3v6M6 9h10"/>`,
  "input-touchpad": `<rect x="3.5" y="4" width="15" height="14" rx="2.5"/><path d="M3.5 14h15M11 14v4"/>`,
  "printer": `<path d="M6 8V3.5h10V8"/><rect x="3" y="8" width="16" height="7" rx="2"/><path d="M6 13h10v5.5H6z"/>`,
  "list-add": `<path d="M11 4.5v13M4.5 11h13"/>`,
  "network-vpn": `<path d="M11 3l6.5 2.5v5c0 4-3 6.5-6.5 8-3.5-1.5-6.5-4-6.5-8v-5z"/><circle cx="11" cy="10" r="2"/><path d="M11 12v3"/>`,
  "security-high": `<path d="M11 3l6.5 2.5v5c0 4-3 6.5-6.5 8-3.5-1.5-6.5-4-6.5-8v-5z"/><path d="M8 11l2 2 4-4"/>`,
  "preferences-system-network-proxy": `<circle cx="11" cy="11" r="7.5"/><path d="M3.5 11h15M11 3.5c2.5 2.5 2.5 12.5 0 15M11 3.5c-2.5 2.5-2.5 12.5 0 15"/>`,
  "preferences-desktop-locale": `<circle cx="11" cy="11" r="7.5"/><path d="M3.5 11h15M11 3.5c2.5 2.5 2.5 12.5 0 15M11 3.5c-2.5 2.5-2.5 12.5 0 15"/>`,
  "preferences-desktop-font": `<path d="M3.5 17L8 5l4.5 12M5.2 13h5.6"/><path d="M14.5 10.5a2.5 2.5 0 0 1 4 2V17M18.5 14h-2.3a1.6 1.6 0 1 0 0 3.2c1.2 0 2.3-.8 2.3-2.2"/>`,
  "preferences-desktop-icons": `<rect x="4" y="4" width="5" height="5" rx="1.2"/><rect x="13" y="4" width="5" height="5" rx="1.2"/><rect x="4" y="13" width="5" height="5" rx="1.2"/><rect x="13" y="13" width="5" height="5" rx="1.2"/>`,
  "preferences-desktop-effects": `<path d="M11 3.5l1.6 4.4 4.4 1.6-4.4 1.6L11 15.5l-1.6-4.4L5 9.5l4.4-1.6z"/><path d="M16.5 14.5l.6 1.6 1.6.6-1.6.6-.6 1.6-.6-1.6-1.6-.6 1.6-.6z"/>`,
  "preferences-system-windows": `<rect x="3" y="4.5" width="16" height="13" rx="2"/><path d="M3 8.5h16"/><circle cx="6" cy="6.5" r=".6" fill="currentColor"/>`,
  "preferences-desktop-panel": `<rect x="3" y="4.5" width="16" height="13" rx="2"/><path d="M6 15h10"/><rect x="8" y="13.5" width="6" height="3" rx="1" fill="currentColor" stroke="none"/>`,
  "preferences-desktop-default-applications": `<rect x="4" y="4" width="14" height="14" rx="3"/><path d="M8 11l2 2 4-4"/>`,
  "system-run": `<path d="M7.5 5v12l10-6z"/>`,
  "application-x-ms-dos-executable": `<rect x="3" y="4.5" width="16" height="13" rx="2"/><path d="M3 8.5h16M7 12l2 1.5L7 15M11 15h4"/>`,
  "preferences-desktop-filetype-association": `<path d="M6 3.5h7l4 4v11H6z"/><path d="M13 3.5v4h4M9 12.5h5M9 15.5h3"/>`,
  "user-identity": person,
  "system-users": `<circle cx="8" cy="8" r="3"/><path d="M2.5 18a5.5 5.5 0 0 1 11 0"/><circle cx="15" cy="7.5" r="2.5"/><path d="M14 12.6a5 5 0 0 1 5.5 5.4"/>`,
  "preferences-desktop-accessibility": `<circle cx="11" cy="4.8" r="1.6"/><path d="M4.5 8.5l6.5 1.5 6.5-1.5M11 10v4l-3 5M11 14l3 5"/>`,
  "edit-undo": `<path d="M8 7L4.5 10.5 8 14"/><path d="M4.5 10.5H13a4.5 4.5 0 0 1 0 9h-2"/>`,
  "edit-clear-history": `<path d="M4 7h14M8 7V4.5h6V7M6 7l1 11.5h8L16 7"/><path d="M9.5 10.5v5M12.5 10.5v5"/>`,
  "system-search": `<circle cx="9.5" cy="9.5" r="5.5"/><path d="M13.5 13.5L18 18"/>`,
  "office-chart-line": `<path d="M3.5 18.5h15"/><path d="M4.5 15l4-5 3 3 5.5-7"/>`,
  "drive-harddisk-symbolic": `<rect x="3" y="6" width="16" height="10" rx="2"/><circle cx="15" cy="11" r="1" fill="currentColor"/><path d="M6 11h5"/>`,
  "weather-clear-night": `<path d="M16.5 13.5A6.5 6.5 0 0 1 8.5 5.5a6.5 6.5 0 1 0 8 8z"/>`,
  "smartphone": `<rect x="6.5" y="3" width="9" height="16" rx="2"/><path d="M10 16h2"/>`,
  "preferences-desktop-wallpaper": `<rect x="3" y="4.5" width="16" height="13" rx="2"/><path d="M3.5 15l4.5-4.5 3.5 3.5 2.5-2.5 5 4.5"/><circle cx="14.5" cy="8.5" r="1.2"/>`,
  "system-software-install": `<path d="M5 8h12l-1 10.5H6z"/><path d="M8.5 8V6.5a2.5 2.5 0 0 1 5 0V8"/>`,
  "help-about": `<circle cx="11" cy="11" r="7.5"/><path d="M11 10v5"/><circle cx="11" cy="7.2" r=".9" fill="currentColor"/>`,
  "preferences-desktop-taskbar": `<rect x="3" y="4.5" width="16" height="13" rx="2"/><path d="M6 15h10"/><rect x="8" y="13.5" width="6" height="3" rx="1" fill="currentColor" stroke="none"/>`,
  "configure": `<circle cx="11" cy="11" r="2.5"/><path d="M11 2.5v2.2M11 17.3v2.2M2.5 11h2.2M17.3 11h2.2M5 5l1.6 1.6M15.4 15.4L17 17M5 17l1.6-1.6M15.4 6.6L17 5"/>`,
};
for (const [n, body] of Object.entries(settingsIcons)) {
  put(`symbolic/categories/${n}.svg`, symbolic(body));
  put(`symbolic/categories/${n}-symbolic.svg`, symbolic(body));
}

// ---------------------------------------------------------------- symbolic status (top bar tray)
// Exact names Plasma's tray applets ask for. Each is also written as "<name>-symbolic",
// because an exact match in an inherited theme would otherwise win over ours.
const speaker = `<path d="M3.5 8.5h3l4-3.5v12l-4-3.5h-3z"/>`;
const wave = (n) => [`<path d="M13.5 9a3 3 0 0 1 0 4"/>`, `<path d="M15.5 7a6 6 0 0 1 0 8"/>`, `<path d="M17.5 5a9 9 0 0 1 0 12"/>`].slice(0, n).join("");
const wifi = (n) => {
  const arcs = [`<path d="M3 8.5a11.5 11.5 0 0 1 16 0"/>`, `<path d="M5.5 11a8 8 0 0 1 11 0"/>`, `<path d="M8 13.5a4.5 4.5 0 0 1 6 0"/>`];
  return arcs.map((a, i) => (3 - i) <= n ? a : a.replace("<path", `<path opacity=".3"`)).join("") + `<circle cx="11" cy="16.5" r="1.2" fill="currentColor" stroke="none"/>`;
};
const battery = (level, charging) =>
  `<rect x="3" y="7" width="14" height="8" rx="2"/><path d="M19 9.5v3"/>` +
  (level > 0 ? `<rect x="5" y="9" width="${Math.max(1, 10 * level)}" height="4" rx=".8" fill="currentColor" stroke="none"${level < 0.15 ? ' opacity=".9"' : ""}/>` : "") +
  (charging ? `<path d="M10.5 8l-2 3.2h3l-2 3.3" stroke-width="1.5"/>` : "");
const status = {
  "audio-volume-high": speaker + wave(3),
  "audio-volume-medium": speaker + wave(2),
  "audio-volume-low": speaker + wave(1),
  "audio-volume-muted": speaker + `<path d="M14 9l4 4M18 9l-4 4"/>`,
  "audio-volume-high-warning": speaker + wave(3),
  "microphone-sensitivity-high": `<rect x="8" y="3" width="6" height="10" rx="3"/><path d="M5.5 10.5a5.5 5.5 0 0 0 11 0M11 16v3"/>`,
  "microphone-sensitivity-muted": `<rect x="8" y="3" width="6" height="10" rx="3"/><path d="M5.5 10.5a5.5 5.5 0 0 0 11 0M11 16v3M4 4l14 14"/>`,
  "network-wireless-signal-excellent": wifi(3), "network-wireless-connected-100": wifi(3), "network-wireless-100": wifi(3),
  "network-wireless-signal-good": wifi(3), "network-wireless-connected-75": wifi(3), "network-wireless-80": wifi(3),
  "network-wireless-signal-ok": wifi(2), "network-wireless-connected-50": wifi(2), "network-wireless-60": wifi(2),
  "network-wireless-signal-low": wifi(1), "network-wireless-connected-25": wifi(1), "network-wireless-40": wifi(1),
  "network-wireless-signal-none": wifi(0), "network-wireless-connected-00": wifi(0), "network-wireless-20": wifi(0),
  "network-wireless-disconnected": wifi(0) + `<path d="M15 15l4 4M19 15l-4 4"/>`,
  "network-wireless-acquiring": wifi(1),
  "network-wired-activated": `<rect x="4" y="4" width="14" height="10" rx="2"/><path d="M8 18h6M11 14v4"/>`,
  "network-wired": `<rect x="4" y="4" width="14" height="10" rx="2"/><path d="M8 18h6M11 14v4"/>`,
  "network-wired-activated-limited": `<rect x="4" y="4" width="14" height="10" rx="2"/><path d="M8 18h6M11 14v4M11 7v3"/><circle cx="11" cy="12" r=".6" fill="currentColor"/>`,
  "network-wired-disconnected": `<rect x="4" y="4" width="14" height="10" rx="2" opacity=".45"/><path d="M8 18h6M11 14v4" opacity=".45"/><path d="M15 15l4 4M19 15l-4 4"/>`,
  "network-offline": `<circle cx="11" cy="11" r="7.5"/><path d="M3.5 11h15M11 3.5c2.5 2.5 2.5 12.5 0 15M11 3.5c-2.5 2.5-2.5 12.5 0 15"/><path d="M16 16l3.5 3.5" />`,
  "network-limited": `<circle cx="11" cy="11" r="7.5"/><path d="M3.5 11h15M11 3.5c2.5 2.5 2.5 12.5 0 15M11 3.5c-2.5 2.5-2.5 12.5 0 15"/>`,
  "network-flightmode-on": `<path d="M11 3c1 0 1.5 1 1.5 2v4l6 3.5v1.8l-6-1.8v3.5l2 1.5V19L11 18l-3.5 1v-1.5l2-1.5v-3.5l-6 1.8v-1.8l6-3.5V5c0-1 .5-2 1.5-2z"/>`,
  "airplane-mode": `<path d="M11 3c1 0 1.5 1 1.5 2v4l6 3.5v1.8l-6-1.8v3.5l2 1.5V19L11 18l-3.5 1v-1.5l2-1.5v-3.5l-6 1.8v-1.8l6-3.5V5c0-1 .5-2 1.5-2z"/>`,
  "bluetooth-active": `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5"/>`,
  "bluetooth-online": `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5"/>`,
  "preferences-system-bluetooth-activated": `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5"/>`,
  "bluetooth-disabled": `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5" opacity=".45"/><path d="M4 4l14 14"/>`,
  "bluetooth-inactive": `<path d="M6.5 7.5l9 7.5-4.5 4V3l4.5 4-9 7.5" opacity=".45"/>`,
  "battery-100": battery(1), "battery-full": battery(1), "battery-090": battery(0.9), "battery-080": battery(0.8),
  "battery-070": battery(0.7), "battery-good": battery(0.7), "battery-060": battery(0.6), "battery-050": battery(0.5),
  "battery-040": battery(0.4), "battery-030": battery(0.3), "battery-low": battery(0.25), "battery-020": battery(0.2),
  "battery-010": battery(0.1), "battery-caution": battery(0.1), "battery-000": battery(0), "battery-empty": battery(0),
  "battery-100-charging": battery(1, true), "battery-full-charging": battery(1, true), "battery-080-charging": battery(0.8, true),
  "battery-060-charging": battery(0.6, true), "battery-040-charging": battery(0.4, true), "battery-020-charging": battery(0.2, true),
  "battery-000-charging": battery(0, true), "battery-missing": battery(0) + `<path d="M8 9l4 4M12 9l-4 4"/>`,
  "ac-adapter": `<path d="M8 3v4M14 3v4M6 7h10v3a5 5 0 0 1-10 0zM11 15v4"/>`,
  "brightness-high": `<circle cx="11" cy="11" r="3.5"/><path d="M11 2.5v2M11 17.5v2M2.5 11h2M17.5 11h2M5 5l1.4 1.4M15.6 15.6L17 17M5 17l1.4-1.4M15.6 6.4L17 5"/>`,
  "brightness-medium": `<circle cx="11" cy="11" r="3.5"/><path d="M11 4v1.5M11 16.5V18M4 11h1.5M16.5 11H18M6 6l1 1M15 15l1 1M6 16l1-1M15 7l1-1"/>`,
  "brightness-low": `<circle cx="11" cy="11" r="3.5"/><path d="M11 5.5v.5M11 16v.5M5.5 11h.5M16 11h.5"/>`,
  "display-brightness": `<circle cx="11" cy="11" r="3.5"/><path d="M11 2.5v2M11 17.5v2M2.5 11h2M17.5 11h2M5 5l1.4 1.4M15.6 15.6L17 17M5 17l1.4-1.4M15.6 6.4L17 5"/>`,
  "redshift-status-on": `<path d="M16.5 13.5A6.5 6.5 0 0 1 8.5 5.5a6.5 6.5 0 1 0 8 8z"/>`,
  "redshift-status-off": `<path d="M16.5 13.5A6.5 6.5 0 0 1 8.5 5.5a6.5 6.5 0 1 0 8 8z" opacity=".45"/>`,
  "notifications": `<path d="M6 15V10a5 5 0 0 1 10 0v5l1.5 2h-13z"/><path d="M9.5 19.5a1.8 1.8 0 0 0 3 0"/>`,
  "notification-inactive": `<path d="M6 15V10a5 5 0 0 1 10 0v5l1.5 2h-13z"/><path d="M9.5 19.5a1.8 1.8 0 0 0 3 0"/>`,
  "notification-active": `<path d="M6 15V10a5 5 0 0 1 10 0v5l1.5 2h-13z"/><path d="M9.5 19.5a1.8 1.8 0 0 0 3 0"/><circle cx="16.5" cy="5.5" r="2.5" fill="currentColor" stroke="none"/>`,
  "notifications-disabled": `<path d="M6 15V10a5 5 0 0 1 10 0v5l1.5 2h-13z" opacity=".45"/><path d="M4 4l14 14"/>`,
  "klipper": `<rect x="5" y="4.5" width="12" height="15" rx="2"/><rect x="8" y="3" width="6" height="3" rx="1"/><path d="M8 11h6M8 14.5h4"/>`,
  "edit-paste": `<rect x="5" y="4.5" width="12" height="15" rx="2"/><rect x="8" y="3" width="6" height="3" rx="1"/><path d="M8 11h6M8 14.5h4"/>`,
  "device-notifier": `<rect x="6" y="9" width="10" height="10" rx="2"/><path d="M8 9V4h6v5M9 6h1M12 6h1"/>`,
  "drive-removable-media": `<rect x="6" y="9" width="10" height="10" rx="2"/><path d="M8 9V4h6v5M9 6h1M12 6h1"/>`,
  "preferences-desktop-display-randr": `<rect x="3" y="4" width="16" height="11" rx="2"/><path d="M8 19h6M11 15v4"/>`,
  "video-display": `<rect x="3" y="4" width="16" height="11" rx="2"/><path d="M8 19h6M11 15v4"/>`,
  "input-keyboard": `<rect x="2.5" y="6" width="17" height="10" rx="2"/><path d="M6 9.5h.5M9 9.5h.5M12 9.5h.5M15 9.5h.5M7 13h8"/>`,
  "media-playback-playing": `<path d="M7.5 5v12l10-6z"/>`,
  "media-playback-paused": `<path d="M7 5v12M15 5v12"/>`,
  "arrow-down": `<path d="M6 9l5 5 5-5"/>`, "go-down": `<path d="M6 9l5 5 5-5"/>`, "pan-down": `<path d="M6 9l5 5 5-5"/>`,
  "arrow-up": `<path d="M6 13l5-5 5 5"/>`, "go-up": `<path d="M6 13l5-5 5 5"/>`, "pan-up": `<path d="M6 13l5-5 5 5"/>`,
};
for (const [n, body] of Object.entries(status)) {
  put(`symbolic/status/${n}.svg`, symbolic(body));
  put(`symbolic/status/${n}-symbolic.svg`, symbolic(body));
}
// the action icons used in the tray (lock / log out) also get -symbolic twins
for (const [n, body] of Object.entries(actions)) put(`symbolic/actions/${n}-symbolic.svg`, symbolic(body));

// ---------------------------------------------------------------- index.theme
put("index.theme", `
[Icon Theme]
Name=TwilightOS
Comment=TwilightOS Twilight icons (original artwork). Everything else comes from Breeze Dark.
Inherits=breeze-dark,breeze,hicolor
Example=folder
DisplayDepth=32
FollowsColorScheme=true
Directories=scalable/apps,scalable/places,symbolic/actions,symbolic/status,symbolic/categories

[scalable/apps]
Size=48
MinSize=16
MaxSize=512
Context=Applications
Type=Scalable

[scalable/places]
Size=48
MinSize=16
MaxSize=512
Context=Places
Type=Scalable

[symbolic/actions]
Size=22
MinSize=16
MaxSize=128
Context=Actions
Type=Scalable

[symbolic/status]
Size=22
MinSize=16
MaxSize=128
Context=Status
Type=Scalable

[symbolic/categories]
Size=22
MinSize=16
MaxSize=128
Context=Categories
Type=Scalable
`);

rmSync(OUT, { recursive: true, force: true });
for (const [rel, svg] of files) {
  const p = join(OUT, rel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, svg);
}
console.log(`TwilightOS icons: ${files.size} files -> ${OUT}`);
