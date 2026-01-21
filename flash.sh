#!/bin/bash
#
# ESPSomfy-RTS Flash Script
# Automates flashing firmware to XIAO ESP32-C6 devices
#

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default values
ENV="debug"
SKIP_BUILD=false
SKIP_FS=false
MONITOR=false
FORCE=false
PORT=""

# Print colored output
info() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# Show usage
usage() {
    cat << EOF
Usage: $(basename "$0") [OPTIONS]

Flash ESPSomfy-RTS firmware to a XIAO ESP32-C6 device.

OPTIONS:
    -e, --env ENV       Build environment: debug, release, debugSSDP, releaseSSDP
                        (default: debug)
    -p, --port PORT     Serial port (auto-detected if not specified)
    -s, --skip-build    Skip building, use existing firmware
    -f, --skip-fs       Skip filesystem upload
    -m, --monitor       Open serial monitor after flashing
    -y, --yes           Skip confirmation prompt
    -h, --help          Show this help message

EXAMPLES:
    $(basename "$0")                    # Flash with defaults (debug build)
    $(basename "$0") -e release         # Flash release build
    $(basename "$0") -e release -m      # Flash release and monitor
    $(basename "$0") -s -f              # Quick reflash (skip build & fs)
    $(basename "$0") -p /dev/cu.usbmodem2101  # Specify port

EOF
    exit 0
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -e|--env)
            ENV="$2"
            shift 2
            ;;
        -p|--port)
            PORT="$2"
            shift 2
            ;;
        -s|--skip-build)
            SKIP_BUILD=true
            shift
            ;;
        -f|--skip-fs)
            SKIP_FS=true
            shift
            ;;
        -m|--monitor)
            MONITOR=true
            shift
            ;;
        -y|--yes)
            FORCE=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            error "Unknown option: $1\nUse --help for usage."
            ;;
    esac
done

# Validate environment
case $ENV in
    debug|release|debugSSDP|releaseSSDP)
        ;;
    *)
        error "Invalid environment: $ENV\nValid options: debug, release, debugSSDP, releaseSSDP"
        ;;
esac

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║          ESPSomfy-RTS Flash Script                        ║${NC}"
echo -e "${GREEN}║          Target: XIAO ESP32-C6                            ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# Check if PlatformIO is installed
info "Checking PlatformIO installation..."
if ! command -v pio &> /dev/null; then
    error "PlatformIO not found. Install with: uv tool install platformio"
fi
success "PlatformIO found: $(pio --version)"

# Check for device
info "Detecting device..."

if [[ -n "$PORT" ]]; then
    if [[ ! -e "$PORT" ]]; then
        error "Specified port not found: $PORT"
    fi
    info "Using specified port: $PORT"
else
    # Auto-detect on macOS/Linux
    if [[ "$OSTYPE" == "darwin"* ]]; then
        PORTS=($(ls /dev/cu.usbmodem* 2>/dev/null || true))
    else
        PORTS=($(ls /dev/ttyACM* /dev/ttyUSB* 2>/dev/null || true))
    fi
    
    if [[ ${#PORTS[@]} -eq 0 ]]; then
        error "No device detected. Please connect your XIAO ESP32-C6 and try again."
    elif [[ ${#PORTS[@]} -gt 1 ]]; then
        warn "Multiple devices detected:"
        for i in "${!PORTS[@]}"; do
            echo "  [$i] ${PORTS[$i]}"
        done
        echo ""
        read -p "Select device [0-$((${#PORTS[@]}-1))]: " selection
        if [[ ! "$selection" =~ ^[0-9]+$ ]] || [[ "$selection" -ge ${#PORTS[@]} ]]; then
            error "Invalid selection"
        fi
        PORT="${PORTS[$selection]}"
    else
        PORT="${PORTS[0]}"
    fi
    success "Device detected: $PORT"
fi

CHIP_TYPE="pending"

# Confirmation prompt
if [[ "$FORCE" == false ]]; then
    echo ""
    echo -e "${YELLOW}Ready to flash:${NC}"
    echo "  Port:        $PORT"
    echo "  Chip:        ${CHIP_TYPE:-unknown}"
    echo "  Environment: $ENV"
    echo ""
    read -p "Proceed with flashing? [Y/n]: " confirm
    if [[ "$confirm" =~ ^[Nn]$ ]]; then
        error "Aborted by user"
    fi
fi

# Build firmware
if [[ "$SKIP_BUILD" == false ]]; then
    echo ""
    info "Building firmware (environment: $ENV)..."
    echo "─────────────────────────────────────────────────────────────"
    
    if pio run -e "$ENV"; then
        success "Build completed successfully"
    else
        error "Build failed"
    fi
else
    warn "Skipping build (using existing firmware)"
fi

# Upload firmware
echo ""
info "Uploading firmware to $PORT..."
echo "─────────────────────────────────────────────────────────────"

UPLOAD_LOG=$(mktemp)
if pio run -e "$ENV" -t upload --upload-port "$PORT" 2>&1 | tee "$UPLOAD_LOG"; then
    if grep -q "Chip is ESP32-C6" "$UPLOAD_LOG"; then
        CHIP_TYPE="ESP32-C6"
        MAC=$(grep -oE "MAC: [0-9a-f:]+" "$UPLOAD_LOG" | head -1 || true)
        success "Firmware uploaded successfully"
        success "Verified chip: $CHIP_TYPE ${MAC:+($MAC)}"
    elif grep -q "Chip is ESP32-C3" "$UPLOAD_LOG"; then
        rm -f "$UPLOAD_LOG"
        error "Wrong chip: ESP32-C3 detected. This firmware is for ESP32-C6 only."
    elif grep -q "Chip is ESP32" "$UPLOAD_LOG"; then
        rm -f "$UPLOAD_LOG"
        error "Wrong chip detected. This firmware is for ESP32-C6 only."
    else
        success "Firmware uploaded successfully"
    fi
else
    rm -f "$UPLOAD_LOG"
    error "Firmware upload failed"
fi
rm -f "$UPLOAD_LOG"

# Upload filesystem
if [[ "$SKIP_FS" == false ]]; then
    echo ""
    info "Uploading filesystem (LittleFS)..."
    echo "─────────────────────────────────────────────────────────────"
    
    if pio run -e "$ENV" -t uploadfs --upload-port "$PORT"; then
        success "Filesystem uploaded successfully"
    else
        error "Filesystem upload failed"
    fi
else
    warn "Skipping filesystem upload"
fi

# Summary
echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  Flash completed successfully!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo "  Environment:  $ENV"
echo "  Port:         $PORT"
echo "  Firmware:     $(ls -lh .pio/build/$ENV/firmware.bin 2>/dev/null | awk '{print $5}' || echo 'N/A')"
echo ""
echo "  Next steps:"
echo "    1. Device will create WiFi AP 'ESPSomfy-RTS' on first boot"
echo "    2. Connect to AP and configure at http://192.168.4.1"
echo ""

# Monitor if requested
if [[ "$MONITOR" == true ]]; then
    info "Opening serial monitor (Ctrl+C to exit)..."
    echo "─────────────────────────────────────────────────────────────"
    pio device monitor --port "$PORT" --baud 115200
fi
