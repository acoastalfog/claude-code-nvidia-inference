#!/bin/bash
# setup_env.sh - Environment setup for Claude Code with NVIDIA Hosted Endpoint
#
# This script sets up Claude Code to use NVIDIA's hosted Claude API via LiteLLM proxy.
# It handles everything: API key setup, LiteLLM installation, and proxy startup.
#
# Usage:
#   source scripts/setup_env.sh           # Basic setup + start proxy
#   source scripts/setup_env.sh --venv    # Create/activate virtual environment first
#   source scripts/setup_env.sh --restart # Force restart proxy (e.g., after changing API key)
#   source scripts/setup_env.sh --verbose # Show detailed install output
#
# What this script does:
#   1. Installs uv (fast Python package manager) if not present
#   2. Installs Claude Code CLI (via native installer) if not present
#   3. Prompts for your NVIDIA API key and saves it to ~/.bashrc
#   4. Installs LiteLLM proxy using uv
#   5. Starts the LiteLLM proxy server in the background
#   6. Configures Claude Code via ~/.claude/settings.json (proper method)
#   7. Skips Claude onboarding via ~/.claude.json
#
# Prerequisites:
#   - NVIDIA API key from https://inference.nvidia.com/key-management
#   - Basic system tools: curl, lsof, python3 (usually pre-installed)
#
# Environment variables (set before running for non-interactive mode):
#   NVIDIA_API_KEY - Your NVIDIA Inference API key

set -e

# ============================================================================
# Check: Must be sourced, not executed
# ============================================================================
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo ""
    echo "❌ ERROR: This script must be SOURCED, not executed directly."
    echo ""
    echo "   Wrong:   ./scripts/setup_env.sh"
    echo "   Wrong:   bash scripts/setup_env.sh"
    echo "   Correct: source scripts/setup_env.sh"
    echo ""
    echo "   Sourcing exports environment variables to your current shell."
    exit 1
fi

# Parse arguments
FORCE_RESTART=false
USE_VENV=false
VERBOSE=false
for arg in "$@"; do
    case $arg in
        --restart) FORCE_RESTART=true ;;
        --venv) USE_VENV=true ;;
        --verbose) VERBOSE=true ;;
    esac
done

# Log file for install output
INSTALL_LOG="/tmp/claude_nvidia_setup.log"
echo "" > "$INSTALL_LOG"

# ============================================================================
# Helper Functions
# ============================================================================

# Spinner animation
spin() {
    local pid=$1
    local msg=$2
    local spinchars='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    local i=0
    
    # Hide cursor
    tput civis 2>/dev/null || true
    
    while kill -0 "$pid" 2>/dev/null; do
        printf "\r   %s %s" "${spinchars:i++%${#spinchars}:1}" "$msg"
        sleep 0.1
    done
    
    # Show cursor
    tput cnorm 2>/dev/null || true
    
    # Wait for process and get exit code
    wait "$pid"
    return $?
}

# Run command with spinner (suppresses output unless verbose)
run_with_spinner() {
    local msg=$1
    shift
    
    if [ "$VERBOSE" = true ]; then
        echo "   $msg"
        "$@"
        return $?
    fi
    
    # Run in background, capture output to log
    "$@" >> "$INSTALL_LOG" 2>&1 &
    local pid=$!
    
    if spin "$pid" "$msg"; then
        printf "\r   ✓ %-60s\n" "$msg"
        return 0
    else
        printf "\r   ❌ %-60s\n" "$msg"
        echo "      See log: $INSTALL_LOG"
        return 1
    fi
}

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
echo "║       Claude Code + NVIDIA Inference - Environment Setup          ║"
echo "╚════════════════════════════════════════════════════════════════════╝"
echo ""

# ============================================================================
# Check System Dependencies
# ============================================================================
echo "📦 System Dependencies"
echo "   ─────────────────────────────────────────────────────────────────"

# Check basic commands
MISSING_CMDS=""
for cmd in curl lsof python3; do
    if ! command -v $cmd &> /dev/null; then
        MISSING_CMDS="$MISSING_CMDS $cmd"
    fi
done

if [ -n "$MISSING_CMDS" ]; then
    error "Missing required commands:$MISSING_CMDS"
    echo "      Install with: sudo apt install$MISSING_CMDS"
    return 1 2>/dev/null || exit 1
