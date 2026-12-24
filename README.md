<div align="center">

<img src="theme/branding/twilightos-logo.svg" width="96" alt="TwilightOS logo">

# TwilightOS

**A calm, familiar desktop on Arch Linux.**
KDE Plasma 6, reworked so it feels at home for people coming from Windows, with a few
macOS-style conveniences, its own look, and an installed desktop that idles well under
1 GB of RAM.

[Download](#download) · [Tour](#tour) · [Install](#installing) · [Update](#updating) · [Performance](#performance) · [Build it yourself](#building-from-source)

![TwilightOS desktop](docs/screenshots/desktop.jpg)

</div>

---

## Highlights

- **Its own desktop.** A slim floating top bar (active app, date and time, CPU/RAM
  meters, notifications, Quick Settings) and a floating dock. The look is navy with
  amber accents ("Twilight"), the Inter font, and an original icon set.
- **A Start menu with a view.** A landscape (or your own picture) that can follow the time
  of day fades into your apps. Search and calculate from the first key press, drag
  favourites into order, and personalise it without leaving the menu.
- **Themes that match everywhere.** One click sets the colours and one background for the
  desktop, Start menu, lock screen and sign-in screen. Nine come with it, from mountain
  sunsets to plain neutral greys, or make and save your own.
- **Windows-style tools, written for TwilightOS.** Settings, Task Manager and
  Quick Settings all follow the accent colour, and their icons recolour with it.
  **Every setting is changed inside the Settings app**. It never hands you off to KDE's
  own control panels.
- **Zero CPU at idle.** An idle desktop uses 0.0% CPU for every process: the widgets are
  event-driven and there are no watchdog timers.
- **Updates in Settings.** Settings › Update installs new TwilightOS versions along with
  system and app updates, and a snapshot from before each one is kept.
- **Setup, the installer.** A step-by-step installer like Windows Setup: language,
  disk, account, then a progress screen. It installs onto btrfs with snapshots and the
  TwilightOS boot menu, on its own or **next to Windows or another Linux**.
- **Themed boot and sign-in.** A GRUB boot menu, sign-in screen, lock screen and
  sign-out screen in the same style.
- **Light and dark.** Twilight Dark and Twilight Light. Every TwilightOS widget and app
  follows the switch, as do the accent colours.
- **Light on memory.** About 900 MB for an idle installed desktop, with zram swap and
  idle background services trimmed. See [Performance](#performance).
- **Ready to use.** Firefox, Dolphin, Konsole (with a TwilightOS greeting), Kate, Okular,
  Gwenview, Haruna (video and music), Spectacle, Ark, Discover, printing (CUPS) and a
  firewall (on by default after install). Windows-program support (Wine) installs with
  one click from Settings › Apps, and office suites are a click away in Discover.

No Microsoft or Apple logos, fonts, icons or wallpapers are used anywhere.

---

## Download

The latest ISO is on the **[Releases page](https://github.com/vinayakkam/TwilightOS/releases/latest)**.

Download the **`.iso`** file and its **`.sha256`** checksum from the release, then check
the download:

```powershell
Get-FileHash twilightos-*.iso -Algorithm SHA256   # Windows: compare with the .sha256 file
```

```sh
sha256sum -c twilightos-*.iso.sha256              # Linux
```

**Make a USB stick:**
- **Ventoy:** copy the ISO onto the stick.
- **Rufus:** choose *DD image mode* when asked.
- **Linux:** `sudo dd if=twilightos-…iso of=/dev/sdX bs=4M status=progress oflag=sync`.

Then boot from it. **Turn Secure Boot off** first: the boot loader isn't signed yet.

### System requirements

| | Minimum | Recommended |
|---|---|---|
| CPU | 64-bit x86 (x86_64) | 4 cores |
| Memory | 2 GB | 4 GB or more |
| Disk (to install) | 20 GB | 64 GB SSD |
| Firmware | UEFI (BIOS boots the live ISO too) | UEFI, Secure Boot off |
| Graphics | Anything with a KMS driver | Intel / AMD; NVIDIA via the `-Nvidia` build |

---

## Tour

### Boot menu

The ISO and installed systems share one GRUB theme: a large TwilightOS logo in neutral
greys, an icon for every entry and a ring that counts down. The sign-in screen shows each
person's own desktop background and accent colour (or the logo, in Settings > Accounts >
Sign-in options); any key or click brings in the password box.

![Boot menu](docs/screenshots/grub.jpg)

### Sign in, lock and sign out

| Sign-in screen | Password box | Lock screen |
|---|---|---|
| ![Sign-in screen](docs/screenshots/login.jpg) | ![Password box](docs/screenshots/login-password.jpg) | ![Lock screen](docs/screenshots/lock.jpg) |

Both password boxes have an eye button to show what you typed.

**Ctrl+Alt+Del** opens the sign-out screen: Lock, Sign out, Sleep, Restart and Shut down
in one place.

![Sign-out screen](docs/screenshots/logout.jpg)

### Desktop

A slim floating top bar and a floating dock that stays visible, so windows stop above it
instead of covering it.

- **Top bar:** shows the active app on the left and the date and time in the middle. On
  the right are live CPU/RAM bars, the notifications bell, and a Quick Settings button
  that covers network, sound and battery.
- **Hot corner:** the top-left corner opens Overview, macOS-style.

![Desktop](docs/screenshots/desktop.jpg)

### Start menu

Press the **Win/Meta** key or the dock's first button.

- **On top:** the time, the date and a background that fades into the menu. It can match the
  desktop and follow the time of day: dawn, day, sunset and night.
- **Tabs:** *Favourites*, *All apps* and *Recent*. Drag favourites to rearrange them;
  right-click an app to open it, move it to the front, or add and remove it.
- **Personalise** (the palette button): background, time of day, icon size and the tab it
  opens on. Settings → Personalisation → Start menu has the rest.

| Favourites | Search |
|---|---|
| ![Launcher](docs/screenshots/start.jpg) | ![Launcher search](docs/screenshots/start-search.jpg) |

### Themes

A theme sets the colours, the accent and one background for the desktop, Start menu, lock screen
and sign-in screen. Pick one in **Settings › Personalisation**, or choose *Make your own*.

| Daylight | Neutral Light | Neutral Dark |
|---|---|---|
| ![Daylight](docs/screenshots/light-start.jpg) | ![Neutral Light](docs/screenshots/neutral-light.jpg) | ![Neutral Dark](docs/screenshots/neutral-dark.jpg) |

### Quick Settings and notifications

**Win+A** (or a click on the network/volume icons) opens Quick Settings:
- **Toggles:** Wi-Fi, Bluetooth, Airplane mode, Night light, Do not disturb, Dark mode
  and Keep awake (no sleep or screen lock until you turn it off).
- **Wi-Fi networks:** the arrow on the Wi-Fi tile lists them. Click one, type its password
  and connect, all inside the panel.
- **Sliders:** volume and brightness.
- **Footer:** battery status, plus buttons for a screenshot, Lock, Settings and Power.

The bell opens notification history.

| Quick Settings | Notifications |
|---|---|
| ![Quick Settings](docs/screenshots/quicksettings.jpg) | ![Notifications](docs/screenshots/notifications.jpg) |

### CPU and memory at a glance

Click the CPU/RAM bars for a live monitor with:
- **Graphs:** CPU and memory over the last two minutes.
- **Memory breakdown:** an exact split into in use, cache, available, compressed (zram)
  and swap.
- **Busiest processes:** the top few, with a button for Task Manager.

Memory is counted the way Windows Task Manager does: in use = total − available.

![CPU and memory monitor](docs/screenshots/meters.jpg)

### Settings

A Windows-style Settings app. Open it with **Win+I**. Everything is handled inside
the app, and changes apply immediately:

| Page | What you can change |
|---|---|
| **System** | Display (resolution, refresh rate, scale, orientation, multiple screens), night light, sound (outputs, inputs, per-app volume), notifications (Do not disturb, pop-up position and timing), screen and sleep, power button and lid, storage clean-up, device name and specs |
| **Bluetooth & devices** | Pair, connect and remove Bluetooth devices; mouse and touchpad (speed, precision, natural scrolling, tap to click); keyboard layouts and repeat; printers; phone link (KDE Connect) |
| **Network & internet** | Wi-Fi (connect with a password right there), airplane mode, connection properties (automatic connect, metered, static IP, DNS), VPN (WireGuard and OpenVPN files), proxy |
| **Personalisation** | Themes and your own custom themes, dark or light, accent colour, background, Start menu, fonts, icons, animations and effects, window behaviour (snapping, focus, line or lamp buttons, on the right or the left), terminal |
| **Taskbar** | Floating top bar, dock behaviour, what search finds, hot corners |
| **Apps** | Default apps (browser, email, files, photos, PDF, music, video, documents, terminal), startup apps, Windows apps (installs Wine with one click) |
| **Accounts** | Your name, picture and password; sign-in options (auto-lock, password after sleep, automatic sign-in); add, remove and promote other users |
| **Privacy & security** | Screen lock, activity history, search indexing, firewall, saved passwords, app permissions (Flatpak) |
| **Time & language** | Automatic time, time zone, 24-hour clock, seconds in the top bar, display language, regional formats, accessibility (magnifier, pointer size, reduce motion, sticky, slow and bounce keys) |

Changes that need administrator rights (device name, other users, automatic sign-in,
firewall, printers) ask for your password through the standard system prompt.

| Home | Personalisation |
|---|---|
| ![Settings home](docs/screenshots/settings-home.jpg) | ![Settings personalisation](docs/screenshots/settings-personalise.jpg) |

| Display | Sound |
|---|---|
| ![Settings display](docs/screenshots/settings-display.jpg) | ![Settings sound](docs/screenshots/settings-sound.jpg) |

| Default apps | Your info |
|---|---|
| ![Settings default apps](docs/screenshots/settings-defaults.jpg) | ![Settings your info](docs/screenshots/settings-you.jpg) |

### Task Manager

**Ctrl+Shift+Esc**, like on Windows.
- **Processes:** sorted by memory, with search and End task.
- **Performance:** CPU, memory, disk and network graphs.
- **Startup apps.**

| Processes | Performance |
|---|---|
| ![Task Manager](docs/screenshots/taskmanager.jpg) | ![Task Manager performance](docs/screenshots/taskmanager-perf.jpg) |

### Files and terminal

Dolphin with TwilightOS folder icons, and Konsole in the theme's dark colours. The terminal's
logo, summary and prompt use your accent colour; the prompt shows the git branch and turns red
after a command that failed. Settings › Personalisation › Terminal has the text size and turns
the summary off.

| Files | Terminal |
|---|---|
| ![Files](docs/screenshots/files.jpg) | ![Terminal](docs/screenshots/terminal.jpg) |

### Window buttons

Plain lines, or amber, green and red lamps, on the right or the left:
**Settings › Personalisation › Window behaviour**.

![Lamp window buttons](docs/screenshots/lamps.jpg)

### Light mode

Switch in Settings → Personalisation, or with the Dark mode tile in Quick Settings.

| Desktop | Launcher | Settings |
|---|---|---|
| ![Light desktop](docs/screenshots/light-desktop.jpg) | ![Light launcher](docs/screenshots/light-start.jpg) | ![Light settings](docs/screenshots/light-settings.jpg) |

---

## Installing

Boot the ISO and double-click **Install TwilightOS** on the desktop. You can also find
it in the launcher.

| 1. Language and region | 2. Where to install |
|---|---|
| ![Setup: language](docs/screenshots/setup-1-language.jpg) | ![Setup: disk](docs/screenshots/setup-2-disk.jpg) |
| **3. Your account** | **4. Ready to install** |
| ![Setup: account](docs/screenshots/setup-3-account.jpg) | ![Setup: summary](docs/screenshots/setup-4-ready.jpg) |
| **5. Installing** | **6. Done** |
| ![Setup: installing](docs/screenshots/setup-5-installing.jpg) | ![Setup: done](docs/screenshots/setup-6-done.jpg) |

**Keyboard:** Alt+N goes to the next step, Alt+B goes back, and Tab moves between fields.

**What Setup does:**
- **Disk layout:** one of three, depending on what is on the disk:
  - *Install next to* Windows or another Linux: that system gives up some free space
    (you choose how much) and keeps its files. Its EFI partition is shared, never formatted.
  - *Use the empty space:* only unallocated space is used.
  - *Erase the whole disk:* creates GPT with a 1 GB EFI partition (UEFI) or a BIOS boot
    partition (BIOS). Never preselected when the disk has another system on it.
- **Filesystem:** btrfs with zstd compression and the subvolumes `@`, `@home`,
  `@snapshots`, `@var_log` and `@pkg`. Snapper is configured.
- **System copy:** copies the system from the ISO, then removes the live session's
  settings (auto-login, passwordless sudo, live user).
- **Your account:** a password account in the `wheel` group, with sudo access. The root
  account is locked.
- **Region:** sets the time zone, language and keyboard you chose.
- **Boot loader:** installs the TwilightOS GRUB boot menu, plus the fallback boot path
  for firmware that forgets boot entries. When it shares the PC, the menu also lists the
  other systems.

> **Before installing next to Windows:** back up your files, choose **Restart** in Windows
> (not Shut down, which leaves the disk in use), and keep the PC plugged in. Setup refuses to
> resize a Windows partition that is still in use or locked with BitLocker. Windows may
> check its disk the first time it starts afterwards.

Installs typically take 5–15 minutes. The full log is in `/run/twilightos-install/install.log`.

---

## Updating

**Settings › Update** looks for updates when you open it, and a notification tells you once a
day when some are ready.

![Settings, Update page](docs/screenshots/settings-update.jpg)

New versions of TwilightOS arrive there too: your files, apps and
settings stay as they are, and a snapshot of the system from before the update is kept. Restart
when it asks. In a terminal, `sudo pacman -Syu` does the same.

**Installed TwilightOS from an ISO older than 2026.12.23?** Those versions can't see new ones yet.
Run this once, then restart:

```sh
curl -fLO https://raw.githubusercontent.com/vinayakkam/TwilightOS/main/scripts/enable-updates.sh
sudo bash enable-updates.sh
```

---

## Keyboard shortcuts

| Keys | Action |
|---|---|
| **Win** | Start menu |
| **Win+A** | Quick Settings |
| **Win+N** | Notifications |
| **Win+I** | Settings |
| **Win+E** | Files (Dolphin) |
| **Ctrl+Alt+T** | Terminal |
| **Ctrl+Shift+Esc** | Task Manager |
| **Ctrl+Alt+Del** | Sign-out screen |
| **Win+L** | Lock |
| **Win+V** | Clipboard history |
| **Win+.** | Emoji |
| **Alt+Space** / **Alt+F2** | Search anything (KRunner) |
| **Win+←/→/↑** | Snap or maximise windows |
| **Print** / **Win+Shift+S** | Screenshot (Spectacle) |
| Top-left corner | Overview |

---

## Performance

All figures were measured in a VirtualBox VM (4 cores, 6 GB RAM, 3D acceleration on)
right after sign-in. "In use" is total − available, the Windows Task Manager figure.

| | In use | Notes |
|---|---|---|
| **Installed system, idle desktop** | **≈ 900 MB** | about 990 MB with Files and a terminal open |
| Live session (ISO), idle desktop | ≈ 950 MB | includes the live overlay kept in RAM |
| CPU at idle, all processes | **0.0 %** | measured over 60 s with `top`; the VM's own virtual-hardware interrupts add about 1–2 % that real PCs don't have |

Biggest processes on an idle desktop: plasmashell ≈ 250 MB and KWin ≈ 250 MB. Everything
else is under 60 MB each.

**What keeps it lean:**
- **Memory settings:** zram swap (zstd), `MALLOC_ARENA_MAX=2` for Plasma, and blur and
  contrast effects off by default.
- **Fewer background services:** unused KDE background modules are disabled, and KDE
  Connect only runs if a device is paired. No KWallet or Baloo indexing in the live
  session. The systray and its helpers (xembedsniproxy, gmenudbusmenuproxy, kaccess) are
  gone.
- **Nothing wakes the CPU when idle:**
  - The top-bar meters read `/proc` every 3 seconds without starting any process, and
    redraw only when a number actually changes.
  - The clock wakes once a minute.
  - Quick Settings checks status every 2 minutes while closed, and at once when opened.
  - The kernel watchdogs are off (`nowatchdog`), and disk writeback runs every 15 s
    instead of 5 s.
  - Printing (CUPS) starts only when something prints.

---

## Building from source

The ISO is built with [archiso](https://gitlab.archlinux.org/archlinux/archiso) on Arch
Linux: natively, or in WSL on Windows.

```sh
# On Arch Linux
sudo pacman -S --needed archiso git rsync librsvg base-devel grub inter-font fontconfig
sudo bash scripts/build-iso.sh            # ISO -> out/
```

```powershell
# On Windows, with an "archlinux" WSL distro
.\scripts\build-iso.ps1                   # add -Nvidia for the NVIDIA open drivers
.\scripts\test-vm.ps1                     # boot the newest ISO in VirtualBox
```

A build takes 10–15 minutes.

**Releases are built by GitHub Actions** (`.github/workflows/build-iso.yml`): push a tag
such as `v2026.12.01` (or run the workflow by hand with a tag) and it builds the ISO and
attaches it, with its checksum, to that release as a single file. The release also carries the
`twilightos-desktop` package and its small pacman repository (`scripts/pack-desktop.sh`), which is
where installed systems get the new version from. The workflow stops if
the ISO reaches GitHub's 2 GiB per-file limit. Run it by hand without a tag for a test
build (kept as a workflow artifact for a week).

### Project layout

| Path | What's there |
|---|---|
| `iso/` | archiso profile: package list, boot menus, live-session services |
| `theme/` | Look-and-feel package and layout, colour schemes, icons (`generate.mjs`), GRUB, SDDM, lock and sign-out screens, terminal greeting, `/etc/xdg` and `/etc/skel` defaults |
| `plasmoids/` | Top bar and Start menu widgets: Start menu, Quick Settings, CPU/RAM meters, clock, active-window title |
| `apps/settings` | Settings app (QML) and its shell helper |
| `apps/taskmanager` | Task Manager (QML, KSysGuard models) |
| `apps/setup` | Setup: the installer window, its root backend `twilightos-install` and the disk scanner `twilightos-disks` |
| `apps/common` | Parts shared by the apps and Quick Settings (Wi-Fi, spinner) |
| `packages/` | PKGBUILDs for a build-time local repo; only those listed in `iso/packages.x86_64` are built |
| `scripts/` | Build, GRUB-theme generation and VirtualBox test scripts |

---

## Known limitations

- Secure Boot is not supported yet (unsigned boot loader).
- Installing next to another system needs a UEFI PC and a GPT disk. It can shrink NTFS and ext4 partitions;
  for anything else, make some empty space first with KDE Partition Manager (included).
- On BIOS machines the live ISO shows a simpler boot menu;
  installed systems get the themed menu on both.
- The TwilightOS update package isn't signed yet; it is downloaded over HTTPS from this repository's
  releases. System packages come from Arch Linux and are signed as usual.

## Credits

TwilightOS is built on [Arch Linux](https://archlinux.org) and
[KDE Plasma](https://kde.org/plasma-desktop/), and uses the
[Inter](https://rsms.me/inter/) typeface (SIL Open Font License). The Denali wallpaper
and the Twilight colours come from the
[Twilight desktop](https://github.com/vinayakkam/twilight-desktop) project.

The TwilightOS code, icons and themes in this repository are under the [MIT License](LICENSE).
Bundled software keeps its own licences.
