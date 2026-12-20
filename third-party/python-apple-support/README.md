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
