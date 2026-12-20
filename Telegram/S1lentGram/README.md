# S1lentGram plugin foundation

This directory tracks the plugin subsystem's design and integration status. The
Swift implementation lives in `submodules/SettingsUI/Sources/S1lentGram/` so
the Settings UI can use it without introducing a dependency from a submodule
back into the app target.

## Current behavior
- Reads Exteragram-style Python `.plugin` files as UTF-8 text.
- Extracts conventional metadata fields: `__id__`, `__name__`, `__version__`,
  `__author__`, `__description__`, `__app_version__`, and `__sdk_version__`.
- Accepts only `.plugin` files in the manager; rejects oversized files, invalid
  identifiers, missing required metadata, binary/NUL-containing data, and duplicate IDs.
- Uses the document picker's security-scoped URL while importing and checks the
  file size before reading its contents.
- Stores the original source as inert data and persists install/enable state.
- Provides a native plugin manager screen with document-picker import, an
  installed-plugin list, an enable/disable toggle, deletion confirmation, and
  Russian-language validation/storage errors.
- Adds the “Управление плагинами” entry to both the classic Settings tab and
  the newer Settings v2 tab.
- Defines a native Swift plugin SDK with stable capability identifiers,
  explicit permission contexts, lifecycle methods, and a small typed event API.
- Provides an actor-isolated runtime that registers compiled native modules,
  starts enabled modules only when all requested capabilities are granted,
  stops modules when disabled, and routes typed events only to active modules
  with the chat-event capability.
- Includes runtime regression tests for startup, event delivery, permission
  denial, and stopping a module after it is disabled.

## Security and compatibility boundary
The importer does not execute Python, DEX, Java, or arbitrary native code.
Plugin identifiers are validated again before enable/disable and removal
operations, so malformed IDs cannot be used to form paths outside the plugin
directory. Android plugins that depend on Android APIs or Exteragram hooks are
not directly executable on iOS. Each feature needs a reviewed native Swift
adapter using the S1lentGram SDK. Native implementations must be compiled into
the signed app; imported script files remain inert. The runtime does not use
dynamic library loading or evaluate downloaded code. The current event API is
a typed foundation; it still needs to be connected to actual Telegram lifecycle
and chat callbacks, and UI/settings extension points are not yet implemented.

## Integration status
The plugin implementation is included by the existing SettingsUI Bazel source
glob, and both Settings navigation paths point to the manager screen. The test
target currently contains nine authored regression tests covering metadata
parsing, identifier and size validation, path-traversal rejection, store
install/toggle/remove behavior, and explicit capability grants/denials. The
tests have not been executed. The Bazel
build has not yet run; compilation and IPA generation are not confirmed.
