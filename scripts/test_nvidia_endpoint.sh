#!/bin/bash
#
# Test Claude Code with NVIDIA's Hosted Endpoint via LiteLLM
#
# This script can be run entirely in Cursor's terminal to verify
# that Claude Code works through the NVIDIA inference API.
#
# Prerequisites:
#   - NVIDIA_INFERENCE_KEY set in ~/.zshrc
#   - litellm installed: pip install 'litellm[proxy]'
#   - claude CLI installed: curl -fsSL https://claude.ai/install.sh | bash
#
# Usage:
#   ./scripts/test_nvidia_endpoint.sh
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
CONFIG_FILE="$REPO_DIR/litellm_config.yaml"
PROXY_PORT=4000

echo "========================================"
echo "Claude Code + NVIDIA Endpoint Test"
echo "========================================"
echo ""

# Step 1: Check prerequisites
echo "[1/6] Checking prerequisites..."

if ! command -v litellm &> /dev/null; then
    echo "ERROR: litellm not found. Install with: pip install 'litellm[proxy]'"
    exit 1
fi

if ! command -v claude &> /dev/null; then
    echo "ERROR: claude CLI not found. Install with: curl -fsSL https://claude.ai/install.sh | bash"
    exit 1
fi

# Load environment
source ~/.zshrc 2>/dev/null || source ~/.bashrc 2>/dev/null || true

if [ -z "$NVIDIA_INFERENCE_KEY" ]; then
    echo "ERROR: NVIDIA_INFERENCE_KEY not set in ~/.zshrc"
    echo "Add this line to ~/.zshrc:"
    echo '  export NVIDIA_INFERENCE_KEY="your-key-here"'
    exit 1
fi

if [ ! -f "$CONFIG_FILE" ]; then
    echo "ERROR: Config file not found: $CONFIG_FILE"
    exit 1
fi

echo "  - litellm: OK"
echo "  - claude CLI: OK"
echo "  - NVIDIA_INFERENCE_KEY: OK"
echo "  - Config file: OK"
echo ""

# Step 2: Kill any existing LiteLLM proxy
echo "[2/6] Stopping any existing LiteLLM proxy..."
pkill -f "litellm.*--port $PROXY_PORT" 2>/dev/null || true
sleep 1
echo "  Done"
echo ""

# Step 3: Start LiteLLM proxy
echo "[3/6] Starting LiteLLM proxy on port $PROXY_PORT..."
export NVIDIA_API_KEY="$NVIDIA_INFERENCE_KEY"
cd "$REPO_DIR"
litellm --config "$CONFIG_FILE" --port $PROXY_PORT > /tmp/litellm.log 2>&1 &
LITELLM_PID=$!
echo "  PID: $LITELLM_PID"

# Wait for proxy to start
echo "  Waiting for proxy to start..."
for i in {1..10}; do
    if curl -s http://localhost:$PROXY_PORT/health > /dev/null 2>&1; then
        echo "  Proxy is ready!"
        break
    fi
    if [ $i -eq 10 ]; then
        echo "ERROR: Proxy failed to start. Check /tmp/litellm.log"
        cat /tmp/litellm.log
        exit 1
    fi
    sleep 1
done
echo ""

# Step 4: Configure Claude Code environment
echo "[4/6] Configuring Claude Code environment..."
unset ANTHROPIC_AUTH_TOKEN 2>/dev/null || true
export ANTHROPIC_BASE_URL="http://localhost:$PROXY_PORT"
export ANTHROPIC_API_KEY="sk-litellm-local-dev"
echo "  ANTHROPIC_BASE_URL=$ANTHROPIC_BASE_URL"
echo "  ANTHROPIC_API_KEY=sk-litellm-local-dev"
echo ""

# Step 5: Test direct API call
echo "[5/6] Testing direct API call to proxy..."
RESPONSE=$(curl -s -X POST "http://localhost:$PROXY_PORT/v1/messages" \
    -H "Content-Type: application/json" \
    -H "x-api-key: sk-litellm-local-dev" \
    -H "anthropic-version: 2023-06-01" \
    -d '{
        "model": "claude-opus-4-5-20250929",
        "max_tokens": 50,
        "messages": [{"role": "user", "content": "Say OK if you can hear me"}]
    }' 2>&1)

if echo "$RESPONSE" | grep -q "OK\|ok\|hear"; then
    echo "  Direct API test: PASSED"
else
    echo "  Direct API test: FAILED"
    echo "  Response: $RESPONSE"
    echo ""
    echo "Check /tmp/litellm.log for details"
    kill $LITELLM_PID 2>/dev/null || true
    exit 1
fi
echo ""

# Step 6: Test Claude Code (Opus default)
echo "[6/7] Testing Claude Code with Opus (default)..."
echo "  Running: claude -p \"Say OPUS\""
echo ""

CLAUDE_RESPONSE=$(claude -p "Say OPUS if you are working" 2>&1)
echo "  Claude Code (Opus default) response:"
echo "  $CLAUDE_RESPONSE"
echo ""

# Step 7: Test Claude Code (Sonnet)
echo "[7/7] Testing Claude Code with Sonnet..."
echo "  Running: claude --model claude-sonnet-4-5 -p \"Say SONNET\""
echo ""

SONNET_RESPONSE=$(claude --model claude-sonnet-4-5 -p "Say SONNET if you are working" 2>&1)
echo "  Claude Code (Sonnet) response:"
echo "  $SONNET_RESPONSE"
echo ""

# Cleanup
echo "========================================"
echo "Test Complete!"
echo "========================================"
echo ""
echo "The LiteLLM proxy is still running (PID: $LITELLM_PID)"
echo ""
echo "Available models:"
echo "  - Opus (default):   claude -p \"prompt\""
echo "  - Sonnet:           claude --model claude-sonnet-4-5 -p \"prompt\""
echo ""
echo "To use Claude Code with NVIDIA endpoint:"
echo "  export ANTHROPIC_BASE_URL=\"http://localhost:$PROXY_PORT\""
echo "  export ANTHROPIC_API_KEY=\"sk-litellm-local-dev\""
echo "  claude -p \"your prompt here\""
echo ""
echo "To stop the proxy:"
echo "  kill $LITELLM_PID"
echo ""
