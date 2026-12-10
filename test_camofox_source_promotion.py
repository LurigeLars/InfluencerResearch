"""Offline regression checks for immutable Camofox fork promotion."""
from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import propose_camofox_source_update as promote

OLD = "a" * 40
NEW = "b" * 40


class CamofoxSourcePromotionTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.pin = root / "fork.json"
        self.sync = root / "sync.py"
        self.test = root / "runtime.test.py"
        self.readme = root / "README.md"
        self.pin.write_text(json.dumps({"repository": "LurigeLars/camofox-browser", "commit": OLD}))
        for path in (self.sync, self.test, self.readme):
            path.write_text(f"Reviewed source {OLD}.\n")
        self.paths = {
            "PIN": self.pin,
            "SYNC": self.sync, "TEST": self.test, "README": self.readme,
            "ROOT": root,
        }
        patcher = patch.multiple(promote, **self.paths)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_replaces_all_reviewed_source_references_only(self):
        self.assertTrue(promote.update_pin(NEW))
        self.assertFalse(promote.update_pin(NEW))
        self.assertEqual(json.loads(self.pin.read_text())["commit"], NEW)
        for path in (self.sync, self.test, self.readme):
            self.assertIn(NEW, path.read_text())
            self.assertNotIn(OLD, path.read_text())

    def test_rejects_bad_sha_without_modifying_files(self):
        original = self.pin.read_text()
        with self.assertRaises(ValueError):
            promote.update_pin("master")
        self.assertEqual(self.pin.read_text(), original)

    def test_rejects_foreign_repository_without_writes(self):
        self.pin.write_text(json.dumps({"repository": "jo-inc/camofox-browser", "commit": OLD}))
        original = self.pin.read_text()
        with self.assertRaises(ValueError):
            promote.update_pin(NEW)
        self.assertEqual(self.pin.read_text(), original)
        self.assertIn(OLD, self.sync.read_text())

if __name__ == "__main__":
    unittest.main()
