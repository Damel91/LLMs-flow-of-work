#!/usr/bin/env python3
# Run 'python3 tools/flowctl.py --help' before using this tool.
"""Deterministic CLI for flow-of-work governance checks.

`flowctl` is intentionally boring: it validates document structure and gate
records. It does not call models, judge product merit, or accept work.
"""

from __future__ import annotations

import argparse
import filecmp
import re
import sys
from pathlib import Path

from control_plane_lint import (
    LintResult,
    check_framework_mode,
    check_workspace_mode,
    clean_cell,
    document_cell,
    extract_section,
    normalize_label,
    parse_markdown_table,
    parse_overlay_map,
    parse_strong_fields,
    read_text,
    resolve_declared_path,
    scope_document,
    validate_diff_index,
    validate_scope_links,
)


CONTRACT_FILES = [
    "00-INDEX.md",
    "01-LLM-SESSION-CONTRACT.md",
    "02-DOCSET-GOVERNANCE-CONTRACT.md",
    "03-BEHAVIORAL-DEFINITION-GATE.md",
    "04-TEST-AND-HANDOFF-CONTRACT.md",
    "05-PROJECT-STRUCTURE.md",
    "06-VALIDATION-EXECUTION-CONTRACT.md",
]

AUTHORITY_TYPES = {
    "requirements_diff",
    "use_case",
    "sequence",
    "user_instruction",
    "working_code_reference",
    "not_applicable",
}

REQUIRED_IMPL_GATE_FIELDS = [
    "gate status",
    "authority type",
    "authority reference",
    "runtime/user-visible behavior affected",
    "fallback/error behavior affected",
]

LOCATION_ALIASES = {
    "baseline": "Requirements baseline",
    "requirements baseline": "Requirements baseline",
    "interactions": "Interactions",
    "diffs": "Requirement diffs",
    "requirement diffs": "Requirement diffs",
    "diff-index": "Requirement diff index",
    "requirement diff index": "Requirement diff index",
    "impl": "Implementation packets",
    "implementation packets": "Implementation packets",
    "impl-index": "Implementation packet index",
    "implementation packet index": "Implementation packet index",
    "reviews": "Review records",
    "review records": "Review records",
    "review-index": "Review index",
    "review index": "Review index",
    "campaigns": "Test campaigns",
    "test campaigns": "Test campaigns",
    "campaign-index": "Test campaign index",
    "test campaign index": "Test campaign index",
    "startup-helper": "Test environment startup helper",
    "test environment startup helper": "Test environment startup helper",
    "traceability": "Traceability matrix",
    "traceability matrix": "Traceability matrix",
}


def parse_frontmatter(text: str) -> dict[str, str]:
    if not text.startswith("---\n"):
        return {}
    _, rest = text.split("---\n", 1)
    if "---\n" not in rest:
        return {}
    raw, _ = rest.split("---\n", 1)
    fields: dict[str, str] = {}
    for line in raw.splitlines():
        if ":" not in line:
            continue
        key, value = line.split(":", 1)
        fields[normalize_label(key)] = value.strip()
    return fields


def metadata_status(path: Path) -> str:
    text = path.read_text(encoding="utf-8")
    frontmatter = parse_frontmatter(text)
    if "status" in frontmatter:
        return frontmatter["status"]
    fields = parse_strong_fields(text)
    return fields.get("status", "unknown")


def detect_mode(root: Path) -> str:
    if (root / "flow-of-work-contract").is_dir() and (root / "templates").is_dir():
        return "framework"
    if (root / "authorities" / "flow-of-work-contract").is_dir():
        return "workspace"
    return "unknown"


def resolve_existing_target(target: str) -> Path | None:
    root = Path(target).resolve()
    if not root.exists() or not root.is_dir():
        return None
    return root


def resolve_workspace_file(root: Path, value: str) -> Path:
    path = Path(value)
    return path if path.is_absolute() else root / path


def overlay_location(root: Path, row_name: str) -> Path | None:
    overlay = root / "authorities" / "PROJECT-OVERLAY.md"
    if not overlay.exists():
        return None
    result = LintResult("workspace", root)
    text = read_text(result, overlay)
    map_section = extract_section(text, "## 10. Document Location Map")
    if not map_section:
        return None
    location_map = parse_overlay_map(map_section)
    row = location_map.get(row_name)
    if not row:
        return None
    return resolve_declared_path(result, root, row[0], row[1], row_name)


def is_placeholder(value: str | None) -> bool:
    if value is None:
        return True
    stripped = clean_cell(value)
    return not stripped or ("[" in stripped and "]" in stripped)


def emit_issues(result: LintResult) -> int:
    return result.emit()


def merge_issues(target: LintResult, source: LintResult) -> None:
    target.issues.extend(source.issues)


