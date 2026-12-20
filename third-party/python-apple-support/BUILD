load("@build_bazel_rules_apple//apple:apple.bzl", "apple_dynamic_xcframework_import")
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")

# The official BeeWare archive is verified and extracted by the CI workflow.
# The imported XCFramework selects the matching device/simulator binary slice.
apple_dynamic_xcframework_import(
    name = "PythonFramework",
    xcframework_imports = glob([
        "Python.xcframework/**",
    ]),
    visibility = ["//visibility:public"],
)

# Preserve the directory hierarchy required by CPython's standard library and
# its platform-specific extension modules. The runtime sets PYTHONHOME to the
# Python.xcframework root inside this bundle.
apple_resource_bundle(
    name = "PythonRuntimeResources",
    bundle_id = "com.s1lentgram.python.runtime.resources",
    bundle_name = "PythonRuntimeResources",
    structured_resources = glob([
        "Python.xcframework/lib/python3.11/**",
        "Python.xcframework/ios-arm64/lib-arm64/python3.11/lib-dynload/**",
        "Python.xcframework/ios-arm64_x86_64-simulator/lib-*/python3.11/lib-dynload/**",
        "app/**",
    ]),
    visibility = ["//visibility:public"],
)
