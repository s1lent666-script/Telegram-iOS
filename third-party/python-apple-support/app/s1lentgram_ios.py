"""Portable Exteragram-style client facade backed by native iOS host actions.

Read-only platform metadata is available directly. UI/device operations return
validated action descriptors which the native host executes after permission checks.
"""
import platform
import sys
from urllib.parse import urlparse


def _action(name, permission=None, **values):
    result = {"__s1lentgram_native_action__": name}
    if permission:
        result["required_permission"] = permission
    result.update(values)
    return result


def get_platform():
    return "ios"


def get_device_info():
    return {
        "platform": "ios",
        "system": platform.system(),
        "release": platform.release(),
        "machine": platform.machine(),
        "python_version": platform.python_version(),
        "implementation": platform.python_implementation(),
    }


def show_alert(title, message):
    return _action("show_alert", title=str(title)[:120], message=str(message)[:2000])


def copy_text(text):
    return _action("copy_text", "clipboard.write", text=str(text)[:100000])


def open_url(url):
    value = str(url).strip()
    parsed = urlparse(value)
    if parsed.scheme.lower() not in ("https", "http", "tg") or not parsed.netloc:
        raise ValueError("Only http, https and tg links can be opened")
    return _action("open_url", "url.open", url=value[:2048])


def haptic(style="medium"):
    allowed = {"light", "medium", "heavy", "soft", "rigid", "success", "warning", "error"}
    if style not in allowed:
        raise ValueError("Unsupported haptic style")
    return _action("haptic", "device.haptics", style=style)


class IOSClient:
    """Small iOS replacement for common Exteragram client helpers."""

    def __init__(self, plugin=None, account=None):
        self.plugin = plugin
        self.account = account

    def get_platform(self):
        return get_platform()

    def get_device_info(self):
        return get_device_info()

    def show_alert(self, title, message):
        return show_alert(title, message)

    def copy_text(self, text):
        return copy_text(text)

    def open_url(self, url):
        return open_url(url)

    def haptic(self, style="medium"):
        return haptic(style)


ios = IOSClient()
