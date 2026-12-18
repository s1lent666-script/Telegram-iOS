# S1lentGram plugin foundation

This directory contains the first iOS-native foundation for importing plugin packages.

## Current behavior
- Reads Exteragram-style Python .plugin files as UTF-8 text.
- Extracts conventional metadata fields: __id__, __name__, __version__, __author__,
  __description__, __app_version__, and __sdk_version__.
- Rejects oversized files, invalid identifiers, binary/NUL-containing data, and duplicate IDs.
- Stores the original source as inert data and persists install/enable state.

## Security and compatibility boundary
The importer does not execute Python, DEX, Java, or native code. Android plugins that
depend on Android APIs or Exteragram hooks are not directly executable on iOS. Each feature
needs a reviewed native Swift adapter using an explicit S1lentGram SDK API.

## Integration status
These source files are staged on the s1lentgram/plugin-foundation branch. They are not yet
referenced by Telegram Bazel targets and are not yet exposed in Telegram Settings.
A build and tests on the supported macOS/Xcode toolchain are still required.
