"""Exteragram-compatible plugin API surface for S1lentGram.

This module preserves common source-level interfaces. Android/Java-only features
are deliberately not emulated; host integrations are added by the iOS adapter.
"""
from dataclasses import dataclass
from enum import Enum
import json
import logging
import os
from pathlib import Path
from typing import Any, Callable, Dict, Optional
from s1lentgram_ios import IOSClient


class HookStrategy(Enum):
    DEFAULT = "default"
    CONTINUE = "default"
    MODIFY = "modify"
    MODIFY_FINAL = "modify_final"
    CANCEL = "cancel"


@dataclass
class HookResult:
    strategy: HookStrategy = HookStrategy.DEFAULT
    request: Any = None
    response: Any = None
    update: Any = None
    updates: Any = None
    params: Any = None


class AppEvent(Enum):
    START = "start"
    STOP = "stop"
    PAUSE = "pause"
    RESUME = "resume"


class MenuItemType(Enum):
    MESSAGE_CONTEXT_MENU = "message_context_menu"
    DRAWER_MENU = "drawer_menu"
    MAIN_MENU = "main_menu"
    CHAT_ACTION_MENU = "chat_action_menu"
    PROFILE_ACTION_MENU = "profile_action_menu"


@dataclass
class MenuItemData:
    menu_type: MenuItemType
    text: str
    on_click: Callable
    item_id: Optional[str] = None
    icon: Optional[str] = None
    subtext: Optional[str] = None
    condition: Optional[str] = None
    priority: int = 0
    on_long_click: Optional[Callable] = None


class _PluginLogger:
    def __init__(self, plugin_id: str):
        self._logger = logging.getLogger("plugin." + plugin_id)

    def debug(self, message, *args, **kwargs): self._logger.debug(message, *args, **kwargs)
    def info(self, message, *args, **kwargs): self._logger.info(message, *args, **kwargs)
    def warning(self, message, *args, **kwargs): self._logger.warning(message, *args, **kwargs)
    def error(self, message, *args, **kwargs): self._logger.error(message, *args, **kwargs)
    def exception(self, message, *args, **kwargs): self._logger.exception(message, *args, **kwargs)
    def dump(self, value): self._logger.info("%r", value)


class BasePlugin:
    """Common lifecycle/settings/hook registration contract used by exteraGram."""

    def __init__(self):
        self._plugin_id = str(getattr(self.__class__, "__plugin_id__", self.__class__.__name__))
        self._plugin_name = self.__class__.__name__
        # Settings recovery can emit warnings; initialize the logger before
        # reading persisted data so malformed JSON never aborts plugin startup.
        self.logger = _PluginLogger(self._plugin_id)
        self._settings: Dict[str, Any] = self._load_settings()
        self._hooks = set()
        self._menu_items = {}
        self._next_menu_id = 1

    def _settings_file(self) -> Path:
        allowed = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        if not self._plugin_id or len(self._plugin_id) > 80 or any(c not in allowed for c in self._plugin_id):
            raise ValueError("Invalid plugin identifier for settings storage")
        configured_root = os.environ.get("S1LENTGRAM_PLUGIN_DATA_ROOT")
        if configured_root:
            root = Path(configured_root)
        else:
            root = Path.home() / "Library" / "Application Support" / "S1lentGram" / "PluginData"
        return root / self._plugin_id / "settings.json"

    def _load_settings(self) -> Dict[str, Any]:
        path = self._settings_file()
        try:
            with path.open("r", encoding="utf-8") as handle:
                value = json.load(handle)
            if not isinstance(value, dict):
                self.logger.warning("Ignoring malformed plugin settings: expected an object")
                return {}
            return value
        except FileNotFoundError:
            return {}
        except (OSError, ValueError, TypeError) as error:
            self.logger.warning("Unable to load plugin settings: %s", error)
            return {}

    def _save_settings(self) -> None:
        path = self._settings_file()
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = path.with_suffix(".json.tmp")
        with temporary.open("w", encoding="utf-8") as handle:
            json.dump(self._settings, handle, ensure_ascii=False, sort_keys=True)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(str(temporary), str(path))

    def getName(self) -> str:
        return str(self._plugin_name)

    def get_setting(self, key: str, default=None):
        return self._settings.get(key, default)

    def set_setting(self, key: str, value, reload_settings: bool = False):
        if not isinstance(key, str) or not key:
            raise ValueError("Setting keys must be non-empty strings")
        # Validate serializability before mutating the in-memory state.
        json.dumps(value, ensure_ascii=False)
        previous = self._settings.get(key, None)
        existed = key in self._settings
        self._settings[key] = value
        try:
            self._save_settings()
        except Exception:
            if existed:
                self._settings[key] = previous
            else:
                self._settings.pop(key, None)
            raise
        return value

    def export_settings(self) -> Dict[str, Any]:
        return dict(self._settings)

    def import_settings(self, settings: Dict[str, Any], reload_settings: bool = True):
        if not isinstance(settings, dict):
            raise TypeError("settings must be a dictionary")
        updated = dict(self._settings)
        updated.update(settings)
        json.dumps(updated, ensure_ascii=False)
        previous = self._settings
        self._settings = updated
        try:
            self._save_settings()
        except Exception:
            self._settings = previous
            raise

    def add_hook(self, name: str, match_substring: bool = False, priority: int = 0):
        self._hooks.add(("request", name, bool(match_substring), int(priority)))

    def add_on_send_message_hook(self, priority: int = 0):
        self._hooks.add(("send_message", None, False, int(priority)))

    def add_on_update_hook(self, name: str, match_substring: bool = False, priority: int = 0):
        """Register a Telegram update-constructor hook."""
        if not isinstance(name, str) or not name:
            raise ValueError("Update hook names must be non-empty strings")
        self._hooks.add(("update", name, bool(match_substring), int(priority)))

    def add_on_updates_hook(self, name: str, match_substring: bool = False, priority: int = 0):
        """Register a Telegram updates-container hook."""
        if not isinstance(name, str) or not name:
            raise ValueError("Updates hook names must be non-empty strings")
        self._hooks.add(("updates", name, bool(match_substring), int(priority)))

    def remove_hook(self, name: str):
        if not isinstance(name, str) or not name:
            raise ValueError("Hook names must be non-empty strings")
        self._hooks = {hook for hook in self._hooks if hook[1] != name}

    def add_menu_item(self, item: MenuItemData):
        item_id = item.item_id or f"{self._plugin_id}:{self._next_menu_id}"
        self._next_menu_id += 1
        self._menu_items[item_id] = item
        return item_id

    def remove_menu_item(self, item_id: str):
        self._menu_items.pop(item_id, None)

    def on_plugin_load(self):
        pass

    def on_plugin_unload(self):
        pass

    def on_app_event(self, event_type: AppEvent):
        pass

    def pre_request_hook(self, request_name: str, account: int, request: Any) -> HookResult:
        return HookResult()

    def post_request_hook(self, request_name: str, account: int, response: Any, error: Any) -> HookResult:
        return HookResult()

    def on_update_hook(self, update_name: str, account: int, update: Any) -> HookResult:
        return HookResult()

    def on_updates_hook(self, container_name: str, account: int, updates: Any) -> HookResult:
        return HookResult()

    def on_send_message_hook(self, account: int, params: Any) -> HookResult:
        return HookResult()

    def create_settings(self):
        return []

    def client(self, account=None):
        """Return the native iOS client facade for portable Exteragram-style plugins."""
        return IOSClient(plugin=self, account=account)

    def _s1lentgram_registered_hooks(self):
        return tuple(sorted(self._hooks, key=lambda hook: hook[3], reverse=True))
