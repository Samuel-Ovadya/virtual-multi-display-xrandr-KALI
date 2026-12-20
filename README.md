# Kali Virtual Multi-Display Manager (X11 / Proxmox)

Switch a Kali Linux VM between one, two or three independent Full HD monitors for RustDesk. This is the Kali-focused successor to [virtual-multi-display-xrandr-proxmox](https://github.com/Samuel-Ovadya/virtual-multi-display-xrandr-proxmox).

## Why this version exists

On the newer Kali X11 graphics stack, QXL may expose a RandR output with an active resolution but still report it as disconnected. RustDesk can detect that monitor while the desktop cannot render or move windows onto it. The older scripts also used panning and several intermediate layouts, which could leave the graphics stack black or frozen.

This version explicitly forces the required QXL DRM connectors on, registers missing resolutions, validates a complete layout and applies it without panning. Unused virtual connectors return to automatic detection. Root privileges are used for connector status writes only; X11 commands run as the desktop user.

## Requirements

- Proxmox VE VM with display set to **SPICE (3 monitors)** / QXL3; guest OS type Linux.
- Kali Linux with **XFCE and an X11 session**, the QXL kernel driver and a working primary 1920×1080 display.
- Virtual-1, Virtual-2 and Virtual-3 outputs on the same QXL card for three-monitor mode. The script also handles Virtual-4 if present.
- A desktop user authorized to use sudo, plus RustDesk if remote access is required.
- Sufficient QXL graphics memory (see below). Keep a Proxmox recovery console accessible.

Install guest dependencies if missing:

```bash
sudo apt update
sudo apt install x11-xserver-utils spice-vdagent sudo xdg-user-dirs
```

The observed Kali setup used the generic Xorg modesetting driver with the QXL kernel driver; this project does not require installing an obsolete Xorg QXL package. GNOME X11 or other Linux distributions may work but are not verified. Wayland is explicitly unsupported.

## Proxmox graphics memory

QXL has separate memory regions: the VGA draw/framebuffer region (`vgamem_mb`), the main QXL RAM region (`ram_size`) and surface memory (`vram_size`). Increasing ordinary VM RAM or the Proxmox Display memory field alone does not necessarily change `vgamem_mb`.

| Layout | Desktop size | One 32-bit framebuffer |
|---|---|---:|
| 1 display | 1920 × 1080 | 7.91 MiB |
| 2 displays | 3840 × 1080 | 15.82 MiB |
| 3 displays | 5760 × 1080 | 23.73 MiB |

These numbers are raw buffer sizes, not proven minimum GPU-memory requirements; real rendering needs additional buffers and bookkeeping.

**Recommended baseline:** use at least 64 MiB for the VGA region when experimenting. For this Kali release, prefer the observed working configuration with 128 MiB VGA memory, approximately 512 MiB main QXL RAM and 256 MiB surface memory. Two monitors were reported working after the DRM connector fix with those observed allocations; the minimum sufficient memory and three-monitor stability have not yet been established. QEMU caps QXL's VGA region at 256 MiB.

### Configure on the Proxmox host

Save guest work, record the existing configuration and shut the VM down gracefully. Substitute your VM ID for 127:

```bash
qm config 127
qm shutdown 127
qm status 127
```

Once stopped, select QXL3 and increase the Display memory (an example starting value of 32 MiB in the Proxmox Display field, which is not the same as the QXL VGA region):

```bash
qm set 127 --vga qxl3,memory=32
```

If there is **no existing custom args setting**, set:

```bash
qm set 127 --args '-global qxl-vga.vgamem_mb=128'
```

If custom args already exist, preserve them and merge this option manually; `qm set --args` replaces the entire field. Proxmox/QEMU versions may calculate and round QXL memory differently. Inspect the actual command, then start the VM:

```bash
qm showcmd 127 --pretty | grep -Ei 'qxl|vgamem|ram_size|vram_size'
qm start 127
```

Inside Kali, verify the actual allocations:

```bash
sudo dmesg | grep -E 'qxl:|draw area'
xrandr --listproviders
grep -H . /sys/class/drm/card*-Virtual-*/status
```

The reported working guest configuration included:

```text
[drm] 134217728 byte draw area at offset 0x0
[drm] qxl: 128M of VRAM memory size
[drm] qxl: 511M of IO pages memory ready (VRAM domain)
[drm] qxl: 256M of Surface memory size
```

If your surface or main RAM values are smaller, review the Proxmox Display memory setting and the generated QEMU command before increasing it. Do not assume that more memory fixes driver bugs. If the VM does not start, restore the previously recorded VGA and args settings while it is stopped. Only use `qm set 127 --delete args` if there were no custom args originally.

References: [Proxmox VM display documentation](https://pve.proxmox.com/pve-docs/chapter-qm.html), [QEMU QXL memory initialization](https://github.com/qemu/qemu/blob/master/hw/display/qxl.c), [Linux DRM connector status implementation](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/drm_sysfs.c).

## Installation

Review the installer, launchers and scripts before installing.

```bash
git clone https://github.com/Samuel-Ovadya/virtual-multi-display-xrandr-KALI.git
cd virtual-multi-display-xrandr-KALI
sudo bash install.sh
```

Use `sudo bash install.sh -y` to skip confirmation. The installer creates root-owned files under `/opt/kali-virtual-display-manager` and three system-wide application menu entries. When invoked through sudo, it also creates desktop shortcut links for the invoking user if their XDG desktop directory exists. Existing desktop files are not overwritten. It does not change VM configuration, install sudoers rules, or automatically change display settings.

## Usage

In XFCE, click one of the launchers:

- **Kali - 1 Display Setup** — restore a single Full HD display.
- **Kali - 2 Display Setup** — extend across two Full HD displays.
- **Kali - 3 Display Setup** — extend across three Full HD displays.

Launchers open a terminal for normal sudo authentication. Never run the display manager itself using sudo.

Alternatively, execute from the graphical session:

```bash
/opt/kali-virtual-display-manager/xrandr_setup.sh 1
/opt/kali-virtual-display-manager/xrandr_setup.sh 2
/opt/kali-virtual-display-manager/xrandr_setup.sh 3
```

Run only the command for the desired layout. Check `xrandr --listactivemonitors` and reconnect RustDesk if needed. The second and third displays should be separately selectable.

## Troubleshooting and recovery

If the second monitor remains black, inspect whether it is really connected:

```bash
xrandr | grep -E '^Screen|^Virtual'
xrandr --listactivemonitors
grep -H . /sys/class/drm/card*-Virtual-*/status
```

An active geometry on a disconnected output is not sufficient. The manager stops if required connectors remain disconnected. Run it from a terminal if more error details are needed.

If a configuration fails and the desktop is responsive, return to the one-display setup. Connector forcing is temporary (no boot configuration is changed). Note that a dry run cannot guarantee a kernel-level GPU change will succeed. There is no automatic rollback after a graphics hang. If both RustDesk and VNC go black, try a TTY or an already configured administrative access channel. Collect logs first:

```bash
sudo journalctl -b -k --no-pager | tail -100
```

Restarting the display manager may recover X11 but closes graphical applications and loses unsaved work:

```bash
sudo systemctl restart display-manager
```

A hard reset should be a last resort. On reboot, check the previous boot logs with `sudo journalctl -b -1 -k --no-pager`.

## Uninstallation

Select the one-display setup first if desired; uninstalling does not change the active display or Proxmox configuration.

```bash
sudo bash uninstall.sh
```

Use `-y` to skip confirmation. Only this project's installed files and matching desktop symlinks for the invoking user are removed. Unrelated files under /opt and the original Proxmox display manager are preserved.

## Project layout

```text
install.sh
uninstall.sh
src/
├── shortcuts/
│   ├── xrandr_setup_1.desktop
│   ├── xrandr_setup_2.desktop
│   └── xrandr_setup_3.desktop
└── virtual-display-manager/
    ├── xrandr_setup.sh
    ├── xrandr_setup_1.sh
    ├── xrandr_setup_2.sh
    └── xrandr_setup_3.sh
```

## Validation status

The manual DRM connector workaround was reported working on Kali XFCE/X11 with QXL and kernel 7.2.15+kali-amd64. This packaged release still requires end-to-end testing on a real VM, including switching 1 → 2 → 3 → 1, RustDesk capture on each display, install/uninstall and recovery after reboot. No claim is made that the script eliminates all GPU-driver failures.

Author: Samuel Ovadya.
