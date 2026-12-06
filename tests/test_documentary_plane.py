import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


FRAMEWORK = Path(__file__).resolve().parents[1]
NAME = "REQUIREMENTS_DIFF_v1.1-SAMPLE.md"
NEXT = "REQUIREMENTS_DIFF_v1.2-SAMPLE.md"
CORRECTIVE = "authorities/impl/IMPL-2-CORRECTIVE.md"
DIRECTION = "authorities/directions/DIRECTION-SAMPLE.md"


def install_fixture(target):
    a = target / "authorities"
    templates = FRAMEWORK / "templates"
    shutil.copytree(FRAMEWORK / "flow-of-work-contract", a / "flow-of-work-contract")
    shutil.copytree(FRAMEWORK / "manual", a / "manual")
    (target / "tools").mkdir()
    shutil.copy2(FRAMEWORK / "tools/flowctl.sh", target / "tools")
    for name in ("CODE-BOOTSTRAP.md", "CODE-WORKFLOW-CONTRACT.md"):
        shutil.copy2(FRAMEWORK / name, target / name)
    for name in ("baseline", "interactions", "directions", "diffs", "impl", "reviews", "campaigns"):
        (a / name).mkdir()
    for source, dest in (
        ("AUTHORITY-INDEX.md", "index.md"),
        ("VISION-TEMPLATE.md", "directions/VISION-TEMPLATE.md"),
        ("TRACEABILITY_MATRIX.md", "TRACEABILITY_MATRIX.md"),
        ("REQUIREMENTS-DIFF-INDEX-TEMPLATE.md", "diffs/REQUIREMENTS_DIFF_INDEX.md"),
        ("REQUIREMENTS-DIFF-TEMPLATE.md", "diffs/REQUIREMENTS-DIFF-TEMPLATE.md"),
        ("IMPL-INDEX.md", "impl/IMPL-INDEX.md"),
        ("IMPL-TEMPLATE.md", "impl/IMPL-TEMPLATE.md"),
        ("REVIEW-INDEX-TEMPLATE.md", "reviews/REVIEW-INDEX.md"),
        ("REVIEW-TEMPLATE.md", "reviews/REVIEW-TEMPLATE.md"),
        ("TEST-CAMPAIGN-INDEX-TEMPLATE.md", "campaigns/TEST-CAMPAIGN-INDEX.md"),
        ("TEST-CAMPAIGN-TEMPLATE.md", "campaigns/TEST-CAMPAIGN-TEMPLATE.md"),
        ("TEST-ENVIRONMENT-STARTUP-TEMPLATE.md", "campaigns/TEST-ENVIRONMENT-STARTUP.md"),
    ):
        shutil.copy2(templates / source, a / dest)
    for name in ("baseline", "interactions"):
        (a / name / "index.md").write_text(f"# {name.title()}\n", encoding="utf-8")
    (a / "directions/vision.md").write_text(
        "# Fixture vision\n\n"
        "## Problem And Audience\nMaintainers need a clear origin for work.\n\n"
        "## Intended Outcome\nStart each change from a recorded scope.\n\n"
        "## Responsibility Boundaries\nThe operator decides intent.\n\n"
        "## Alternatives And Tradeoffs\nUse plain notes for one-off work.\n\n"
        "## Design Criterion\nDoes it remove duplicate state?\n\n"
        "## Observable Success\nA clean checkout can recover its scope.\n",
        encoding="utf-8",
    )
    (a / "directions/index.md").write_text(
        "# Directions\n\n## Vision\n\n- [[directions/vision]]\n- [[directions/VISION-TEMPLATE]]\n",
        encoding="utf-8",
    )
    agent = (templates / "AGENT-TEMPLATE.md").read_text(encoding="utf-8")
    agent = re.sub(r"\nIf `PROJECT-OVERLAY.md`.*?\n---", "\n\n---", agent, count=1, flags=re.S)
    (target / "AGENT.md").write_text(agent.replace("[Project Name]", "Fixture"), encoding="utf-8")
    overlay = (templates / "PROJECT-OVERLAY.md").read_text(encoding="utf-8")
    overlay = overlay.replace("[Project Name]", "Fixture").replace("[actual path]", "default")
    for field, value in {
        "Adoption mode": "greenfield", "Adoption procedure": "starter_guided",
        "Conversation language": "English", "Documentation language": "English",
        "Manual bootstrap status": "completed", "Manual readiness level": "operational",
        "Manual override acknowledged": "no", "Code bootstrap mode": "not_required",
        "Code bootstrap status": "not_required", "Code bootstrap source type": "none",
        "Code bootstrap requested output": "not_required",
    }.items():
        overlay = re.sub(r"(?m)^\*\*" + field + r":\*\* .*", f"**{field}:** {value}", overlay)
    (a / "PROJECT-OVERLAY.md").write_text(overlay, encoding="utf-8")


def git(root, *args):
    return subprocess.check_output(
        ["git", "-c", "user.name=Flow fixture", "-c", "user.email=fixture@example.invalid",
         "-c", "core.hooksPath=/dev/null", *args], cwd=root,
    )


