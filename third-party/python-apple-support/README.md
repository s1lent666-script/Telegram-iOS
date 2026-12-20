# Embedded CPython for S1lentGram

The CI pipeline downloads the official BeeWare Python 3.11-b13 iOS support archive
and verifies the archive SHA-256 against GitHub's release metadata before extracting it.

The expected Bazel package inputs are:
- `Python.xcframework` for device/simulator framework linking.
- The selected iOS slice's `bin/`, `include/`, and `lib/` directories as app resources.
- `app/` for the host-provided Python import package.

The archive's exact directory layout is validated by the CPython smoke workflow.