def workspace_scope(root: Path, result: LintResult, *, local: bool = False) -> dict[str, str] | None:
    overlay = root / "authorities/PROJECT-OVERLAY.md"
    if detect_mode(root) != "workspace" or not overlay.is_file():
        result.error("workspace-not-adopted", f"{root} is not an adopted workspace; check its overlay and worktree.")
        return None
    if local and (overlay.is_symlink() or not overlay.resolve().is_relative_to(root)):
        result.error("scope-external-overlay", "Recovery requires a local workspace overlay.")
        return None
    index = overlay_location(root, "Requirement diff index")
    if index is None or not index.is_file():
        result.error("diff-index-missing", "The declared REQUIREMENTS_DIFF_INDEX.md could not be read. Check overlay section 10.")
        return None
    if local and (index.is_symlink() or not index.resolve().is_relative_to(root)):
        result.error("scope-external-index", "Recovery requires a local diff index.")
        return None
    diff_dir = overlay_location(root, "Requirement diffs")
    if diff_dir is None or not diff_dir.is_dir():
        result.error("diff-directory-missing", "The declared Requirement diffs directory does not exist. Check overlay section 10.")
        return None
    scope = validate_diff_index(result, index, diff_dir)
    if scope is None or result.has_errors():
        return None
    text = read_text(result, overlay)
    scope.update(validate_scope_links(result, scope, parse_overlay_map(extract_section(text, "## 10. Document Location Map"))))
    if result.has_errors():
        return None
    scope["diff index"] = str(index)
    if scope["active diff"].lower() != "none":
        scope["diff path"] = str(diff_dir / scope["active diff"])

    overlay_fields = parse_strong_fields(text)
    manual = clean_cell(overlay_fields.get("manual bootstrap status", ""))
    code_mode = clean_cell(overlay_fields.get("code bootstrap mode", ""))
    code_status = clean_cell(overlay_fields.get("code bootstrap status", ""))
    if manual in {"pending", "in-progress"}:
        scope.update(route="manual-bootstrap", document=str(root / "authorities/manual/MANUAL-BOOTSTRAP.md"))
    elif code_mode != "not_required" and code_status in {"pending", "in-progress"}:
        scope.update(route="code-bootstrap", document=str(root / "CODE-BOOTSTRAP.md"))
    elif "diff path" in scope:
        scope.update(route="normal-work", document=scope["diff path"])
    elif "direction path" in scope:
        scope.update(route="direction-definition", document=scope["direction path"])
    else:
        scope["route"] = "idle"
    return scope


def print_workspace_scope(scope: dict[str, str]) -> None:
    print(f"Requirement diff index: {scope['diff index']}")
    print(f"Active diff: {scope['active diff']}")
    print(f"Active state: {scope['active state']}")
    if "diff path" in scope:
        print(f"Active diff resolved path: {scope['diff path']}")
        print("Active diff exists: yes")
    if "direction path" in scope:
        print(f"Direction in definition: {scope['direction path']}")
    if "corrective path" in scope:
        print(f"Review corrective: {scope['review corrective']} ({scope['finding']} in {scope['review path']})")