def mark_head(root, name=NAME):
    diffs = root / "authorities/diffs"
    (diffs / name).write_text("# A fixture diff\n", encoding="utf-8")
    index = diffs / "REQUIREMENTS_DIFF_INDEX.md"
    text = index.read_text(encoding="utf-8")
    text = re.sub(r"(?m)^\| Active diff \| .* \|$", f"| Active diff | {name} |", text)
    text = text.replace("| Active state | none |", "| Active state | active head |")
    text = text.replace(
        "| none | none | none | No active or historical diffs have been registered yet |",
        f"| {name} | sample | active head | Sample |",
    )
    index.write_text(text, encoding="utf-8")


class DocumentaryPlaneTest(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory(prefix="documentary-plane-")
        self.addCleanup(private.cleanup)
        self.root = (Path(private.name) / "base fixture").resolve()
        install_fixture(self.root)
        self.index = self.root / "authorities/diffs/REQUIREMENTS_DIFF_INDEX.md"
        self.cli = (
            ("/bin/bash", str(self.root / "tools/flowctl.sh")),
            ("python3", "-B", str(FRAMEWORK / "tools/flowctl.py")),
        )

    def change(self, path, old, new):
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def both(self, args, expected=None, error=None):
        results = []
        for cli in self.cli:
            with self.subTest(cli=cli[0], args=args):
                result = subprocess.run([*cli, *args], cwd=self.root, capture_output=True, timeout=30)
                out = (result.stdout + result.stderr).decode()
                self.assertEqual(result.returncode, 1 if error else 0, out)
                if expected or error:
                    self.assertIn(expected or error, out)
                results.append(result.stdout)
        return results

    def test_idle_without_plugin_and_handoff(self):
        self.both(("doctor", ".", "--mode", "workspace"), "errors=0 warnings=0")
        self.both(("handoff", "."), "errors=0 warnings=0")
        self.both(("handoff", ".", "--impl", "authorities/impl/IMPL-TEMPLATE.md"), "errors=0 warnings=0")
        self.both(("check", "catalog", "."), "errors=0 warnings=0")
        self.both(("state", "."), "Route: idle")
        views = self.both(("context", "."), "route\0idle\0")
        self.assertEqual(*views)
        self.assertNotIn(b"packet\0", views[0])
        self.assertIn(f"vision\0{self.root / 'authorities/directions/vision.md'}\0".encode(), views[0])
        self.assertNotIn(b"Maintainers need a clear origin for work.", views[0])

    def test_direction_is_selected_and_manual_bootstrap_has_precedence(self):
        path = self.root / DIRECTION
        path.write_text("# Fixture direction\n", encoding="utf-8")
        self.change(self.index, "| Direction in definition | none |", f"| Direction in definition | {DIRECTION} |")
        self.both(("route", "."), "Route: direction-definition")
        views = self.both(("context", "."), f"document\0{path}\0")
        self.assertEqual(*views)
        overlay = self.root / "authorities/PROJECT-OVERLAY.md"
        self.change(overlay, "**Manual bootstrap status:** completed", "**Manual bootstrap status:** pending")
        self.both(("route", "."), "Route: manual-bootstrap")
        self.change(overlay, "**Manual bootstrap status:** pending", "**Manual bootstrap status:** completed")
        path.unlink()
        self.both(("route", "."), error="direction-pointer-invalid")

    def test_idle_disagreeing_with_ledger_blocks_all_readers(self):
        self.change(self.index, "| none | none | none |", f"| {NAME} | sample | active head |")
        for args in (("doctor", "."), ("state", "."), ("route", "."), ("active-diff", "show", ".")):
            self.both(args, error="diff-index-idle-with-head")
        views = self.both(("context", "."), error="diff-index-idle-with-head")
        self.assertEqual(views, [b"", b""])

    def test_overlapping_heads_and_duplicate_selectors_block(self):
        mark_head(self.root)
        row = f"| {NAME} | sample | active head | Sample |"
        self.change(self.index, row, row + f"\n| {NEXT} | other | active head | Overlap |")
        self.both(("active-diff", "show", "."), error="diff-index-multiple-active-heads")
        self.change(self.index, "| Review corrective | none |", "| Review corrective | none |\n| Review corrective | none |")
        self.both(("route", "."), error="diff-index-duplicate-field")

    def test_existing_linked_registry_projects_only_matching_packet_authority(self):
        mark_head(self.root)
        self.change(self.index, f"| {NAME} | sample |", f"| [Current]({NAME}) | sample |")
        ledger = self.root / "authorities/impl/IMPL-INDEX.md"
        ledger.write_text(
            "# Existing register\n\n## Current change\n\n"
            "| Packet | Authority | Scope | State |\n|---|---|---|---|\n"
            "| [IMPL1](IMPL-1-BASE.md) | v1.1 | Fixture | Pending acceptance |\n"
            "| [IMPL2](IMPL-2-OTHER.md) | v1.10 | Other work | Open |\n"
        )
        (ledger.parent / "IMPL-1-BASE.md").write_text("# Active packet\n")
        (ledger.parent / "IMPL-2-OTHER.md").write_text("# Unrelated packet\n")
        views = self.both(("context", "."), "packet_state\0Pending acceptance\0")
        self.assertEqual(*views)
        self.assertNotIn(b"IMPL-2-OTHER", views[0])
        self.change(self.index, f"[Current]({NAME})", f"[{NAME}]({NEXT})")
        self.both(("route", "."), error="diff-index-ledger-mismatch")

    def test_review_corrective_requires_a_recorded_decision_and_open_packet(self):
        mark_head(self.root)
        review = "authorities/reviews/REVIEW-REGRESSION.md"
        path = self.root / CORRECTIVE
        path.write_text(
            "# Corrective\n\n## 4. Behavioral Definition Gate\n\n**Gate status:** clear\n**Authority reference:** REQ-01\n\n"
            f"## Review Corrective\n\n**Review record:** {review}\n"
            "**Review finding:** R1\n**Behavior to restore:** REQ-01 rejects an empty selection.\n",
            encoding="utf-8",
        )
        (self.root / review).write_text(
            "# Review\n\n## 3. Findings / Questions\n\n| ID | Finding |\n|---|---|\n| R1 | Regression |\n\n"
            "## 5. Decision / Answer\n\n| Finding | Decision | Authority |\n|---|---|---|\n| R1 | Restore behavior | REQ-01 |\n",
            encoding="utf-8",
        )
        ledger = self.root / "authorities/impl/IMPL-INDEX.md"
        self.change(ledger, "| `IMPL-00-[SLUG].md` | [foundational topic] | Open |", f"| {path.name} | Review fix | Open |")
        self.change(self.index, "| Review corrective | none |", f"| Review corrective | {CORRECTIVE} |")
        self.both(("doctor", "."), "errors=0 warnings=0")
        self.both(("state", "."), f"Review corrective: {CORRECTIVE} (R1")
        self.change(self.root / review, "Restore behavior", "[unresolved]")
        self.both(("route", "."), error="review-corrective-decision")
        self.change(self.root / review, "[unresolved]", "Restore behavior")
        self.change(ledger, "| Review fix | Open |", "| Review fix | Implemented |")
        self.both(("route", "."), error="review-corrective-not-open")

    def test_catalog_extension_and_nested_links(self):
        index = self.root / "authorities/index.md"
        link = "- [[directions/index|Project vision and directions]]\n"
        self.change(index, link, "")
        folder = self.root / "authorities/directions"
        self.both(("check", "catalog", "."), error="catalog-extension-unlisted")
        self.change(index, "## Product\n\n", "## Product\n\n" + link)
        vision = folder / "vision.md"
        original = vision.read_text(encoding="utf-8")
        vision.unlink()
        self.both(("check", "catalog", "."), error="catalog-link-unresolved")
        vision.write_text(original, encoding="utf-8")
        nested = folder / "index.md"
        self.change(nested, "- [[directions/VISION-TEMPLATE]]", "- [[directions/VISION-TEMPLATE]]\n- [[directions/DIRECTION-SAMPLE]]")
        self.both(("check", "catalog", "."), error="catalog-link-unresolved")
        (self.root / DIRECTION).write_text("# Sample\n")
        self.both(("check", "catalog", "."), "errors=0 warnings=0")

    def test_upgrade_preserves_ledger_and_checkouts_recover_their_own_scope(self):
        git(self.root, "init", "-q")
        mark_head(self.root)
        old_index = "\n".join(line for line in self.index.read_text().split("\n") if not line.startswith((
            "| Direction in definition |", "| Review corrective |",
        )))
        self.index.write_text(old_index)
        ledger = self.root / "authorities/impl/IMPL-INDEX.md"
        self.change(ledger, "Current active diff: `[REQUIREMENTS_DIFF_* / none]`", f"Current active diff: `{NAME}`")
        self.change(ledger, "| `IMPL-N.0-[SLUG].md` | [slice] | Planned |",
                    "| IMPL-1-BASE.md | Slice | Pending acceptance |")
        (self.root / "authorities/impl/IMPL-1-BASE.md").write_text("# Base packet\n")
        (self.root / "tools/flowctl.sh").chmod(0o755)
        git(self.root, "add", ".")
        git(self.root, "commit", "-qm", "Adopted project before adapter")
        base = self.both(("context", "."), "packet_state\0Pending acceptance\0")
        self.assertEqual(*base)
        self.assertEqual(self.index.read_text(), old_index)
        integrated = self.root.parent / "integrated fixture"
        git(self.root.parent, "clone", "-q", "--local", str(self.root), str(integrated))
        plugin = integrated / ".opencode/plugins/flow-doc-context.js"
        plugin.parent.mkdir(parents=True)
        shutil.copy2(FRAMEWORK / "integrations/opencode/flow-doc-context.js", plugin)
        self.assertEqual(git(self.root, "rev-parse", "HEAD"), git(integrated, "rev-parse", "HEAD"))
        subprocess.run(["node", str(FRAMEWORK / "tests/opencode_recovery.mjs"), str(self.root), str(integrated)], check=True, timeout=50)


if __name__ == "__main__":
    unittest.main()
