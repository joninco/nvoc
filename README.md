# nvoc

Simple, reliable NVIDIA GPU overclocking for Linux headless/mining rigs that use Intel integrated graphics for the desktop.

`nvoc` temporarily swaps the X server from Intel to NVIDIA, applies clock offsets via `nvidia-settings`, then restores the Intel display — all with timeouts and cleanup on failure.

## Usage

```bash
nvoc <core_offset> <mem_offset> [gpu_id]
```

| Argument | Default | Range | Description |
|-|-|-|-|
| `core_offset` | 0 | -350 to 350 | GPU core clock offset in MHz |
| `mem_offset` | 0 | -2000 to 6000 | Memory transfer rate offset in MHz |
| `gpu_id` | all | 0–N or `all` | Target a specific GPU or all GPUs |

Examples:

```bash
nvoc 150 1200        # +150 core, +1200 mem on all GPUs
nvoc 100 800 0       # GPU 0 only
nvoc 0 0             # Reset all offsets to zero
```

Overclocks persist until reboot or driver reload.

## Environment Variables

| Variable | Default | Description |
|-|-|-|
| `NVSET_TIMEOUT_SEC` | 15 | Timeout (seconds) for each `nvidia-settings` call. Increase if you see timeout failures. |

## Requirements

- NVIDIA proprietary drivers (`nvidia-smi`, `nvidia-settings`)
- An X server capable of running on the NVIDIA GPU (Xorg)
- Intel integrated graphics with the `i915` driver (for the display restore feature)
- `glxinfo` (usually in `mesa-utils`)
- `timeout` (GNU coreutils)

## Setup

### 1. X Server Config Files

The display helper scripts expect two Xorg configs:

- `/etc/X11/xorg-nvidia.conf` — X server targeting the NVIDIA GPU(s)
- `/etc/X11/xorg-intel.conf` — X server targeting the Intel iGPU

Example configs are provided in the `examples/` directory:

| File | Description |
|-|-|
| [`examples/xorg-nvidia.conf`](examples/xorg-nvidia.conf) | Single GPU setup with commented multi-GPU instructions |
| [`examples/xorg-nvidia-8gpu.conf`](examples/xorg-nvidia-8gpu.conf) | 8-GPU rig (all Device/Screen sections pre-configured) |
| [`examples/xorg-intel.conf`](examples/xorg-intel.conf) | Intel iGPU for desktop restore |

Copy and edit for your system:

```bash
sudo cp examples/xorg-nvidia.conf /etc/X11/xorg-nvidia.conf
sudo cp examples/xorg-intel.conf /etc/X11/xorg-intel.conf
```

You **must** update the `BusID` lines to match your hardware. Find your PCI bus IDs:

```bash
lspci | grep -iE 'vga|3d'
# e.g. "01:00.0 VGA ..." → BusID "PCI:1:0:0"
# Hex to decimal: 11:00.0 → PCI:17:0:0, 61:00.0 → PCI:97:0:0
```

### 2. Coolbits (Enable Overclocking)

The example NVIDIA configs already include `Coolbits "31"` on each Device, which enables clock offsets, memory offsets, voltage control, and thermal controls. If you write your own config, make sure each Device section includes:

```
Option "Coolbits" "31"
```

Coolbits is a bitmask: `31` (1+2+4+8+16) enables everything — thermal monitoring, legacy clocks, core offset, memory offset, and voltage offset. `nvoc` only needs core and memory offsets, so `28` (4+8+16) is the minimum. `31` is the safer default since the extra bits don't hurt.

### 3. Passwordless sudo

`nvoc` wraps `sudo` calls inside `timeout`. If `sudo` prompts for a password, the timeout will expire and the command will fail silently. Configure passwordless sudo for the required commands:

```bash
sudo visudo -f /etc/sudoers.d/nvoc
```

```
# /etc/sudoers.d/nvoc
your_user ALL=(ALL) NOPASSWD: /usr/bin/nvidia-settings
your_user ALL=(ALL) NOPASSWD: /usr/bin/X
your_user ALL=(ALL) NOPASSWD: /usr/bin/Xorg
your_user ALL=(ALL) NOPASSWD: /usr/bin/pkill
your_user ALL=(ALL) NOPASSWD: /sbin/modprobe
your_user ALL=(ALL) NOPASSWD: /usr/bin/rm
```

Replace `your_user` with your username. Tighten these rules as you see fit — the `/usr/bin/rm` entry is only used for cleaning up X lock files in `/tmp`.

### 4. Verify

```bash
# Should list your GPUs
nvidia-smi -L

# Should respond without a password prompt
sudo nvidia-settings -c :0 -q gpus
```

## How It Works

1. Checks if an Intel display is currently on `:0`
2. Runs `start-nvidia-display.sh` — kills existing X, starts a new X server on the NVIDIA GPU
3. Applies core and memory offsets to all performance levels on each target GPU
4. On exit (success or failure), runs `start-intel-display.sh` to restore the desktop if Intel was originally active

## Files

| File | Purpose |
|-|-|
| `nvoc` | Main script — argument parsing, overclock logic |
| `start-nvidia-display.sh` | Stops current X server, starts one on the NVIDIA GPU |
| `start-intel-display.sh` | Stops current X server, starts one on the Intel iGPU |
| `examples/xorg-nvidia.conf` | Example Xorg config for 1 NVIDIA GPU |
| `examples/xorg-nvidia-8gpu.conf` | Example Xorg config for 8 NVIDIA GPUs |
| `examples/xorg-intel.conf` | Example Xorg config for Intel iGPU |

## Troubleshooting

**Timeout failures**: Increase the timeout with `NVSET_TIMEOUT_SEC=30 nvoc 150 1200`.

**"nvidia-settings cannot talk to control display :0"**: The NVIDIA X server didn't start properly. Check `/var/log/Xorg.0.nvidia.log`.

**Offsets not applying**: Ensure Coolbits is set correctly — run `nvidia-settings -c :0 -q all | grep Coolbits` to verify.

**Display not restoring**: Run `start-intel-display.sh` manually to recover your desktop.
