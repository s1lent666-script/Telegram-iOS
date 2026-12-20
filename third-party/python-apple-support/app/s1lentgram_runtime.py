"""Lifecycle loader and dispatchers for send, request, update, and app-event hooks on iOS."""
import inspect
import json
import json
import re
import sys
import types
from base_plugin import AppEvent, BasePlugin, HookResult, HookStrategy

_loaded = {}
_PLUGIN_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$")


def load_plugin(plugin_id, source, permissions=()):
    if not isinstance(plugin_id, str) or not _PLUGIN_ID.fullmatch(plugin_id):
        raise ValueError("Invalid plugin identifier")
    if not isinstance(source, str):
        raise TypeError("Plugin source must be text")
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
        instance = None
        if candidates:
            setattr(candidates[0], "__plugin_id__", plugin_id)
            instance = candidates[0]()
            instance._plugin_id = plugin_id
            instance._plugin_permissions = frozenset(str(value) for value in permissions)
            instance._plugin_name = str(module.__dict__.get("__name__", plugin_id))
            instance.logger = __import__("base_plugin")._PluginLogger(plugin_id)
            instance.on_plugin_load()
            instance._s1lentgram_settings = list(instance.create_settings() or [])
        _loaded[plugin_id] = (module, instance)
        return {
            "plugin_id": plugin_id,
            "class_name": type(instance).__name__ if instance is not None else None,
            "settings_count": len(instance._s1lentgram_settings) if instance is not None else 0,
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
            try:
                instance.on_plugin_unload()
            except Exception:
                instance.logger.exception("Plugin unload callback failed")
    finally:
        sys.modules.pop("s1lentgram_plugin_" + plugin_id, None)
    return True


def loaded_plugin_ids():
    return tuple(sorted(_loaded))


def _instances_for_hook(hook_kind, hook_name=None):
    """Return loaded plugin instances in descending registered priority."""
    entries = []
    for plugin_id, (_, instance) in tuple(_loaded.items()):
        if instance is None:
            continue
        for kind, name, match_substring, priority in instance._s1lentgram_registered_hooks():
            if kind != hook_kind:
                continue
            if hook_name is not None and name is not None:
                matches = hook_name in name if match_substring else hook_name == name
                if not matches:
                    continue
            entries.append((-priority, plugin_id, instance))
    entries.sort(key=lambda item: (item[0], item[1]))
    return [(plugin_id, instance) for _, plugin_id, instance in entries]


def _dispatch_result(instance, callback, *args):
    try:
        result = callback(*args)
        if isinstance(result, HookResult):
            return result
        return HookResult()
    except Exception:
        instance.logger.exception("Plugin hook failed")
        return HookResult()


def dispatch_send_message(account, params):
    """Run registered outgoing-message hooks in priority order."""
    modified = False
    for _, instance in _instances_for_hook("send_message"):
        result = _dispatch_result(instance, instance.on_send_message_hook, account, params)
        if result.params is not None:
            params = result.params
            modified = True
        if result.strategy is HookStrategy.CANCEL:
            return HookResult(strategy=HookStrategy.CANCEL, params=params)
        if result.strategy in (HookStrategy.MODIFY, HookStrategy.MODIFY_FINAL):
            modified = True
        if result.strategy is HookStrategy.MODIFY_FINAL:
            break
    return HookResult(
        strategy=HookStrategy.MODIFY if modified else HookStrategy.DEFAULT,
        params=params if modified else None,
    )


def dispatch_pre_request(request_name, account, request):
    """Run matching registered request hooks before a network request."""
    modified = False
    for _, instance in _instances_for_hook("request", request_name):
        result = _dispatch_result(instance, instance.pre_request_hook, request_name, account, request)
        if result.request is not None:
            request = result.request
            modified = True
        if result.strategy is HookStrategy.CANCEL:
            return HookResult(strategy=HookStrategy.CANCEL, request=request)
        if result.strategy in (HookStrategy.MODIFY, HookStrategy.MODIFY_FINAL):
            modified = True
        if result.strategy is HookStrategy.MODIFY_FINAL:
            break
    return HookResult(
        strategy=HookStrategy.MODIFY if modified else HookStrategy.DEFAULT,
        request=request if modified else None,
    )


def dispatch_post_request(request_name, account, response, error=None):
    """Run matching request hooks after a network response."""
    modified = False
    for _, instance in _instances_for_hook("request", request_name):
        result = _dispatch_result(instance, instance.post_request_hook, request_name, account, response, error)
        if result.response is not None:
            response = result.response
            modified = True
        if result.strategy is HookStrategy.CANCEL:
            return HookResult(strategy=HookStrategy.CANCEL, response=response)
        if result.strategy in (HookStrategy.MODIFY, HookStrategy.MODIFY_FINAL):
            modified = True
        if result.strategy is HookStrategy.MODIFY_FINAL:
            break
    return HookResult(
        strategy=HookStrategy.MODIFY if modified else HookStrategy.DEFAULT,
        response=response if modified else None,
    )


def _native_namespace_value(value):
    if isinstance(value, dict):
        return types.SimpleNamespace(**{str(key): _native_namespace_value(item) for key, item in value.items()})
    if isinstance(value, list):
        return [_native_namespace_value(item) for item in value]
    return value


def make_native_update(update_name, payload):
    """Turn a JSON snapshot of a Telegram update into a convenient attribute object."""
    try:
        decoded = json.loads(payload) if isinstance(payload, str) else payload
    except (TypeError, ValueError):
        decoded = payload
    if isinstance(decoded, dict):
        update = _native_namespace_value(decoded)
        if not isinstance(update, types.SimpleNamespace):
            update = types.SimpleNamespace()
    else:
        update = types.SimpleNamespace()
    update.name = str(update_name)
    update.payload = _native_namespace_value(decoded)
    return update


def dispatch_update(update_name, account, update):
    """Run update hooks registered for the matching Telegram update constructor."""
    modified = False
    for _, instance in _instances_for_hook("update", update_name):
        result = _dispatch_result(instance, instance.on_update_hook, update_name, account, update)
        if result.update is not None:
            update = result.update
            modified = True
        if result.strategy is HookStrategy.CANCEL:
            return HookResult(strategy=HookStrategy.CANCEL, update=update)
        if result.strategy in (HookStrategy.MODIFY, HookStrategy.MODIFY_FINAL):
            modified = True
        if result.strategy is HookStrategy.MODIFY_FINAL:
            break
    return HookResult(
        strategy=HookStrategy.MODIFY if modified else HookStrategy.DEFAULT,
        update=update if modified else None,
    )


def dispatch_updates(container_name, account, updates):
    """Run hooks for a Telegram updates container."""
    modified = False
    for _, instance in _instances_for_hook("updates", container_name):
        result = _dispatch_result(instance, instance.on_updates_hook, container_name, account, updates)
        if result.updates is not None:
            updates = result.updates
            modified = True
        if result.strategy is HookStrategy.CANCEL:
            return HookResult(strategy=HookStrategy.CANCEL, updates=updates)
        if result.strategy in (HookStrategy.MODIFY, HookStrategy.MODIFY_FINAL):
            modified = True
        if result.strategy is HookStrategy.MODIFY_FINAL:
            break
    return HookResult(
        strategy=HookStrategy.MODIFY if modified else HookStrategy.DEFAULT,
        updates=updates if modified else None,
    )

def dispatch_app_event(event_type, plugin_id=None):
    """Notify loaded plugins, optionally targeting one lifecycle transition."""
    failures = []
    if isinstance(event_type, str):
        try:
            event_type = AppEvent(event_type)
        except ValueError:
            pass
    target_ids = (plugin_id,) if plugin_id is not None else loaded_plugin_ids()
    for current_id in target_ids:
        loaded = _loaded.get(current_id)
        if loaded is None:
            continue
        instance = loaded[1]
        if instance is not None:
            try:
                instance.on_app_event(event_type)
            except Exception:
                instance.logger.exception("Plugin app-event callback failed")
                failures.append(current_id)
    return tuple(failures)


def registered_menu_items(menu_type=None):
    """Return menu descriptors in deterministic priority order."""
    items = []
    for plugin_id, (_, instance) in tuple(_loaded.items()):
        if instance is None:
            continue
        for item_id, item in instance._menu_items.items():
            current_type = getattr(item.menu_type, "value", str(item.menu_type))
            if menu_type is None or current_type == menu_type:
                items.append((plugin_id, item_id, item))
    items.sort(key=lambda entry: (-int(entry[2].priority), entry[0], entry[1]))
    return tuple(items)


def describe_plugin_settings(plugin_id):
    """Return JSON-safe iOS-renderable descriptors for a loaded plugin."""
    loaded = _loaded.get(plugin_id)
    if loaded is None or loaded[1] is None:
        return []
    from ui.settings import Header, Divider, Switch, Selector, Input, EditText, Text, Custom

    descriptors = []
    settings = getattr(loaded[1], "_s1lentgram_settings", None)
    if settings is None:
        settings = list(loaded[1].create_settings() or [])
        loaded[1]._s1lentgram_settings = settings
    for item in settings:
        if isinstance(item, Header):
            descriptors.append({"type": "header", "text": str(item.text)})
        elif isinstance(item, Divider):
            descriptors.append({"type": "divider", "text": str(item.text or "")})
        elif isinstance(item, Switch):
            value = loaded[1].get_setting(item.key, item.default)
            descriptors.append({
                "type": "switch", "key": str(item.key), "text": str(item.text),
                "subtext": item.subtext, "value": bool(value),
            })
        elif isinstance(item, Selector):
            items = [str(value) for value in (item.items or [])]
            value = loaded[1].get_setting(item.key, item.default)
            try:
                value = int(value)
            except (TypeError, ValueError):
                value = int(item.default)
            if items:
                value = min(max(value, 0), len(items) - 1)
            else:
                value = 0
            descriptors.append({
                "type": "selector", "key": str(item.key), "text": str(item.text),
                "items": items, "value": value,
            })
        elif isinstance(item, Input):
            value = loaded[1].get_setting(item.key, item.default)
            descriptors.append({
                "type": "input", "key": str(item.key), "text": str(item.text),
                "subtext": item.subtext, "value": str(value),
            })
        elif isinstance(item, EditText):
            value = loaded[1].get_setting(item.key, item.default)
            descriptors.append({
                "type": "edit_text", "key": str(item.key), "text": str(item.hint),
                "value": str(value), "multiline": bool(item.multiline),
                "max_length": item.max_length,
            })
        elif isinstance(item, Text):
            descriptors.append({
                "type": "text", "text": str(item.text), "subtext": item.subtext,
                "accent": bool(item.accent), "red": bool(item.red),
            })
        elif isinstance(item, Custom):
            descriptors.append({
                "type": "unsupported", "text": "Custom Android UI is unavailable on iOS.",
            })
    return descriptors


def update_plugin_setting(plugin_id, key, value):
    """Persist a setting and notify its optional descriptor callback."""
    loaded = _loaded.get(plugin_id)
    if loaded is None or loaded[1] is None:
        raise KeyError("Plugin is not loaded")
    if not isinstance(key, str) or not key or len(key) > 160:
        raise ValueError("Invalid plugin setting key")
    import json
    json.dumps(value, ensure_ascii=False)
    instance = loaded[1]
    descriptors = getattr(instance, "_s1lentgram_settings", None)
    if descriptors is None:
        descriptors = list(instance.create_settings() or [])
        instance._s1lentgram_settings = descriptors
    descriptor = next((
        item for item in descriptors
        if getattr(item, "key", None) == key
    ), None)
    if descriptor is None:
        raise KeyError("Setting is not declared by this plugin")
    from ui.settings import Switch, Selector, Input, EditText
    if isinstance(descriptor, Switch) and not isinstance(value, bool):
        raise TypeError("Switch settings require a boolean value")
    if isinstance(descriptor, Selector):
        if not isinstance(value, int) or isinstance(value, bool):
            raise TypeError("Selector settings require an integer index")
        if value < 0 or value >= len(descriptor.items):
            raise ValueError("Selector index is out of range")
    if isinstance(descriptor, (Input, EditText)) and not isinstance(value, str):
        raise TypeError("Text settings require a string value")
    instance.set_setting(key, value)
    callback = getattr(descriptor, "on_change", None)
    if callable(callback):
        callback(value)
    return value


def describe_registered_menu_items(menu_type=None):
    """Export all loaded menu entries for native Telegram context-menu surfaces."""
    items = []
    for plugin_id, item_id, item in registered_menu_items(menu_type):
        items.append({
            "plugin_id": plugin_id,
            "item_id": str(item_id),
            "menu_type": str(getattr(item.menu_type, "value", item.menu_type)),
            "text": str(item.text),
            "subtext": str(item.subtext or ""),
            "icon": str(item.icon or ""),
            "priority": int(item.priority),
        })
    return items


def describe_plugin_menu_items(plugin_id):
    """Export a plugin's menu items as safe display metadata for the native host."""
    loaded = _loaded.get(plugin_id)
    if loaded is None or loaded[1] is None:
        return []
    result = []
    for item_id, item in loaded[1]._menu_items.items():
        menu_type = getattr(item.menu_type, "value", str(item.menu_type))
        result.append({
            "item_id": str(item_id),
            "menu_type": str(menu_type),
            "text": str(item.text),
            "subtext": str(item.subtext or ""),
            "icon": str(item.icon or ""),
            "priority": int(item.priority),
        })
    result.sort(key=lambda item: (-item["priority"], item["item_id"]))
    return result


def dispatch_menu_item(plugin_id, item_id, long_click=False, context=None):
    """Invoke one menu callback, passing native context only when its signature accepts it."""
    loaded = _loaded.get(plugin_id)
    if loaded is None or loaded[1] is None:
        raise KeyError("Plugin is not loaded")
    item = loaded[1]._menu_items.get(item_id)
    if item is None:
        raise KeyError("Plugin menu item was not found")
    callback = item.on_long_click if long_click and callable(item.on_long_click) else item.on_click
    if not callable(callback):
        raise TypeError("Plugin menu item has no callable action")
    accepts_context = False
    if context is not None:
        try:
            parameters = inspect.signature(callback).parameters.values()
            accepts_context = any(
                parameter.kind in (inspect.Parameter.POSITIONAL_ONLY, inspect.Parameter.POSITIONAL_OR_KEYWORD, inspect.Parameter.VAR_POSITIONAL)
                for parameter in parameters
            )
        except (TypeError, ValueError):
            accepts_context = False
    return callback(context) if accepts_context else callback()
