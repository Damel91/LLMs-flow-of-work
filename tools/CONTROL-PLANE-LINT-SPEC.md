# CONTROL-PLANE-LINT-SPEC

This document is the runtime-neutral version of the control-plane integrity
audit.

## Running workspace scope

Read the current diff fields and ledger as one record. `none` must have zero
ledger heads; a named head must exist and be the sole corresponding ledger
head. Do not recover work from inconsistent or missing pointers. Bootstrap
takes precedence over the post-bootstrap routes `idle`, `direction-definition`
and `normal-work`. An idle workspace may select a direction document, but
not an implementation or corrective packet.

The optional `Review corrective` field selects one IMPL only. Its gate must
be clear, its registry entry open, and its referenced review must record the
named finding and its decision. The packet names the behavior being restored.
The `context` command projects verified scope references for a host, not
execution authorization. The wire is described in
[`integrations/opencode/README.md`](../integrations/opencode/README.md).

For `check catalog`, start at `authorities/index.md`, follow linked subindexes,
and verify wikilink targets within the same authority root. A declared
directions or product-contracts directory within that root must be listed.
This catalog check is separate from the governing registers.

Use it when:

- the active model cannot run `python3`
- the workspace is available only through chat, web fetch, pasted files, or a
  non-Python tool environment
- you still want the same structural checks performed explicitly
- you are doing an extraordinary repository-integrity check, not normal
  initiative work

This spec does not replace the deterministic local tools:

- `tools/flowctl.sh` is the primary cross-platform governance CLI installed
  into adopted workspaces.
- `tools/flowctl.py` is the Python 3 equivalent normally run from the framework
  repository unless its helper is copied too.
- `tools/control_plane_lint.py` is the lower-level structural validator used by
  the Python `flowctl doctor`.

It mirrors their minimum checks in a form that any sufficiently capable model
can execute by reading the target repository.

This audit is not part of the normal flow of work.
Do not run it by default in every session.

---

## 1. Purpose

Validate structural coherence of either:

1. the framework repository itself (`framework` mode)
2. an adopted project workspace (`workspace` mode)

This lint does **not** judge:

- whether requirements are good
- whether a campaign is epistemically valid in substance
- whether the traceability matrix is honest in the merit of its contents
- whether a design decision is correct

It checks only structural and state coherence.

Use it mainly:

- before publishing the framework
- after structural refactors of the control plane
- after migrations or adoptions that may have gone wrong
- when routing, overlay state, or declared paths look suspicious

---

## 2. Required Output Format

When executing this spec, always return:

1. `Mode`
2. `Target`
3. `Errors`
4. `Warnings`
5. `Summary`

Rules:

- every failure must be classified as either `error` or `warning`
- if no issues exist, state `Errors: none` and `Warnings: none`
- the `Summary` must explicitly say whether the target passes structural lint
- do not silently fix files during lint execution

---

## 3. Execution Rules

Before checking anything:

1. state which mode you are running: `framework` or `workspace`
2. state the target path or target repository you are evaluating
3. read only the files needed for the chosen mode
4. do not infer missing file contents from memory
5. if a required file is absent, emit an `error` instead of guessing

During execution:

- do not rewrite files
- do not normalize invalid values silently
- do not promote a warning to pass/fail prose without listing it

---

## 4. Framework Mode

Use this mode when the target is the framework repository itself.

### 4.1 Required Files

The framework repo must contain at least:

- `README.md`
- `STARTER.md`
- `CODE-BOOTSTRAP.md`
- `CODE-WORKFLOW-CONTRACT.md`
- `WHY.md`
- `tools/CONTROL-PLANE-LINT-SPEC.md`
- `tools/flowctl.sh`
- `tools/flowctl.py`
- `tools/control_plane_lint.py`
- `templates/AGENT-TEMPLATE.md`
- `templates/PROJECT-OVERLAY.md`
- `templates/IMPL-INDEX.md`
- `templates/TRACEABILITY_MATRIX.md`
- `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md`
- `templates/REQUIREMENTS-DIFF-TEMPLATE.md`
- `templates/IMPL-TEMPLATE.md`
- `templates/REVIEW-INDEX-TEMPLATE.md`
- `templates/REVIEW-TEMPLATE.md`
- `templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md`
- `templates/TEST-CAMPAIGN-TEMPLATE.md`
- `templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md`
- `manual/MANUAL-BOOTSTRAP.md`
- `manual/REACHING-THE-LLMS.md`
- `flow-of-work-contract/00-INDEX.md`
- `flow-of-work-contract/01-LLM-SESSION-CONTRACT.md`
- `flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md`
- `flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md`
- `flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md`
- `flow-of-work-contract/05-PROJECT-STRUCTURE.md`
- `flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md`

If one is missing: `error`.

