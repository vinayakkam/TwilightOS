#!/usr/bin/env bash
# Generate the TwilightOS GRUB theme into <outdir>.
#   make-grub-theme.sh <outdir> <logo-screen.svg> <theme.txt>
# Needs: rsvg-convert (librsvg), grub-mkfont (grub), the Inter font (inter-font).
set -euo pipefail
out=$1 screen=$2 themetxt=$3
mkdir -p "$out/icons"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

install -m644 "$themetxt" "$out/theme.txt"

# --- background: the TwilightOS logo screen
rsvg-convert -w 1920 -h 1080 "$screen" -o "$out/background.png"

# --- the pill behind the selected entry: one 52 px high rounded bar, cut into a left end,
#     a middle and a right end
piece() {  # piece <name> <x> <width>
    cat > "$tmp/piece.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" width="$3" height="52" viewBox="$2 0 $3 52">
  <rect x=".75" y=".75" width="98.5" height="50.5" rx="17" fill="#dfe5f2" fill-opacity=".15" stroke="#fff" stroke-opacity=".32" stroke-width="1.5"/>
</svg>
EOF
    rsvg-convert -w "$3" -h 52 "$tmp/piece.svg" -o "$out/select_$1.png"
}
piece w 0 22
piece c 40 8
piece e 78 22

# --- one dot of the countdown ring
echo '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 4 4"><circle cx="2" cy="2" r="1.9" fill="#dfe4ee"/></svg>' > "$tmp/tick.svg"
rsvg-convert -w 4 -h 4 "$tmp/tick.svg" -o "$out/tick.png"
# GRUB draws no ring at all without a centre picture
rsvg-convert -w 6 -h 6 "$tmp/tick.svg" -o "$out/center.png"

# --- entry icons, by GRUB menu class (plain line drawings, no other system's logo)
icon() {  # icon <drawing> <class>...
    local d=$1 c; shift
    echo "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><g fill='none' stroke='#fff' stroke-width='1.9' stroke-linecap='round' stroke-linejoin='round'>$d</g></svg>" > "$tmp/icon.svg"
    for c in "$@"; do rsvg-convert -w 26 -h 26 "$tmp/icon.svg" -o "$out/icons/$c.png"; done
}
icon '<g fill="#fff" stroke="none"><rect x="3" y="3" width="8" height="8" rx="2.4"/><circle cx="17" cy="7" r="3.6"/><rect x="3" y="13" width="8" height="8" rx="2.4"/><rect x="13" y="13" width="8" height="8" rx="2.4"/></g>' twilightos
icon '<rect x="2.5" y="4" width="19" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>' windows os
icon '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.6"/>' gnu-linux
icon '<path d="M4 7h9M19 7h1M4 17h1M11 17h9"/><circle cx="16" cy="7" r="2.6"/><circle cx="8" cy="17" r="2.6"/>' advanced
icon '<path d="M4 9.5v5h3.5L12 18.5V5.500L7.500 9.500zM15.500 9a4 4 0 0 1 0 6M18 6.500a8 8 0 0 1 0 11"/>' screenreader
icon '<rect x="3" y="7" width="18" height="10" rx="1.5"/><path d="M7.500 10.500v3M12 10.500v3M16.500 10.500v3M7 17v2.500M12 17v2.500M17 17v2.500"/>' memtest86 memtest tool
icon '<rect x="2.5" y="4" width="19" height="16" rx="2.5"/><path d="M6.500 9l3 3-3 3M12.500 15h4.500"/>' shell
icon '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9.500 2.500V6M14.500 2.500V6M9.500 18v3.500M14.500 18v3.500M2.500 9.500H6M2.500 14.500H6M18 9.500h3.500M18 14.500h3.500"/>' efi
icon '<path d="M12 3v8.500M7 5.800a8 8 0 1 0 10 0"/>' shutdown
icon '<path d="M19.500 12a7.500 7.500 0 1 1-2.200-5.300M18.600 3.200v4.300h-4.300"/>' reboot

# --- fonts (GRUB needs its own bitmap format)
inter=$(fc-match -f '%{file}' 'Inter:style=Regular' 2>/dev/null || true)
[[ -f "$inter" ]] || inter=$(ls /usr/share/fonts/inter/*.ttf /usr/share/fonts/inter/*.otf 2>/dev/null | head -n1)
[[ -f "$inter" ]] || { echo "Inter font not found (pacman -S inter-font)" >&2; exit 1; }
for size in 14 16 20; do grub-mkfont -n "Inter" -s "$size" -o "$out/inter-regular-$size.pf2" "$inter" 2>/dev/null; done
for size in 20 36; do grub-mkfont -b -n "Inter" -s "$size" -o "$out/inter-bold-$size.pf2" "$inter" 2>/dev/null; done

echo "  GRUB theme: $(find "$out" -type f | wc -l) files in $out"
