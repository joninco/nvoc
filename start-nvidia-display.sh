#!/bin/bash
# start-nvidia-display.sh (simplified version)
# Start X server on NVIDIA GPU for overclocking

set -euo pipefail

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() {
    echo -e "${GREEN}[$(date '+%H:%M:%S')]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log "Starting NVIDIA display setup..."

# Check if NVIDIA display is already running (before any cleanup)
if [ -S /tmp/.X11-unix/X0 ]; then
    if timeout 5 nvidia-settings -q GPUGraphicsClockOffset -c :0 >/dev/null 2>&1; then
        log "✓ NVIDIA display already running on :0"
        exit 0
    fi
fi

# Stop ALL X servers
log "Stopping all existing X servers..."
sudo pkill -f "Xorg.*:" 2>/dev/null || true
sudo pkill -f "X.*:" 2>/dev/null || true

# Wait for X processes to actually terminate (up to 10 seconds)
for i in {1..10}; do
    if ! pgrep -f "Xorg.*:|^X :" >/dev/null 2>&1; then
        break
    fi
    if [ "$i" -eq 5 ]; then
        log "X server still running, sending SIGKILL..."
        sudo pkill -9 -f "Xorg.*:" 2>/dev/null || true
        sudo pkill -9 -f "X.*:" 2>/dev/null || true
    fi
    sleep 1
done

# Wait for socket to be gone (up to 5 more seconds)
for i in {1..5}; do
    if [ ! -S /tmp/.X11-unix/X0 ]; then
        break
    fi
    sudo rm -f /tmp/.X*-lock /tmp/.X11-unix/X* 2>/dev/null || true
    sleep 1
done

# Final cleanup
sudo rm -f /tmp/.X*-lock /tmp/.X11-unix/X* 2>/dev/null || true

if [ -S /tmp/.X11-unix/X0 ]; then
    error "Could not clean up existing X server socket"
    exit 1
fi

# Check NVIDIA driver
if ! lsmod | grep -q "^nvidia"; then
    log "Loading NVIDIA driver..."
    sudo modprobe nvidia
fi

# Start X server
log "Starting X server on NVIDIA GPU..."
sudo X :0 \
    -config /etc/X11/xorg-nvidia.conf \
    -allowMouseOpenFail \
    -ignoreABI \
    -noreset \
    +extension GLX \
    +extension RANDR \
    +extension RENDER \
    -logfile /var/log/Xorg.0.nvidia.log \
    >/dev/null 2>&1 &

# Wait for X to start
for i in {1..15}; do
    if [ -S /tmp/.X11-unix/X0 ]; then
        log "✓ X server started successfully"
        break
    fi
    sleep 1
    echo -n "."
done
echo ""

if [ ! -S /tmp/.X11-unix/X0 ]; then
    error "X server failed to start. Check /var/log/Xorg.0.nvidia.log"
    exit 1
fi

# Verify NVIDIA GPU via nvidia-settings
sleep 1
if timeout 5 nvidia-settings -q GPUGraphicsClockOffset -c :0 >/dev/null 2>&1; then
    log "✓ NVIDIA GPU verified on display :0"
    nvidia-smi --query-gpu=index,name --format=csv,noheader 2>/dev/null | sed 's/^/  GPU /' || true
else
    warning "Could not verify NVIDIA GPU - display may still work"
fi

log "═══════════════════════════════════════"
log "✓ NVIDIA display ready on :0"
log "✓ Ready for overclocking with nvoc"
log "═══════════════════════════════════════"