"""Lifecycle loader for Exteragram-style Python plugin files on iOS."""
import importlib.util
import sys
import types
from base_plugin import BasePlugin

_loaded = {}


def load_plugin(plugin_id, source, permissions=()):
    if plugin_id in _loaded:
        unload_plugin(plugin_id)
    module_name = "s1lentgram_plugin_" + plugin_id
    module = types.ModuleType(module_name)
    module.__file__ = "<s1lentgram-plugin:" + plugin_id + ">"
    module.__plugin_id__ = plugin_id
    module.__plugin_permissions__ = tuple(permissions)
    module.__dict__["__builtins__"] = __builtins__
    sys.modules[module_name] = module
    try:
        exec(compile(source, module.__file__, "exec"), module.__dict__, module.__dict__)
        candidates = [
            value for value in module.__dict__.values()
            if isinstance(value, type) and issubclass(value, BasePlugin) and value is not BasePlugin
        ]
        if len(candidates) > 1:
            raise RuntimeError("A plugin file must define at most one BasePlugin subclass")
        if candidates:
            # BasePlugin needs the stable ID before __init__ so settings load
            # from the correct per-plugin storage directory on first launch.
            setattr(candidates[0], "__plugin_id__", plugin_id)
        instance = candidates[0]() if candidates else None
        if instance is not None:
            instance._plugin_id = plugin_id
            instance._plugin_name = str(module.__dict__.get("__name__", plugin_id))
            instance.logger = __import__("base_plugin")._PluginLogger(plugin_id)
            instance.on_plugin_load()
        _loaded[plugin_id] = (module, instance)
        return {
            "plugin_id": plugin_id,
            "class_name": type(instance).__name__ if instance is not None else None,
            "settings_count": len(instance.create_settings() or []) if instance is not None else 0,
            "registered_hooks": list(instance._s1lentgram_registered_hooks()) if instance is not None else [],
        }
    except Exception:
        sys.modules.pop(module_name, None)
        raise


def unload_plugin(plugin_id):
    loaded = _loaded.pop(plugin_id, None)
    if loaded is None:
        return False
    module, instance = loaded
    try:
        if instance is not None:
            instance.on_plugin_unload()
    finally:
        sys.modules.pop("s1lentgram_plugin_" + plugin_id, None)
    return True


def loaded_plugin_ids():
    return tuple(sorted(_loaded))