fi
status "curl, lsof, python3"

# ============================================================================
# Install uv (Python package manager)
# ============================================================================
if ! command -v uv &> /dev/null; then
    run_with_spinner "Installing uv (Python package manager)..." \
        bash -c 'curl -LsSf https://astral.sh/uv/install.sh | sh'
    
    # Add to PATH for current session
    export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
fi

if command -v uv &> /dev/null; then
    PKG_MANAGER="uv"
    PKG_INSTALL="uv pip install"
    status "uv $(uv --version 2>/dev/null | head -1 || echo '')"
elif command -v pip &> /dev/null; then
    PKG_MANAGER="pip"
    PKG_INSTALL="pip install"
    warn "uv not available, using pip"
else
    error "Neither 'uv' nor 'pip' available"
    return 1 2>/dev/null || exit 1
fi

# ============================================================================
# Claude Code CLI Setup (Native Installer)
# ============================================================================
echo ""
echo "🤖 Claude Code CLI"
echo "   ─────────────────────────────────────────────────────────────────"

# Add common installation paths
export PATH="$HOME/.local/bin:$PATH"

if command -v claude &> /dev/null; then
    CLAUDE_VERSION=$(claude --version 2>/dev/null || echo "unknown")
    status "Claude CLI $CLAUDE_VERSION"
else
    # Use native installer (npm installation is deprecated)
    run_with_spinner "Installing Claude Code CLI (native installer)..." \
        bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
    
    # Update PATH to include installation location
    export PATH="$HOME/.local/bin:$PATH"
    
    # Verify installation
    if command -v claude &> /dev/null; then
        status "Claude CLI installed"
    else
        warn "Installation completed but 'claude' not in PATH"
        echo "      Try: export PATH=\"\$HOME/.local/bin:\$PATH\""
        echo "      Or run: claude install"
    fi
fi

# Optional: Create virtual environment
if [ "$USE_VENV" = true ]; then
    echo ""
    echo "📦 Virtual Environment"
    echo "   ─────────────────────────────────────────────────────────────────"
    if [ ! -d "venv" ]; then
        run_with_spinner "Creating virtual environment..." \
            python3 -m venv venv
    fi
    # shellcheck disable=SC1091
    source venv/bin/activate
    status "Activated: $(which python)"
fi

# ============================================================================
# NVIDIA API Key Setup
# ============================================================================
echo ""
echo "🔑 NVIDIA API Key"
echo "   ─────────────────────────────────────────────────────────────────"

# Determine which profile file to use
if [ -f "$HOME/.bashrc" ]; then
    PROFILE_FILE="$HOME/.bashrc"
elif [ -f "$HOME/.bash_profile" ]; then
    PROFILE_FILE="$HOME/.bash_profile"
elif [ -f "$HOME/.zshrc" ]; then
    PROFILE_FILE="$HOME/.zshrc"
else
    PROFILE_FILE="$HOME/.bashrc"
fi

KEY_ALREADY_SAVED=false
if [ -z "$NVIDIA_API_KEY" ]; then
    # Check if key exists in profile but not exported to current session
    if grep -q "export NVIDIA_API_KEY=" "$PROFILE_FILE" 2>/dev/null; then
        # shellcheck disable=SC1090
        source "$PROFILE_FILE"
        KEY_ALREADY_SAVED=true
    fi
fi

if [ -z "$NVIDIA_API_KEY" ]; then
    if [ -t 0 ]; then  # Interactive terminal
        echo "   Get your key: https://inference.nvidia.com/key-management"
        echo "   Key format: sk-xxxxxxxxxxxxxxxxxxxxxxxx"
        echo ""
        read -sp "   Enter your NVIDIA API key: " NVIDIA_API_KEY
        echo ""
        
        if [ -n "$NVIDIA_API_KEY" ]; then
            # Save to profile file
            echo "" >> "$PROFILE_FILE"
            echo "# NVIDIA API Key for Claude Code (added by setup_env.sh)" >> "$PROFILE_FILE"
            echo "export NVIDIA_API_KEY='$NVIDIA_API_KEY'" >> "$PROFILE_FILE"
            status "Saved to $PROFILE_FILE"
        fi
    else
        error "NVIDIA_API_KEY not set (non-interactive mode)"
        echo "      Set it with: export NVIDIA_API_KEY='your-key'"
        return 1 2>/dev/null || exit 1
    fi
