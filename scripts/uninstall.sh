#!/usr/bin/env bash
#
# Hermes Hot-Reload Patch Uninstaller
#
# Usage:
#   ./uninstall.sh [hermes_home]
#
# Arguments:
#   hermes_home: Path to Hermes installation (default: ~/.hermes)
#
# Author: 天羽みく (Amaha Miku)
# License: MIT

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Default Hermes home
HERMES_HOME="${1:-$HOME/.hermes}"
AGENT_DIR="$HERMES_HOME/hermes-agent"
GATEWAY_DIR="$AGENT_DIR/gateway"
PATCH_MODULE="$AGENT_DIR/hot_reload_patch.py"
RUN_PY="$GATEWAY_DIR/run.py"
BACKUP_DIR="$HERMES_HOME/hot-reload-backups"

echo -e "${YELLOW}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${YELLOW}║       Hermes Hot-Reload Patch Uninstaller v1.0.0        ║${NC}"
echo -e "${YELLOW}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# Check if Hermes exists
if [ ! -d "$AGENT_DIR" ]; then
    echo -e "${RED}❌ Error: Hermes agent directory not found at $AGENT_DIR${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Found Hermes at: $HERMES_HOME${NC}"

# Remove hot_reload_patch.py
echo ""
echo "🗑️  Removing hot_reload_patch.py..."
if [ -f "$PATCH_MODULE" ]; then
    rm "$PATCH_MODULE"
    echo -e "${GREEN}   ✓ Removed $PATCH_MODULE${NC}"
else
    echo -e "${YELLOW}   ⚠️  hot_reload_patch.py not found${NC}"
fi

# Remove patch from gateway/run.py
echo ""
echo "📝 Removing patch from gateway/run.py..."

if grep -q "from hot_reload_patch import" "$RUN_PY" 2>/dev/null; then
    # Create temporary file without the patch
    TEMP_FILE=$(mktemp)
    
    # Remove the import block
    sed '/^# Hot-reload patch: detect config changes/,/^$/d' "$RUN_PY" > "$TEMP_FILE"
    
    # Remove the hot-reload check block
    sed -i '/# Hot-reload: check if config changed/,/logger.debug("Hot-reload check failed: %s", e)/d' "$TEMP_FILE"
    
    # Replace original file
    mv "$TEMP_FILE" "$RUN_PY"
    echo -e "${GREEN}   ✓ Removed patch from gateway/run.py${NC}"
else
    echo -e "${YELLOW}   ⚠️  Patch not found in gateway/run.py${NC}"
fi

# Ask about backups
echo ""
echo "📦 Backups are stored in: $BACKUP_DIR"
read -p "Do you want to remove backups? (y/N): " -n 1 -r
echo ""
if [[ $REPLY =~ ^[Yy]$ ]]; then
    rm -rf "$BACKUP_DIR"
    echo -e "${GREEN}   ✓ Removed backups${NC}"
else
    echo -e "${YELLOW}   ⚠️  Backups kept${NC}"
fi

# Verify uninstallation
echo ""
echo "🔍 Verifying uninstallation..."

ERRORS=0

if [ ! -f "$PATCH_MODULE" ]; then
    echo -e "${GREEN}   ✓ hot_reload_patch.py removed${NC}"
else
    echo -e "${RED}   ❌ hot_reload_patch.py still exists${NC}"
    ERRORS=$((ERRORS + 1))
fi

if ! grep -q "from hot_reload_patch import" "$RUN_PY" 2>/dev/null; then
    echo -e "${GREEN}   ✓ Patch removed from gateway/run.py${NC}"
else
    echo -e "${RED}   ❌ Patch still in gateway/run.py${NC}"
    ERRORS=$((ERRORS + 1))
fi

echo ""
if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║            ✅ Uninstallation successful!                 ║${NC}"
    echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "To apply changes, restart your gateway:"
    echo "  systemctl --user restart hermes-gateway-<agent>"
else
    echo -e "${RED}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║            ❌ Uninstallation completed with errors       ║${NC}"
    echo -e "${RED}╚═══════════════════════════════════════════════════════════╝${NC}"
fi
