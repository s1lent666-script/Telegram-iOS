"""Small, stable Python API exposed to imported S1lentGram plugins.

This first SDK layer exposes plugin identity, granted capabilities, and logging.
It deliberately does not pretend to provide Telegram chat or device APIs yet.
"""

from dataclasses import dataclass
from typing import Iterable


class PermissionError(RuntimeError):
    """Raised when a plugin uses a capability the user did not grant."""


@dataclass(frozen=True)
class PluginContext:
    plugin_id: str
    permissions: frozenset[str]

    def has_permission(self, capability: str) -> bool:
        return capability in self.permissions

    def require_permission(self, capability: str) -> None:
        if not self.has_permission(capability):
            raise PermissionError(
                f"Plugin {self.plugin_id!r} does not have {capability!r}"
            )


def create_context(plugin_id: str, permissions: Iterable[str]) -> PluginContext:
    return PluginContext(plugin_id, frozenset(permissions))


def log(message: object) -> None:
    """Write a plugin message to the host process log."""
    print(f"[S1lentGram plugin] {message}")