else
    if [ "$KEY_ALREADY_SAVED" = true ]; then
        status "Loaded from $PROFILE_FILE"
    else
        status "Using existing environment variable"
    fi
fi
export NVIDIA_API_KEY

# Validate key format
if [[ "$NVIDIA_API_KEY" =~ ^sk-[a-zA-Z0-9]+ ]]; then
    status "Key configured (${NVIDIA_API_KEY:0:7}...)"
else
    warn "Key format looks unusual (expected sk-...)"
fi

# ============================================================================
# LiteLLM Proxy Setup
# ============================================================================
echo ""
echo "🔄 LiteLLM Proxy"
echo "   ─────────────────────────────────────────────────────────────────"

# Check if LiteLLM is installed and working
LITELLM_NEEDS_INSTALL=false
if ! command -v litellm &> /dev/null; then
    if [ -f "venv/bin/litellm" ] && [ "$USE_VENV" = false ]; then
        warn "LiteLLM found in venv/ but venv not activated"
        echo "      Re-run with: source scripts/setup_env.sh --venv"
        return 1 2>/dev/null || exit 1
    fi
    LITELLM_NEEDS_INSTALL=true
else
    # LiteLLM exists, but check if proxy dependencies are installed
    if ! python3 -c "import backoff" 2>/dev/null; then
        warn "LiteLLM installed but missing proxy dependencies"
        LITELLM_NEEDS_INSTALL=true
    fi
fi

if [ "$LITELLM_NEEDS_INSTALL" = true ]; then
    # Use requirements.txt if available (more reliable than extras)
    if [ -f "requirements.txt" ]; then
        run_with_spinner "Installing LiteLLM from requirements.txt..." \
            $PKG_INSTALL -r requirements.txt
    else
        # Fallback: install litellm[proxy] directly
        run_with_spinner "Installing LiteLLM..." \
            $PKG_INSTALL 'litellm[proxy]'
    fi
    status "LiteLLM installed"
else
    status "LiteLLM ready"
fi

# Check if config file exists
if [ ! -f "litellm_config.yaml" ]; then
    error "litellm_config.yaml not found"
    echo "      Make sure you're in the project directory"
    return 1 2>/dev/null || exit 1
fi

# ============================================================================
# Start LiteLLM Proxy Server
# ============================================================================
echo ""
echo "🚀 Starting Proxy"
echo "   ─────────────────────────────────────────────────────────────────"

# Function to start proxy with spinner
start_proxy_with_spinner() {
    # Backup old log
    [ -f /tmp/litellm_proxy.log ] && mv /tmp/litellm_proxy.log /tmp/litellm_proxy.log.bak 2>/dev/null || true
    
    # Start LiteLLM in background
    nohup litellm --config litellm_config.yaml --port 4000 > /tmp/litellm_proxy.log 2>&1 &
    local PROXY_PID=$!
    
    # Spinner while waiting for health
    local spinchars='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    local i=0
    local msg="Starting proxy on port 4000..."
    
    tput civis 2>/dev/null || true
    
    for _ in {1..30}; do
        if curl -s http://localhost:4000/health &> /dev/null; then
            tput cnorm 2>/dev/null || true
            printf "\r   ✓ %-60s\n" "Proxy running (PID: $PROXY_PID)"
            return 0
        fi
        
        if ! kill -0 $PROXY_PID 2>/dev/null; then
            tput cnorm 2>/dev/null || true
            printf "\r   ❌ %-60s\n" "Proxy failed to start"
            echo "      Check logs: cat /tmp/litellm_proxy.log"
            return 1
        fi
        
        printf "\r   %s %s" "${spinchars:i++%${#spinchars}:1}" "$msg"
        sleep 1
    done
    
    tput cnorm 2>/dev/null || true
    printf "\r   ❌ %-60s\n" "Proxy timeout after 30 seconds"
    return 1
}

