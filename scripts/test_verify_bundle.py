#!/usr/bin/env python3
"""Deterministic verifier tests using fake product trees, not iOS binaries."""
from pathlib import Path
import plistlib
import tempfile
import unittest
import zipfile
from verify_bundle import Bundle, verify


class StructureChecks(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.app = Path(self.tmp.name) / "AIKeyboard.app"
        self.extension = self.app / "PlugIns/KeyboardExtension.appex"
        self.extension.mkdir(parents=True)
        for path, kind, package, executable in (
            (self.app, "", "APPL", "AIKeyboard"),
            (self.extension, ".KeyboardExtension", "XPC!", "KeyboardExtension"),
        ):
            info = {
                "CFBundleIdentifier": "com.rivalic.aikeyboard" + kind,
                "CFBundleSupportedPlatforms": ["iPhoneOS"],
                "CFBundleExecutable": executable,
                "CFBundlePackageType": package,
                "CFBundleVersion": "1",
                "CFBundleShortVersionString": "1.0",
            }
            if kind:
                info["NSExtension"] = {
                    "NSExtensionPointIdentifier": "com.apple.keyboard-service",
                    "NSExtensionPrincipalClass": "KeyboardExtension.KeyboardViewController",
                    "NSExtensionAttributes": {"RequestsOpenAccess": False},
                }
            (path / executable).write_bytes(b"\xcf\xfa\xed\xfeFAKE_FIXTURE_NOT_AN_EXECUTABLE")
            (path / "Info.plist").write_bytes(plistlib.dumps(info))

    def tearDown(self):
        self.tmp.cleanup()

    def validate(self, path=None, platform="iPhoneOS"):
        bundle = Bundle(path or self.app)
        try:
            return verify(bundle, platform, True)
        finally:
            bundle.close()

    def test_valid_tree_fixture(self):
        self.assertEqual(self.validate(), ("com.rivalic.aikeyboard", "com.rivalic.aikeyboard.KeyboardExtension"))

    def test_ipa_fixture(self):
        ipa = Path(self.tmp.name) / "test.ipa"
        with zipfile.ZipFile(ipa, "w") as z:
            for p in self.app.rglob("*"):
                if p.is_file():
                    z.write(p, "Payload/AIKeyboard.app/" + str(p.relative_to(self.app)))
        self.assertEqual(self.validate(ipa)[1], "com.rivalic.aikeyboard.KeyboardExtension")

    def test_missing_extension(self):
        (self.extension / "Info.plist").unlink()
        with self.assertRaisesRegex(ValueError, "Missing"):
            self.validate()

    def test_wrong_platform(self):
        with self.assertRaisesRegex(ValueError, "platform"):
            self.validate(platform="iPhoneSimulator")

    def test_extension_version_mismatch(self):
        p = self.extension / "Info.plist"
        data = plistlib.loads(p.read_bytes()); data["CFBundleVersion"] = "2"; p.write_bytes(plistlib.dumps(data))
        with self.assertRaisesRegex(ValueError, "mismatch"):
            self.validate()

    def test_unexpanded_principal(self):
        p = self.extension / "Info.plist"
        data = plistlib.loads(p.read_bytes())
        data["NSExtension"]["NSExtensionPrincipalClass"] = "$(PRODUCT_MODULE_NAME).KeyboardViewController"
        p.write_bytes(plistlib.dumps(data))
        with self.assertRaisesRegex(ValueError, "principal class"):
            self.validate()

    def test_wrong_bundle_id_prefix(self):
        p = self.extension / "Info.plist"
        data = plistlib.loads(p.read_bytes()); data["CFBundleIdentifier"] = "com.other.keyboard"; p.write_bytes(plistlib.dumps(data))
        with self.assertRaisesRegex(ValueError, "prefixed"):
            self.validate()

    def test_profile_rejected(self):
        (self.extension / "embedded.mobileprovision").write_text("fixture")
        with self.assertRaisesRegex(ValueError, "provisioning"):
            self.validate()

    def test_invalid_executable(self):
        (self.app / "AIKeyboard").write_bytes(b"not a compiled executable")
        with self.assertRaisesRegex(ValueError, "Mach-O"):
            self.validate()


if __name__ == "__main__":
    unittest.main(verbosity=2)
