# Current Status

## What's Working
- LiteLLM proxy is running (PID: 68938)
- NVIDIA API key is configured
- Proxy successfully handles requests after retry
- Last test showed: 400 Bad Request → 200 OK on retry

## Current Configuration
- **Default model**: Opus 4.5 (remapped from `claude-sonnet-4-5-20250929`)
- **Explicit Sonnet**: `claude --model claude-sonnet-4-5`
- **Explicit Opus**: `claude --model claude-opus-4-5-20250929`

## Known Issues

### 1. Initial Request Failures
Claude Code sometimes sends requests that fail on first attempt but succeed on retry.

**Symptom**: 
```
400 Bad Request: "The provided request is not valid"
```

**Root cause**: 
- Claude Code v2.1.27 sends beta parameters and newer features
- NVIDIA's Bedrock endpoint doesn't support all parameters
- Currently dropping: `context_management`, `extended_thinking`
- May need to drop additional parameters

### 2. Model Selection UX
When you run `claude` without flags, the UI says "Sonnet 4.5" but you're actually getting Opus 4.5 due to backend mapping. This is confusing.

**Better approach**: Use Claude Code's `/model` command to select Opus directly in the UI.

## Recommendations

### Option A: Use UI Model Selection (Recommended)
1. Run `claude` (interactive mode)
2. Type `/model`
3. Select "Opus" from the menu
4. This makes the configuration transparent

### Option B: Keep Backend Mapping (Current)
- Works but confusing since UI doesn't match reality
- Requires understanding that "Sonnet" actually means "Opus"

### Option C: Revert to Clean Mapping
1. Map Sonnet → Sonnet, Opus → Opus (no tricks)
2. Use `--model claude-opus-4-5` when you want Opus
3. Or set Opus via `/model` in interactive mode
4. More explicit, less confusing

## Next Steps

1. **Test if current setup works**: 
   ```bash
   cd ~/git-repos/claude-code-nvidia-inference
   claude -p "What model are you?"
   ```
   
2. **If you get consistent failures**: Need to add more parameters to `additional_drop_params`

3. **Decide on model selection strategy**: Backend mapping vs UI selection vs explicit flags

## Files Modified
- `litellm_config.yaml` - Added `additional_drop_params` for all models
- `README.md` - Updated to show Opus as default
- `docs/SETUP.md` - Updated model selection docs
- `scripts/test_nvidia_endpoint.sh` - Updated to test Opus by default

## Proxy Management
- **Check status**: `curl http://localhost:4000/health`
- **View logs**: `tail -f /tmp/litellm_proxy.log`
- **Restart**: `source scripts/setup_env.sh --restart`
- **Stop**: `lsof -ti :4000 | xargs kill`
