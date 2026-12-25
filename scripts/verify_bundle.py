#!/usr/bin/env python3
"""Fail closed if a built app/IPA does not contain a runnable native keyboard target.

No Apple account, device, certificate, Xcode, or third-party dependency required.
Built product assertions are not an app launch, code-signature validation, or a
claim that a device IPA can be installed.
"""
from __future__ import annotations
import argparse
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import sys
import zipfile


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


class Bundle:
    """Uniform directory and IPA-file access, without unpacking archive paths."""

    def __init__(self, path: Path):
        self.path = path
        self.zip = zipfile.ZipFile(path) if path.is_file() else None
        if self.zip:
            names = self.zip.namelist()
            require(len(names) == len(set(names)), "Duplicate paths in IPA")
            require(self.zip.testzip() is None, "IPA CRC/integrity failure")
            for n in names:
                p = PurePosixPath(n)
                require(not p.is_absolute() and ".." not in p.parts and "\\" not in n, "Invalid IPA member path")
            self.prefix = "Payload/AIKeyboard.app/"
            apps = {n.split("/")[1] for n in names if n.startswith("Payload/") and len(n.split("/")) > 2 and n.split("/")[1].endswith(".app")}
            require(apps == {"AIKeyboard.app"}, "IPA must contain exactly Payload/AIKeyboard.app")
            self.names = {n[len(self.prefix):] for n in names if n.startswith(self.prefix)}
        else:
            require(path.is_dir() and path.name == "AIKeyboard.app", "Expected built AIKeyboard.app directory")
            self.prefix = ""
            self.names = {p.relative_to(path).as_posix() for p in path.rglob("*")}

    def read(self, name: str) -> bytes:
        require(name in self.names, f"Missing {name}")
        if self.zip:
            data = self.zip.read(self.prefix + name)
        else:
            data = (self.path / name).read_bytes()
        require(bool(data), f"Empty {name}")
        return data

    def plist(self, name: str) -> dict:
        data = plistlib.loads(self.read(name))
        require(isinstance(data, dict), f"{name} is not a plist dictionary")
        return data

    def close(self):
        if self.zip:
            self.zip.close()


MACHO_MAGICS = {b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf", b"\xcf\xfa\xed\xfe",
                b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca", b"\xca\xfe\xba\xbf", b"\xbf\xba\xfe\xca"}


def verify(bundle: Bundle, platform: str, unsigned: bool) -> tuple[str, str]:
    extension_root = "PlugIns/KeyboardExtension.appex/"
    host = bundle.plist("Info.plist")
    extension = bundle.plist(extension_root + "Info.plist")
    for root, pl, expected_type in (("", host, "APPL"), (extension_root, extension, "XPC!")):
        desc = root or "host"
        require(pl.get("CFBundlePackageType") == expected_type, f"{desc}: wrong package type")
        require(platform in pl.get("CFBundleSupportedPlatforms", []), f"{desc}: expected built target platform {platform}")
        executable = pl.get("CFBundleExecutable")
        require(isinstance(executable, str) and re.fullmatch(r"[A-Za-z0-9._-]+", executable) is not None, f"{desc}: invalid executable")
        require(bundle.read(root + executable)[:4] in MACHO_MAGICS, f"{desc}: executable is not Mach-O")
        bundle_id = pl.get("CFBundleIdentifier")
        require(isinstance(bundle_id, str) and re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle_id) is not None, f"{desc}: malformed or unexpanded bundle ID")
        for k in ("CFBundleVersion", "CFBundleShortVersionString"):
            val = pl.get(k)
            require(isinstance(val, str) and bool(val) and "$(" not in val, f"{desc}: missing/unexpanded {k}")
        if unsigned:
            require(root + "embedded.mobileprovision" not in bundle.names, f"{desc}: found provisioning profile in supposedly unsigned artifact")
            require(root + "_CodeSignature/CodeResources" not in bundle.names, f"{desc}: found resource signature in supposedly unsigned artifact")
    host_id, extension_id = host["CFBundleIdentifier"], extension["CFBundleIdentifier"]
    require(extension_id.startswith(host_id + "."), "Keyboard extension ID must be prefixed by host bundle ID")
    for k in ("CFBundleVersion","CFBundleShortVersionString"):
        require(host[k] == extension[k], f"Host/extension {k} mismatch")
    spec = extension.get("NSExtension", {})
    require(spec.get("NSExtensionPointIdentifier") == "com.apple.keyboard-service", "Not a system keyboard extension")
    principal = spec.get("NSExtensionPrincipalClass", "")
    require(isinstance(principal, str) and "$(" not in principal and principal.split(".")[-1] == "KeyboardViewController",
            "Keyboard extension principal class is invalid or unexpanded")
    attrs = spec.get("NSExtensionAttributes", {})
    require(isinstance(attrs.get("RequestsOpenAccess"), bool), "Keyboard RequestsOpenAccess must explicitly be a boolean")
    return host_id, extension_id


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("bundle", type=Path)
    p.add_argument("--platform", choices=("iPhoneOS", "iPhoneSimulator"), required=True)
    p.add_argument("--unsigned", action="store_true", help="reject bundled provisioning profiles/resource signatures")
    args = p.parse_args(argv)
    bundle = None
    try:
        bundle = Bundle(args.bundle)
        host, ext = verify(bundle, args.platform, args.unsigned)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, plistlib.InvalidFileException, zipfile.BadZipFile) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        return 1
    finally:
        if bundle:
            bundle.close()
    print(f"PASS: {args.platform} built app {host} + embedded keyboard {ext}.")
    if args.unsigned:
        print("No bundled Apple provisioning profiles/resource signatures; still requires proper signing before installation.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
