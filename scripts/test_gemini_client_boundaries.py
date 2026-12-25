#!/usr/bin/env python3
"""Narrow source-level regressions for iOS boundaries that portable Swift can't exercise.
Not a substitute for testing an actual signed keyboard and iOS paste permissions."""
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
def src(p): return (ROOT/p).read_text()
class BridgeBoundaryTests(unittest.TestCase):
    def test_local_keychain_only(self):
        vault=src("Shared/BridgeVault.swift")
        self.assertIn("kSecAttrAccessibleWhenUnlockedThisDeviceOnly",vault)
        self.assertIn("kSecAttrSynchronizable as String: false",vault)
        self.assertNotIn("kSecAttrAccessGroup",vault)
        self.assertNotIn("UserDefaults.",vault)
        self.assertNotIn("print(",vault)
    def test_clipboard_only_for_deliberate_setup(self):
        host=src("AIKeyboard/Views/GeminiSetupSection.swift")
        self.assertIn('Button("Copy setup for keyboard',host)
        self.assertIn(".localOnly: true, .expirationDate: transfer.expires",host)
        self.assertIn("SecureField(",host)
        controller=src("KeyboardExtension/KeyboardViewController.swift")
        self.assertEqual(controller.count("UIPasteboard.general"),1)
        paste=controller.split("private func pasteSetup()",1)[1].split("private func beginCloud(",1)[0]
        self.assertIn("pb.data(forPasteboardType: BridgeTransfer.pasteType)",paste)
        self.assertIn("pb.changeCount == stamp",paste)
        self.assertIn("case 0: pasteSetup()",controller)
        self.assertNotIn("UIPasteboard.general.string",host+controller)
    def test_transport_entry_gates_and_no_automatic_sends(self):
        c=src("KeyboardExtension/KeyboardViewController.swift")
        send=c.split("private func send(_ request: CloudRequest)",1)[1].split("// MARK:",1)[0]
        self.assertIn("capture() == request.target.anchor",send)
        self.assertIn("configuredBridge() == request.bridge",send)
        self.assertEqual(c.count("WritingService().suggestion("),1)
        self.assertEqual(c.count("WritingService().alternatives("),1)
        self.assertIn("case .alternatives(let mode):",send)
        self.assertIn("plan.appendOnly ? .suffix : request.target.kind",c)
        self.assertEqual(c.count("send(request)"),1)
        self.assertIn("case .confirm(let request):",c)
        trans=src("KeyboardExtension/AI/WritingService.swift")
        self.assertIn("willPerformHTTPRedirection",trans)
        self.assertIn("completionHandler(nil)",trans)
        self.assertNotIn("generativelanguage.googleapis.com",trans)
        self.assertNotIn("x-goog-api-key",trans.lower())
if __name__=="__main__": unittest.main()