def command_doctor(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        missing = Path(args.target).resolve()
        result = LintResult(args.mode, missing)
        result.error("target-missing", f"Target path does not exist: {missing}")
        return emit_issues(result)
    mode = args.mode
    if mode == "auto":
        mode = detect_mode(root)
    result = LintResult(mode, root)
    if mode == "framework":
        check_framework_mode(result)
    elif mode == "workspace":
        check_workspace_mode(result)
    else:
        result.error("mode-undetected", "Could not detect framework or workspace mode")
    return emit_issues(result)


def command_status(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(args.target).resolve()}")
        return 1
    mode = detect_mode(root)
    print(f"Mode: {mode}")
    print(f"Target: {root}")

    if mode == "framework":
        contract_dir = root / "flow-of-work-contract"
        print("Contracts:")
        for name in CONTRACT_FILES:
            path = contract_dir / name
            status = metadata_status(path) if path.exists() else "missing"
            print(f"- {name}: {status}")
        return 0

    result = LintResult("scope", root)
    scope = workspace_scope(root, result)
    if scope is None:
        return result.emit()
    print_workspace_scope(scope)
    return 0


def command_active_diff_show(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(args.target).resolve()}")
        return 1
    result = LintResult("scope", root)
    scope = workspace_scope(root, result)
    if scope is None:
        return result.emit()
    print(f"Index: {scope['diff index']}")
    print(f"Active diff: {scope['active diff']}")
    print(f"Active state: {scope['active state']}")
    if "diff path" in scope:
        print(f"Resolved path: {scope['diff path']}")
        print("Exists: yes")
    return 0


def command_state(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(args.target).resolve()}")
        return 1
    result = LintResult("scope", root)
    scope = workspace_scope(root, result)
    if scope is None:
        return result.emit()
    print("Mode: workspace")
    print(f"Target: {root}")
    fields = parse_strong_fields((root / "authorities/PROJECT-OVERLAY.md").read_text(encoding="utf-8"))
    for label in (
        "Manual bootstrap status", "Manual readiness level", "Code bootstrap mode",
        "Code bootstrap status", "Code bootstrap source type", "Code bootstrap requested output",
    ):
        print(f"{label}: {clean_cell(fields.get(label.lower(), 'unknown'))}")
    print_workspace_scope(scope)
    print(f"Route: {scope['route']}")
    return 0


def command_route(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(args.target).resolve()}")
        return 1
    result = LintResult("scope", root)
    scope = workspace_scope(root, result)
    if scope is None:
        return result.emit()
    print(f"Route: {scope['route']}")
    if document := scope.get("document"):
        path = Path(document)
        print(f"Document: {path.relative_to(root) if path.is_relative_to(root) else path}")
    else:
        print("Next: Define a direction when requested; no implementation packet is active.")
    return 0


def command_context(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(args.target).resolve()}", file=sys.stderr)
        return 1
    result = LintResult("scope", root)
    scope = workspace_scope(root, result, local=True)
    if scope is None:
        for issue in result.issues:
            print(f"{issue.severity.upper()}: [{issue.code}] {issue.message}", file=sys.stderr)
        return 1

    def emit(key: str, value: str) -> None:
        sys.stdout.buffer.write(f"{key}\0{value}\0".encode("utf-8"))

    emit("schema", "flow-context-v1")
    emit("root", str(root))
    emit("route", scope["route"])
    emit("diff_index", scope["diff index"])
    vision = root / "authorities/directions/vision.md"
    if vision.is_file() and not vision.is_symlink() and vision.resolve().is_relative_to(root):
        emit("vision", str(vision))
    if "document" in scope:
        emit("document", scope["document"])
    if scope["route"] != "normal-work":
        return 0
    emit("diff", scope["diff path"])
    if (family := scope.get("implementation family")) and family != "none":
        emit("family", family)
    for key, label in (("review_index", "Review index"), ("campaign_index", "Test campaign index")):
        if (path := overlay_location(root, label)) and path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root):
            emit(key, str(path))
    for key, field in (
        ("corrective", "corrective path"), ("review", "review path"), ("finding", "finding"),
    ):
        if (value := scope.get(field)) and value != "none":
            emit(key, value)
    index = overlay_location(root, "Implementation packet index")
    if index is None or not index.is_file() or index.is_symlink() or not index.resolve().is_relative_to(root):
        emit("packet_projection", "index-unavailable")
        return 0
    emit("impl_index", str(index))
    text = index.read_text(encoding="utf-8")
    plan = extract_section(text, "## 6. Active Diff Planning")
    prefix = "Current active diff: "
    owner = document_cell("\n".join(line[len(prefix):] for line in plan.splitlines() if line.startswith(prefix)))
    name = Path(scope["diff path"]).name
    state_column = 2
    if owner in {scope["active diff"], name}:
        rows = parse_markdown_table(plan)[1:]
    else:
        # Alternate adopted registry: an explicit authority column binds each packet.
        match = re.fullmatch(r"REQUIREMENTS_DIFF_(v[0-9]+(?:\.[0-9]+)+)-.*\.md", name)
        authorities = {name, match[1]} if match else {name}
        table = False
        state_column = 3
        rows = []
        for line in text.splitlines():
            if not line.startswith("|"):
                table = False
                continue
            for row in parse_markdown_table(line):
                if row == ["Packet", "Authority", "Scope", "State"]:
                    table = True
                elif table and len(row) == 4 and clean_cell(row[1]) in authorities:
                    rows.append(row)
        if not rows:
            emit("packet_projection", "no-active-plan")
            return 0
    base = overlay_location(root, "Implementation packets") or root / "authorities/impl"
    packets = []
    for row in rows:
        ref = document_cell(row[0])
        if ref.startswith("IMPL-") and ref.endswith(".md") and not is_placeholder(ref):
            packets.append((ref, clean_cell(row[state_column]) if len(row) > state_column else ""))
    for ref, state in packets[:24]:
        candidate = base / ref
        path = scope_document(root, str(candidate.relative_to(root)), base, "IMPL-*.md") if candidate.is_relative_to(root) else None
        if path is None:
            emit("packet_unavailable", ref)
        else:
            emit("packet", str(path))
            emit("packet_state", state)
    emit("packet_projection", "active-plan")
    emit("packet_omitted", str(max(0, len(packets) - 24)))
    return 0


