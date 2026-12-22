# Sourced by startplasma for every Plasma session.
# glibc creates one malloc arena per thread by default; Qt/KDE apps are heavily
# threaded, so freed memory stays pinned in many arenas. Two arenas keeps RSS of
# plasmashell, kwin and friends noticeably lower at no visible cost.
export MALLOC_ARENA_MAX=2

# The TwilightOS CPU/RAM meter reads /proc/stat and /proc/meminfo directly (QML
# XMLHttpRequest) instead of waking the ksystemstats daemon every second.
export QML_XHR_ALLOW_FILE_READ=1

# Quick Settings hands a typed Wi-Fi password to its back end through a private file in
# $XDG_RUNTIME_DIR, so it never shows up on a command line.
export QML_XHR_ALLOW_FILE_WRITE=1
