import tempfile
import unittest
from pathlib import Path

import check_qml_seam


def write_qml(root: Path, rel: str, text: str) -> Path:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


class QmlSeamTests(unittest.TestCase):
    def test_undeclared_compositor_use_fails_with_file_and_rule(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/foo.qml", "Item { property var w: Kwin.windowList }\n")
            baseline = root / "baseline.txt"
            baseline.write_text("", encoding="utf-8")

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual(1, len(failures))
        self.assertIn("shell/foo.qml:1", failures[0])
        self.assertIn("[compositor-singleton]", failures[0])
        self.assertIn("undeclared", failures[0])

    def test_commented_compositor_use_is_ignored(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/foo.qml", "Item {\n    // Kwin.a\n    /* qdbus6 */\n}\n")
            baseline = root / "baseline.txt"
            baseline.write_text("", encoding="utf-8")

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual([], failures)

    def test_line_comment_does_not_swallow_the_code_after_it(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(
                root,
                "shell/foo.qml",
                "Item {\n    // opens /* here\n    property var a: Kwin.a\n    // */\n}\n",
            )
            baseline = root / "baseline.txt"
            baseline.write_text("", encoding="utf-8")

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual(1, len(failures))
        self.assertIn("shell/foo.qml:3", failures[0])

    def test_url_string_does_not_swallow_the_code_after_it(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(
                root,
                "shell/foo.qml",
                'Item { property string url: "https://example.com"; property var w: Kwin.windowList }\n',
            )
            baseline = root / "baseline.txt"
            baseline.write_text("", encoding="utf-8")

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual(1, len(failures))
        self.assertIn("shell/foo.qml:1", failures[0])
        self.assertIn("[compositor-singleton]", failures[0])

    def test_retired_budget_may_not_grow(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/foo.qml", "Item { property var a: Kwin.a\nproperty var b: Kwin.b }\n")
            baseline = root / "baseline.txt"
            baseline.write_text(
                "compositor-singleton | shell/foo.qml | 1 | retire | legacy use\n",
                encoding="utf-8",
            )

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual(1, len(failures))
        self.assertIn("grew from 1 to 2", failures[0])

    def test_retired_budget_may_shrink(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/foo.qml", "Item { property var a: Kwin.a }\n")
            baseline = root / "baseline.txt"
            baseline.write_text(
                "compositor-singleton | shell/foo.qml | 3 | retire | legacy use\n",
                encoding="utf-8",
            )

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual([], failures)

    def test_adapter_entry_is_exempt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/port/KwinAdapter.qml", "Item { property var a: Kwin.a\nproperty var b: Kwin.b }\n")
            baseline = root / "baseline.txt"
            baseline.write_text(
                "compositor-singleton | shell/port/KwinAdapter.qml | * | adapter | owns KWin calls\n",
                encoding="utf-8",
            )

            failures = check_qml_seam.check(root / "shell", baseline)

        self.assertEqual([], failures)

    def test_update_records_current_counts_with_a_reason(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            write_qml(root, "shell/foo.qml", "Item { property var a: Kwin.windowList }\n")
            baseline = root / "baseline.txt"

            entries = check_qml_seam.update(root / "shell", baseline)

            self.assertEqual(1, len(entries))
            entry = entries[("compositor-singleton", "shell/foo.qml")]
            self.assertEqual("retire", entry.disposition)
            self.assertTrue(entry.reason.startswith("retire:"))
            self.assertIn("shell/foo.qml", baseline.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
