# Detailed Setup Guide

This guide provides detailed instructions for setting up Claude Code with NVIDIA's hosted inference API.

## How It Works

```
┌─────────────┐     ┌─────────────┐     ┌──────────────────────┐
│ Claude Code │────▶│   LiteLLM   │────▶│ NVIDIA Inference API │
│ (Anthropic  │     │   Proxy     │     │ (Sonnet / Opus)      │
│  format)    │     │ (localhost) │     │                      │
└─────────────┘     └─────────────┘     └──────────────────────┘
```

- **Claude Code** expects Anthropic's API format (`/v1/messages`)
- **NVIDIA's API** uses OpenAI-compatible format (`/chat/completions`)
- **LiteLLM** translates between the two formats

## Available Models

NVIDIA's Inference API provides these Claude models:

| NVIDIA Model | Type | Claude Code Alias |
|--------------|------|-------------------|
| `aws/anthropic/claude-opus-4-5` | Opus 4.5 | `claude-opus-4-5-20250929` |
| `aws/anthropic/bedrock-claude-sonnet-4-5-v1` | Sonnet 4.5 | `claude-sonnet-4-5-20250929`, `claude-sonnet-4-20250514` |

This repo remaps Claude Code's default model name (`claude-sonnet-4-5-20250929`) to Opus, so running `claude` uses Opus by default.

## Prerequisites

