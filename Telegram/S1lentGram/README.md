# S1lentGram plugin foundation

This directory tracks the plugin subsystem's design and integration status. The
Swift implementation lives in `submodules/SettingsUI/Sources/S1lentGram/` so
the Settings UI can use it without introducing a dependency from a submodule
back into the app target.

## Current behavior
- Reads Exteragram-style Python `.plugin` files as UTF-8 text.
- Extracts conventional metadata fields: `__id__`, `__name__`, `__version__`,
  `__author__`, `__description__`, `__app_version__`, and `__sdk_version__`.
- Rejects oversized files, invalid identifiers, binary/NUL-containing data,
  and duplicate IDs.
- Stores the original source as inert data and persists install/enable state.
- Provides a native plugin manager screen with document-picker import, an
  installed-plugin list, and an enable/disable toggle.
- Adds the “Управление плагинами” entry to both the classic Settings tab and
  the newer Settings v2 tab.

## Security and compatibility boundary
The importer does not execute Python, DEX, Java, or native code. Android plugins
that depend on Android APIs or Exteragram hooks are not directly executable on
iOS. Each feature needs a reviewed native Swift adapter using an explicit
S1lentGram SDK API.

## Integration status
The plugin implementation is included by the existing SettingsUI Bazel source
glob, and both Settings navigation paths point to the manager screen. The
Bazel build and tests have not yet been run; compilation is not confirmed.
