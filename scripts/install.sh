#!/usr/bin/env bash
#
# Hermes Hot-Reload Patch Installer
#
# Usage:
#   ./install.sh [hermes_home]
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

# Script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$(dirname "$SCRIPT_DIR")/src"

echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║       Hermes Hot-Reload Patch Installer v1.0.0          ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
echo ""

# Check if Hermes exists
if [ ! -d "$AGENT_DIR" ]; then
    echo -e "${RED}❌ Error: Hermes agent directory not found at $AGENT_DIR${NC}"
    echo "   Please provide the correct path: ./install.sh /path/to/.hermes"
    exit 1
fi

if [ ! -f "$RUN_PY" ]; then
    echo -e "${RED}❌ Error: gateway/run.py not found at $RUN_PY${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Found Hermes at: $HERMES_HOME${NC}"

# Create backup directory
mkdir -p "$BACKUP_DIR"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Backup original files
echo ""
echo "📦 Creating backups..."

if [ -f "$RUN_PY" ]; then
    cp "$RUN_PY" "$BACKUP_DIR/run.py.backup.$TIMESTAMP"
    echo -e "${GREEN}   ✓ Backed up gateway/run.py${NC}"
fi

if [ -f "$PATCH_MODULE" ]; then
    cp "$PATCH_MODULE" "$BACKUP_DIR/hot_reload_patch.py.backup.$TIMESTAMP"
    echo -e "${GREEN}   ✓ Backed up hot_reload_patch.py${NC}"
fi

# Copy hot_reload_patch.py
echo ""
echo "📥 Installing hot_reload_patch.py..."
cp "$SRC_DIR/hot_reload_patch.py" "$PATCH_MODULE"
echo -e "${GREEN}   ✓ Installed to $PATCH_MODULE${NC}"

# Check if patch is already applied
echo ""
echo "🔍 Checking if patch is already applied..."

if grep -q "from hot_reload_patch import" "$RUN_PY" 2>/dev/null; then
    echo -e "${YELLOW}   ⚠️  Patch already applied, skipping gateway/run.py modification${NC}"
else
    echo "📝 Patching gateway/run.py..."
    
    # Find the line to insert after
    # We need to add the import after "from hermes_constants import get_hermes_home"
    INSERT_LINE=$(grep -n "from hermes_constants import get_hermes_home" "$RUN_PY" | head -1 | cut -d: -f1)
    
    if [ -z "$INSERT_LINE" ]; then
        echo -e "${RED}   ❌ Could not find insertion point in run.py${NC}"
        echo "   Please manually add the following lines after 'from hermes_constants import get_hermes_home':"
        echo ""
        echo "   try:"
        echo "       from hot_reload_patch import check_config_changed, invalidate_agent_cache"
        echo "   except ImportError:"
        echo "       check_config_changed = None"
        echo "       invalidate_agent_cache = None"
        exit 1
    fi
    
    # Create temporary file with patch
    TEMP_FILE=$(mktemp)
    
    # Add import after the found line
    head -n "$INSERT_LINE" "$RUN_PY" > "$TEMP_FILE"
    cat >> "$TEMP_FILE" << 'PATCH_IMPORT'

# Hot-reload patch: detect config changes and invalidate agent cache
try:
    from hot_reload_patch import check_config_changed, invalidate_agent_cache
except ImportError:
    check_config_changed = None
    invalidate_agent_cache = None
PATCH_IMPORT
    tail -n +"$((INSERT_LINE + 1))" "$RUN_PY" >> "$TEMP_FILE"
    
    # Replace original file
    mv "$TEMP_FILE" "$RUN_PY"
    echo -e "${GREEN}   ✓ Added import statement${NC}"
    
    # Now add the check in _resolve_session_agent_runtime
    # Find the method and add the check at the beginning
    if grep -q "_resolve_session_agent_runtime" "$RUN_PY"; then
        # Use Python to do the precise insertion
        python3 << 'PATCH_INSERT'
import re

run_py_path = """RUN_PY_PATH"""

with open(run_py_path, 'r') as f:
    content = f.read()

# Find _resolve_session_agent_runtime method
# Add the hot-reload check at the beginning of the method
pattern = r'(def _resolve_session_agent_runtime\(self[^)]*\):[^\n]*\n)'
replacement = r'''\1
        # Hot-reload: check if config changed and invalidate cache if needed
        if check_config_changed is not None:
            try:
                if check_config_changed(_hermes_home):
                    invalidate_agent_cache(self)
            except Exception as e:
                logger.debug("Hot-reload check failed: %s", e)
'''

new_content, count = re.subn(pattern, replacement, content, count=1)

if count > 0:
    with open(run_py_path, 'w') as f:
        f.write(new_content)
    print("   ✓ Added hot-reload check to _resolve_session_agent_runtime")
else:
    print("   ⚠️  Could not find _resolve_session_agent_runtime method")
    print("   Please manually add the hot-reload check (see README.md)")
PATCH_INSERT
    else
        echo -e "${YELLOW}   ⚠️  Could not find _resolve_session_agent_runtime method${NC}"
        echo "   Please manually add the hot-reload check (see README.md)"
    fi
fi

# Verify installation
echo ""
echo "🔍 Verifying installation..."

ERRORS=0

if [ -f "$PATCH_MODULE" ]; then
    echo -e "${GREEN}   ✓ hot_reload_patch.py exists${NC}"
else
    echo -e "${RED}   ❌ hot_reload_patch.py not found${NC}"
    ERRORS=$((ERRORS + 1))
fi

if grep -q "from hot_reload_patch import" "$RUN_PY" 2>/dev/null; then
    echo -e "${GREEN}   ✓ Patch applied to gateway/run.py${NC}"
else
    echo -e "${RED}   ❌ Patch not applied to gateway/run.py${NC}"
    ERRORS=$((ERRORS + 1))
fi

echo ""
if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${GREEN}║            ✅ Installation successful!                   ║${NC}"
    echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "To apply changes, restart your gateway:"
    echo "  systemctl --user restart hermes-gateway-<agent>"
    echo ""
    echo "Backups saved to: $BACKUP_DIR"
    echo ""
    echo "To uninstall, run: ./uninstall.sh $HERMES_HOME"
else
    echo -e "${RED}╔═══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${RED}║            ❌ Installation completed with errors         ║${NC}"
    echo -e "${RED}╚═══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo "Please check the errors above and see README.md for manual installation."
fi