def command_check_catalog(args: argparse.Namespace) -> int:
    root = Path(args.target).resolve()
    result = LintResult("catalog", root)
    authority = root / "authorities"
    first = authority / "index.md"
    if not first.is_file() or first.is_symlink() or authority.is_symlink():
        result.error("catalog-missing", "Install authorities/index.md from the catalog template.")
        return result.emit()
    visited: set[Path] = set()
    pending = [first]
    while pending:
        catalog = pending.pop()
        if catalog in visited:
            continue
        visited.add(catalog)
        for link in re.findall(r"\[\[([^][]+)\]\]", read_text(result, catalog)):
            ref = re.split(r"[|#]", link, maxsplit=1)[0].strip()
            if not ref or Path(ref).is_absolute():
                result.error("catalog-link-invalid", f"Use an authorities-relative wikilink in {catalog}: {ref}")
                continue
            path = authority / (ref if ref.endswith(".md") else ref + ".md")
            resolved = path.resolve()
            if not path.is_file() or path.is_symlink() or not resolved.is_relative_to(authority):
                result.error("catalog-link-unresolved", f"{catalog} links to '{ref}'; link to an existing Markdown file inside authorities/.")
            elif resolved.name == "index.md":
                pending.append(resolved)
    for label in ("Directions", "Product contracts"):
        if (base := overlay_location(root, label)) and base.is_dir():
            path = base.resolve() / "index.md"
            if path.is_relative_to(authority) and path not in visited:
                result.error("catalog-extension-unlisted", f"Link the {label} index ({path}) from authorities/index.md.")
    return result.emit()


def command_where(args: argparse.Namespace) -> int:
    if not args.values:
        target = "."
        alias = ""
    elif len(args.values) == 1:
        target = "."
        alias = args.values[0]
    elif len(args.values) == 2:
        target = args.values[0]
        alias = args.values[1]
    else:
        print("ERROR: where accepts at most target and key")
        return 1

    root = resolve_existing_target(target)
    if root is None:
        print(f"ERROR: target path does not exist: {Path(target).resolve()}")
        return 1
    if detect_mode(root) != "workspace":
        print("ERROR: where requires an adopted workspace target")
        return 1
    if not alias:
        print(
            "Known keys: "
            + ", ".join(
                [
                    "baseline",
                    "interactions",
                    "diffs",
                    "diff-index",
                    "impl",
                    "impl-index",
                    "reviews",
                    "review-index",
                    "campaigns",
                    "campaign-index",
                    "startup-helper",
                    "traceability",
                ]
            )
        )
        return 0

    row = LOCATION_ALIASES.get(normalize_label(alias))
    if row is None:
        print(f"ERROR: unknown location key: {alias}")
        return 1
    path = overlay_location(root, row)
    if path is None:
        print(f"ERROR: could not resolve overlay location for: {row}")
        return 1
    print(path)
    return 0