# Check if proxy is already running
if lsof -i :4000 &> /dev/null; then
    if curl -s http://localhost:4000/health &> /dev/null; then
        if [ "$FORCE_RESTART" = true ]; then
            printf "   %s %s" "⠋" "Restarting proxy..."
            lsof -ti :4000 | xargs kill 2>/dev/null || true
            sleep 2
            [ "$(lsof -i :4000 2>/dev/null)" ] && lsof -ti :4000 | xargs kill -9 2>/dev/null || true
            sleep 1
            printf "\r   ✓ %-60s\n" "Stopped old proxy"
            start_proxy_with_spinner || { return 1 2>/dev/null || exit 1; }
        else
            status "Proxy already running on port 4000"
        fi
    else
        error "Port 4000 in use by another process"
        echo "      Kill it: lsof -ti :4000 | xargs kill -9"
        return 1 2>/dev/null || exit 1
    fi
else
    start_proxy_with_spinner || { return 1 2>/dev/null || exit 1; }
fi

# ============================================================================
# Configure Claude Code (via settings.json)
# ============================================================================
echo ""
echo "⚙️  Claude Code Config"
echo "   ─────────────────────────────────────────────────────────────────"

# Create Claude config directory
mkdir -p "$HOME/.claude"

# Create/update ~/.claude/settings.json with proxy configuration
CLAUDE_SETTINGS="$HOME/.claude/settings.json"
if [ -f "$CLAUDE_SETTINGS" ]; then
    # Backup existing settings
    cp "$CLAUDE_SETTINGS" "$CLAUDE_SETTINGS.bak"
    
    # Check if we need to update (using python for JSON handling)
    python3 << EOF
import json
import sys

settings_file = "$CLAUDE_SETTINGS"
try:
    with open(settings_file, 'r') as f:
        settings = json.load(f)
except (json.JSONDecodeError, FileNotFoundError):
    settings = {}

# Ensure env section exists
if 'env' not in settings:
    settings['env'] = {}

# Update proxy settings
settings['env']['ANTHROPIC_API_KEY'] = 'sk-litellm-local-dev'
settings['env']['ANTHROPIC_BASE_URL'] = 'http://localhost:4000'

with open(settings_file, 'w') as f:
    json.dump(settings, f, indent=2)
EOF
    status "Updated $CLAUDE_SETTINGS"
else
    # Create new settings.json
    cat > "$CLAUDE_SETTINGS" << 'EOF'
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000"
  }
}
EOF
    status "Created $CLAUDE_SETTINGS"
fi

# Create ~/.claude.json to skip onboarding (if not exists)
CLAUDE_JSON="$HOME/.claude.json"
if [ ! -f "$CLAUDE_JSON" ]; then
    echo '{"hasCompletedOnboarding": true}' > "$CLAUDE_JSON"
    status "Created $CLAUDE_JSON (skip onboarding)"
else
    # Check if hasCompletedOnboarding is set
    if ! grep -q '"hasCompletedOnboarding"' "$CLAUDE_JSON" 2>/dev/null; then
        # Add hasCompletedOnboarding to existing file
        python3 << EOF
import json
config_file = "$CLAUDE_JSON"
try:
    with open(config_file, 'r') as f:
        config = json.load(f)
except (json.JSONDecodeError, FileNotFoundError):
    config = {}
config['hasCompletedOnboarding'] = True
with open(config_file, 'w') as f:
    json.dump(config, f, indent=2)
EOF
        status "Updated $CLAUDE_JSON (skip onboarding)"
    else
        status "Onboarding already configured"
    fi
fi

# ============================================================================
# Summary
# ============================================================================
echo ""
echo "╔════════════════════════════════════════════════════════════════════╗"
echo "║                        ✓ Setup Complete!                           ║"
echo "╚════════════════════════════════════════════════════════════════════╝"
echo ""
echo "   🟢 Proxy: http://localhost:4000"
echo "   🔧 Config: ~/.claude/settings.json"
echo ""
echo "   Run Claude Code:"
echo ""
echo "      claude"
echo ""
echo "─────────────────────────────────────────────────────────────────────"
echo "   Proxy logs: /tmp/litellm_proxy.log"
echo "   Stop proxy: lsof -ti :4000 | xargs kill"
echo "   Restart:    source scripts/setup_env.sh --restart"
echo "─────────────────────────────────────────────────────────────────────"
echo ""
