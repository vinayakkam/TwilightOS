#!/usr/bin/env bash
# pack-desktop.sh <airootfs> <out dir> <version> <release>
#
# Moves everything that makes the desktop TwilightOS (widgets, apps, themes, defaults) out of the
# staged airootfs into one pacman package, twilightos-desktop, and writes a small [twilightos]
# repository with it to <out dir>. The ISO installs that package, and each GitHub release carries
# the repository, so installed systems get new TwilightOS versions with their normal updates.
# Live-session files (live user, Setup, autologin) stay behind in airootfs.
set -euo pipefail
air=${1%/} out=$2 ver=$3 rel=$4

work=$(mktemp -d /var/tmp/twilightos-desktop.XXXXXX)
trap 'rm -rf "$work"' EXIT
root="$work/root"
mkdir -p "$root" "$work/home" "$work/dist"

take() {    # move a path, relative to airootfs, into the package
    [[ -e "$air/$1" || -L "$air/$1" ]] || { echo "pack-desktop: missing $1" >&2; exit 1; }
    mkdir -p "$root/$(dirname "$1")"
    mv "$air/$1" "$root/$1"
}
# these belong to the live session only
mkdir -p "$work/live/applications" "$work/live/twilightos"
mv "$air/usr/share/applications/org.twilightos.setup.desktop" "$work/live/applications/"
mv "$air/usr/share/twilightos/setup" "$work/live/twilightos/"
take usr/share
mkdir -p "$air/usr/share"
cp -a "$work/live/." "$air/usr/share/"
take usr/local/share/applications
for b in session-trim settings settings-helper settings-pages settings-root shell sync-shell taskmanager update-check wifi; do
    take "usr/local/bin/twilightos-$b"
done
take etc/xdg
take etc/skel
take etc/systemd/user
take etc/systemd/zram-generator.conf
take etc/sysctl.d
take etc/modprobe.d
take etc/tmpfiles.d
take etc/pacman.d/hooks/90-twilightos-logout.hook

find "$root" -type d -exec chmod 755 {} +
find "$root" -type f -exec chmod 644 {} +
chmod 755 "$root"/usr/local/bin/*
find "$root/etc/xdg/plasma-workspace/env" -name '*.sh' -exec chmod 755 {} + 2>/dev/null || true

cat > "$work/PKGBUILD" <<PKG
pkgname=twilightos-desktop
pkgver=$ver
pkgrel=$rel
pkgdesc="The TwilightOS desktop: widgets, apps, themes and defaults"
arch=(any)
url="https://github.com/vinayakkam/TwilightOS"
license=(MIT CC-BY-SA-4.0)
depends=(plasma-desktop sddm python networkmanager pacman-contrib)
backup=(etc/systemd/zram-generator.conf etc/sysctl.d/90-twilightos-idle.conf etc/modprobe.d/twilightos-nowatchdog.conf)
options=(!strip !purge !zipman !debug)
install=twilightos-desktop.install
package() { cp -a "$root/." "\$pkgdir/"; }
PKG
cat > "$work/twilightos-desktop.install" <<'INS'
post_upgrade() {
    # the boot menu reads its own copy of the theme
    if [ -d /boot/grub/themes/twilightos ]; then
        cp -r /usr/share/grub/themes/twilightos/. /boot/grub/themes/twilightos/ || true
        # list other Linux systems in the boot menu; it is only written again when this is new
        if ! cmp -s /usr/share/twilightos/grub/30_other-systems /etc/grub.d/30_other-systems; then
            install -m755 /usr/share/twilightos/grub/30_other-systems /etc/grub.d/30_other-systems || true
            if /etc/grub.d/30_other-systems 2>/dev/null | grep -q '^menuentry'; then
                sed -i 's/^GRUB_TIMEOUT=3$/GRUB_TIMEOUT=10/' /etc/default/grub
            fi
            if grub-mkconfig -o /boot/grub/grub.cfg.twilightos >/dev/null 2>&1 && grub-script-check /boot/grub/grub.cfg.twilightos; then
                mv /boot/grub/grub.cfg.twilightos /boot/grub/grub.cfg
            else
                rm -f /boot/grub/grub.cfg.twilightos
            fi
        fi
    fi
    systemd-tmpfiles --create twilightos-signin.conf 2>/dev/null || true
}
INS
chown -R nobody "$work"
chmod 755 "$work"
(cd "$work" && runuser -u nobody -- env HOME="$work/home" PKGDEST="$work/dist" PACKAGER="TwilightOS Project <noreply@github.com>" PKGEXT=.pkg.tar.zst \
    makepkg --force --nodeps --noconfirm --noprogressbar >"$work/log" 2>&1) || { tail -20 "$work/log" >&2; exit 1; }

mkdir -p "$out"
rm -f "$out"/twilightos-desktop-*.pkg.tar.zst "$out"/twilightos.db* "$out"/twilightos.files*
cp "$work"/dist/twilightos-desktop-*.pkg.tar.zst "$out/"
(cd "$work/dist" && repo-add -q twilightos.db.tar.gz twilightos-desktop-*.pkg.tar.zst)
# real files, not links: release files can't be links
cp -L "$work/dist/twilightos.db" "$out/twilightos.db"
cp -L "$work/dist/twilightos.files" "$out/twilightos.files"
ls -lh "$out"
