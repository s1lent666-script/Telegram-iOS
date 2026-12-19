#!/usr/bin/env python3
"""Create runner-local, self-signed provisioning profiles for an unsigned IPA build.

The checked-in fake profiles are test fixtures and may expire. This script preserves
their app identifiers and entitlements, refreshes only ExpirationDate, replaces
DeveloperCertificates with the repository's SelfSigned certificate, and CMS-signs
the resulting profiles. It writes only to the supplied output directory.
"""
import argparse
import base64
import datetime
import os
import plistlib
import shutil
import tempfile

from BuildEnvironment import run_executable_with_output
from GenerateProfiles import (
    get_certificate_base64_from_p12,
    get_signing_identity_from_p12,
    setup_temp_keychain,
)


def renew_profile(source, destination, certificate_data, signing_identity, keychain_name, expiration):
    decoded = run_executable_with_output(
        "security", arguments=["cms", "-D", "-i", source], check_result=True
    )
    profile = plistlib.loads(decoded.encode("utf-8"))
    profile["ExpirationDate"] = expiration
    profile["DeveloperCertificates"] = [base64.b64decode(certificate_data)]
    profile.pop("DER-Encoded-Profile", None)

    os.makedirs(os.path.dirname(destination), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".plist", delete=False) as handle:
        temporary_plist = handle.name
        handle.write(plistlib.dumps(profile, fmt=plistlib.FMT_XML, sort_keys=False))

    try:
        run_executable_with_output(
            "security",
            arguments=[
                "cms", "-S", "-k", keychain_name, "-N", signing_identity,
                "-i", temporary_plist, "-o", destination,
            ],
            check_result=True,
        )
        verified = run_executable_with_output(
            "security", arguments=["cms", "-D", "-i", destination], check_result=True
        )
        verified_profile = plistlib.loads(verified.encode("utf-8"))
        if verified_profile.get("ExpirationDate") != expiration:
            raise RuntimeError("Renewed profile expiration did not verify: " + source)
    finally:
        os.unlink(temporary_plist)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, help="Original fake-codesigning directory")
    parser.add_argument("--output", required=True, help="Runner-local output directory")
    args = parser.parse_args()

    source_profiles = os.path.join(args.source, "profiles")
    source_certs = os.path.join(args.source, "certs")
    p12_path = os.path.join(source_certs, "SelfSigned.p12")
    if not os.path.isfile(p12_path):
        raise SystemExit("Missing test signing identity: " + p12_path)

    output_profiles = os.path.join(args.output, "profiles")
    output_certs = os.path.join(args.output, "certs")
    os.makedirs(output_profiles, exist_ok=True)
    os.makedirs(output_certs, exist_ok=True)

    for name in os.listdir(source_certs):
        path = os.path.join(source_certs, name)
        if os.path.isfile(path) and name.endswith((".p12", ".cer")):
            shutil.copy2(path, os.path.join(output_certs, name))

    profile_names = [
        name for name in os.listdir(source_profiles) if name.endswith(".mobileprovision")
    ]
    if not profile_names:
        raise SystemExit("No fake provisioning profiles found in " + source_profiles)

    expiration = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=3650)).replace(microsecond=0).replace(tzinfo=None)
    certificate_data = get_certificate_base64_from_p12(p12_path, "")
    signing_identity = get_signing_identity_from_p12(p12_path, "")
    if not signing_identity:
        raise SystemExit("Could not read the SelfSigned.p12 signing identity")

    keychain_name = setup_temp_keychain(p12_path, "")
    # Keep this keychain available for the subsequent Bazel build. The renewed
    # profiles list the SelfSigned certificate as their DeveloperCertificates;
    # deleting the keychain here removes the matching private-key identity before
    # rules_apple processes and signs extension bundles (for example IntentsExtension).
    for name in sorted(profile_names):
        renew_profile(
            os.path.join(source_profiles, name),
            os.path.join(output_profiles, name),
            certificate_data,
            signing_identity,
            keychain_name,
            expiration,
        )
        print("Renewed runner-local profile: " + name)

    print("Created {} temporary profiles; retained signing keychain for the build.".format(len(profile_names)))


if __name__ == "__main__":
    main()
