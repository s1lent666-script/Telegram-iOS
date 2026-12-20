"""Exteragram-compatible plugin API surface for S1lentGram.

This module preserves common source-level interfaces. Android/Java-only features
are deliberately not emulated; host integrations are added by the iOS adapter.
"""
from dataclasses import dataclass
from enum import Enum
import logging
from typing import Any, Callable, Dict, Optional


class HookStrategy(Enum):
    CONTINUE = "continue"
    MODIFY = "modify"
    CANCEL = "cancel"


@dataclass
class HookResult:
    strategy: HookStrategy = HookStrategy.CONTINUE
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
        self._plugin_id = str(getattr(self, "__plugin_id__", self.__class__.__name__))
        self._plugin_name = self.__class__.__name__
        self.logger = _PluginLogger(self._plugin_id)
        self._settings: Dict[str, Any] = {}
        self._hooks = set()
        self._menu_items = {}
        self._next_menu_id = 1

    def getName(self) -> str:
        return str(self._plugin_name)

    def get_setting(self, key: str, default=None):
        return self._settings.get(key, default)

    def set_setting(self, key: str, value, reload_settings: bool = False):
        self._settings[key] = value
        return value

    def export_settings(self) -> Dict[str, Any]:
        return dict(self._settings)

    def import_settings(self, settings: Dict[str, Any], reload_settings: bool = True):
        if not isinstance(settings, dict):
            raise TypeError("settings must be a dictionary")
        self._settings.update(settings)

    def add_hook(self, name: str, match_substring: bool = False, priority: int = 0):
        self._hooks.add(("request", name, bool(match_substring), int(priority)))

    def add_on_send_message_hook(self, priority: int = 0):
        self._hooks.add(("send_message", None, False, int(priority)))

    def remove_hook(self, name: str):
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

    def post_request_hook(self, request_name: str, account: int, request: Any, response: Any) -> HookResult:
        return HookResult()

    def on_send_message_hook(self, account: int, params: Any) -> HookResult:
        return HookResult()

    def create_settings(self):
        return []

    def client(self, account=None):
        raise NotImplementedError(
            "The Exteragram Android client bridge is not available on iOS yet."
        )

    def _s1lentgram_registered_hooks(self):
        return tuple(sorted(self._hooks, key=lambda hook: hook[3], reverse=True))
