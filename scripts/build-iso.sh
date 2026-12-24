#!/usr/bin/env bash
# Build the TwilightOS live ISO.
#
# Runs as root on Arch Linux (WSL "archlinux" distro or the CI container).
# Needs: archiso git rsync librsvg   (pacman -S --needed archiso git rsync librsvg)
#
# Environment:
#   OUT_DIR    where the .iso lands          (default: <repo>/out)
#   WORK_ROOT  scratch dir, keep on a Linux fs (default: /var/tmp/twilightos-build)
#   NVIDIA=1   also install packages from iso/packages.nvidia
#   KEEP_WORK=1  keep mkarchiso's work dir (faster debugging, ~10 GB)
#   TIMEZONE   live-session timezone        (default: Asia/Kolkata)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$REPO/out}"
WORK_ROOT="${WORK_ROOT:-/var/tmp/twilightos-build}"
NVIDIA="${NVIDIA:-0}"
KEEP_WORK="${KEEP_WORK:-0}"
TIMEZONE="${TIMEZONE:-Asia/Kolkata}"

# Pinned upstream commit. Bump deliberately.
TWILIGHT_REPO="${TWILIGHT_REPO:-https://github.com/vinayakkam/twilight-desktop.git}"
TWILIGHT_REF="${TWILIGHT_REF:-32bf10521f80c6b022171fc1bc5102b730c70b15}"           # MIT: wallpaper + Konsole theme

PROFILE="$WORK_ROOT/profile"
AIR="$PROFILE/airootfs"
SRC="$WORK_ROOT/src"
# the same date as the ISO's name; CI's run number makes a second release on one day the newer one
VERSION="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
RELEASE="${GITHUB_RUN_NUMBER:-1}"

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (WSL: wsl -d archlinux -u root -- bash scripts/build-iso.sh)"
for c in mkarchiso git rsync rsvg-convert runuser makepkg repo-add grub-mkfont grub-mkstandalone fc-match; do
    command -v "$c" >/dev/null || die "missing '$c' (pacman -S --needed archiso git rsync librsvg base-devel grub inter-font fontconfig)"
done

log "Preparing work dir $WORK_ROOT"
# An interrupted pacstrap can leave /proc, /sys, /dev bind-mounted inside the work dir;
# never rm -rf through them.
if findmnt -rn -o TARGET | grep -q "^$WORK_ROOT/"; then
    findmnt -rn -o TARGET | grep "^$WORK_ROOT/" | sort -r | xargs -r -n1 umount -R
    findmnt -rn -o TARGET | grep -q "^$WORK_ROOT/" && die "stale mounts under $WORK_ROOT; unmount them first"
fi
rm -rf "$PROFILE" "$WORK_ROOT/work" "$WORK_ROOT/fluent-kde-home"
mkdir -p "$PROFILE" "$SRC" "$OUT_DIR"
chmod 755 "$WORK_ROOT"

log "Copying archiso profile"
rsync -a --delete "$REPO/iso/" "$PROFILE/"
# Files coming from NTFS (/mnt/d) arrive as 0777; normalise. profiledef.sh sets special modes.
find "$PROFILE" -type d -exec chmod 755 {} +
find "$PROFILE" -type f -exec chmod 644 {} +
# Strip any CRLF that slipped in from Windows editors
find "$PROFILE" -type f \( -name '*.sh' -o -name '*.conf' -o -name '*.cfg' -o -name '*.service' \
     -o -name 'packages.*' -o -path '*/usr/local/bin/*' -o -path '*/sudoers.d/*' \) -exec sed -i 's/\r$//' {} +

log "Recreating symlinks from iso/symlinks.list"
grep -vE '^[[:space:]]*(#|$)' "$REPO/iso/symlinks.list" | sed 's/\r$//' | while read -r link target; do
    mkdir -p "$AIR$(dirname "$link")"
    ln -sfn "$target" "$AIR$link"
done
rm -f "$PROFILE/symlinks.list"

[[ -f "/usr/share/zoneinfo/$TIMEZONE" ]] || die "unknown TIMEZONE '$TIMEZONE'"
ln -sfn "/usr/share/zoneinfo/$TIMEZONE" "$AIR/etc/localtime"
echo "  timezone: $TIMEZONE"

