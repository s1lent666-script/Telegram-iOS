"""Portable Exteragram-style client facade backed by native iOS host actions.

The facade intentionally exposes only documented, permission-gated operations.
It never exposes UIKit objects, filesystem access, arbitrary selectors or Telegram
internal objects to Python plugins.
"""
import platform
from urllib.parse import urlparse


class IOSPermissionError(PermissionError):
    """Raised when a plugin has not been granted a native iOS capability."""


def _action(name, permission=None, **values):
    result = {"__s1lentgram_native_action__": name}
    if permission:
        result["required_permission"] = permission
    result.update(values)
    return result


class IOSClient:
    """Small iOS replacement for common Exteragram client helpers."""

    def __init__(self, plugin=None, account=None):
        self.plugin = plugin
        self.account = account

    def _require(self, capability):
        if self.plugin is None:
            raise IOSPermissionError("Use BasePlugin.client() to access permission-gated iOS APIs")
        permissions = frozenset(getattr(self.plugin, "_plugin_permissions", ()))
        if capability not in permissions:
            raise IOSPermissionError(
                f"Plugin {getattr(self.plugin, '_plugin_id', '<unknown>')!r} "
                f"does not have {capability!r}"
            )

    def get_platform(self):
        return "ios"

    def get_device_info(self):
        self._require("device.info")
        return {
            "platform": "ios",
            "system": platform.system(),
            "release": platform.release(),
            "machine": platform.machine(),
            "python_version": platform.python_version(),
            "implementation": platform.python_implementation(),
        }

    def show_alert(self, title, message):
        self._require("system.dialog")
        return _action("show_alert", "system.dialog", title=str(title)[:120], message=str(message)[:2000])

    def copy_text(self, text):
        self._require("clipboard.write")
        return _action("copy_text", "clipboard.write", text=str(text)[:100000])

    def open_url(self, url):
        self._require("url.open")
        value = str(url).strip()
        parsed = urlparse(value)
        if parsed.scheme.lower() not in ("https", "http", "tg") or not parsed.netloc:
            raise ValueError("Only http, https and tg links can be opened")
        return _action("open_url", "url.open", url=value[:2048])

    def haptic(self, style="medium"):
        self._require("device.haptics")
        allowed = {"light", "medium", "heavy", "soft", "rigid", "success", "warning", "error"}
        if style not in allowed:
            raise ValueError("Unsupported haptic style")
        return _action("haptic", "device.haptics", style=style)

    def show_notification(self, title, body, identifier=""):
        self._require("notifications.post")
        return _action(
            "show_notification",
            "notifications.post",
            title=str(title)[:120],
            body=str(body)[:2000],
            identifier=str(identifier)[:80],
        )

    def share_text(self, text):
        self._require("share.present")
        return _action("share_text", "share.present", text=str(text)[:100000])


def get_platform():
    return "ios"


def client(plugin=None, account=None):
    """Create a plugin-bound client facade. Prefer BasePlugin.client()."""
    return IOSClient(plugin=plugin, account=account)


# Unbound by design: permission-gated calls fail closed. Use self.client()
# inside a BasePlugin subclass so the host can validate the plugin's grants.
ios = IOSClient()
