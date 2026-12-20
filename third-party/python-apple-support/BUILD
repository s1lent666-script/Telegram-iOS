load("@build_bazel_rules_apple//apple:apple.bzl", "apple_dynamic_xcframework_import")
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")

# The archive is fetched and verified by .github/workflows/build.yml before Bazel runs.
# The XCFramework has iOS device and simulator slices; rules_apple selects the
# matching binary slice for the current target platform.
apple_dynamic_xcframework_import(
    name = "PythonFramework",
    xcframework_imports = glob([
        "Python.xcframework/**",
    ]),
    visibility = ["//visibility:public"],
)

# BeeWare's iOS slice directory is PYTHONHOME: it contains bin/, include/ and lib/.
# Keep the resource paths under Python.xcframework/ios-arm64 so the runtime can
# locate the correct home directory inside this resource bundle.
apple_resource_bundle(
    name = "PythonRuntimeResources",
    bundle_name = "PythonRuntimeResources",
    resources = glob([
        "Python.xcframework/ios-arm64/bin/**",
        "Python.xcframework/ios-arm64/include/**",
        "Python.xcframework/ios-arm64/lib/**",
        "app/**",
    ]),
    visibility = ["//visibility:public"],
)