1. **NVIDIA Inference API Key** - Get from [NVIDIA NGC](https://ngc.nvidia.com/) or your organization
2. **Claude Code CLI** - Install with `curl -fsSL https://claude.ai/install.sh | bash`
3. **Python 3.10+** with pip

## Quick Start

### Step 1: Install LiteLLM

```bash
pip install 'litellm[proxy]'
```

### Step 2: Set Your NVIDIA API Key

Add to your `~/.zshrc` or `~/.bashrc`:

```bash
export NVIDIA_INFERENCE_KEY="your-nvidia-api-key-here"
```

Then reload: `source ~/.zshrc`

### Step 3: Create LiteLLM Config

Create `litellm_config.yaml` in your project directory (or use the one included in this repo):

```yaml
model_list:
  # Default Claude Code model → NVIDIA Opus
  - model_name: claude-sonnet-4-5-20250929
    litellm_params:
      model: openai/aws/anthropic/claude-opus-4-5
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  # Sonnet models → NVIDIA Sonnet
  - model_name: claude-sonnet-4-5
    litellm_params:
      model: openai/aws/anthropic/bedrock-claude-sonnet-4-5-v1
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  - model_name: claude-sonnet-4-20250514
    litellm_params:
      model: openai/aws/anthropic/bedrock-claude-sonnet-4-5-v1
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  - model_name: claude-3-5-sonnet-20241022
    litellm_params:
      model: openai/aws/anthropic/bedrock-claude-sonnet-4-5-v1
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  # Haiku models → NVIDIA Sonnet (no Haiku available)
  - model_name: claude-haiku-4-5-20251001
    litellm_params:
      model: openai/aws/anthropic/bedrock-claude-sonnet-4-5-v1
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  # Opus models → NVIDIA Opus
  - model_name: claude-opus-4-5
    litellm_params:
      model: openai/aws/anthropic/claude-opus-4-5
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  - model_name: claude-opus-4-5-20250929
    litellm_params:
      model: openai/aws/anthropic/claude-opus-4-5
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

  - model_name: claude-3-opus-20240229
    litellm_params:
      model: openai/aws/anthropic/claude-opus-4-5
      api_base: https://inference-api.nvidia.com
      api_key: os.environ/NVIDIA_API_KEY

general_settings:
  master_key: sk-litellm-local-dev

litellm_settings:
  drop_params: true
```

### Step 4: Configure Claude Code

Create the Claude config directory and settings:

```bash
mkdir -p ~/.claude
```

Create `~/.claude/settings.json`:

```json
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000"
  }
}
```

Create `~/.claude.json` to skip onboarding:

```json
{
  "hasCompletedOnboarding": true
}
```

### Step 5: Start the Proxy and Test

Run the test script (see below) or manually:

```bash
# Terminal 1: Start LiteLLM proxy
source ~/.zshrc
export NVIDIA_API_KEY="$NVIDIA_INFERENCE_KEY"
litellm --config litellm_config.yaml --port 4000

# Terminal 2: Test Claude Code
claude -p "hello"
```

Or use the automated setup script (recommended):

```bash
source scripts/setup_env.sh
claude -p "hello"
```

## Selecting Models

By default, Claude Code uses Opus. To use Sonnet:

```bash
# Default (Opus)
claude -p "hello"

# Use Sonnet
claude --model claude-sonnet-4-5 -p "hello"
```

| Model | Command |
|-------|---------|
| Opus (default) | `claude -p "prompt"` |
| Sonnet | `claude --model claude-sonnet-4-5 -p "prompt"` |

In interactive mode, `claude /model` will list the model names from your `litellm_config.yaml`, including versioned entries like `claude-opus-4-5-20250929` and `claude-sonnet-4-20250514`.

## Context Window Compaction

NVIDIA's endpoint has a smaller context window (~111K tokens) than Claude Code expects (200K tokens). Claude Code normally triggers auto-compaction at ~95% capacity (~190K tokens), which would exceed NVIDIA's limit.

The setup script configures `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50` in `~/.claude/settings.json` to force compaction at 100K tokens (50% of 200K), safely under NVIDIA's limit.

If you're manually configuring, add this to your `~/.claude/settings.json`:

```json
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "50"
  }
}
```

You can monitor context usage with the `/context` command in Claude Code.

## Important: Logout First!

**If you're already logged into Claude Code with an Anthropic account**, you must logout first:

```bash
claude /logout
```

Otherwise, Claude Code will try to use your Anthropic credentials instead of the LiteLLM proxy, causing authentication conflicts.

**Signs you need to logout:**
- You see "Auth conflict: Both a token and an API key are set"
- You get 401 errors with "invalid x-api-key"
- Claude Code prompts you to login

## Running Everything in Cursor

You can run the proxy and test Claude Code entirely within Cursor's terminal. Here's how:

### Option 1: Use the Test Script

Run the included test script:

```bash
./scripts/test_nvidia_endpoint.sh
```

### Option 2: Manual Steps in Cursor Terminal

1. Open Cursor's integrated terminal (`` Ctrl+` `` or `Cmd+``)
2. Run the proxy in the background:
   ```bash
   source ~/.zshrc && export NVIDIA_API_KEY="$NVIDIA_INFERENCE_KEY" && \
   litellm --config litellm_config.yaml --port 4000 &
   ```
3. Wait a few seconds for startup, then test:
   ```bash
   claude -p "hello"
   ```

Note: Claude Code reads its configuration from `~/.claude/settings.json`. The setup script configures this automatically.

## Troubleshooting

### "Auth conflict" Warning

```
Auth conflict: Both a token (ANTHROPIC_AUTH_TOKEN) and an API key (ANTHROPIC_API_KEY) are set.
```

**Fix:** Run `claude /logout` and `unset ANTHROPIC_AUTH_TOKEN`

### 401 Unauthorized Errors

```
401 {"error":{"message":"invalid x-api-key"}}
```

**Possible causes:**
1. You're hitting `/anthropic` endpoint (goes to real Anthropic API) - use `http://localhost:4000` without `/anthropic`
2. NVIDIA_API_KEY isn't set correctly - check with `echo $NVIDIA_API_KEY`
3. LiteLLM proxy isn't running - check with `curl http://localhost:4000/health`

### Claude Code Hangs Without Output

This can happen if Claude Code isn't configured correctly. Ensure:
1. `ANTHROPIC_BASE_URL` is set to `http://localhost:4000`
2. You're using the `-p` flag for programmatic mode
3. You've logged out of any existing Claude authentication

### "Model not found" Errors

The model name Claude Code requests must match your `litellm_config.yaml`. Check LiteLLM logs to see what model is being requested and add it to your config.

## Configuration Reference

### Shell Environment (for LiteLLM proxy)

| Variable | Value | Purpose |
|----------|-------|---------|
| `NVIDIA_INFERENCE_KEY` | Your NVIDIA API key | Stored in ~/.zshrc |
| `NVIDIA_API_KEY` | `$NVIDIA_INFERENCE_KEY` | Used by LiteLLM config |

### Claude Code Configuration (~/.claude/settings.json)

```json
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000"
  }
}
```

| Setting | Value | Purpose |
|---------|-------|---------|
| `ANTHROPIC_BASE_URL` | `http://localhost:4000` | Points Claude Code to LiteLLM |
| `ANTHROPIC_API_KEY` | `sk-litellm-local-dev` | LiteLLM master key |

Note: The `env` section in `settings.json` is the official way to configure Claude Code environment variables (per [Anthropic docs](https://docs.anthropic.com/en/docs/claude-code/settings)).

## Limitations

1. **Programmatic mode only** - Use `-p` flag; interactive mode may have issues
2. **Some features may not work** - Tool use, streaming, and other advanced features need testing
3. **Additional latency** - Extra hop through LiteLLM adds ~50-100ms
4. **Context window** - NVIDIA's models have ~100K token limit vs 200K on direct Anthropic API
