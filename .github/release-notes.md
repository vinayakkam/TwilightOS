TwilightOS @VERSION@: Arch Linux with a reworked KDE Plasma 6 desktop that feels familiar to Windows users.

**New in this version**
- **Lamp window buttons**: amber, green and red, on the right or the left (Settings › Personalisation › Window behaviour)
- **The terminal follows your theme**: a smooth new logo, the summary and a new prompt in your accent colour, and neutral colours with the Neutral themes. The prompt shows the git branch and turns red after an error
- **Settings › Personalisation › Terminal**: text size, and the summary on or off
- **Quick Settings**: a *Keep awake* tile, and buttons for a screenshot and for locking the screen
- **Boot menu**: finds other Linux systems it used to miss, such as CachyOS
- **Setup** opens the disc drive when it restarts, so the PC doesn't start Setup again

**Fixed**
- *Magic lamp when minimising* did nothing, because another animation stayed on
- Window titles with web code in them could upset the top bar
- With a VPN on, Quick Settings could show the network as disconnected

**Already on 2026.12.23?** This version arrives in **Settings › Update**. Restart afterwards.

**What TwilightOS has**
- **Start menu**: a landscape that can follow the time of day melts into your apps; drag favourites into order, right-click for more, and personalise it on the spot
- **Themes**: nine looks that match the desktop, start menu, lock screen and sign-in screen, including new Neutral Light and Neutral Dark, or make and save your own with any picture and colour
- **Redrawn app icons**, each with its own colour (or all in your accent colour)
- Slim floating top bar, Quick Settings (Win+A), notifications, CPU/RAM monitor
- Settings app with everything in-app: display, sound, Bluetooth, mouse and keyboard, network and VPN, accounts, privacy, time and language, accessibility
- Task Manager (Ctrl+Shift+Esc), sign-out screen (Ctrl+Alt+Del), lock and sign-in screens with show-password
- **Install next to Windows or another Linux**, use empty space, or erase the disk
- Wi-Fi: type the password right in Quick Settings; wrong passwords are reported quickly and clearly
- Theme and accent changes show at once in every TwilightOS app
- **Setup**, a step-by-step installer: btrfs with snapshots, themed GRUB boot menu, firewall on
- **TwilightOS updates itself**: new versions arrive in **Settings › Update** with your system and app updates, with a snapshot from before each one
- A new boot menu with a large TwilightOS logo, and a sign-in screen that shows your own desktop background and accent
- A daily notification when updates are ready, and a TwilightOS splash between sign-in and desktop
- Clipboard history (Win+V), notifications (Win+N), and "Find a setting" jumps straight to the right page as you type
- Lock screen: typing your password quickly after waking the screen always works
- Display changes undo themselves after 15 seconds unless you keep them
- About 900 MB of RAM and 0.0% CPU on an idle installed desktop (measured in a VM)

**Install**
1. Download **@ISO@** (and the `.sha256` file to check it: `sha256sum -c @ISO@.sha256`).
2. Write it to a USB stick with Ventoy, Rufus (DD image mode) or `dd`.
3. Turn **Secure Boot off**, start from the stick, and double-click **Install TwilightOS** on the desktop. Setup can keep the system already on the disk; back up your files first.

**Installed from an ISO older than 2026.12.23?** Run this once, then restart. After that, new versions show up in Settings › Update.
```sh
curl -fLO https://raw.githubusercontent.com/vinayakkam/TwilightOS/main/scripts/enable-updates.sh
sudo bash enable-updates.sh
```
The other files on this release (`twilightos-desktop-….pkg.tar.zst`, `twilightos.db`, `twilightos.files`) are what installed systems update from; you don't need to download them.

Windows apps: Wine is not on the ISO any more. Install it from **Settings › Apps › Windows apps** when you need it.

See the [README](https://github.com/vinayakkam/TwilightOS#readme) for the full tour with screenshots.
