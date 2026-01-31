from typing import Optional

from fastapi import HTTPException
import litellm
from litellm.integrations.custom_logger import CustomLogger
from litellm.proxy.proxy_server import UserAPIKeyAuth


class ProxyErrorTransformer(CustomLogger):
    async def async_post_call_failure_hook(
        self,
        request_data: dict,
        original_exception: Exception,
        user_api_key_dict: UserAPIKeyAuth,
        traceback_str: Optional[str] = None,
    ) -> Optional[HTTPException]:
        """
        Transform context window errors into an Anthropic-style error payload.
        This helps Claude Code recognize the failure and trigger compaction.
        """
        # Check for LiteLLM's ContextWindowExceededError
        is_context_error = isinstance(original_exception, litellm.ContextWindowExceededError)
        
        # Also check error message for context window keywords (NVIDIA/Bedrock errors)
        error_msg = str(original_exception).lower()
        context_keywords = ["context", "token", "too long", "exceeds", "maximum", "limit"]
        has_context_keyword = any(kw in error_msg for kw in context_keywords)
        
        if is_context_error or has_context_keyword:
            # Anthropic-style error payload: {"type": "error", "error": {...}}
            return HTTPException(
                status_code=400,
                detail={
                    "type": "error",
                    "error": {
                        "type": "invalid_request_error",
                        "message": (
                            "prompt is too long: your prompt exceeds the model's context window. "
                            "Please reduce the prompt length."
                        ),
                    },
                },
            )
        return None


proxy_handler_instance = ProxyErrorTransformer()
