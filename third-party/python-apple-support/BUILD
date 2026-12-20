load("@build_bazel_rules_apple//apple:apple.bzl", "apple_dynamic_xcframework_import")
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")

# The official BeeWare archive is verified and extracted by the CI workflow.
apple_dynamic_xcframework_import(
    name = "PythonFramework",
    xcframework_imports = glob([
        "Python.xcframework/**",
    ]),
    visibility = ["//visibility:public"],
)

# PYTHONHOME is reconstructed in CI so that the shared stdlib and device
# extension modules appear together in the layout expected by CPython.
apple_resource_bundle(
    name = "PythonRuntimeResources",
    bundle_id = "com.s1lentgram.python.runtime.resources",
    bundle_name = "PythonRuntimeResources",
    structured_resources = glob([
        "PythonHome/**",
    ]),
    visibility = ["//visibility:public"],
)
