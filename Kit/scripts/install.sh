#!/bin/bash
set -eu

BUNDLE_ID="eu.exelban.Stats"
REPO="exelban/stats"
UID_NUM="$(id -u)"

VERSION="latest"
APP_DST="/Applications/Stats.app"
CUSTOM_APP_DST=0

usage() {
    echo "Usage: install.sh [options]"
    echo ""
    echo "Installs Stats on this Mac."
    echo ""
    echo "Options:"
    echo "  -v, --version TAG    Install a specific release tag (default: latest)"
    echo "  -a, --app PATH       Target location of Stats.app (default: /Applications/Stats.app)"
    echo "  -h, --help           Show this help"
}

while [[ "$#" -gt 0 ]]; do case "$1" in
  -v|--version)
    if [[ "$#" -lt 2 || -z "$2" || "$2" == -* || "$2" == "v" ]]; then
        echo "Missing release tag for $1"
        exit 1
    fi
    VERSION="${2#v}"; shift;;
  -a|--app)
    if [[ "$#" -lt 2 || -z "$2" || "$2" == -* ]]; then
        echo "Missing app path for $1"
        exit 1
    fi
    APP_DST="$2"; CUSTOM_APP_DST=1; shift;;
  -h|--help) usage; exit 0;;
  *) echo "Unknown parameter passed: $1"; exit 1;;
esac; shift; done

json() {
    local VALUE
    VALUE="$(/usr/bin/plutil -extract "$2" raw -expect "${3:-string}" -o - "$1" 2>/dev/null)" || return 0
    printf '%s' "$VALUE"
}

if [[ "$(uname)" != "Darwin" ]]; then
    echo "This script runs on macOS only"
    exit 1
fi

if [[ "$UID_NUM" -eq 0 ]]; then
    echo "Run this script as the user who will run Stats, without sudo."
    exit 1
fi
if [[ "$APP_DST" != /* ]]; then
    APP_DST="$PWD/$APP_DST"
fi

TMP="$(/usr/bin/mktemp -d)"
MOUNT=""
cleanup() {
    if [[ -n "$MOUNT" ]]; then
        if ! /usr/bin/hdiutil detach "$MOUNT" >/dev/null 2>&1; then
            echo "Could not unmount $MOUNT. Temporary files were kept at $TMP." >&2
            return
        fi
    fi
    rm -rf "$TMP"
}
trap 'INSTALL_EXIT_STATUS=$?; cleanup; exit "$INSTALL_EXIT_STATUS"' EXIT

if [[ -d "$APP_DST" ]]; then
    APP="$APP_DST"
elif [[ "$CUSTOM_APP_DST" -eq 0 && -d "$HOME/Applications/Stats.app" ]]; then
    APP="$HOME/Applications/Stats.app"
else
    if [[ "$VERSION" == "latest" ]]; then
        URL="https://github.com/$REPO/releases/latest/download/Stats.dmg"
    else
        URL="https://github.com/$REPO/releases/download/v$VERSION/Stats.dmg"
    fi
    echo "Downloading Stats ($VERSION)..."
    /usr/bin/curl -fL --retry 3 -o "$TMP/Stats.dmg" "$URL"
    MOUNT="$TMP/mount"
    /bin/mkdir -p "$MOUNT"
    /usr/bin/hdiutil attach -nobrowse -noautoopen -quiet -readonly -mountpoint "$MOUNT" "$TMP/Stats.dmg"

    DEST="$(dirname "$APP_DST")"
    INSTALL_PARENT="$DEST"
    while [[ ! -d "$INSTALL_PARENT" ]]; do
        INSTALL_PARENT="$(dirname "$INSTALL_PARENT")"
    done
    INSTALL_CMD=(command)
    if [[ ! -w "$INSTALL_PARENT" ]]; then
        if sudo -v 2>/dev/null; then
            INSTALL_CMD=(sudo)
        elif [[ "$CUSTOM_APP_DST" -eq 0 ]]; then
            DEST="$HOME/Applications"
            APP_DST="$DEST/Stats.app"
            echo "Installing to $DEST (no admin privileges)..."
        else
            echo "Cannot write to $DEST without admin privileges."
            exit 1
        fi
    fi
    "${INSTALL_CMD[@]}" /bin/mkdir -p "$DEST"
    if command -v ditto >/dev/null 2>&1; then
        "${INSTALL_CMD[@]}" ditto "$MOUNT/Stats.app" "$APP_DST"
    else
        "${INSTALL_CMD[@]}" cp -Rf "$MOUNT/Stats.app" "$APP_DST"
    fi
    /usr/bin/hdiutil detach "$MOUNT" >/dev/null 2>&1
    MOUNT=""
    "${INSTALL_CMD[@]}" /usr/bin/xattr -dr com.apple.quarantine "$APP_DST" 2>/dev/null || true
    APP="$APP_DST"
    echo "Installed Stats to $APP"
fi

BIN="$APP/Contents/MacOS/Stats"
if [[ ! -x "$BIN" ]]; then
    echo "Stats executable not found at $BIN"
    exit 1
fi

echo "Stats is installed at $APP"
