#!/bin/bash
# pack-wallpapers.sh <root>: lists some of the theme backgrounds by name in KDE's wallpaper picker.
# They are links to /usr/share/twilightos/scenes, so they take no extra space.
set -euo pipefail
root=${1%/}
pack() {    # id, name, picture
    local d="$root/usr/share/wallpapers/$1"
    rm -rf "$d"
    mkdir -p "$d/contents/images"
    ln -s "/usr/share/twilightos/scenes/$3" "$d/contents/images/2560x1440.${3##*.}"
    cat > "$d/metadata.json" <<JSON
{
    "KPackageStructure": "Wallpaper/Images",
    "KPlugin": {
        "Authors": [{ "Name": "TwilightOS Project" }],
        "Id": "$1",
        "License": "CC-BY-SA-4.0",
        "Name": "$2"
    }
}
JSON
}
pack TwilightMountains "Clear Mountains" mountains-day.jpg
pack TwilightDunes     "Desert Dawn"     dunes-dawn.jpg
pack TwilightOcean     "Evening Tide"    ocean-sunset.jpg
pack TwilightForest    "Pine Dawn"       forest-dawn.jpg
pack TwilightCity      "City Night"      city-night.jpg
pack TwilightLogoLight "Neutral Light"   logo-light.png
pack TwilightLogoDark  "Neutral Dark"    logo-dark.png
