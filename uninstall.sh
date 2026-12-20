#!/bin/bash
# Remove only files owned by this project; do not modify the graphics state.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run sudo ./uninstall.sh"; exit 1; }
[[ $# -eq 0 || ( $# -eq 1 && $1 == -y ) ]] || { echo "Usage: $0 [-y]"; exit 1; }
if [[ ${1:-} != -y ]]; then
    read -r -p "Uninstall Kali virtual display manager? [y/N] " answer
    [[ "$answer" =~ ^[yY]$ ]] || exit 0
fi
target=/opt/kali-virtual-display-manager
[[ ! -L "$target" ]] || { echo "Refusing symlink: $target"; exit 1; }
if [[ -e "$target" ]]; then
    [[ -d "$target" && $(stat -c '%u' "$target") == 0 && $(stat -c '%a' "$target") == 755 ]] ||
        { echo "Unsafe installation directory: $target"; exit 1; }
fi
if [[ -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then
    runuser -u "$SUDO_USER" -- bash -c '
        command -v xdg-user-dir >/dev/null || exit 0
        desktop=$(xdg-user-dir DESKTOP)
        [[ "$desktop" != "$HOME" && -d "$desktop" ]] || exit 0
        for i in 1 2 3; do
            link="$desktop/kali-xrandr_setup_$i.desktop"
            target="/usr/share/applications/kali-xrandr_setup_$i.desktop"
            if [[ -L "$link" && "$(readlink -- "$link")" == "$target" ]]; then rm -- "$link"; fi
        done
    ' || echo "Desktop links could not be removed; remove them manually if needed."
fi
for i in 1 2 3; do
    rm -f -- "/usr/share/applications/kali-xrandr_setup_$i.desktop" "$target/xrandr_setup_$i.sh"
done
rm -f -- "$target/xrandr_setup.sh"
if [[ -d "$target" ]]; then rmdir -- "$target" || echo "Directory retained: contains additional files."; fi
echo "Uninstalled. Display layout and Proxmox VM settings are unchanged."