def check_impl_file(path: Path) -> LintResult:
    result = LintResult("impl", path)
    if not path.exists():
        result.error("impl-missing", f"IMPL file does not exist: {path}")
        return result

    text = read_text(result, path)
    section = extract_section(text, "## 4. Behavioral Definition Gate")
    if not section:
        result.error("impl-behavior-gate-missing", "Missing section: ## 4. Behavioral Definition Gate")
        return result

    doc_fields = parse_strong_fields(text)
    fields = parse_strong_fields(section)
    for field in REQUIRED_IMPL_GATE_FIELDS:
        if field not in fields:
            result.error("impl-gate-field-missing", f"Missing gate field: {field}")
    if result.has_errors():
        return result

    is_template = "template" in clean_cell(doc_fields.get("status", "")).lower()
    if is_template:
        return result

    completion_section = extract_section(text, "### 7.1 Completion Criteria Ledger")
    execution_status = clean_cell(doc_fields.get("execution status", "")).lower()
    handoff_status = clean_cell(doc_fields.get("handoff status", "")).lower()
    if not completion_section:
        if execution_status == "implemented":
            result.error(
                "impl-completion-ledger-missing",
                "Implemented packet requires section: ### 7.1 Completion Criteria Ledger",
            )
        else:
            result.warning(
                "impl-completion-ledger-missing",
                "Missing completion criteria ledger; packet cannot be treated as implemented",
            )
    else:
        completion_fields = parse_strong_fields(completion_section)
        for field in (
            "completion claim",
            "movement-bias guard completed",
            "skeleton/stub-only changes present",
        ):
            if field not in completion_fields:
                result.error(
                    "impl-completion-field-missing",
                    f"Missing completion field: {field}",
                )

        completion_claim = clean_cell(completion_fields.get("completion claim", "")).lower()
        movement_guard = clean_cell(
            completion_fields.get("movement-bias guard completed", "")
        ).lower()
        skeleton_present = clean_cell(
            completion_fields.get("skeleton/stub-only changes present", "")
        ).lower()

        if completion_claim not in {
            "not started",
            "scaffolded",
            "partial",
            "implemented",
            "blocked",
        }:
            result.error(
                "impl-completion-claim-invalid",
                "Completion claim must be not started, scaffolded, partial, implemented, or blocked",
            )

        concrete_rows = []
        invalid_residuals = []
        incomplete_residuals = []
        for row in parse_markdown_table(completion_section)[1:]:
            if len(row) < 4 or all(is_placeholder(cell) for cell in row[:4]):
                continue
            concrete_rows.append(row)
            residual = clean_cell(row[3]).lower()
            if residual not in {"complete", "partial", "blocked", "deferred", "not_applicable"}:
                invalid_residuals.append(residual or "<empty>")
            if residual not in {"complete", "not_applicable"}:
                incomplete_residuals.append(residual or "<empty>")

        if completion_claim == "implemented":
            if movement_guard != "yes":
                result.error(
                    "impl-movement-bias-guard-not-complete",
                    "Implemented packet requires movement-bias guard completed = yes",
                )
            if skeleton_present == "yes":
                result.error(
                    "impl-skeleton-present-implemented",
                    "Packet cannot claim implemented while skeleton/stub-only changes are present",
                )
            if not concrete_rows:
                result.error(
                    "impl-completion-ledger-empty",
                    "Implemented packet requires concrete completion criteria rows",
                )
            if incomplete_residuals:
                result.error(
                    "impl-completion-ledger-incomplete",
                    "Implemented packet has non-complete residual statuses: "
                    + ", ".join(sorted(set(incomplete_residuals))),
                )
        if completion_claim == "scaffolded":
            if not concrete_rows:
                result.error(
                    "impl-scaffolded-ledger-empty",
                    "Scaffolded packet requires concrete completion criteria rows",
                )
            if not incomplete_residuals:
                result.error(
                    "impl-scaffolded-without-residual-work",
                    "Scaffolded packet must leave at least one incomplete residual row",
                )
            if execution_status in {
                "implemented",
                "merged",
                "closed",
                "closed after empirical validation",
                "cancelled",
                "deferred",
            }:
                result.error(
                    "impl-scaffolded-terminal-status",
                    f"Scaffolded packet cannot have terminal execution status: {execution_status}",
                )
            if handoff_status.startswith("ready"):
                result.error(
                    "impl-scaffolded-ready-handoff",
                    "Scaffolded packet is not ready for validation handoff as implemented",
                )
        if execution_status == "implemented" and completion_claim != "implemented":
            result.error(
                "impl-execution-status-contradicts-completion",
                "Execution status is implemented but completion claim is not implemented",
            )
        if invalid_residuals:
            result.error(
                "impl-completion-residual-invalid",
                "Invalid completion residual status: "
                + ", ".join(sorted(set(invalid_residuals))),
            )

    gate_status = clean_cell(fields.get("gate status", "")).lower()
    authority_type = clean_cell(fields.get("authority type", "")).lower()
    authority_reference = clean_cell(fields.get("authority reference", ""))
    runtime_affected = clean_cell(fields.get("runtime/user-visible behavior affected", "")).lower()
    fallback_affected = clean_cell(fields.get("fallback/error behavior affected", "")).lower()

    if gate_status not in {"clear", "blocked"}:
        result.error("impl-gate-status-invalid", "Gate status must be clear or blocked")

    if gate_status == "clear":
        if authority_type not in AUTHORITY_TYPES:
            result.error("impl-authority-type-invalid", "Authority type is missing or invalid")
        if authority_type == "not_applicable":
            if runtime_affected == "yes" or fallback_affected == "yes":
                result.error(
                    "impl-authority-not-applicable-invalid",
                    "Authority type cannot be not_applicable when behavior is affected",
                )
        elif is_placeholder(authority_reference):
            result.error("impl-authority-reference-missing", "Clear gate requires authority reference")
        if runtime_affected not in {"yes", "no"}:
            result.error(
                "impl-runtime-affected-invalid",
                "Runtime/user-visible behavior affected must be yes or no",
            )
        if fallback_affected not in {"yes", "no", "out_of_scope"}:
            result.error(
                "impl-fallback-affected-invalid",
                "Fallback/error behavior affected must be yes, no, or out_of_scope",
            )

    if gate_status == "blocked":
        rows = parse_markdown_table(section)
        data_rows = [
            row for row in rows[1:]
            if len(row) >= 3 and not all(is_placeholder(cell) for cell in row[:3])
        ]
        if not data_rows:
            result.error(
                "impl-blocked-missing-decision",
                "Blocked gate requires at least one concrete missing-behavior row",
            )

    return result


def command_check_impl(args: argparse.Namespace) -> int:
    return emit_issues(check_impl_file(Path(args.path).resolve()))


