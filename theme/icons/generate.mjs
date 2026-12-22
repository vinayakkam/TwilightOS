// TwilightOS icon theme generator.
//
//   node theme/icons/generate.mjs        -> writes theme/icons/TwilightOS/ (accent colour)
//                                           and theme/icons/TwilightOS-Colour/ (own colours)
//
// One design language for every icon:
//   apps     one squircle tile, one solid glyph (see "app tiles" below)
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

const files = new Map();
const put = (rel, svg) => files.set(rel, svg.trim() + "\n");

// ---------------------------------------------------------------- app tiles
// Rules that keep the set even: one squircle tile, glyphs inside a 24 px live area (12..36)
// centred on 24, solid shapes first, strokes 2.8 wide with round ends, one lighter tone
// (55 %) for secondary parts, and cut-outs that show the tile itself. No bevels, no shadows
// on the glyph.
//
// Two sets come out of it:
//   TwilightOS          navy tile, glyph in the system accent colour (KDE recolours the
//                       "ColorScheme-Accent" class from the current colour scheme)
//   TwilightOS-Colour   a colour of its own for every app, white glyph
const ACCENT_STYLE = `<style id="current-color-scheme">.ColorScheme-Accent{color:${C.orange};}.ColorScheme-Text{color:${C.text};}</style>`;
const SQUIRCLE = "M17 3h14c5.6 0 8.5.9 10.8 3.2S45 11.4 45 17v14c0 5.6-.9 8.5-3.2 10.8S36.6 45 31 45H17c-5.6 0-8.5-.9-10.8-3.2S3 36.6 3 31V17c0-5.6.9-8.5 3.2-10.8S11.4 3 17 3z";
function tile([top, bottom], glyph, tint) {
  return `
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
  ${tint === "accent" ? ACCENT_STYLE : ""}
  <defs>
    <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="24" y1="3" x2="24" y2="45">
      <stop offset="0" stop-color="${top}"/><stop offset="1" stop-color="${bottom}"/>
    </linearGradient>
  </defs>
  <path fill="#000" fill-opacity=".18" transform="translate(0 1)" d="${SQUIRCLE}"/>
  <path fill="url(#bg)" d="${SQUIRCLE}"/>
  <path fill="none" stroke="#fff" stroke-opacity=".12" stroke-width=".8" transform="translate(.46 .46) scale(.981)" d="${SQUIRCLE}"/>
  ${tint === "own" ? glyph : `<g ${tint === "accent" ? `class="ColorScheme-Accent" fill="currentColor" stroke="currentColor"` : `fill="#fff" stroke="#fff"`} stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round">${glyph}</g>`}
</svg>`;
}

const fill = `stroke="none"`;                               // solid part
const soft = `stroke="none" opacity=".55"`;                 // secondary solid part
const line = `fill="none"`;                                 // stroke
const cut = `stroke="none" fill="url(#bg)"`;                // hole
const cutLine = `fill="none" stroke="url(#bg)" stroke-width="2.4"`;
const glyphs = {
  // The TwilightOS / Twilight start mark: three rounded tiles and an orbit dot.
  mark: `<rect x="13" y="13" width="10" height="10" rx="3.2" fill="#f58a5c"/>
         <circle cx="30" cy="18" r="4" fill="#f7c86a"/>
         <rect x="13" y="25" width="10" height="10" rx="3.2" fill="${C.orange}"/>
         <rect x="25" y="25" width="10" height="10" rx="3.2" fill="${C.amber}"/>`,
  folder: `<path ${soft} d="M12 17.2a3.2 3.2 0 0 1 3.2-3.2h4.7c.9 0 1.7.4 2.3 1l1.8 2h8.8a3.2 3.2 0 0 1 3.2 3.2V26H12z"/>
           <rect ${fill} x="12" y="20.5" width="24" height="14" rx="3.2"/>`,
  terminal: `<path ${line} stroke-width="3.2" d="M14.5 17l7 7-7 7M25 31h8.5"/>`,
  gear: (() => {
    const pt = (r, deg) => { const a = deg * Math.PI / 180; return `${(24 + r * Math.sin(a)).toFixed(2)} ${(24 - r * Math.cos(a)).toFixed(2)}`; };
    let d = "";
    for (let i = 0; i < 8; i++) { const a = i * 45; d += `${i ? "L" : "M"}${pt(8.6, a - 14)}L${pt(11.4, a - 8.5)}L${pt(11.4, a + 8.5)}L${pt(8.6, a + 14)}`; }
    return `<path stroke-width="1.6" d="${d}z"/><circle ${cut} cx="24" cy="24" r="4.1"/>`;
  })(),
  sliders: `<g ${line} opacity=".55"><path d="M13.5 16.5h21M13.5 24h21M13.5 31.5h21"/></g>
            <g ${fill}><circle cx="29" cy="16.5" r="3.6"/><circle cx="19" cy="24" r="3.6"/><circle cx="27" cy="31.5" r="3.6"/></g>`,
  bag: `<path ${line} stroke-width="2.4" d="M18.6 19v-.6a5.4 5.4 0 0 1 10.8 0v.6"/>
        <path ${fill} d="M15 18.6h18a2 2 0 0 1 2 1.8l.9 11a3.4 3.4 0 0 1-3.4 3.7h-17a3.4 3.4 0 0 1-3.4-3.7l.9-11a2 2 0 0 1 2-1.8z"/>
        <path ${cutLine} d="M19 23a5 5 0 0 0 10 0"/>`,
  pencil: `<g transform="rotate(45 24 24)"><path ${soft} d="M20.6 13.6a2.6 2.6 0 0 1 2.6-2.6h1.6a2.6 2.6 0 0 1 2.6 2.6v1.6h-6.8z"/>
           <path ${fill} d="M20.6 17h6.8v13.4l-2.5 5.4a1 1 0 0 1-1.8 0l-2.5-5.4z"/></g>
           <path ${line} opacity=".55" d="M27 34.6h7.6"/>`,
  picture: `<rect ${fill} x="12" y="14" width="24" height="20" rx="4.2"/><circle ${cut} cx="29.4" cy="20.2" r="2.3"/>
            <path ${cut} d="M15.6 30.9l5-6.3a1.2 1.2 0 0 1 1.9 0l3.2 4 1.7-1.9a1.2 1.2 0 0 1 1.8 0l3.4 4.2z"/>`,
  book: `<path ${fill} d="M23 17.3c-2.5-1.9-5.7-2.7-9.4-2.8a1.6 1.6 0 0 0-1.6 1.6v14.2c0 .9.7 1.6 1.6 1.6 3.7.1 6.9.9 9.4 2.8z"/>
         <path ${soft} d="M25 17.3c2.5-1.9 5.7-2.7 9.4-2.8a1.6 1.6 0 0 1 1.6 1.6v14.2c0 .9-.7 1.6-1.6 1.6-3.7.1-6.9.9-9.4 2.8z"/>`,
  capture: `<path ${line} d="M13.4 19v-2.200a3.4 3.4 0 0 1 3.4-3.400H19M29 13.4h2.200a3.4 3.4 0 0 1 3.4 3.400V19M34.6 29v2.200a3.4 3.4 0 0 1-3.4 3.400H29M19 34.6h-2.200a3.4 3.4 0 0 1-3.4-3.400V29"/>
            <circle ${fill} cx="24" cy="24" r="4.8"/>`,
  archive: `<rect ${fill} x="12" y="13.5" width="24" height="7" rx="2.4"/>
            <path ${fill} d="M14 22.300h20v9a3.4 3.4 0 0 1-3.4 3.400H17.400a3.4 3.4 0 0 1-3.4-3.400z"/>
            <path ${cutLine} d="M21.2 26.700h5.6"/>`,
  donut: `<circle ${line} opacity=".55" stroke-width="5.6" cx="24" cy="24" r="8.9"/>
          <path ${line} stroke-width="5.6" stroke-linecap="butt" d="M24 15.100a8.9 8.9 0 0 1 6.3 15.2"/>`,
  pulse: `<path ${line} stroke-width="3" d="M12.5 25h4.300l3.7-9 6 15.5 3.4-8.7 1.3 2.200h4.3"/>`,
  phone: `<rect ${fill} x="16" y="11.5" width="16" height="25" rx="3.8"/><rect ${cut} x="18.8" y="14.8" width="10.4" height="15.4" rx="1.4"/><path fill="none" stroke="url(#bg)" stroke-width="1.8" d="M22.8 33.300h2.4"/>`,
  calc: `<rect ${fill} x="14.5" y="11.5" width="19" height="25" rx="4.2"/><rect ${cut} x="18" y="15" width="12" height="5" rx="1.6"/>
         <g ${cut}><circle cx="19.6" cy="25" r="1.65"/><circle cx="24" cy="25" r="1.65"/><circle cx="28.4" cy="25" r="1.65"/>
         <circle cx="19.6" cy="30.6" r="1.65"/><circle cx="24" cy="30.6" r="1.65"/><circle cx="28.4" cy="30.6" r="1.65"/></g>`,
  wine: `<path ${fill} d="M18.3 11.500h11.400a1.2 1.2 0 0 1 1.2 1.100l.4 5.400a7.3 7.3 0 0 1-14.6 0l.4-5.400a1.2 1.2 0 0 1 1.2-1.100z"/><path ${line} d="M24 26v8.500M19.2 35h9.6"/>`,
  help: `<path ${line} stroke-width="3.4" d="M18.8 19a5.2 5.2 0 1 1 7.7 4.500c-1.7 1-2.5 2-2.5 3.9"/><circle ${fill} cx="24" cy="33.6" r="2.2"/>`,
  play: `<path stroke-width="3.4" d="M19 15.800v16.400L33 24z"/>`,
  disc: `<circle ${fill} cx="24" cy="24" r="12"/><path ${cut} d="M21 18.900v10.200c0 .8.9 1.3 1.6.9l8-5.100a1.1 1.1 0 0 0 0-1.800l-8-5.100c-.7-.4-1.6.1-1.6.9z"/>`,
  bars: `<g ${fill}><rect opacity=".55" x="12.5" y="25" width="6" height="10" rx="2"/><rect x="21" y="13" width="6" height="22" rx="2"/><rect opacity=".55" x="29.5" y="19" width="6" height="16" rx="2"/></g>`,
  chip: `<path ${line} stroke-width="2.4" opacity=".55" d="M20 12.200v4M28 12.200v4M20 31.800v4M28 31.800v4M12.2 20h4M12.2 28h4M31.8 20h4M31.8 28h4"/>
         <rect ${fill} x="15.5" y="15.5" width="17" height="17" rx="3.8"/><rect ${cut} x="20.3" y="20.3" width="7.4" height="7.4" rx="1.8"/>`,
  note: `<rect ${fill} x="14.5" y="12" width="19" height="24" rx="4"/><path ${cutLine} d="M19.3 18.800h9.400M19.3 24h9.400M19.3 29.200h5"/>`,
  smile: `<circle ${fill} cx="24" cy="24" r="12"/><g ${cut}><circle cx="19.7" cy="21" r="1.8"/><circle cx="28.3" cy="21" r="1.8"/></g><path ${cutLine} d="M18.6 26.800a6 6 0 0 0 10.8 0"/>`,
  list: `<path ${line} d="M21.5 16.500h13M21.5 24h13M21.5 31.500h13"/>
         <g ${soft}><circle cx="15" cy="16.5" r="2.3"/><circle cx="15" cy="24" r="2.3"/><circle cx="15" cy="31.5" r="2.3"/></g>`,
};

const apps = [
  // [names...], own colours (top, bottom), glyph
  [["twilightos-start", "start-here", "start-here-kde", "start-here-kde-plasma", "distributor-logo"], null, "mark"],
  [["org.twilightos.settings", "twilightos-settings"], ["#8b96bd", "#57628c"], "gear"],
  [["system-file-manager", "org.kde.dolphin"], ["#ffb94d", "#f0852c"], "folder"],
  [["utilities-terminal", "org.kde.konsole", "konsole"], ["#3c4870", "#1b2341"], "terminal"],
  [["org.kde.discover", "plasmadiscover", "system-software-install"], ["#ff7f62", "#de435b"], "bag"],
  [["systemsettings", "preferences-system", "org.kde.systemsettings"], ["#7d8b99", "#4e5b69"], "sliders"],
  [["accessories-text-editor", "org.kde.kate", "kate"], ["#5ba3ff", "#3364e0"], "pencil"],
  [["org.kde.gwenview", "gwenview", "image-viewer"], ["#c981ea", "#8749cd"], "picture"],
  [["org.kde.okular", "okular", "document-viewer"], ["#f0645f", "#c43048"], "book"],
  [["org.kde.spectacle", "spectacle", "applets-screenshooter"], ["#48c4d9", "#2183b9"], "capture"],
  [["org.kde.ark", "ark", "utilities-file-archiver"], ["#c39065", "#8b5b3d"], "archive"],
  [["org.kde.partitionmanager", "partitionmanager", "drive-harddisk"], ["#7f87f3", "#4e44ca"], "donut"],
  [["org.kde.plasma-systemmonitor", "utilities-system-monitor", "ksysguard"], ["#38c99d", "#178f7f"], "pulse"],
  [["org.kde.kdeconnect.app", "kdeconnect", "smartphone"], ["#52b2fb", "#2a72de"], "phone"],
  [["accessories-calculator", "org.kde.kcalc"], ["#ff9b50", "#e4602d"], "calc"],
  [["wine", "wine-winecfg"], ["#b94d6e", "#782140"], "wine"],
  [["help-browser", "help-about"], ["#5ab0f5", "#306dd2"], "help"],
  [["haruna", "org.kde.haruna"], ["#a871f1", "#6735ca"], "play"],
  [["mpv"], ["#6f61da", "#3d2e97"], "disc"],
  [["htop"], ["#80c95e", "#3b8f4c"], "bars"],
  [["hwinfo", "org.kde.kinfocenter"], ["#42bfb6", "#208394"], "chip"],
  [["kwrite", "org.kde.kwrite"], ["#ffc94f", "#ee9a29"], "note"],
  [["preferences-desktop-emoticons"], ["#ffc845", "#f6922f"], "smile"],
  [["kmenuedit"], ["#828eb8", "#505b86"], "list"],
];
const colour = new Map();
for (const [names, own, glyph] of apps) {
  // the TwilightOS mark keeps its brand colours in both sets
  const svg = tile([C.navyTop, C.navyBottom], glyphs[glyph], own ? "accent" : "own");
  for (const n of names) {
    put(`scalable/apps/${n}.svg`, svg);
    if (own) colour.set(`scalable/apps/${n}.svg`, tile(own, glyphs[glyph], "white").trim() + "\n");
  }
}

// ---------------------------------------------------------------- places
// Folder body in the accent colour (back panel darkened, front lightened).
function folder(emblem, own) {
  const body = (d) => own ? `<path fill="#f79a35" d="${d}"/>` : `<path class="ColorScheme-Accent" fill="currentColor" d="${d}"/>`;
  const back = "M4 12a4 4 0 0 1 4-4h9.2a4 4 0 0 1 2.8 1.2L22.8 12H40a4 4 0 0 1 4 4v14H4z";
  const front = "M4 20.5a4 4 0 0 1 4-4h32a4 4 0 0 1 4 4V37a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4z";
  return `
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
  ${ACCENT_STYLE}
  <defs>
    <linearGradient id="shade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#000" stop-opacity=".22"/><stop offset="1" stop-color="#000" stop-opacity=".34"/>
    </linearGradient>
    <linearGradient id="lift" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".22"/><stop offset="1" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
  </defs>
  ${body(back)}<path fill="url(#shade)" d="${back}"/>
  ${body(front)}<path fill="url(#lift)" d="${front}"/>
  <g fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">${emblem}</g>
</svg>`;
}
const emblems = {
  plain: ``,
  documents: `<path d="M19 25h10M19 29.5h10M19 34h6"/>`,
  download: `<path d="M24 23v11M19.5 29.5L24 34l4.5-4.5"/>`,
  pictures: `<path d="M18 35l4.5-5 3 3 2-2 3.5 4"/><circle cx="28" cy="25.5" r="1.6"/>`,
  music: `<path d="M22 33.5V24l7-1.5v9"/><circle cx="20.5" cy="33.5" r="1.8"/><circle cx="27.5" cy="31.5" r="1.8"/>`,
  videos: `<path d="M21.5 24.5v9l7.5-4.5z" fill="#fff"/>`,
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
  for (const n of names) {
    put(`scalable/places/${n}.svg`, folder(emblems[emblem]));
    colour.set(`scalable/places/${n}.svg`, folder(emblems[emblem], true).trim() + "\n");
  }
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
Name=TwilightOS Accent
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

// The colourful set is complete, not just the apps: when a name is missing KDE first shortens it
// ("preferences-system-time" -> "preferences-system") and would find an app tile that way.
for (const [rel, svg] of files) if (!colour.has(rel)) colour.set(rel, svg);
colour.set("index.theme", files.get("index.theme")
  .replace(/^Name=.*$/m, "Name=TwilightOS Colour")
  .replace(/^Comment=.*$/m, "Comment=TwilightOS icons with a colour of their own for every app (original artwork)"));

for (const [dir, set] of [[OUT, files], [OUT + "-Colour", colour]]) {
  rmSync(dir, { recursive: true, force: true });
  for (const [rel, svg] of set) {
    const p = join(dir, rel);
    mkdirSync(dirname(p), { recursive: true });
    writeFileSync(p, svg);
  }
  console.log(`TwilightOS icons: ${set.size} files -> ${dir}`);
}
