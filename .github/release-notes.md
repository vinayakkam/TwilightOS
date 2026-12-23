TwilightOS @VERSION@: Arch Linux with a reworked KDE Plasma 6 desktop that feels familiar to Windows users.

**Highlights**
- **New start menu**: a landscape that can follow the time of day melts into your apps; drag favourites into order, right-click for more, and personalise it on the spot
- **Themes**: seven looks that match the desktop, start menu and lock screen, or make and save your own with any picture and colour
- **Redrawn app icons**, each with its own colour (or all in your accent colour)
- Slim floating top bar, Quick Settings (Win+A), notifications, CPU/RAM monitor
- Settings app with everything in-app: display, sound, Bluetooth, mouse and keyboard, network and VPN, accounts, privacy, time and language, accessibility
- Task Manager (Ctrl+Shift+Esc), sign-out screen (Ctrl+Alt+Del), lock and sign-in screens with show-password
- **Install next to Windows or another Linux**, use empty space, or erase the disk
- Wi-Fi: type the password right in Quick Settings; wrong passwords are reported quickly and clearly
- Theme and accent changes show at once in every TwilightOS app
- **Setup**, a step-by-step installer: btrfs with snapshots, themed GRUB boot menu, firewall on
- **Settings › Update** checks for and installs system and app updates, with a snapshot from before each one
- A new boot menu with a large TwilightOS logo, and a sign-in screen that shows your own desktop background and accent
- A daily notification when updates are ready, and a TwilightOS splash between sign-in and desktop
- Clipboard history (Win+V), notifications (Win+N), and "Find a setting" jumps straight to the right page as you type
- Display changes undo themselves after 15 seconds unless you keep them
- About 900 MB of RAM and 0.0% CPU on an idle installed desktop (measured in a VM)

**Install**
1. Download **@ISO@** (and the `.sha256` file to check it: `sha256sum -c @ISO@.sha256`).
2. Write it to a USB stick with Ventoy, Rufus (DD image mode) or `dd`.
3. Turn **Secure Boot off**, start from the stick, and double-click **Install TwilightOS** on the desktop. Setup can keep the system already on the disk; back up your files first.

Windows apps: Wine is not on the ISO any more. Install it from **Settings › Apps › Windows apps** when you need it.

See the [README](https://github.com/vinayakkam/TwilightOS#readme) for the full tour with screenshots.