### 4.2 Forbidden Residuals

The framework repo must not contain or reference stale names such as:

- `MANUAL-STARTER.md`
- `starter_manual`
- `templates/AGENT.md`
- `AGENT-TEMPORARY-COMPACT.md`
- `PROJECT-OVERLAY-TEMPORARY-CODE-BOOTSTRAP.md`
- `CODE-BOOTSTRAP-TEMPORARY-INTEGRATION.md`

Rule:

- if the stale name appears as a live framework reference, emit an `error`
- if it appears only inside an IMPL packet as historical discussion, that is
  allowed

### 4.3 AGENT Template Checks

Check `templates/AGENT-TEMPLATE.md`.

It must:

- inspect overlay sec. 8 before sec. 9
- route to `authorities/manual/MANUAL-BOOTSTRAP.md`
- route to `CODE-BOOTSTRAP.md`
- read or reference `CODE-WORKFLOW-CONTRACT.md`
- read or reference `REQUIREMENTS_DIFF_INDEX.md` before the active diff
- resolve `REQUIREMENTS_DIFF_INDEX.md` from the overlay document map instead
  of hardcoding `authorities/diffs/REQUIREMENTS_DIFF_INDEX.md`

If ordering or routing is missing: `error`.

### 4.4 Overlay Template Checks

Check `templates/PROJECT-OVERLAY.md`.

It must contain:

- `## 8. Manual Onboarding State`
- `## 9. Code Bootstrap State`
- `## 10. Document Location Map`
- `## 11. Operational Tooling`

It must also define fields for:

- `Manual bootstrap status`
- `Manual readiness level`
- `Manual override acknowledged`
- `Code bootstrap mode`
- `Code bootstrap status`
- `Code bootstrap source type`
- `Code bootstrap requested output`
- `Runtime state command`
- `Route command`
- `Location command`
- `Governance status command`
- `Active diff command`
- `Workspace doctor command`
- `Handoff command`
- `IMPL check command`
- `Traceability check command`
- `Diff check command`
- `Campaign check command`
- `Sync check command`

Operational tooling commands must name the installed `flowctl.sh` command for
the relevant operation:

- runtime state inspection uses `state`
- runtime route inspection uses `route`
- overlay location resolution uses `where`
- governance status uses `status`
- active diff inspection uses `active-diff`
- workspace doctor uses `doctor`
- handoff checks use `handoff`
- IMPL gate checks use `check impl`
- traceability matrix checks use `check matrix`
- requirements diff checks use `check diff`
- campaign checks use `check campaign`
- workspace/framework sync checks use `sync-check`

Missing section, missing field, or unrelated command: `error`.

### 4.5 STARTER Checks

Check `STARTER.md`.

It must:

- include `authorities/manual/*` in the required install set
- include `CODE-WORKFLOW-CONTRACT.md` in the required install set
- include `tools/flowctl.sh` in the required install set
- require `chmod +x tools/flowctl.sh` during filesystem adoption when the
  available shell supports chmod-style permissions
- include `REQUIREMENTS_DIFF_INDEX.md` in the required install set
- include `REQUIREMENTS-DIFF-INDEX-TEMPLATE.md` in the framework adoption set
- include the standing index/helper templates and category templates in the
  required install set:
  - `REQUIREMENTS-DIFF-TEMPLATE.md` at the final `diffs` location
  - `IMPL-TEMPLATE.md` at the final `impl` location
  - `REVIEW-INDEX.md` at the final `reviews` location
  - `REVIEW-TEMPLATE.md` at the final `reviews` location
  - `TEST-CAMPAIGN-INDEX.md` at the final `campaigns` location
  - `TEST-CAMPAIGN-TEMPLATE.md` at the final `campaigns` location
  - `TEST-ENVIRONMENT-STARTUP.md` at the final `campaigns` location
- include `STARTER.md` in the non-install set
- describe overlay sec. 8 routing before overlay sec. 9 routing in the final
  handoff logic

If any of these fail: `error`.

### 4.6 Structure Contract Checks

Check `flow-of-work-contract/05-PROJECT-STRUCTURE.md`.

It must:

- declare `authorities/manual/`
- declare `CODE-WORKFLOW-CONTRACT.md` as a root-level steady-state file
- declare `authorities/diffs/REQUIREMENTS_DIFF_INDEX.md`
- declare the standing indexes, environment helper, and category templates in
  the canonical destination folders
- describe `STARTER.md` as temporary adoption-only root file, not steady-state
  control plane

If missing: `error`.

### 4.7 Diff Index Template Checks

Check `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md`.

It must not duplicate current active state in header fields such as:

- `Current active diff`
- `Current implementation family`

The `Current Active Diff` table is the only active-state source in the
template.

If duplicate header state exists: `error`.

---

## 5. Workspace Mode

