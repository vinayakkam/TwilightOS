#!/usr/bin/env bash
# For TwilightOS installed from an ISO older than 2026.12.23: moves the desktop to the
# twilightos-desktop package, so new versions arrive in Settings > Update from then on.
#   sudo bash enable-updates.sh
set -euo pipefail
SERVER="${SERVER:-https://github.com/vinayakkam/TwilightOS/releases/latest/download}"
[[ $EUID -eq 0 ]] || { echo "Run it with sudo: sudo bash $0" >&2; exit 1; }
[[ -d /usr/share/twilightos ]] || { echo "This doesn't look like a TwilightOS system." >&2; exit 1; }
[[ ! -d /run/archiso ]] || { echo "Install TwilightOS first: this is the live session." >&2; exit 1; }

# a source that does not answer would make every later update fail
curl -fsL -o /dev/null "$SERVER/twilightos.db" || { echo "Can't reach the TwilightOS updates right now. Nothing was changed; try again later." >&2; exit 1; }

if ! grep -q '^\[twilightos\]' /etc/pacman.conf; then
    cp /etc/pacman.conf /etc/pacman.conf.before-twilightos
    printf '\n# TwilightOS desktop updates\n[twilightos]\nSigLevel = Optional TrustAll\nServer = %s\n' "$SERVER" >> /etc/pacman.conf
fi
# a full update: installing onto an old package list can break Arch. The desktop's files are
# already on the disk without a package, so let the package take them over
pacman -Sy --noconfirm --needed archlinux-keyring
pacman -Su --noconfirm --needed --overwrite '/usr/share/*,/usr/local/*,/etc/xdg/*,/etc/skel/*,/etc/systemd/*,/etc/sysctl.d/*,/etc/modprobe.d/*,/etc/tmpfiles.d/*,/etc/pacman.d/hooks/*' twilightos-desktop
echo "Done. Restart to use the new TwilightOS; later versions show up in Settings > Update."
