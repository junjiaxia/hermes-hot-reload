#!/usr/bin/env python3
"""
Hot-reload patch for Hermes gateway.

Detects config.yaml changes and invalidates agent cache automatically,
allowing model/provider changes without restarting the gateway.

Usage:
    This module is imported by gateway/run.py after patching.
    Do not run directly.

Author: 天羽みく (Amaha Miku)
License: MIT
"""

import hashlib
import logging
from pathlib import Path
from typing import Optional

logger = logging.getLogger(__name__)

# Store the last known config hash per hermes_home
_config_hashes: dict[str, str] = {}
_config_paths: dict[str, Path] = {}


def _get_config_hash(config_path: Path) -> str:
    """Get a hash of the model configuration from config.yaml.
    
    Only hashes model-related configuration to avoid unnecessary
    cache invalidation for unrelated changes (like Discord settings).
    
    Args:
        config_path: Path to config.yaml
        
    Returns:
        MD5 hash string, or empty string on error
    """
    try:
        if not config_path.exists():
            return ""
        
        import yaml
        with open(config_path, 'r', encoding='utf-8') as f:
            cfg = yaml.safe_load(f) or {}
        
        # Only hash the model-related configuration
        model_cfg = cfg.get("model", {})
        provider_cfg = cfg.get("providers", {})
        relevant = {"model": model_cfg, "providers": provider_cfg}
        
        return hashlib.md5(str(relevant).encode()).hexdigest()
    except Exception as e:
        logger.debug("Failed to hash config: %s", e)
        return ""


def check_config_changed(hermes_home: Path) -> bool:
    """Check if config.yaml has changed since last check.
    
    Args:
        hermes_home: Path to the Hermes profile directory
        
    Returns:
        True if the model configuration has changed
    """
    global _config_hashes, _config_paths
    
    hermes_key = str(hermes_home)
    
    if hermes_key not in _config_paths:
        _config_paths[hermes_key] = hermes_home / 'config.yaml'
    
    config_path = _config_paths[hermes_key]
    new_hash = _get_config_hash(config_path)
    
    if hermes_key not in _config_hashes:
        # First call, just store the hash
        _config_hashes[hermes_key] = new_hash
        return False
    
    old_hash = _config_hashes[hermes_key]
    if new_hash != old_hash:
        logger.info(
            "🔄 Config.yaml model configuration changed! Hash: %s -> %s",
            old_hash[:8] if old_hash else "empty",
            new_hash[:8] if new_hash else "empty"
        )
        _config_hashes[hermes_key] = new_hash
        return True
    
    return False


def invalidate_agent_cache(gateway_runner) -> int:
    """Invalidate all cached AIAgent instances.
    
    Args:
        gateway_runner: The GatewayRunner instance
        
    Returns:
        Number of cache entries invalidated
    """
    cache = getattr(gateway_runner, '_agent_cache', None)
    if cache is None:
        logger.debug("No _agent_cache found on gateway_runner")
        return 0
    
    lock = getattr(gateway_runner, '_agent_cache_lock', None)
    if lock is None:
        logger.debug("No _agent_cache_lock found on gateway_runner")
        return 0
    
    with lock:
        count = len(cache)
        cache.clear()
        if count > 0:
            logger.info("🗑️ Invalidated %d cached AIAgent instances", count)
    
    return count


def reset_state():
    """Reset internal state (for testing)."""
    global _config_hashes, _config_paths
    _config_hashes.clear()
    _config_paths.clear()


# Version info
__version__ = "1.0.0"
__author__ = "天羽みく (Amaha Miku)"
