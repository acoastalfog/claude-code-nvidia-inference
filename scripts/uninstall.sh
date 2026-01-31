#!/bin/bash
# uninstall.sh - Uninstall Claude Code with NVIDIA Hosted Endpoint setup
#
# This script reverses the changes made by setup_env.sh.
# It stops the proxy, removes configurations, and optionally uninstalls packages.
#
# Usage:
#   bash scripts/uninstall.sh              # Basic uninstall (keep packages)
#   bash scripts/uninstall.sh --full       # Full uninstall (remove packages)
#   bash scripts/uninstall.sh --keep-key   # Keep NVIDIA_API_KEY in profile
#
# What this script does:
#   1. Stops the LiteLLM proxy server if running
#   2. Removes Claude Code configuration (~/.claude/settings.json modifications)
#   3. Removes API key from shell profile (optional)
#   4. Uninstalls LiteLLM (optional)
#   5. Uninstalls Claude Code CLI (optional with --full)
#   6. Uninstalls uv (optional with --full)
#   7. Removes log files and backups

# ============================================================================
# Parse Arguments
# ============================================================================
FULL_UNINSTALL=false
KEEP_API_KEY=false
for arg in "$@"; do
    case $arg in
        --full) FULL_UNINSTALL=true ;;
        --keep-key) KEEP_API_KEY=true ;;
        --help)
            echo "Usage: bash scripts/uninstall.sh [options]"
            echo ""
            echo "Options:"
            echo "  --full       Full uninstall (remove all packages)"
            echo "  --keep-key   Keep NVIDIA_API_KEY in shell profile"
            echo "  --help       Show this help message"
            echo ""
            echo "By default, this script removes configurations and stops the proxy,"
            echo "but keeps installed packages (Claude CLI, LiteLLM, uv)."
            exit 0
            ;;
    esac
done

# ============================================================================
# Helper Functions
# ============================================================================

# Print status line
status() {
    printf "   ✓ %s\n" "$1"
}

# Print warning
warn() {
    printf "   ⚠️  %s\n" "$1"
}

# Print error
error() {
    printf "   ❌ %s\n" "$1"
}

# ============================================================================
# Header
# ============================================================================
echo ""
echo "╔════════════════════════════════════════════════════════════════════╗"
echo "║       Claude Code + NVIDIA Inference - Uninstall Script           ║"
echo "╚════════════════════════════════════════════════════════════════════╝"
echo ""

if [ "$FULL_UNINSTALL" = true ]; then
    echo "   Mode: FULL uninstall (removing packages)"
else
    echo "   Mode: Basic uninstall (keeping packages)"
fi
echo ""

# ============================================================================
# Stop LiteLLM Proxy
# ============================================================================
echo "🛑 Stopping LiteLLM Proxy"
echo "   ─────────────────────────────────────────────────────────────────"

if lsof -i :4000 &> /dev/null; then
    if lsof -ti :4000 | xargs kill 2>/dev/null; then
        status "Stopped proxy (graceful)"
        sleep 2
        # Force kill if still running
        if lsof -i :4000 &> /dev/null; then
            lsof -ti :4000 | xargs kill -9 2>/dev/null
            status "Stopped proxy (forced)"
        fi
    else
        warn "Could not stop proxy on port 4000"
    fi
else
    status "Proxy not running"
fi

# Remove proxy log files
if [ -f /tmp/litellm_proxy.log ]; then
    rm -f /tmp/litellm_proxy.log /tmp/litellm_proxy.log.bak
    status "Removed proxy logs"
fi

# Remove setup log
if [ -f /tmp/claude_nvidia_setup.log ]; then
    rm -f /tmp/claude_nvidia_setup.log
    status "Removed setup logs"
fi

# ============================================================================
# Restore Claude Code Configuration
# ============================================================================
echo ""
echo "⚙️  Restoring Claude Code Configuration"
echo "   ─────────────────────────────────────────────────────────────────"

