# Claude Code with NVIDIA Inference API

Run [Claude Code](https://www.anthropic.com/claude-code) using NVIDIA's hosted inference API instead of direct Anthropic API access.

## Quick Start

1. Get an NVIDIA API Key from [inference.nvidia.com/key-management](https://inference.nvidia.com/key-management)

2. Clone and setup:
   ```bash
   git clone https://github.com/dburkhardt/claude-code-nvidia-inference.git
   cd claude-code-nvidia-inference
   source scripts/setup_env.sh
   ```

3. Run Claude Code:
   ```bash
   claude
   ```

## Available Models

| Model | Usage |
|-------|-------|
| Opus 4.5 (default) | `claude` |
| Sonnet 4.5 | `claude --model claude-sonnet-4-5` |

Or use `/model` in interactive mode to switch.

## Returning Users

```bash
cd claude-code-nvidia-inference
source scripts/setup_env.sh
claude
```

## Troubleshooting

| Problem | Solution |
|---------|----------|
| "Auth conflict" warning | Run `claude /logout` |
| 401 errors | Check `echo $NVIDIA_API_KEY` is set |
| Proxy not running | Run `source scripts/setup_env.sh --restart` |

## Context Window

NVIDIA's endpoint has a ~111K token limit (vs 200K on direct Anthropic API). The setup script configures `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50` to trigger Claude Code's compaction at 100K tokens, preventing context overflow errors.

## Documentation

- [Detailed Setup Guide](docs/SETUP.md) - Manual configuration steps
- [AGENTS.md](AGENTS.md) - Technical reference for AI assistants

## License

MIT License