Use this mode when the target is an adopted project workspace.

### 5.1 Required Files

The adopted workspace must contain at least:

- `AGENT.md`
- `CODE-BOOTSTRAP.md`
- `CODE-WORKFLOW-CONTRACT.md`
- `tools/flowctl.sh`
- `authorities/PROJECT-OVERLAY.md`
- `authorities/TRACEABILITY_MATRIX.md`
- `authorities/flow-of-work-contract/00-INDEX.md`
- `authorities/flow-of-work-contract/01-LLM-SESSION-CONTRACT.md`
- `authorities/flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md`
- `authorities/flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md`
- `authorities/flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md`
- `authorities/flow-of-work-contract/05-PROJECT-STRUCTURE.md`
- `authorities/flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md`
- `authorities/manual/MANUAL-BOOTSTRAP.md`
- `authorities/manual/REACHING-THE-LLMS.md`

If one is missing: `error`.

When filesystem metadata is available, `tools/flowctl.sh` should be executable
after starter adoption. If executable-bit activation cannot be verified on the
current platform, `bash tools/flowctl.sh ...` remains the supported invocation
and the handoff should say so.

### 5.2 Runtime AGENT Checks

Check `AGENT.md`.

It must **not** still contain template-only adoption logic such as:

- `## 1. Initialization Check`
- routing text back to `STARTER.md`
- framework-repo adoption fallback language
- unresolved `[Project Name]` placeholder text

If any of these remain: `error`.

It must reference `CODE-WORKFLOW-CONTRACT.md`.
If missing: `error`.

### 5.3 Overlay State Checks

Check `authorities/PROJECT-OVERLAY.md`.

The following fields must exist and hold valid values:

- `Adoption mode`
- `Adoption procedure`
- `Manual bootstrap status`
- `Manual readiness level`
- `Manual override acknowledged`
- `Code bootstrap mode`
- `Code bootstrap status`
- `Code bootstrap source type`
- `Code bootstrap requested output`
- `Runtime state command`
- `Route command`
- `Location command`
- `Governance status command`
- `Active diff command`
- `Workspace doctor command`
- `Handoff command`
- `IMPL check command`
- `Traceability check command`

Valid values:

- `Adoption mode`:
  - `greenfield`
  - `migration`
  - `code_first`
  - `unknown`
- `Adoption procedure`:
  - `starter_guided`
  - `unknown`
- `Manual bootstrap status`:
  - `pending`
  - `in-progress`
  - `completed`
  - `skipped_by_user`
  - `unknown`
- `Manual readiness level`:
  - `not_started`
  - `basic`
  - `operational`
  - `unknown`
- `Manual override acknowledged`:
  - `yes`
  - `no`
  - `unknown`
- `Code bootstrap mode`:
  - `not_required`
  - `local_code_first_derivation`
  - `external_source_integration`
  - `unknown`
- `Code bootstrap status`:
  - `not_required`
  - `pending`
  - `in-progress`
  - `completed`
  - `unknown`
- `Code bootstrap source type`:
  - `local_project`
  - `filesystem_repo`
  - `git_repo`
  - `url`
  - `web_research`
  - `archive`
  - `pasted_code`
  - `none`
  - `unknown`
- `Code bootstrap requested output`:
  - `not_required`
  - `bootstrap_docs_only`
  - `understanding_only`
  - `integration_recommendation`
  - `new_impl_required`
  - `implementation_candidate`
  - `unknown`
Operational tooling commands must name the installed `flowctl.sh` command for
the relevant operation.

Invalid or missing value: `error`.

### 5.4 Overlay Consistency Rules

Apply these rules:

1. If `manual bootstrap status = skipped_by_user`, then
   `manual override acknowledged` must be `yes`.
   Otherwise: `error`.

2. If `manual bootstrap status = completed`, then
   `manual readiness level` must be `basic` or `operational`.
   Otherwise: `error`.

3. If `code bootstrap mode = not_required`, then
   `code bootstrap status` should be `not_required` or `unknown`.
   Otherwise: `error`.

4. If `code bootstrap status = not_required`, then
   `code bootstrap mode` should be `not_required` or `unknown`.
   Otherwise: `error`.

5. If `code bootstrap mode = local_code_first_derivation`, then
   `adoption mode` must be `code_first`.
   Otherwise: `error`.

6. If `code bootstrap mode = local_code_first_derivation`, then
   `code bootstrap source type` should be `local_project` or `unknown`.
   Otherwise: `error`.

7. If `code bootstrap mode = external_source_integration`, then
   `code bootstrap source type` must not be `none` or `local_project`.
   Otherwise: `error`.

