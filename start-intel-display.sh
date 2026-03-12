#!/bin/bash
# start-intel-display.sh (simplified version)
# Start X server on Intel GPU for browser/desktop use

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

log "Starting Intel display setup..."

# Stop ALL X servers first
log "Stopping all existing X servers..."
sudo pkill -f "Xorg.*:" 2>/dev/null || true
sudo pkill -f "X.*:" 2>/dev/null || true
sleep 2

# Clean up all X server files
sudo rm -f /tmp/.X*-lock /tmp/.X11-unix/X* 2>/dev/null || true

# Check if Intel display is already running after cleanup
if [ -S /tmp/.X11-unix/X0 ]; then
    if timeout 3 glxinfo -display :0 2>/dev/null | grep -q "Intel"; then
        log "✓ Intel display already running on :0"
        exit 0
    fi
fi

# Check Intel driver
if ! lsmod | grep -q "^i915"; then
    log "Loading Intel i915 driver..."
    sudo modprobe i915
fi

# Start X server
log "Starting X server on Intel GPU..."
sudo X :0 \
    -config /etc/X11/xorg-intel.conf \
    -allowMouseOpenFail \
    -ignoreABI \
    -noreset \
    +extension GLX \
    +extension RANDR \
    +extension RENDER \
    -logfile /var/log/Xorg.0.intel.log \
    2>/dev/null &

x_pid=$!

# Wait for X to start
for i in {1..10}; do
    if [ -S /tmp/.X11-unix/X0 ]; then
        log "✓ X server started successfully (PID: $x_pid)"
        break
    fi
    sleep 1
    echo -n "."
done
echo ""

if [ ! -S /tmp/.X11-unix/X0 ]; then
    error "X server failed to start. Check /var/log/Xorg.0.intel.log"
    exit 1
fi

# Verify Intel GPU
sleep 1
if timeout 5 glxinfo -display :0 2>/dev/null | grep -q "Intel"; then
    log "✓ Intel GPU verified on display :0"
    timeout 5 glxinfo -display :0 2>/dev/null | grep -E "OpenGL vendor|OpenGL renderer" | sed 's/^/  /' || true
else
    warning "Could not verify Intel GPU - display may still work"
fi

log "═══════════════════════════════════════"
log "✓ Intel display ready on :0"
log "✓ Ready for browser/desktop use"
log "═══════════════════════════════════════"