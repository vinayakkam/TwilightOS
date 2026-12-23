#!/usr/bin/env bash
# find-other-systems.sh : list the other Linux systems on this PC in GRUB's menu.
# Works on TwilightOS, and on another distribution that uses GRUB (CachyOS, Arch...) to list TwilightOS there.
#   curl -fsSL https://raw.githubusercontent.com/vinayakkam/TwilightOS/main/scripts/find-other-systems.sh | sudo bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run this with sudo." >&2; exit 1; }
src=https://raw.githubusercontent.com/vinayakkam/TwilightOS/main/theme/grub/30_other-systems
mk=$(command -v grub-mkconfig || command -v grub2-mkconfig || true)
cfg=/boot/grub/grub.cfg; [[ -f $cfg ]] || cfg=/boot/grub2/grub.cfg
[[ -n $mk && -f $cfg && -d /etc/grub.d ]] || { echo "This system doesn't use GRUB, so nothing was changed." >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 is needed. Nothing was changed." >&2; exit 1; }

new=$(mktemp); trap 'rm -f "$new" "$cfg.new"' EXIT
if [[ -n ${1:-} ]]; then cp "$1" "$new"; else curl -fsSL "$src" -o "$new"; fi
head -n1 "$new" | grep -q '^#!/usr/bin/env python3' || { echo "The download went wrong. Nothing was changed." >&2; exit 1; }
echo "Looking for other systems..."
python3 "$new" | grep '^menuentry' >/dev/null || { echo "No other Linux system was found that isn't listed already. Nothing was changed." >&2; exit 1; }

install -m755 "$new" /etc/grub.d/30_other-systems
[[ -d /usr/share/twilightos ]] && sed -i 's/^GRUB_TIMEOUT=3$/GRUB_TIMEOUT=10/' /etc/default/grub
"$mk" -o "$cfg.new" >/dev/null 2>&1 || { rm -f /etc/grub.d/30_other-systems; echo "Writing the boot menu failed; the old one is still in place." >&2; exit 1; }
chk=$(command -v grub-script-check || command -v grub2-script-check || true)
[[ -z $chk ]] || "$chk" "$cfg.new" || { rm -f /etc/grub.d/30_other-systems; echo "The new boot menu has an error; the old one is still in place." >&2; exit 1; }
cp -p "$cfg" "$cfg.before-other-systems"
cat "$cfg.new" > "$cfg"
echo "Done. Restart to see it in the boot menu. (The old menu is kept as $cfg.before-other-systems)"
