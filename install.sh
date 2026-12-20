#!/bin/bash
# Install only this project's files. Review this repository before running as root.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run sudo ./install.sh"; exit 1; }
[[ $# -eq 0 || ( $# -eq 1 && $1 == -y ) ]] || { echo "Usage: $0 [-y]"; exit 1; }
if [[ ${1:-} != -y ]]; then
    read -r -p "Install Kali virtual display manager? [y/N] " answer
    [[ "$answer" =~ ^[yY]$ ]] || exit 0
fi
src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
target=/opt/kali-virtual-display-manager
apps=/usr/share/applications
for cmd in xrandr sudo install; do
    command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd"; exit 1; }
done
# Never chmod/chown /opt recursively or follow a target directory symlink.
[[ ! -L "$target" ]] || { echo "Refusing symlink: $target"; exit 1; }
if [[ -e "$target" ]]; then
    [[ -d "$target" && $(stat -c '%u' "$target") == 0 && $(stat -c '%a' "$target") == 755 ]] ||
        { echo "Unsafe installation directory: $target"; exit 1; }
fi
for file in xrandr_setup.sh xrandr_setup_1.sh xrandr_setup_2.sh xrandr_setup_3.sh; do
    [[ -f "$src/src/virtual-display-manager/$file" && ! -L "$target/$file" ]] || exit 1
done
for i in 1 2 3; do
    [[ -f "$src/src/shortcuts/xrandr_setup_$i.desktop" && ! -L "$apps/kali-xrandr_setup_$i.desktop" ]] || exit 1
done
install -d -o root -g root -m 0755 "$target"
for file in xrandr_setup.sh xrandr_setup_1.sh xrandr_setup_2.sh xrandr_setup_3.sh; do
    install -o root -g root -m 0755 "$src/src/virtual-display-manager/$file" "$target/$file"
done
for i in 1 2 3; do
    install -o root -g root -m 0755 "$src/src/shortcuts/xrandr_setup_$i.desktop" "$apps/kali-xrandr_setup_$i.desktop"
done

# Desktop links for the installing user; all interaction with their home runs as them.
# Do not overwrite existing desktop files or create links as root in user directories.
if [[ -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then
    runuser -u "$SUDO_USER" -- bash -c '
        command -v xdg-user-dir >/dev/null || exit 0
        desktop=$(xdg-user-dir DESKTOP)
        [[ "$desktop" != "$HOME" && -d "$desktop" ]] || exit 0
        for i in 1 2 3; do
            link="$desktop/kali-xrandr_setup_$i.desktop"
            target="/usr/share/applications/kali-xrandr_setup_$i.desktop"
            if [[ ! -e "$link" && ! -L "$link" ]]; then ln -s -- "$target" "$link"; fi
        done
    ' || echo "Desktop links could not be created; menu entries remain available."
fi
echo "Installed. Launch Kali - 1/2/3 Display Setup from the application menu."
echo "Launchers open a terminal for sudo authentication."
