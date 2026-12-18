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
- Stores the original source as inert data and persists install/enable state.
- Provides a native plugin manager screen with document-picker import, an
  installed-plugin list, an enable/disable toggle, deletion confirmation, and
  Russian-language validation/storage errors.
- Adds the “Управление плагинами” entry to both the classic Settings tab and
  the newer Settings v2 tab.

## Security and compatibility boundary
The importer does not execute Python, DEX, Java, or native code. Android plugins
that depend on Android APIs or Exteragram hooks are not directly executable on
iOS. Each feature needs a reviewed native Swift adapter using an explicit
S1lentGram SDK API.

## Integration status
The plugin implementation is included by the existing SettingsUI Bazel source
glob, and both Settings navigation paths point to the manager screen. The test target currently contains seven regression tests covering metadata parsing,
identifier and size validation, and store install/toggle/remove behavior. The tests
have been authored but not executed. The Bazel build has not yet run; compilation
and IPA generation are not confirmed.


### Storage path hardening

Stored plugin identifiers are revalidated before enable/disable and removal operations. This prevents malformed persisted records or caller-supplied identifiers from escaping the plugin storage directory. A regression test covers path-traversal identifiers. The seven tests are authored but have not yet been executed in CI.