CLAUDE_SETTINGS="$HOME/.claude/settings.json"

if [ -f "$CLAUDE_SETTINGS" ]; then
    # Remove proxy configuration using Python
    python3 << 'EOF'
import json
import sys
import os

settings_file = os.path.expanduser("~/.claude/settings.json")

try:
    with open(settings_file, 'r') as f:
        settings = json.load(f)
except (json.JSONDecodeError, FileNotFoundError):
    sys.exit(1)

# Remove proxy settings from env
modified = False
if 'env' in settings:
    if 'ANTHROPIC_API_KEY' in settings['env']:
        del settings['env']['ANTHROPIC_API_KEY']
        modified = True
    if 'ANTHROPIC_BASE_URL' in settings['env']:
        del settings['env']['ANTHROPIC_BASE_URL']
        modified = True
    
    # Remove env section if empty
    if not settings['env']:
        del settings['env']

# Write back
if modified:
    with open(settings_file, 'w') as f:
        json.dump(settings, f, indent=2)
    sys.exit(0)
else:
    sys.exit(2)
EOF
    
    exit_code=$?
    case $exit_code in
        0)
            status "Removed proxy config from $CLAUDE_SETTINGS"
            ;;
        2)
            status "No proxy config found in $CLAUDE_SETTINGS"
            ;;
        1)
            warn "Could not read $CLAUDE_SETTINGS"
            ;;
    esac
    
    # Restore backup if it exists
    if [ -f "$CLAUDE_SETTINGS.bak" ]; then
        status "Backup available at $CLAUDE_SETTINGS.bak"
    fi
else
    status "No Claude settings file found"
fi

# Note: We don't remove ~/.claude.json (hasCompletedOnboarding) because
# the user may want to keep that flag set

# ============================================================================
# Remove API Key from Shell Profile
# ============================================================================
if [ "$KEEP_API_KEY" = false ]; then
    echo ""
    echo "🔑 Removing API Key from Shell Profile"
    echo "   ─────────────────────────────────────────────────────────────────"
    
    # Determine which profile file to use
    if [ -f "$HOME/.bashrc" ]; then
        PROFILE_FILE="$HOME/.bashrc"
    elif [ -f "$HOME/.bash_profile" ]; then
        PROFILE_FILE="$HOME/.bash_profile"
    elif [ -f "$HOME/.zshrc" ]; then
        PROFILE_FILE="$HOME/.zshrc"
    else
        PROFILE_FILE=""
    fi
    
    if [ -n "$PROFILE_FILE" ]; then
        # Remove the API key line and the comment above it
        if grep -q "export NVIDIA_API_KEY=" "$PROFILE_FILE"; then
            # Create backup
            cp "$PROFILE_FILE" "${PROFILE_FILE}.bak"
            
            # Remove lines related to NVIDIA API key
            # This removes both the comment and the export line
            sed -i.tmp '/# NVIDIA API Key for Claude Code/d; /export NVIDIA_API_KEY=/d' "$PROFILE_FILE" 2>/dev/null || \
            sed -i '' '/# NVIDIA API Key for Claude Code/d; /export NVIDIA_API_KEY=/d' "$PROFILE_FILE" 2>/dev/null
            rm -f "${PROFILE_FILE}.tmp"
            
            status "Removed NVIDIA_API_KEY from $PROFILE_FILE"
            status "Backup saved as ${PROFILE_FILE}.bak"
        else
            status "No NVIDIA_API_KEY found in $PROFILE_FILE"
        fi
        
        # Unset from current session
        unset NVIDIA_API_KEY
        status "Unset NVIDIA_API_KEY from current session"
    else
        warn "Could not determine shell profile file"
    fi
else
    echo ""
    echo "🔑 API Key"
    echo "   ─────────────────────────────────────────────────────────────────"
    status "Keeping NVIDIA_API_KEY in shell profile (--keep-key)"