if [[ "$NVIDIA" == 1 ]]; then
    log "Adding NVIDIA open drivers"
    cat "$REPO/iso/packages.nvidia" >> "$PROFILE/packages.x86_64"
fi
rm -f "$PROFILE/packages.nvidia"

log "Building TwilightOS local packages (packages/*/PKGBUILD -> build-time [twilightos] repo)"
# makepkg refuses to run as root, so it runs as 'nobody' in its own scratch dirs.
# Built packages are cached by name-version-release.
LOCALREPO="$WORK_ROOT/repo"
MK="$WORK_ROOT/makepkg"
mkdir -p "$LOCALREPO" "$MK/src" "$MK/home" "$MK/work"
for pb in "$REPO"/packages/*/PKGBUILD; do
    [[ -f "$pb" ]] || continue
    name=$(cd "$(dirname "$pb")" && bash -c 'source <(sed "s/\r$//" PKGBUILD); echo "$pkgname"')
    # only packages the ISO actually installs (saves downloading the others)
    if ! grep -qx "$name" "$PROFILE/packages.x86_64"; then
        echo "  $name (not in packages.x86_64, skipped)"
        continue
    fi
    id=$(cd "$(dirname "$pb")" && bash -c 'source <(sed "s/\r$//" PKGBUILD); echo "$pkgname-$pkgver-$pkgrel"')
    if compgen -G "$LOCALREPO/$id-*.pkg.tar.zst" >/dev/null; then
        echo "  $id (cached)"
        continue
    fi
    echo "  building $id"
    w="$MK/work/$(basename "$(dirname "$pb")")"
    rm -rf "$w"; mkdir -p "$w"
    sed 's/\r$//' "$pb" > "$w/PKGBUILD"
    chown -R nobody "$MK" "$LOCALREPO"
    (cd "$w" && runuser -u nobody -- env HOME="$MK/home" SRCDEST="$MK/src" PKGDEST="$LOCALREPO" \
        makepkg --force --nodeps --noconfirm --noprogressbar >/dev/null) || die "makepkg failed for $id"
done

log "Fetching pinned upstream sources"
fetch() {  # fetch <name> <url> <commit>
    local dir="$SRC/$1"
    if [[ ! -d "$dir/.git" ]]; then
        git init -q "$dir"
        git -C "$dir" remote add origin "$2"
    fi
    git -C "$dir" remote set-url origin "$2"
    git -C "$dir" fetch -q --depth 1 origin "$3"
    git -C "$dir" checkout -q --force FETCH_HEAD
    git -C "$dir" clean -qfdx
    echo "  $1 @ $(git -C "$dir" rev-parse --short HEAD)"
}
fetch twilight-desktop "$TWILIGHT_REPO" "$TWILIGHT_REF"
TW="$SRC/twilight-desktop/home"

log "Installing TwilightOS icon theme (original artwork, generated by theme/icons/generate.mjs)"
[[ -f "$REPO/theme/icons/TwilightOS/index.theme" ]] || die "run: node theme/icons/generate.mjs"
mkdir -p "$AIR/usr/share/icons"
rsync -a --delete --no-owner --no-group "$REPO/theme/icons/TwilightOS/" "$AIR/usr/share/icons/TwilightOS/"
rsync -a --delete --no-owner --no-group "$REPO/theme/icons/TwilightOS-Colour/" "$AIR/usr/share/icons/TwilightOS-Colour/"

log "Staging TwilightOS Twilight theme (Plasma)"
mkdir -p "$AIR/usr/share/plasma/look-and-feel"
rsync -a --no-owner --no-group "$REPO/theme/look-and-feel/" "$AIR/usr/share/plasma/look-and-feel/"
mkdir -p "$AIR/etc/xdg" "$AIR/etc/skel" "$AIR/usr/share/color-schemes"
rsync -a --no-owner --no-group "$REPO/theme/xdg/" "$AIR/etc/xdg/"
rsync -a --no-owner --no-group "$REPO/theme/skel/" "$AIR/etc/skel/"
install -m644 "$REPO/theme/colors/Twilight.colors" "$AIR/usr/share/color-schemes/Twilight.colors"
install -m644 "$REPO/theme/colors/TwilightLight.colors" "$AIR/usr/share/color-schemes/TwilightLight.colors"
install -m644 "$REPO"/theme/colors/Neutral*.colors "$AIR/usr/share/color-schemes/"
# kdeglobals = full Twilight colour scheme + our overrides (KConfig merges repeated groups,
# later keys win). Apps read colours from kdeglobals, not from the scheme name.
cat "$REPO/theme/colors/Twilight.colors" "$REPO/theme/xdg/kdeglobals" > "$AIR/etc/xdg/kdeglobals"

# theme backgrounds (painted by theme/wallpapers/render.py), and the best of them in KDE's own list
install -Dm644 -t "$AIR/usr/share/twilightos/scenes" "$REPO"/theme/wallpapers/scenes/*.jpg
rsvg-convert -w 2560 -h 1440 "$REPO/theme/branding/logo-screen.svg" -o "$AIR/usr/share/twilightos/scenes/logo-dark.png"
rsvg-convert -w 2560 -h 1440 "$REPO/theme/branding/logo-screen-light.svg" -o "$AIR/usr/share/twilightos/scenes/logo-light.png"
for v in dark light; do
    rsvg-convert "$REPO/theme/branding/logo-menu-$v.svg" -o "$AIR/usr/share/twilightos/scenes/logo-menu-$v.png"
done
bash "$REPO/scripts/pack-wallpapers.sh" "$AIR"

# Konsole colours/profile and the Denali wallpaper come from twilight-desktop
install -Dm644 "$TW/.local/share/konsole/Twilight.colorscheme" "$AIR/usr/share/konsole/Twilight.colorscheme"
install -Dm644 "$TW/.local/share/konsole/Twilight.profile"     "$AIR/usr/share/konsole/Twilight.profile"
DENALI="$TW/.local/share/twilight/wallpapers/denali-wonder-lake.jpg"
[[ -f "$DENALI" ]] || die "Denali wallpaper missing from twilight-desktop"
install -Dm644 "$DENALI" "$AIR/usr/share/wallpapers/Twilight/contents/images/2560x1440.jpg"
cat > "$AIR/usr/share/wallpapers/Twilight/metadata.json" <<'EOF'
{
    "KPackageStructure": "Wallpaper/Images",
    "KPlugin": {
        "Authors": [{ "Name": "US National Park Service (public domain)" }],
        "Id": "Twilight",
        "License": "Public Domain",
        "Name": "Denali, Wonder Lake"
    }
}
EOF

log "Generating the TwilightOS GRUB theme (ISO boot menu + installed systems)"
bash "$REPO/scripts/make-grub-theme.sh" "$PROFILE/grub/themes/twilightos" \
    "$REPO/theme/branding/logo-screen.svg" "$REPO/theme/grub/theme.txt"
mkdir -p "$AIR/usr/share/grub/themes"
cp -r "$PROFILE/grub/themes/twilightos" "$AIR/usr/share/grub/themes/twilightos"
install -Dm644 "$REPO/theme/grub/30_other-systems" "$AIR/usr/share/twilightos/grub/30_other-systems"

log "Staging login (SDDM) and logout screens"
install -d "$AIR/usr/share/sddm/themes"
rsync -a --no-owner --no-group "$REPO/theme/sddm/twilightos/" "$AIR/usr/share/sddm/themes/twilightos/"
install -m644 "$DENALI" "$AIR/usr/share/sddm/themes/twilightos/background.jpg"
install -m644 "$PROFILE/grub/themes/twilightos/background.png" "$AIR/usr/share/sddm/themes/twilightos/logo.png"
install -d "$AIR/usr/share/twilightos/logout" "$AIR/usr/share/twilightos/lockscreen"
install -m644 "$REPO"/theme/logout/*.qml "$AIR/usr/share/twilightos/logout/"
install -m644 "$REPO"/theme/lockscreen/*.qml "$AIR/usr/share/twilightos/lockscreen/"

log "Installing TwilightOS Settings"
install -Dm644 "$REPO/apps/settings/Main.qml" "$AIR/usr/share/twilightos/settings/Main.qml"
install -Dm644 -t "$AIR/usr/share/twilightos/common" "$REPO"/apps/common/*.qml
install -Dm755 "$REPO/apps/settings/twilightos-settings" "$AIR/usr/local/bin/twilightos-settings"
install -Dm755 "$REPO/apps/settings/twilightos-settings-helper" "$AIR/usr/local/bin/twilightos-settings-helper"
install -Dm755 "$REPO/apps/settings/twilightos-settings-pages" "$AIR/usr/local/bin/twilightos-settings-pages"
install -Dm755 "$REPO/apps/settings/twilightos-settings-root" "$AIR/usr/local/bin/twilightos-settings-root"
install -Dm755 "$REPO/apps/settings/twilightos-wifi" "$AIR/usr/local/bin/twilightos-wifi"
install -Dm755 "$REPO/apps/settings/twilightos-update-check" "$AIR/usr/local/bin/twilightos-update-check"
install -Dm644 "$REPO/apps/settings/org.twilightos.settings.policy" "$AIR/usr/share/polkit-1/actions/org.twilightos.settings.policy"
install -Dm644 "$REPO/apps/settings/org.twilightos.settings.desktop" "$AIR/usr/share/applications/org.twilightos.settings.desktop"
echo "$VERSION" > "$AIR/usr/share/twilightos/version"

log "Installing TwilightOS Task Manager and terminal greeting"
install -Dm644 "$REPO/apps/taskmanager/Main.qml" "$AIR/usr/share/twilightos/taskmanager/Main.qml"
install -Dm755 "$REPO/apps/taskmanager/twilightos-taskmanager" "$AIR/usr/local/bin/twilightos-taskmanager"
install -Dm644 "$REPO/apps/taskmanager/org.twilightos.taskmanager.desktop" "$AIR/usr/share/applications/org.twilightos.taskmanager.desktop"

log "Installing TwilightOS Setup (the installer)"
install -Dm644 "$REPO/apps/setup/Main.qml" "$AIR/usr/share/twilightos/setup/Main.qml"
install -Dm755 "$REPO/apps/setup/twilightos-setup" "$AIR/usr/local/bin/twilightos-setup"
install -Dm755 "$REPO/apps/setup/twilightos-install" "$AIR/usr/local/bin/twilightos-install"
install -Dm755 "$REPO/apps/setup/twilightos-disks" "$AIR/usr/local/bin/twilightos-disks"
install -Dm644 "$REPO/apps/setup/org.twilightos.setup.desktop" "$AIR/usr/share/applications/org.twilightos.setup.desktop"
install -Dm644 "$REPO/theme/terminal/fastfetch.jsonc" "$AIR/usr/share/twilightos/terminal/fastfetch.jsonc"
sed -i "s/@VERSION@/$VERSION/" "$AIR/usr/share/twilightos/terminal/fastfetch.jsonc"
install -Dm644 "$REPO/theme/terminal/twilightos-logo.txt" "$AIR/usr/share/twilightos/terminal/twilightos-logo.txt"
install -Dm755 "$REPO/theme/terminal/twilightos-shell" "$AIR/usr/local/bin/twilightos-shell"
install -Dm644 "$REPO/theme/terminal/twilightos-logo.svg" "$AIR/usr/share/twilightos/terminal/twilightos-logo.svg"
install -Dm644 "$REPO/theme/terminal/bashrc" "$AIR/usr/share/twilightos/terminal/bashrc"
install -Dm644 -t "$AIR/usr/share/konsole" "$REPO"/theme/terminal/*.profile "$REPO"/theme/terminal/*.colorscheme
install -d "$AIR/usr/share/kwin/decorations"
cp -r "$REPO/theme/decoration/." "$AIR/usr/share/kwin/decorations/"

WP="$AIR/usr/share/wallpapers/TwilightOS"
install -d "$WP/contents/images"
install -m644 "$REPO/theme/wallpapers/TwilightOS/metadata.json" "$WP/metadata.json"
for size in 1920x1080 2560x1440 3840x2160; do
    rsvg-convert -w "${size%x*}" -h "${size#*x}" "$REPO/theme/wallpapers/TwilightOS/twilightos-wallpaper.svg" \
        -o "$WP/contents/images/$size.png"
done
rsvg-convert -w 400 -h 225 "$REPO/theme/wallpapers/TwilightOS/twilightos-wallpaper.svg" -o "$WP/contents/screenshot.png"

install -Dm644 "$REPO/theme/branding/twilightos-logo.svg" "$AIR/usr/share/icons/hicolor/scalable/apps/twilightos-start.svg"
install -Dm644 "$REPO/theme/branding/twilightos-logo.svg" "$AIR/usr/share/pixmaps/twilightos-logo.svg"
# default account picture: generic person silhouette (theme/branding/default-avatar.svg)
rsvg-convert -w 256 -h 256 "$REPO/theme/branding/default-avatar.svg" -o "$AIR/usr/share/pixmaps/twilightos-avatar.png"

log "Staging plasmoids and installer branding"
mkdir -p "$AIR/usr/share/plasma/plasmoids" "$AIR/usr/share/calamares/branding"
rsync -a --no-owner --no-group --exclude README.md "$REPO/plasmoids/" "$AIR/usr/share/plasma/plasmoids/"
rsync -a --no-owner --no-group "$REPO/calamares/branding/" "$AIR/usr/share/calamares/branding/"
install -m644 "$REPO/theme/branding/twilightos-logo.svg" "$AIR/usr/share/calamares/branding/twilightos/logo.svg"

# Everything staged above must be root-owned and world-readable in the image
chown -R root:root "$AIR/usr/share" "$AIR/etc/xdg" "$AIR/etc/skel"
chmod -R u+rwX,go+rX,go-w "$AIR/usr/share" "$AIR/etc/xdg" "$AIR/etc/skel"

log "Packing the TwilightOS desktop as a package (updates for installed systems)"
rm -rf "$WORK_ROOT/desktop-repo"
bash "$REPO/scripts/pack-desktop.sh" "$AIR" "$WORK_ROOT/desktop-repo" "$VERSION" "$RELEASE"
rm -f "$LOCALREPO"/twilightos.db* "$LOCALREPO"/twilightos.files* "$LOCALREPO"/twilightos-desktop-*
cp "$WORK_ROOT"/desktop-repo/twilightos-desktop-*.pkg.tar.zst "$LOCALREPO/"
rm -f /var/cache/pacman/pkg/twilightos-desktop-*       # an earlier build of the same version
repo-add -q "$LOCALREPO/twilightos.db.tar.gz" "$LOCALREPO"/*.pkg.tar.zst
# Only the build's pacman.conf points here; Setup gives installed systems the online one.
printf '\n[twilightos]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$LOCALREPO" >> "$PROFILE/pacman.conf"

log "Running mkarchiso (this takes a while)"
# build into WSL first: a VM that still has the old ISO open on D: would make the
# final write fail without a clear error
rm -rf "$WORK_ROOT/isoout"
args=(-v -w "$WORK_ROOT/work" -o "$WORK_ROOT/isoout")
[[ "$KEEP_WORK" == 1 ]] || args+=(-r)
mkarchiso "${args[@]}" "$PROFILE"

built="$(ls -t "$WORK_ROOT"/isoout/twilightos-*.iso | head -n1)"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/$(basename "$built")" || die "cannot replace $OUT_DIR/$(basename "$built") (is a VM using it?)"
cp "$built" "$OUT_DIR/" && rm -rf "$WORK_ROOT/isoout"
rm -rf "$OUT_DIR/repo"
cp -r "$WORK_ROOT/desktop-repo" "$OUT_DIR/repo"      # goes on the release next to the ISO
log "Done"
iso="$OUT_DIR/$(basename "$built")"
ls -lh "$iso"
(cd "$(dirname "$iso")" && sha256sum "$(basename "$iso")" | tee "$(basename "$iso").sha256")
