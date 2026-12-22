#!/bin/sh
# shio installer. Usage:
#   curl -fsSL https://raw.githubusercontent.com/binaryofbaaj/shio/main/install.sh | sh
# Options (environment): PREFIX=~/.local (install location), SHIO_FROM_SOURCE=1 (build instead of download).
set -eu

REPO="${SHIO_REPO:-binaryofbaaj/shio}"
PREFIX="${PREFIX:-$HOME/.local}"

say() { printf '\033[38;5;110mshio\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31mshio\033[0m %s\n' "$1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "This installer is for macOS. On Windows, see install.ps1 in the README."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 13 ] || fail "shio needs macOS 13 Ventura or later (this Mac runs $(sw_vers -productVersion))."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "${SHIO_FROM_SOURCE:-0}" != "1" ] &&
   curl -fsSL "https://github.com/$REPO/releases/latest/download/shio-macos.tar.gz" -o "$tmp/shio.tar.gz" 2>/dev/null; then
    tar -xzf "$tmp/shio.tar.gz" -C "$tmp"
    say "Downloaded the latest release."
else
    if ! xcrun --find swiftc >/dev/null 2>&1; then
        xcode-select --install 2>/dev/null || true
        fail "Building needs Apple's Command Line Tools. Finish their install, then run this again."
    fi
    say "Building from source..."
    curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.tar.gz" | tar -xz -C "$tmp"
    src=$(find "$tmp" -maxdepth 1 -type d -name 'shio*' | head -n 1)
    (cd "$src" && make -s .build/shio) || fail "Build failed."
    mkdir -p "$tmp/shio/bin" && cp "$src/.build/shio" "$tmp/shio/bin/"
fi

[ -x "$tmp/shio/bin/shio" ] || fail "The download didn't contain shio."
mkdir -p "$PREFIX/bin"
cp "$tmp/shio/bin/shio" "$PREFIX/bin/shio"
xattr -d com.apple.quarantine "$PREFIX/bin/shio" 2>/dev/null || true
"$PREFIX/bin/shio" --help >/dev/null || fail "Installed, but shio didn't start. Try SHIO_FROM_SOURCE=1."

case ":$PATH:" in
    *":$PREFIX/bin:"*) ;;
    *)
        rc="$HOME/.zshrc"
        [ "${SHELL##*/}" = "bash" ] && rc="$HOME/.bash_profile"
        line="export PATH=\"$PREFIX/bin:\$PATH\""
        if ! grep -qsF "$line" "$rc"; then
            printf '\n# Added by the shio installer\n%s\n' "$line" >> "$rc"
            say "Added $PREFIX/bin to your PATH in $rc. Open a new terminal tab to use it."
        fi
        ;;
esac

say "Installed. Run:  shio"
say "Set your coast once:  shio --city YOUR_SEASIDE_TOWN"
say "Uninstall:  rm \"$PREFIX/bin/shio\" && rm -rf ~/.config/shio ~/Library/Caches/shio"
