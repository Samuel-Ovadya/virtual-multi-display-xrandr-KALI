#!/bin/bash
# Configure Kali/X11 QXL outputs for extended desktops (Samuel Ovadya).
set -euo pipefail
shopt -s nullglob

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
count=${1:-}
[[ $# -eq 1 && "$count" =~ ^[123]$ ]] || die "Usage: $0 {1|2|3}"
[[ $EUID -ne 0 && -n ${DISPLAY:-} && ${XDG_SESSION_TYPE:-} == x11 ]] ||
    die "Run as your desktop user in an X11 session (not with sudo)."
for cmd in xrandr sudo awk readlink; do
    command -v "$cmd" >/dev/null || die "Missing dependency: $cmd"
done

width=1920 height=1080 mode=1920x1080
query=$(xrandr --query) || die "Cannot query X11 outputs."
primary=(/sys/class/drm/card*-Virtual-1/status)
[[ ${#primary[@]} -eq 1 ]] || die "Cannot uniquely identify Virtual-1."
card=${primary[0]%\-Virtual-1/status}
driver=$(readlink -f "$card/device/driver") || die "Cannot resolve GPU driver."
[[ ${driver##*/} == qxl ]] || die "This release requires the QXL kernel driver."

declare -A status
outputs=()
for i in 1 2 3 4; do
    path="$card-Virtual-$i/status"
    if [[ -f "$path" ]] && awk -v name="Virtual-$i" '$1 == name { seen=1 } END { exit !seen }' <<< "$query"; then
        status[$i]="$path"
        outputs+=("$i")
    elif (( i <= count )); then
        die "Required output Virtual-$i is missing."
    fi
done

# Require Full HD on the primary output and enough reported RandR dimensions.
has_mode() {
    awk -v output="$1" -v mode="$mode" '
        $1 == output { found=1; next }
        /^[^[:space:]]/ { found=0 }
        found && $1 == mode { available=1 }
        END { exit !available }
    ' <<< "$query"
}
has_mode Virtual-1 || die "Primary output lacks the 1920x1080 mode."
read -r max_width max_height < <(awk '/^Screen / { print $(NF-2), $NF; exit }' <<< "$query")
[[ "$max_width" =~ ^[0-9]+$ && "$max_height" =~ ^[0-9]+$ ]] || die "Cannot read framebuffer limits."
(( width * count <= max_width && height <= max_height )) || die "Requested layout exceeds RandR limits."

# Root is used only for the kernel connector status writes; xrandr remains unprivileged.
sudo -v
trap 'printf "Configuration failed. If X11 is responsive, use the 1-display launcher to recover; otherwise use the Proxmox console.\n" >&2' ERR
for ((i=2; i<=count; i++)); do
    printf 'Forcing Virtual-%s on\n' "$i"
    printf 'on\n' | sudo tee "${status[$i]}" >/dev/null
done

# Reprobe after forcing the connectors; do not accept active-but-disconnected outputs.
query=$(xrandr --query)
for ((i=2; i<=count; i++)); do
    awk -v name="Virtual-$i" '$1 == name && $2 == "connected" { connected=1 } END { exit !connected }' <<< "$query" ||
        die "Virtual-$i is still disconnected. Check QXL/SPICE and connector status."
    if ! has_mode "Virtual-$i"; then
        xrandr --addmode "Virtual-$i" "$mode"
    fi
done

# Configure the complete layout once, with no panning.
args=(--fb "$((width * count))x$height")
for i in "${outputs[@]}"; do
    args+=(--output "Virtual-$i")
    if (( i <= count )); then
        args+=(--mode "$mode" --pos "$(((i-1)*width))x0" --panning 0x0)
        if (( i == 1 )); then args+=(--primary); fi
    else
        args+=(--off)
    fi
done

echo "Validating layout..."
xrandr --dryrun "${args[@]}"
echo "Applying $count monitor(s)..."
xrandr "${args[@]}"

# Release unused secondary connectors after their CRTCs are disabled.
for i in "${outputs[@]}"; do
    if (( i > count )); then
        printf 'detect\n' | sudo tee "${status[$i]}" >/dev/null
    fi
done

xrandr --listactivemonitors
echo "Done. Reconnect RustDesk if its monitor list is stale."