def check_matrix_file(path: Path) -> LintResult:
    result = LintResult("matrix", path)
    if not path.exists():
        result.error("matrix-missing", f"Traceability matrix does not exist: {path}")
        return result

    text = read_text(result, path)
    section = extract_section(text, "## 2. Functional Traceability")
    if not section:
        result.error("matrix-functional-section-missing", "Missing section: ## 2. Functional Traceability")
        return result

    rows = parse_markdown_table(section)
    if not rows:
        result.error("matrix-table-missing", "Functional traceability table is missing")
        return result

    headers = [normalize_label(cell) for cell in rows[0]]
    required = {"id(s)", "impl packet(s)", "behavior gate", "primary evidence", "status"}
    missing = required - set(headers)
    for header in sorted(missing):
        result.error("matrix-column-missing", f"Missing matrix column: {header}")
    if missing:
        return result

    index = {name: headers.index(name) for name in required}
    for row_number, row in enumerate(rows[1:], start=2):
        if len(row) < len(headers):
            result.error("matrix-row-short", f"Row {row_number} has too few columns")
            continue
        req_id = clean_cell(row[index["id(s)"]])
        gate = clean_cell(row[index["behavior gate"]]).lower()
        evidence = clean_cell(row[index["primary evidence"]])
        status = clean_cell(row[index["status"]]).lower()

        if gate not in {"clear", "blocked", "not_applicable"}:
            result.error(
                "matrix-behavior-gate-invalid",
                f"Row {row_number} ({req_id}) has invalid behavior gate: {gate}",
            )
        if status == "implemented" and gate == "blocked":
            result.error(
                "matrix-implemented-blocked",
                f"Row {row_number} ({req_id}) is Implemented but behavior gate is blocked",
            )
        if status in {"implemented", "partial"} and evidence in {"", "—", "-"}:
            result.error(
                "matrix-evidence-missing",
                f"Row {row_number} ({req_id}) is {status} but primary evidence is missing",
            )

    return result


def command_check_matrix(args: argparse.Namespace) -> int:
    return emit_issues(check_matrix_file(Path(args.path).resolve()))


def check_diff_file(path: Path) -> LintResult:
    result = LintResult("diff", path)
    if not path.exists():
        result.error("diff-missing", f"Requirements diff file does not exist: {path}")
        return result

    text = read_text(result, path)
    for heading in (
        "## 1. Purpose",
        "## 2. Authority And Succession",
        "## 3. Scope",
        "## 4. Requirement Changes",
        "## 5. Interaction And Sequence Impact",
        "## 6. Concept Closure",
        "## 7. Behavioral Definition",
        "## 8. Propagation Impact",
        "## 9. Acceptance Criteria",
        "## 10. Open Questions",
    ):
        if not extract_section(text, heading):
            result.error("diff-section-missing", f"Missing section: {heading}")

    status = metadata_status(path).lower()
    if "template" in status:
        return result

    open_questions = extract_section(text, "## 10. Open Questions")
    for row in parse_markdown_table(open_questions)[1:]:
        if len(row) < 3:
            continue
        question = clean_cell(row[0])
        blocking = clean_cell(row[2]).lower()
        if blocking in {"yes", "true", "blocking"}:
            result.error(
                "diff-blocking-open-question",
                f"Blocking open question remains in diff: {question}",
            )
    return result


def command_check_diff(args: argparse.Namespace) -> int:
    return emit_issues(check_diff_file(Path(args.path).resolve()))


def check_campaign_file(path: Path) -> LintResult:
    result = LintResult("campaign", path)
    if not path.exists():
        result.error("campaign-missing", f"Test campaign file does not exist: {path}")
        return result

    text = read_text(result, path)
    for heading in (
        "## 2. Readiness And Constructibility",
        "## 5.1 Adversarial Validation Design",
        "## 6. Test Matrix",
        "## 7. Evidence Log",
        "## 8. Failure Triage",
        "## 8.1 Blocker Ledger",
        "## 9. Result",
        "## 10. Traceability Recommendation",
        "## 11. Acceptance Record",
    ):
        if not extract_section(text, heading):
            result.error("campaign-section-missing", f"Missing section: {heading}")

    readiness_section = extract_section(text, "## 2. Readiness And Constructibility")
    validation_section = extract_section(text, "## 5.1 Adversarial Validation Design")
    result_section = extract_section(text, "## 9. Result")
    acceptance_section = extract_section(text, "## 11. Acceptance Record")

    readiness_fields = parse_strong_fields(readiness_section)
    validation_fields = parse_strong_fields(validation_section)
    result_fields = parse_strong_fields(result_section)
    acceptance_fields = parse_strong_fields(acceptance_section)

    for field in (
        "readiness for validation handoff",
        "campaign constructibility",
        "packet completion state checked",
    ):
        if field not in readiness_fields:
            result.error("campaign-readiness-field-missing", f"Missing campaign field: {field}")
    for field in (
        "pass-bias guard completed",
        "worst-case path included",
        "negative/error path included",
        "regression path included",
        "real acceptance surface used",
    ):
        if field not in validation_fields:
            result.error(
                "campaign-validation-field-missing",
                f"Missing campaign validation field: {field}",
            )
    if "campaign result" not in result_fields:
        result.error("campaign-result-field-missing", "Missing campaign field: campaign result")
    for field in ("acceptance authority", "decision"):
        if field not in acceptance_fields:
            result.error("campaign-acceptance-field-missing", f"Missing campaign field: {field}")

    status = metadata_status(path).lower()
    if "template" in status:
        return result

    campaign_result = clean_cell(result_fields.get("campaign result", "")).lower()
    decision = clean_cell(acceptance_fields.get("decision", "")).lower()
    packet_completion_checked = clean_cell(
        readiness_fields.get("packet completion state checked", "")
    ).lower()
    pass_bias = clean_cell(validation_fields.get("pass-bias guard completed", "")).lower()
    real_surface = clean_cell(validation_fields.get("real acceptance surface used", "")).lower()
    if packet_completion_checked != "yes":
        result.error(
            "campaign-packet-completion-not-checked",
            "Campaign must check packet completion state before it can be authoritative",
        )
    if pass_bias != "yes":
        result.error(
            "campaign-pass-bias-guard-not-complete",
            "Campaign must complete the pass-bias guard before it can be authoritative",
        )
    if real_surface == "no":
        result.warning(
            "campaign-real-surface-not-used",
            "Campaign does not use the real acceptance surface; result may be support evidence only",
        )
    needs_blockers = campaign_result in {"fail", "partial"} or (
        "constraint" in decision or decision in {"rejected", "deferred"}
    )

    if needs_blockers:
        blocker_section = extract_section(text, "## 8.1 Blocker Ledger")
        concrete = False
        for row in parse_markdown_table(blocker_section)[1:]:
            if len(row) >= 5 and not all(is_placeholder(cell) for cell in row[:5]):
                concrete = True
                break
        if not concrete:
            result.error(
                "campaign-blocker-ledger-missing",
                "FAIL/PARTIAL/constrained campaign requires a concrete blocker ledger row",
            )
    return result


