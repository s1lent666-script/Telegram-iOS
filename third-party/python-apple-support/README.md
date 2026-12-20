# Embedded CPython for S1lentGram

The CI pipeline downloads the official BeeWare Python 3.11-b13 iOS support archive
and verifies the archive SHA-256 against GitHub's release metadata before extracting it.

The expected Bazel package inputs are:
- `Python.xcframework` for device/simulator framework linking.
- The selected iOS slice's `bin/`, `include/`, and `lib/` directories as app resources.
- `app/` for the host-provided Python import package.

The archive's exact directory layout is validated by the CPython smoke workflow.

## Exteragram-style Python dependencies

The embedded host includes `s1lentgram_dependencies`. Before a plugin is imported,
the runtime reads its literal top-level `__requirements__` list with Python's AST
(no plugin code is executed during metadata parsing), resolves packages from PyPI,
verifies wheel SHA-256 digests, and installs them into the app's writable
`S1lentGram/PythonPackages/site-packages` directory. Dependencies are reference-
counted by plugin and released when a plugin is unloaded.

Supported:
- Python 3.11-compatible universal wheels tagged `*-none-any.whl`.
- Basic PEP 508 package names and version constraints, including compound
  constraints such as `requests>=2.28,<3.0`.
- Simple `python_version`, `sys_platform`, and `platform_system` markers in
  dependency metadata.
- Transitive unconditional dependencies, SHA-256 verification, HTTPS-only
  downloads, bounded archive sizes, and safe ZIP extraction.

Not supported:
- Source distributions, native/binary wheels, platform-specific wheels,
  direct URL requirements, extras, complex environment-marker expressions,
  build backends, and `.pth` startup files.
- Android Java/Xposed libraries or Android-specific Python bridges.

This intentionally mirrors exteraGram's pure-Python package-manager boundary,
not the full `pip` feature set. A dependency that needs compiled native code
must be ported and shipped as a reviewed iOS-compatible framework/module.

## Telegram hooks and native iOS client

The Python compatibility layer is connected to the app's real Telegram pipelines:

- **pre_request_hook** runs before a serialized MTProto request is submitted. The request object exposes `name` and `payload`; `payload` is Base64-encoded TL bytes. A hook may return `HookResult(request=request, strategy=MODIFY)` or `HookResult(strategy=CANCEL)`. Only change serialized payloads when the plugin understands the exact Telegram TL constructor and schema. Request-hook `account` is currently `0` (the Network layer does not expose the account record identifier).
- **post_request_hook** runs after a response or network error. The response exposes the request name and Base64-encoded response bytes. A replacement response payload is passed through the normal TL parser; invalid data can cause the request to fail.
- **on_update_hook** receives each incoming Telegram update constructor name and a bounded structured snapshot of the update fields.
- **on_updates_hook** receives an `Updates` container notification. Update hooks are observational on iOS: they cannot cancel or rewrite authoritative `pts`, `qts`, or `seq` state transitions.

Loaded plugin menu items are exposed in native message, chat, and profile context menus. Callbacks that accept one argument receive a small native context object (for example `message_id`, `peer_id`, `text`, or `peer_title`). Menu callbacks may return a declarative native action.

The `s1lentgram_ios` module and `BasePlugin.client()` provide portable iOS operations. Inside a plugin subclass, use `client = self.client()`:
- `get_platform()`: returns `ios`.
- `get_device_info()`: non-sensitive OS, architecture and Python metadata; requires `device.info`.
- `show_alert(title, message)`: native UIKit alert; requires `system.dialog`.
- `copy_text(text)`: writes to the iOS pasteboard; requires `clipboard.write`.
- `open_url(url)`: opens only `http`, `https`, and `tg` URLs; requires `url.open`.
- `haptic(style)`: UIKit notification/impact feedback; requires `device.haptics`.
- `show_notification(title, body, identifier="")`: schedules an immediate local notification; requires `notifications.post` and also respects the iOS notification authorization prompt/settings.
- `share_text(text)`: opens the native iOS share sheet; requires `share.present`.

The Python facade checks the plugin's granted capability set before creating an action. The Swift host independently checks the persisted grant again immediately before executing the action. An unbound `IOSClient()` fails closed for permission-gated operations; plugin code should use `self.client()`.

Declare required native capabilities in plugin metadata, for example:

```python
__permissions__ = "python.execute,device.info,system.dialog,clipboard.write,url.open,device.haptics,notifications.post,share.present"
```

These are iOS-native compatibility helpers, not Android Java or Xposed emulation. Android-only classes, reflection hooks, and framework internals must be ported to the available iOS APIs rather than imported unchanged.