fi

# ============================================================================
# Uninstall Packages (optional)
# ============================================================================
if [ "$FULL_UNINSTALL" = true ]; then
    echo ""
    echo "📦 Uninstalling Packages"
    echo "   ─────────────────────────────────────────────────────────────────"
    
    # Uninstall LiteLLM
    if command -v pip &> /dev/null; then
        if pip show litellm &> /dev/null; then
            pip uninstall -y litellm &> /dev/null
            status "Uninstalled LiteLLM"
        else
            status "LiteLLM not installed via pip"
        fi
    fi
    
    if command -v uv &> /dev/null; then
        if uv pip list 2>/dev/null | grep -q litellm; then
            uv pip uninstall -y litellm &> /dev/null
            status "Uninstalled LiteLLM (via uv)"
        fi
    fi
    
    # Uninstall Claude Code CLI
    if command -v claude &> /dev/null; then
        echo ""
        echo "   Claude Code CLI detected. To uninstall:"
        echo "   - Run: rm $(which claude)"
        echo "   - Or remove: $HOME/.local/bin/claude"
        warn "Manual removal required for Claude CLI"
    fi
    
    # Uninstall uv
    if command -v uv &> /dev/null; then
        echo ""
        echo "   uv package manager detected. To uninstall:"
        echo "   - Run: rm $(which uv)"
        echo "   - Remove: $HOME/.cargo/bin/uv or $HOME/.local/bin/uv"
        warn "Manual removal required for uv"
    fi
    
    # Remove virtual environment if it exists
    if [ -d "venv" ]; then
        echo ""
        read -p "   Remove virtual environment (venv/)? [y/N]: " REMOVE_VENV
        if [[ "$REMOVE_VENV" =~ ^[Yy]$ ]]; then
            rm -rf venv
            status "Removed virtual environment"
        else
            status "Kept virtual environment"
        fi
    fi
else
    echo ""
    echo "📦 Packages"
    echo "   ─────────────────────────────────────────────────────────────────"
    status "Packages kept (use --full to remove)"
fi

# ============================================================================
# Summary
# ============================================================================
echo ""
echo "╔════════════════════════════════════════════════════════════════════╗"
echo "║                     ✓ Uninstall Complete!                          ║"
echo "╚════════════════════════════════════════════════════════════════════╝"
echo ""
echo "   What was removed:"
echo "   ✓ LiteLLM proxy (stopped)"
echo "   ✓ Claude Code proxy configuration"

if [ "$KEEP_API_KEY" = false ]; then
    echo "   ✓ NVIDIA API key from shell profile"
else
    echo "   ○ NVIDIA API key (kept in shell profile)"
fi

if [ "$FULL_UNINSTALL" = true ]; then
    echo "   ✓ LiteLLM package"
    echo "   ○ Claude CLI and uv (manual removal required)"
else
    echo "   ○ Packages (kept, use --full to remove)"
fi

echo ""
echo "   What was kept:"
echo "   • ~/.claude.json (onboarding flag)"

if [ -f "$CLAUDE_SETTINGS.bak" ]; then
    echo "   • $CLAUDE_SETTINGS.bak (backup)"
fi

if [ -n "$PROFILE_FILE" ] && [ -f "${PROFILE_FILE}.bak" ]; then
    echo "   • ${PROFILE_FILE}.bak (backup)"
fi

echo ""
echo "─────────────────────────────────────────────────────────────────────"
echo "   To restore your original Claude configuration:"
echo "   1. Check ~/.claude/settings.json.bak if you need to restore settings"
echo "   2. Run: claude /logout (if you had cloud auth configured)"
echo ""
echo "   To completely remove Claude CLI:"
echo "   - rm \$(which claude)"
echo "   - rm -rf ~/.claude"
echo "─────────────────────────────────────────────────────────────────────"
echo ""