def command_check_campaign(args: argparse.Namespace) -> int:
    return emit_issues(check_campaign_file(Path(args.path).resolve()))


def sync_compare_file(result: LintResult, framework: Path, workspace: Path, fw_rel: str, ws_rel: str) -> None:
    fw_path = framework / fw_rel
    ws_path = workspace / ws_rel
    if not fw_path.exists():
        result.error("sync-framework-file-missing", f"Framework reference file missing: {fw_rel}")
        return
    if not ws_path.exists():
        result.error("sync-workspace-file-missing", f"Workspace installed file missing: {ws_rel}")
        return
    if not filecmp.cmp(fw_path, ws_path, shallow=False):
        result.warning("sync-file-drift", f"Installed file differs from framework: {ws_rel}")


def check_workspace_sync(workspace: Path, framework: Path) -> LintResult:
    result = LintResult("sync-check", workspace)
    if not workspace.exists() or not workspace.is_dir():
        result.error("sync-workspace-missing", f"Workspace path does not exist: {workspace}")
        return result
    if not framework.exists() or not framework.is_dir():
        result.error("sync-framework-missing", f"Framework path does not exist: {framework}")
        return result
    if workspace == framework:
        result.warning(
            "sync-self-compare",
            "Workspace and framework paths are identical; pass --framework when running sync-check from an adopted workspace",
        )
        return result

    for fw_rel, ws_rel in (
        ("tools/flowctl.sh", "tools/flowctl.sh"),
        ("tools/CONTROL-PLANE-LINT-SPEC.md", "tools/CONTROL-PLANE-LINT-SPEC.md"),
        ("CODE-WORKFLOW-CONTRACT.md", "CODE-WORKFLOW-CONTRACT.md"),
        ("CODE-BOOTSTRAP.md", "CODE-BOOTSTRAP.md"),
        ("manual/MANUAL-BOOTSTRAP.md", "authorities/manual/MANUAL-BOOTSTRAP.md"),
        ("manual/REACHING-THE-LLMS.md", "authorities/manual/REACHING-THE-LLMS.md"),
        ("templates/IMPL-TEMPLATE.md", "authorities/impl/IMPL-TEMPLATE.md"),
        ("templates/REQUIREMENTS-DIFF-TEMPLATE.md", "authorities/diffs/REQUIREMENTS-DIFF-TEMPLATE.md"),
        ("templates/REVIEW-TEMPLATE.md", "authorities/reviews/REVIEW-TEMPLATE.md"),
        ("templates/TEST-CAMPAIGN-TEMPLATE.md", "authorities/campaigns/TEST-CAMPAIGN-TEMPLATE.md"),
    ):
        sync_compare_file(result, framework, workspace, fw_rel, ws_rel)

    for name in CONTRACT_FILES:
        sync_compare_file(
            result,
            framework,
            workspace,
            f"flow-of-work-contract/{name}",
            f"authorities/flow-of-work-contract/{name}",
        )

    if not (workspace / "AGENT.md").exists() and (workspace / "AGENTS.md").exists():
        result.warning(
            "sync-agent-entrypoint-legacy",
            "Workspace uses AGENTS.md while the current framework standard is AGENT.md",
        )

    overlay = workspace / "authorities" / "PROJECT-OVERLAY.md"
    if not overlay.exists():
        result.error("sync-overlay-missing", "Workspace overlay missing: authorities/PROJECT-OVERLAY.md")
    elif "## 11. Operational Tooling" not in overlay.read_text(encoding="utf-8"):
        result.warning(
            "sync-overlay-tooling-old",
            "Workspace overlay does not use current sec. 11 Operational Tooling shape",
        )

    return result