8. Operational tooling commands must exist for:
   - workspace doctor
   - runtime state inspection
   - runtime route inspection
   - overlay location resolution
   - governance status
   - active diff inspection
   - handoff checks
   - IMPL gate checks
   - traceability matrix checks

   Each command must use `flowctl.sh` and the matching subcommand.
   Missing or unrelated command: `error`.

### 5.5 Document Location Map Checks

Check `## 10. Document Location Map`.

It must contain rows for:

- `Requirements baseline`
- `Interactions`
- `Requirement diffs`
- `Requirement diff index`
- `Implementation packets`
- `Implementation packet index`
- `Review records`
- `Review index`
- `Test campaigns`
- `Test campaign index`
- `Test environment startup helper`
- `Traceability matrix`

For each row:

- if `Actual location = default`, use the default location
- otherwise use the declared actual path
- if the chosen path still contains placeholder text, emit `error`
- if the chosen path does not exist, emit `error`
- the `Traceability matrix` row must keep `Actual location = default`;
  otherwise emit `error`

Then verify the standing files and category creation templates exist at the
resolved category locations:

- `REQUIREMENTS_DIFF_INDEX.md` at the resolved `Requirement diff index`
  location
- `REQUIREMENTS-DIFF-TEMPLATE.md` in the resolved `Requirement diffs` location
- `IMPL-TEMPLATE.md` in the resolved `Implementation packets` location
- `REVIEW-INDEX.md` at the resolved `Review index` location
- `REVIEW-TEMPLATE.md` in the resolved `Review records` location
- `TEST-CAMPAIGN-INDEX.md` at the resolved `Test campaign index` location
- `TEST-CAMPAIGN-TEMPLATE.md` in the resolved `Test campaigns` location
- `TEST-ENVIRONMENT-STARTUP.md` at the resolved `Test environment startup
  helper` location

If a required standing file or category template is missing: `error`.

Also verify the resolved `Requirement diff index`:

- exists
- is a file
- is named exactly `REQUIREMENTS_DIFF_INDEX.md`
- does not duplicate active state in header fields
- contains `## 3. Current Active Diff`
- contains `## 4. Diff Ledger`
- sets `Active state = none` when `Active diff = none`
- sets `Active state = active head` when `Active diff` names a diff
- declares at most one ledger row with `State in index = active head`
- if `Active diff` is not `none`, the declared diff file exists in the
  resolved `Requirement diffs` location and is registered as `active head` in
  the ledger

If any of these fail: `error`.

### 5.6 Workspace Pass Condition

The workspace passes only if:

- all required files exist
- `AGENT.md` is runtime-ready rather than template-like
- overlay fields are valid
- overlay cross-field rules hold
- the declared document map resolves to existing paths
- required standing indexes, category templates, and startup helper exist at the
  resolved locations
- the resolved `REQUIREMENTS_DIFF_INDEX.md` passes the active-head and ledger
  consistency checks

### 5.7 Focused Artifact Checks

The installed `flowctl.sh` should expose focused checks for the artifact types
that most often drift during long LLM work:

- `check impl`
- `check matrix`
- `check diff`
- `check campaign`

`check campaign` must verify the validation-execution fields from
`06-VALIDATION-EXECUTION-CONTRACT.md`, including the adversarial validation
section, packet completion-state check, and pass-bias guard. A campaign that
has not checked packet completion or completed the pass-bias guard is not
authoritative acceptance evidence.

`check impl` must verify the behavioral definition gate and the completion
criteria ledger. A packet that claims `Implemented` while the ledger is
missing, incomplete, scaffolded, or contradicted by residual statuses is a
control-plane error. This check exists to prevent long chains from rewarding
movement instead of completion.

`check impl` must also treat `Scaffolded` as non-terminal: it requires concrete
ledger rows, at least one incomplete residual row, no terminal execution status,
and no ready-for-validation handoff claim as an implemented packet.

The framework repository may also expose `sync-check`, which compares installed
workspace control-plane files against the current framework repository. This is
not a replacement for project-specific review; it detects stale installed
contracts, templates, tooling, manual files, and legacy entrypoint/tooling
shapes.

---

## 6. Model-Executable Prompts

Use these prompts when you want another model to execute this spec directly.

### Framework mode

`Read tools/CONTROL-PLANE-LINT-SPEC.md and execute it in framework mode against this repository. Return Mode, Target, Errors, Warnings, and Summary only. Do not edit files.`

### Workspace mode

`Read tools/CONTROL-PLANE-LINT-SPEC.md and execute it in workspace mode against this adopted project. Return Mode, Target, Errors, Warnings, and Summary only. Do not edit files.`

---

## 7. Relation To The Python Validator

`tools/control_plane_lint.py` is the mechanical implementation.

This spec is the portable fallback.

If both are available, prefer the Python validator for repeatability.
If Python is unavailable, use this spec and report the result explicitly as a
model-executed integrity audit rather than a mechanical one.
