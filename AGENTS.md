# AGENTS.md - Technical Reference

This document provides technical details for AI assistants working on this codebase.

## Architecture

```
┌─────────────┐     ┌─────────────┐     ┌──────────────────────┐
│ Claude Code │────▶│   LiteLLM   │────▶│ NVIDIA Inference API │
│ (Anthropic  │     │   Proxy     │     │ (Bedrock-hosted)     │
│  format)    │     │ (localhost) │     │                      │
└─────────────┘     └─────────────┘     └──────────────────────┘
```

- **Claude Code** sends requests in Anthropic's `/v1/messages` format
- **LiteLLM Proxy** translates to OpenAI-compatible `/chat/completions` format
- **NVIDIA Inference API** hosts Claude models via AWS Bedrock

## File Structure

```
├── litellm_config.yaml    # LiteLLM proxy configuration (model mappings)
├── scripts/
│   ├── setup_env.sh       # Main setup script (installs deps, starts proxy)
│   └── test_nvidia_endpoint.sh  # End-to-end test script
├── docs/
│   └── SETUP.md           # Detailed setup guide for humans
├── README.md              # Human-friendly quick start
└── AGENTS.md              # This file (for AI assistants)
```

## Model Mappings

The default Claude Code model is remapped to Opus:

| Claude Code Request | NVIDIA Model |
|---------------------|--------------|
| `claude-sonnet-4-5-20250929` (default) | `aws/anthropic/claude-opus-4-5` |
| `claude-opus-4-5-*` | `aws/anthropic/claude-opus-4-5` |
| `claude-sonnet-4-*` | `aws/anthropic/bedrock-claude-sonnet-4-5-v1` |
| `claude-haiku-*` | `aws/anthropic/bedrock-claude-sonnet-4-5-v1` (no Haiku on NVIDIA) |

Key model aliases in `litellm_config.yaml`:
- `claude-opus-4-5-20251101` - Used by `/model` command
- `claude-sonnet-4-5` - Explicit Sonnet selection
- `claude-opus-4-5` - Explicit Opus selection

## Context Window Handling

**NVIDIA Limit:** ~111K tokens (empirically tested)  
**Claude Code Default:** 200K tokens, compacts at ~95% capacity (~190K tokens)

### The Problem

Claude Code is designed for a 200K token context window and triggers auto-compaction at ~95% capacity (~190K tokens). But NVIDIA's endpoint only supports ~111K tokens. This means Claude Code would hit NVIDIA's limit BEFORE triggering compaction.

### The Solution

The setup script configures `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50` in `~/.claude/settings.json`. This forces Claude Code to compact at 50% of its assumed 200K window = **100K tokens**, safely under NVIDIA's ~111K limit.

```json
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "50"
  }
}
```

### Why This Works

Claude Code's compaction system (see [official docs](https://docs.anthropic.com/en/docs/claude-code/settings)):
- Triggers at configurable percentage of context window (default ~95%)
- `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` overrides the default threshold
- At 50%, compaction triggers at ~100K tokens (200K × 0.50)
- This is under NVIDIA's ~111K limit, so compaction happens before errors

## Parameter Dropping

Claude Code v2.1.27+ sends parameters that NVIDIA's Bedrock endpoint doesn't support. These are dropped via `additional_drop_params`:

```yaml
additional_drop_params: ["context_management", "extended_thinking"]
```

If you see errors like `"Extra inputs are not permitted"`, add the offending parameter to this list.

## Proxy Management

| Action | Command |
|--------|---------|
| Start/restart | `source scripts/setup_env.sh --restart` |
| Check health | `curl http://localhost:4000/health` |
| View logs | `tail -f /tmp/litellm_proxy.log` |
| Stop | `lsof -ti :4000 \| xargs kill` |

## Claude Code Configuration

The setup script configures `~/.claude/settings.json`:

```json
{
  "env": {
    "ANTHROPIC_API_KEY": "sk-litellm-local-dev",
    "ANTHROPIC_BASE_URL": "http://localhost:4000",
    "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "50"
  }
}
```

And `~/.claude.json` to skip onboarding:

```json
{
  "hasCompletedOnboarding": true
}
```

## Known Issues

### 1. Initial Request Failures
Some requests fail on first attempt but succeed on retry. This is due to Claude Code sending beta parameters that Bedrock doesn't support.

**Mitigation:** Parameters are dropped via `additional_drop_params`. Add new parameters as needed.

### 2. Model Selection UX Mismatch
Claude Code UI shows "Sonnet 4.5" but the backend remaps to Opus. This is intentional but can be confusing.

**Alternative:** Use `/model` command to explicitly select Opus in the UI.

### 3. Programmatic Mode Hangs
`claude -p "prompt"` may hang in some cases. Interactive mode (`claude`) works reliably.

## Adding New Model Mappings

When Claude Code requests a new model name not in the config:

1. Check LiteLLM logs: `tail -f /tmp/litellm_proxy.log`
2. Find the requested model name
3. Add mapping to `litellm_config.yaml`:

```yaml
- model_name: <requested-name>
  litellm_params:
    model: openai/aws/anthropic/claude-opus-4-5  # or bedrock-claude-sonnet-4-5-v1
    api_base: https://inference-api.nvidia.com
    api_key: os.environ/NVIDIA_API_KEY
    additional_drop_params: ["context_management", "extended_thinking"]
  model_info:
    max_input_tokens: 100000
    max_output_tokens: 8192
```

4. Restart proxy: `source scripts/setup_env.sh --restart`

## Environment Variables

| Variable | Purpose |
|----------|---------|
| `NVIDIA_API_KEY` | NVIDIA Inference API key (starts with `sk-`) |
| `NVIDIA_INFERENCE_KEY` | Alias for NVIDIA_API_KEY (either works) |
| `ANTHROPIC_BASE_URL` | Points Claude Code to LiteLLM (`http://localhost:4000`) |
| `ANTHROPIC_API_KEY` | LiteLLM master key (`sk-litellm-local-dev`) |
| `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` | Forces compaction at 50% (100K tokens) to stay under NVIDIA's ~111K limit |