def command_sync_check(args: argparse.Namespace) -> int:
    workspace = resolve_existing_target(args.workspace)
    if workspace is None:
        print(f"ERROR: workspace path does not exist: {Path(args.workspace).resolve()}")
        return 1
    framework = Path(args.framework).resolve() if args.framework else Path(__file__).resolve().parents[1]
    return emit_issues(check_workspace_sync(workspace, framework))


def command_handoff(args: argparse.Namespace) -> int:
    root = resolve_existing_target(args.target)
    if root is None:
        missing = Path(args.target).resolve()
        result = LintResult("handoff", missing)
        result.error("target-missing", f"Target path does not exist: {missing}")
        return emit_issues(result)

    result = LintResult("handoff", root)
    check_workspace_mode(result)
    for impl_path in args.impl:
        merge_issues(result, check_impl_file(resolve_workspace_file(root, impl_path)))
    for diff_path in args.diff:
        merge_issues(result, check_diff_file(resolve_workspace_file(root, diff_path)))
    for campaign_path in args.campaign:
        merge_issues(result, check_campaign_file(resolve_workspace_file(root, campaign_path)))
    if args.matrix:
        merge_issues(result, check_matrix_file(resolve_workspace_file(root, args.matrix)))
    return emit_issues(result)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="flowctl",
        description="Deterministic flow-of-work governance CLI.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    doctor = sub.add_parser("doctor", help="Run structural control-plane lint")
    doctor.add_argument("target", nargs="?", default=".")
    doctor.add_argument(
        "--mode",
        choices=("auto", "framework", "workspace"),
        default="auto",
        help="Lint mode. Defaults to auto-detection.",
    )
    doctor.set_defaults(func=command_doctor)

    status = sub.add_parser("status", help="Show target governance status")
    status.add_argument("target", nargs="?", default=".")
    status.set_defaults(func=command_status)

    state = sub.add_parser("state", help="Show workspace runtime state")
    state.add_argument("target", nargs="?", default=".")
    state.set_defaults(func=command_state)

    route = sub.add_parser("route", help="Show deterministic workspace route")
    route.add_argument("target", nargs="?", default=".")
    route.set_defaults(func=command_route)

    context = sub.add_parser("context", help="Emit versioned worktree context as NUL-delimited key/value pairs")
    context.add_argument("target", nargs="?", default=".")
    context.set_defaults(func=command_context)

    where = sub.add_parser("where", help="Resolve a document location from overlay sec. 10")
    where.add_argument("values", nargs="*")
    where.set_defaults(func=command_where)

    active = sub.add_parser("active-diff", help="Inspect active requirement diff")
    active_sub = active.add_subparsers(dest="active_command", required=True)
    active_show = active_sub.add_parser("show", help="Show active diff from REQUIREMENTS_DIFF_INDEX.md")
    active_show.add_argument("target", nargs="?", default=".")
    active_show.set_defaults(func=command_active_diff_show)

    handoff = sub.add_parser("handoff", help="Run workspace handoff checks")
    handoff.add_argument("target", nargs="?", default=".")
    handoff.add_argument("--impl", action="append", default=[], help="IMPL packet path to check")
    handoff.add_argument("--diff", action="append", default=[], help="Requirements diff path to check")
    handoff.add_argument("--campaign", action="append", default=[], help="Test campaign path to check")
    handoff.add_argument("--matrix", help="Traceability matrix path to check")
    handoff.set_defaults(func=command_handoff)

    check = sub.add_parser("check", help="Run focused artifact checks")
    check_sub = check.add_subparsers(dest="check_command", required=True)
    check_impl = check_sub.add_parser("impl", help="Check an IMPL behavioral gate")
    check_impl.add_argument("path")
    check_impl.set_defaults(func=command_check_impl)
    check_matrix = check_sub.add_parser("matrix", help="Check a traceability matrix")
    check_matrix.add_argument("path")
    check_matrix.set_defaults(func=command_check_matrix)
    check_diff = check_sub.add_parser("diff", help="Check a requirements diff")
    check_diff.add_argument("path")
    check_diff.set_defaults(func=command_check_diff)
    check_campaign = check_sub.add_parser("campaign", help="Check a test campaign")
    check_campaign.add_argument("path")
    check_campaign.set_defaults(func=command_check_campaign)

    check_catalog = check_sub.add_parser("catalog", help="Validate authority-catalog wikilinks and extension indexes")
    check_catalog.add_argument("target", nargs="?", default=".")
    check_catalog.set_defaults(func=command_check_catalog)

    sync = sub.add_parser("sync-check", help="Compare installed flow files against this framework")
    sync.add_argument("workspace", nargs="?", default=".")
    sync.add_argument("--framework", help="Framework repository path. Defaults to this tool's repo.")
    sync.set_defaults(func=command_sync_check)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
