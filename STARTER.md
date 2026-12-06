# STARTER

This file is the guided adoption entrypoint for a model reading this
repository for the first time.

This is not a software project. It is a governance system for LLM-assisted
software development. Your role here is to help the user install this system
into a destination project.

---

## 0. What This Repo Is

This repository contains:

- a set of contract documents that define how humans and LLMs collaborate on
  software projects without losing control over time
- one session entrypoint template (`templates/AGENT-TEMPLATE.md`) that destination
  projects install at root
- a project overlay template, supporting installation, navigation, helper, and
  document creation templates
- a manual directory containing the front-facing operating manual, its
  onboarding bootstrap, and supporting notes
- one adoption procedure:
  - this guided procedure
- one post-adoption code integration tool:
  - `CODE-BOOTSTRAP.md`
- one root-level code development workflow contract:
  - `CODE-WORKFLOW-CONTRACT.md`
- a reader for browsing the contract documents offline

It is not a project. It has no requirements to implement, no traceability
matrix to update, and no IMPL packets to execute.

Do not create an `authorities/` folder here.
Do not execute project-level implementation work in this repository.
Do not expose a derived `AGENT.md` at the same logical level as this starter
inside the framework repository itself.

---

## 1. Establish Your Capability

Before anything else, determine which scenario applies:

**Scenario A — You have filesystem access**
You can create directories and files in the user's environment.
You will produce a real project structure.

**Scenario B — You do not have filesystem access**
You can only produce output for the user to apply manually.
You will generate the exact file contents and directory structure to copy.

Declare your scenario before proceeding.

---

## 2. Read The Adoption Set

Before starting the guided procedure, read in this order:

1. `flow-of-work-contract/00-INDEX.md`
2. `flow-of-work-contract/01-LLM-SESSION-CONTRACT.md`
3. `flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md`
4. `flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md`
5. `flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md`
6. `flow-of-work-contract/05-PROJECT-STRUCTURE.md`
7. `flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md`
8. `templates/PROJECT-OVERLAY.md`
9. `templates/AGENT-TEMPLATE.md`
10. `templates/IMPL-INDEX.md`
11. `templates/TRACEABILITY_MATRIX.md`
12. `templates/REQUIREMENTS-DIFF-TEMPLATE.md`
13. `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md`
14. `templates/IMPL-TEMPLATE.md`
15. `templates/REVIEW-INDEX-TEMPLATE.md`
16. `templates/REVIEW-TEMPLATE.md`
17. `templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md`
18. `templates/TEST-CAMPAIGN-TEMPLATE.md`
19. `templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md`
20. `CODE-WORKFLOW-CONTRACT.md`
21. `CODE-BOOTSTRAP.md`
22. `manual/REACHING-THE-LLMS.md`
23. `manual/MANUAL-BOOTSTRAP.md`
24. `templates/VISION-TEMPLATE.md`

Goal:

- understand the target project structure
- understand what gets copied as template
- understand what stays generic
- understand what must be project-specific
- understand how the code bootstrap is installed and later activated
- understand how the manual is installed and later used for user onboarding
- understand that document creation templates are drafting aids, while installed
  indexes and helpers become local navigation/support documents

---

## 3. Guided Procedure

Run these steps in sequence.
Ask one question at a time.
Do not skip ahead unless the user explicitly collapses steps.
Collapsing questions does not waive the initial project vision.

### Step 1 — Identify the project state

Ask:

"Which of these are we adopting into the flow of work: a new project from
scratch, an existing project with usable documents to migrate, or an existing
codebase without usable documents?"

Record one of:

- `greenfield`
- `migration`
- `code_first`

### Step 2 — Migration shape

If `adoption mode = migration`, ask:

"Do you want a clean reset of the documentation/control plane, or do you want
to migrate and preserve parts of the current documentation structure?"

Record one of:

- `clean_reset`
- `partial_migration`

If `adoption mode` is `greenfield` or `code_first`, skip this step.

### Step 3 — Project name

Ask:

"What is the name of your project? If you prefer not to set a name, I will
mark it as no-name."

Record the answer.

### Step 4 — Language configuration

Ask:

"What language should be used for our conversations? And what language should
all project documents be written in? These can be different."

Record:

- conversation language
- documentation language

### Step 4a — Define the initial project vision (required)

Use `templates/VISION-TEMPLATE.md` before proceeding to perimeter and
structure. This step is required for `greenfield`, `migration`, and
`code_first`, in Base or Integrated mode, with or without filesystem access.

- For greenfield, elicit the problem, audience, intended outcome, and
  boundaries from the stakeholder.
- For migration, reuse the existing vision and other accepted sources where
  they answer the template. Ask only for missing or conflicting decisions.
- For code-first, use the stakeholder's stated intent. Existing behavior may
  inform the discussion but cannot establish intent on its own. Do not defer
  the vision to code bootstrap.

Work in the declared documentation language. Resolve the necessary answers
one question at a time; stop adoption if the vision cannot be grounded. The
vision describes the project, not the current change. It does not substitute
for an accepted baseline, activate a diff, or admit a packet.

Prepare the filled draft now. Show it for confirmation in Step 11; do not
write before that confirmation. Preserve an existing vision if already
confirmed and complete; do not replace it with a blank template.

### Step 5 — System perimeter

Ask:

"In one or two sentences, what does this system do, and what must it never
touch?"

Record:

- allowed surface
- forbidden surface
- baseline assumption if the user gives one

### Step 6 — Protected subsystems

Ask:

"Are there any protected subsystems or areas that must never be changed
without your explicit approval?"

If yes, record:

- subsystem name
- why it is protected

If no, record `none declared`.

### Step 7 — Working-code behavioral reference

Ask:

"Is there an existing code area or prior implementation that should be treated
as the closest behavioral reference when future behavior is under-specified?"

Record:

- path / description
- or `none`

### Step 8 — Stable runtime context

Ask only for information that will remain useful after adoption. Do not ask for
implementation detail that belongs in requirements.

Ask:

"What runtime context should be predeclared now for future sessions? For
example: main code roots, primary test command, primary run or dev command,
runtime ecosystem, and any initial architecture intent in one or two
sentences."

Record only what the user can already state clearly:

- `primary_code_roots`
- `primary_test_command`
- `primary_run_command`
- `runtime_ecosystem`
- `initial_architecture_intent`
- `accepted_working_assumptions`

If unknown, record `none` or `not yet defined`.

Persist these values in `authorities/PROJECT-OVERLAY.md` only.
Do not duplicate them into `AGENT.md`.

### Step 8a — Manual onboarding starting state

Ask:

"What is your current familiarity with the framework manual: not started,
basic, operational, or do you want the installed project to skip guided manual
onboarding? Use operational only if you have covered the working loop,
Partial, campaign constructibility, scope issues, diff history, review holds,
campaign indexes, environment startup helpers, and blocker ledgers."

Record one of:

- `not_started`
- `basic`
- `operational`
- `skip`

### Step 9 — Structure negotiation

Present the canonical structure from `05-PROJECT-STRUCTURE.md`.

Then ask:

"Do you want to keep the default structure, adapt it while staying compatible
with direct template installation, or adopt a different final structure that
would require the starter to derive final project files before installation?"

Record one of:

- `default`
- `adapted_direct_copy`
- `structure_override`

If the user chooses `adapted_direct_copy`, record the intended final locations.
Use this outcome only when the installed templates can remain semantically
correct without rewriting their structural path assumptions.

If the user chooses `structure_override`, record:

- which operational layer folders are being renamed or relocated:
  - `baseline`
  - `interactions`
  - `diffs`
  - `impl`
  - `reviews`
  - `campaigns`
- whether the final `05-PROJECT-STRUCTURE.md` must be rewritten from the
  framework canonical version
- whether the starter is transforming the current working repository itself
  into the destination repository

Before proceeding, state explicitly to the user:

"In this phase-1 flow you may adapt the operational layer layout, but the
bootstrap anchors remain fixed: `AGENT.md` stays at root; `authorities/`
remains the authority root; `authorities/manual/`, `authorities/directions/`,
`PROJECT-OVERLAY.md`, the contract set, and `TRACEABILITY_MATRIX.md` keep their
framework locations.
`IMPL-INDEX.md` follows the final location of the `impl` layer you choose. If
your chosen `impl`, `diffs`, `reviews`, or `campaigns` locations would make
direct template paths false, this is a `structure_override` case."

### Step 10 — Existing documentation mapping

If `adoption mode = migration`, ask:

"What documentation already exists and should be mapped into the new structure?
For example: requirements, use cases, implementation notes, ADRs, test docs,
release docs."

Then classify with the user:

- what becomes `baseline`
- what becomes `interactions`
- what becomes `diffs`
- what becomes `impl`
- what becomes `reviews`
- what becomes `campaigns`
- what should stay archived and not govern the new system

Do not migrate content yet unless the user asks you to.
This step exists to decide mapping, not to rewrite history automatically.

If `adoption mode` is `greenfield` or `code_first`, skip this step.

### Step 11 — Preview the end state

Select the operating mode independently of adoption:

- **Base** (default): Markdown, Git and `flowctl`; no host integration.
- **Integrated / OpenCode**: same installed plane, plus the optional local
  adapter in `integrations/opencode/`. Using OpenCode alone does not imply
  consent to install it. Do not write to global host configuration here.

Before creating anything, summarize:

- project name
- adoption mode
- adoption procedure (`starter_guided`)
- operating mode and the exact optional integration files
- conversation language
- documentation language
- the filled initial project vision for stakeholder confirmation
- system perimeter
- protected subsystems
- behavioral reference
- runtime context, if declared
- manual onboarding starting state
- chosen structure outcome
- migration shape, if relevant

Ask:

"This is the structure and configuration I am about to create. Do you want to
proceed?"

Do not create files before the stakeholder confirms the vision and the
installation. If either is still unresolved, adoption is not complete.

### Step 12 — Create the structure

**Scenario A — filesystem access**

Create the agreed destination structure.

The starter must first determine whether the chosen structure is:

- `default`
- `adapted_direct_copy`
- `structure_override`

#### 12.1 Always-install control-plane files

Regardless of structure outcome, always ensure the destination project
receives:

- `AGENT.md`
- `authorities/PROJECT-OVERLAY.md`
- `authorities/TRACEABILITY_MATRIX.md`
- `authorities/flow-of-work-contract/*`
- `authorities/manual/*`
- `authorities/directions/vision.md`, filled and confirmed
- `authorities/directions/VISION-TEMPLATE.md`
- `authorities/directions/index.md`
- `IMPL-INDEX.md` at the final `impl` location
- `REQUIREMENTS_DIFF_INDEX.md` at the final diff-index location
- `REQUIREMENTS-DIFF-TEMPLATE.md` at the final `diffs` location
- `IMPL-TEMPLATE.md` at the final `impl` location
- `REVIEW-INDEX.md` at the final `reviews` location
- `REVIEW-TEMPLATE.md` at the final `reviews` location
- `TEST-CAMPAIGN-INDEX.md` at the final `campaigns` location
- `TEST-CAMPAIGN-TEMPLATE.md` at the final `campaigns` location
- `TEST-ENVIRONMENT-STARTUP.md` at the final `campaigns` location
- `CODE-BOOTSTRAP.md`
- `CODE-WORKFLOW-CONTRACT.md`
- `tools/flowctl.sh`
- `authorities/index.md`, derived from `templates/AUTHORITY-INDEX.md`

Apply the catalog in all adoption paths, including structure overrides and
chat-only output. Rewrite wikilink paths relative to `authorities/` using the
actual installed locations. For baseline and interactions create an
`index.md` per cataloged directory: a title, one or more category headings,
and wikilinks to actual documents when there are any. Use the existing
registers for diffs, implementation, review and campaigns. Do not duplicate
their statuses in the catalog.

Install the confirmed vision and copy `templates/VISION-TEMPLATE.md` into
`authorities/directions/` in every structure path. Create the directions
index with links `[[directions/vision|Project vision]]` and
`[[directions/VISION-TEMPLATE|Vision template]]`, relative to `authorities/`.
For chat-only output, provide these files and the confirmed vision as part of
the exact install set. A placeholder file is not a vision.

Install `DIRECTION-TEMPLATE.md` when the project chooses to record a greenfield
or pre-diff direction. Install `contracts/` and its
`CONTRACT-TEMPLATE.md` when there is a product boundary to specify. Give each
installed extension an `index.md`, record its path in overlay section 10,
and link it from the catalog. Do not install `findings/`: findings belong
in reviews. Under a structure override, categories outside `authorities/`
remain discoverable through the overlay, outside the native wiki catalog.

Keep the diff index idle when there is no admitted diff. If the stakeholder
has selected a direction for definition, set `Direction in definition` to
that document's workspace-relative path. Do not open an implementation
packet for this route.

In Integrated mode only, follow `integrations/opencode/README.md` for the
project-local files. Existing user instructions and settings remain in
place. The workstation skill may be installed once separately; it is not
part of the required project install set.

`TRACEABILITY_MATRIX.md` is always installed as a template. Its content may be
empty or skeletal, but the file itself is part of the operational control
plane and must exist for later sessions.

Populate `authorities/PROJECT-OVERLAY.md` with:

- project name
- `adoption mode`
- `adoption procedure = starter_guided`
- conversation language
- documentation language
- protected subsystems
- system perimeter
- baseline assumption
- behavioral reference
- runtime context, if declared
- document location map for the final adopted layout
- operational tooling commands in overlay sec. 11

For overlay section 8:

- if manual familiarity = `not_started`:
  - `manual bootstrap status = pending`
  - `manual readiness level = not_started`
  - `last manual checkpoint = none`
  - `manual override acknowledged = no`
- if manual familiarity = `basic`:
  - `manual bootstrap status = completed`
  - `manual readiness level = basic`
  - `last manual checkpoint = The Core Operating Rules`
  - `manual override acknowledged = no`
- if manual familiarity = `operational`:
  - `manual bootstrap status = completed`
  - `manual readiness level = operational`
  - `last manual checkpoint = Final Advice`
  - `manual override acknowledged = no`
- if manual familiarity = `skip`:
  - `manual bootstrap status = skipped_by_user`
  - `manual readiness level = not_started`
  - `last manual checkpoint = skipped by user`
  - `manual override acknowledged = yes`

For overlay section 9:

- if `adoption mode = greenfield`:
  - `code bootstrap mode = not_required`
  - `code bootstrap status = not_required`
  - `code bootstrap source type = none`
  - `code bootstrap source reference = none`
  - `code bootstrap requested output = not_required`
- if `adoption mode = migration`:
  - `code bootstrap mode = not_required`
  - `code bootstrap status = not_required`
  - `code bootstrap source type = none`
  - `code bootstrap source reference = none`
  - `code bootstrap requested output = not_required`
- if `adoption mode = code_first`:
  - `code bootstrap mode = local_code_first_derivation`
  - `code bootstrap status = pending`
  - `code bootstrap source type = local_project`
  - `code bootstrap source reference = repository root`
  - `code bootstrap requested output = bootstrap_docs_only`

The optional minimum operational docset remains optional only for:

- `REQUIREMENTS.md`
- `REQUIREMENTS_FUNCTIONAL.md`
- `REQUIREMENTS_NON_FUNCTIONAL.md`
- `USE_CASES_AND_SEQUENCES.md`

#### 12.2 Default or direct-copy case

If the structure result is `default` or `adapted_direct_copy`:

- copy `templates/AGENT-TEMPLATE.md` into the destination or private workspace as the
  working source for the final installed `AGENT.md`
- copy `templates/PROJECT-OVERLAY.md` directly into the destination as
  `authorities/PROJECT-OVERLAY.md`
- copy `templates/TRACEABILITY_MATRIX.md` directly into the destination as
  `authorities/TRACEABILITY_MATRIX.md`
- copy `manual/*` directly into the destination as `authorities/manual/`
- copy `templates/IMPL-INDEX.md` directly into the final `impl` location
- copy `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md` directly into the final
  `diffs` location as `REQUIREMENTS_DIFF_INDEX.md`
- copy `templates/REQUIREMENTS-DIFF-TEMPLATE.md` directly into the final
  `diffs` location
- copy `templates/IMPL-TEMPLATE.md` directly into the final `impl` location
- copy `templates/REVIEW-INDEX-TEMPLATE.md` directly into the final `reviews`
  location as `REVIEW-INDEX.md`
- copy `templates/REVIEW-TEMPLATE.md` directly into the final `reviews`
  location
- copy `templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md` directly into the final
  `campaigns` location as `TEST-CAMPAIGN-INDEX.md`
- copy `templates/TEST-CAMPAIGN-TEMPLATE.md` directly into the final
  `campaigns` location
- copy `templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md` directly into the
  final `campaigns` location as `TEST-ENVIRONMENT-STARTUP.md`
- copy `flow-of-work-contract/*` directly into the destination contract set
- copy `CODE-BOOTSTRAP.md` directly into the destination as
  `CODE-BOOTSTRAP.md`
- copy `CODE-WORKFLOW-CONTRACT.md` directly into the destination as
  `CODE-WORKFLOW-CONTRACT.md`
- copy `tools/flowctl.sh` directly into the destination as `tools/flowctl.sh`

After copying `tools/flowctl.sh`, make it operational in the destination
project. When filesystem shell access is available on macOS, Linux, or Windows
through Git Bash, run from the destination project root:

    chmod +x tools/flowctl.sh

The canonical invocation remains `bash tools/flowctl.sh ...` because it works
even when executable-bit preservation is unreliable. The executable bit is still
installed so local operators can also run `./tools/flowctl.sh ...` in
chmod-compatible shells.

No structure-override workspace is required in this branch.
The starter may still use a private working copy of `templates/AGENT-TEMPLATE.md`
before final promotion. Do not hand off the raw template unchanged.

#### 12.3 Structure-override case

If the structure result is `structure_override`:

1. create `.starter-work/`
2. copy into it the working sources needed for derivation:
   - `templates/AGENT-TEMPLATE.md`
   - `flow-of-work-contract/00-INDEX.md`
   - `flow-of-work-contract/05-PROJECT-STRUCTURE.md`
   - `CODE-BOOTSTRAP.md`
   - `CODE-WORKFLOW-CONTRACT.md`
   - `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md`
   - `templates/REVIEW-INDEX-TEMPLATE.md`
   - `templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md`
   - any other starter-needed source files
3. derive inside `.starter-work/`:
   - the final project-specific `AGENT.md`
   - the final project-specific `00-INDEX.md`
   - the final project-specific `05-PROJECT-STRUCTURE.md`
   - if needed, a final project-specific `CODE-BOOTSTRAP.md`
4. copy directly into the destination:
   - `templates/PROJECT-OVERLAY.md` -> `authorities/PROJECT-OVERLAY.md`
   - `templates/TRACEABILITY_MATRIX.md` -> `authorities/TRACEABILITY_MATRIX.md`
   - `manual/*` -> `authorities/manual/`
   - `templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md` -> the final `diffs`
     location as `REQUIREMENTS_DIFF_INDEX.md`
   - `templates/IMPL-INDEX.md` -> the final `impl` location chosen by the user
   - `templates/REQUIREMENTS-DIFF-TEMPLATE.md` -> the final `diffs` location
     chosen by the user
   - `templates/IMPL-TEMPLATE.md` -> the final `impl` location chosen by the user
   - `templates/REVIEW-INDEX-TEMPLATE.md` -> the final `reviews` location as
     `REVIEW-INDEX.md`
   - `templates/REVIEW-TEMPLATE.md` -> the final `reviews` location chosen by
     the user
   - `templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md` -> the final `campaigns`
     location as `TEST-CAMPAIGN-INDEX.md`
   - `templates/TEST-CAMPAIGN-TEMPLATE.md` -> the final `campaigns` location
     chosen by the user
   - `templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md` -> the final
     `campaigns` location as `TEST-ENVIRONMENT-STARTUP.md`
   - the contract set
   - `CODE-WORKFLOW-CONTRACT.md` -> `CODE-WORKFLOW-CONTRACT.md`
   - `tools/flowctl.sh` -> `tools/flowctl.sh`
5. replace only the file(s) that must become project-specific:
   - `AGENT.md`
   - `authorities/flow-of-work-contract/00-INDEX.md`
   - `authorities/flow-of-work-contract/05-PROJECT-STRUCTURE.md`
   - `CODE-BOOTSTRAP.md` if a derived copy was needed
6. promote only the final derived results into the destination project
7. remove `.starter-work/` when promotion is complete

The final promoted `AGENT.md` remains the single structural anchor used by the
next session.

The final promoted `05-PROJECT-STRUCTURE.md` becomes the structural contract of
the adopted project, even if it no longer matches the framework repository's
canonical default.

When the starter derives `AGENT.md` in the private workspace, it may rewrite:

- first-read paths
- IMPL index path
- diffs, reviews, and campaigns paths
- any other structural references needed so that the next session can start
  from `AGENT.md` alone and still find the control plane

Do not rewrite `TRACEABILITY_MATRIX.md` away from
`authorities/TRACEABILITY_MATRIX.md`.

The working `AGENT.md` source may temporarily still contain template-only
placeholders or adoption fallback routing. Those parts belong to the template
stage, not to the final adopted project.

When the starter derives `00-INDEX.md` in the private workspace, it may
rewrite:

- the authority-note references to operational layer locations
- any reading guidance that would otherwise name canonical layer paths that are
  false in the adopted project
- any cross-reference that must align with the final project-specific
  `05-PROJECT-STRUCTURE.md`

When the starter derives `05-PROJECT-STRUCTURE.md` in the private workspace, it
may rewrite:

- the canonical tree shown to the next session
- the authority table entries
- the location statements for baseline, interactions, diffs, impl, reviews, and
  campaigns

`TRACEABILITY_MATRIX.md` remains a fixed bootstrap anchor at
`authorities/TRACEABILITY_MATRIX.md`; do not derive an alternate traceability
location.

If `CODE-BOOTSTRAP.md` needs project-specific structural references in order to
operate coherently later, the starter may derive a final copy in
`.starter-work/` and promote that copy into the destination project.

If no such changes are required, copy the framework file directly.

After installing or deriving `tools/flowctl.sh`, run the same activation step
from the destination project root when filesystem shell access is available on
macOS, Linux, or Windows through Git Bash:

    chmod +x tools/flowctl.sh

If chmod-style permissions are unavailable, keep `bash tools/flowctl.sh ...` as
the supported invocation and record that executable-bit activation could not be
verified in the handoff notes.

If the user wants the minimum operational docset immediately:

- for `greenfield` or `migration`, create the baseline and interaction files at
  their final adopted locations chosen during structure negotiation:
  - `REQUIREMENTS.md`
  - `REQUIREMENTS_FUNCTIONAL.md`
  - `REQUIREMENTS_NON_FUNCTIONAL.md`
  - `USE_CASES_AND_SEQUENCES.md`
- for `code_first`, create only the final adopted baseline and interaction
  folders, without deriving their content yet

Populate created files only with:

- collected answers
- minimal placeholder structure

Do not invent project requirements.
Do not derive code-first baseline or interaction content here.

When writing files:

- write project-specific persistent configuration into
  `authorities/PROJECT-OVERLAY.md`
- keep `AGENT.md` focused on runtime behavior, read order, and rules
- let the starter, not the installed `AGENT.md`, own adoption-time validation
- do not turn `AGENT.md` into a second overlay
- do not duplicate runtime context across multiple files unless `AGENT.md`
  needs a minimal reference to read it from the overlay
- do not let `.starter-work/` or transient adaptation notes survive into the
  final destination project

### Step 12.4 — Final AGENT promotion and workspace validation

Before handoff, perform a starter preflight on the installed control plane.

This preflight checks the installed files and overlay state before the final
runtime `AGENT.md` is promoted. It does not replace the deterministic workspace
doctor.

Check at least:

- `authorities/PROJECT-OVERLAY.md` exists and its project identity is no longer
  `[Project Name]`
- `authorities/index.md` points to the installed catalog documents; run
  `bash tools/flowctl.sh check catalog .` when the shell is available
- `authorities/directions/vision.md` contains all sections of the confirmed
  vision, without template placeholders, and is linked from the directions
  index. `authorities/directions/VISION-TEMPLATE.md` is installed next to it.
- `authorities/flow-of-work-contract/00-INDEX.md` exists
- `authorities/flow-of-work-contract/01-LLM-SESSION-CONTRACT.md` exists
- `authorities/flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md` exists
- `authorities/flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md` exists
- `authorities/flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md` exists
- `authorities/flow-of-work-contract/05-PROJECT-STRUCTURE.md` exists
- `authorities/flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md` exists
- `authorities/TRACEABILITY_MATRIX.md` exists
- `authorities/manual/MANUAL-BOOTSTRAP.md` exists
- `authorities/manual/REACHING-THE-LLMS.md` exists
- `CODE-BOOTSTRAP.md` exists
- `CODE-WORKFLOW-CONTRACT.md` exists
- the installed `IMPL-INDEX.md` exists at the final location declared by the
  overlay
- the installed `REQUIREMENTS_DIFF_INDEX.md` exists at the final location
  declared by the overlay's `Requirement diff index` row
- the installed `REQUIREMENTS-DIFF-TEMPLATE.md` exists at the final `diffs`
  location declared by the overlay
- the installed `IMPL-TEMPLATE.md` exists at the final `impl` location
  declared by the overlay
- the installed `REVIEW-INDEX.md` exists at the final `reviews` location
  declared by the overlay
- the installed `REVIEW-TEMPLATE.md` exists at the final `reviews` location
  declared by the overlay
- the installed `TEST-CAMPAIGN-INDEX.md` exists at the final `campaigns`
  location declared by the overlay
- the installed `TEST-CAMPAIGN-TEMPLATE.md` exists at the final `campaigns`
  location declared by the overlay
- the installed `TEST-ENVIRONMENT-STARTUP.md` exists at the final `campaigns`
  location declared by the overlay
- `tools/flowctl.sh` exists in the destination project
- `tools/flowctl.sh` has been activated with `chmod +x tools/flowctl.sh` when
  the available shell supports chmod-style permissions
- overlay sec. 11 records the installed `flowctl.sh` commands for:
  - runtime state inspection
  - runtime route inspection
  - overlay location resolution
  - workspace doctor
  - governance status
  - active diff inspection
  - handoff checks
  - IMPL gate checks
  - traceability matrix checks
- if the structure was adapted, the overlay document map matches the files
  actually installed
- overlay sec. 8 declares a non-placeholder manual onboarding state
- if `manual bootstrap status = skipped_by_user`, overlay sec. 8 also declares:
  - `manual override acknowledged = yes`
- if `adoption mode = code_first`, overlay sec. 9 declares:
  - `code bootstrap mode = local_code_first_derivation`
  - `code bootstrap status = pending`
- otherwise overlay sec. 9 declares:
  - `code bootstrap mode = not_required`
  - `code bootstrap status = not_required`

If these checks do not pass, do not hand off the project as ready.
Fix the destination control plane first.

After the preflight passes, promote the final installed `AGENT.md`.

The starter may derive this final `AGENT.md` from the template even when the
structure is not overridden. The goal is to leave a runtime-ready entrypoint,
not an adoption procedure.

This finalization is mandatory for every successful adoption path.
The installed project must never keep the raw template form as its final
`AGENT.md`.

The final installed `AGENT.md` should:

- keep the manual-bootstrap handoff
- keep the code-bootstrap handoff
- keep the `CODE-WORKFLOW-CONTRACT.md` read and hard-stop reference
- keep the lightweight runtime boot sequence
- use overlay sec. 10 for installed locations
- use overlay sec. 11 for operational tooling
- keep only essential runtime hard stops
- resolve installed paths coherently when structure was adapted
- remove unresolved placeholders and adoption fallback routing to `STARTER.md`
- keep no adoption-procedure logic once the starter has validated the
  destination control plane successfully

After the final `AGENT.md` has been promoted, run the deterministic validator
from the destination project root when shell access is available:

    chmod +x tools/flowctl.sh
    bash tools/flowctl.sh doctor . --mode workspace

If the result does not report `errors=0`, do not hand off the project as ready.
Fix the destination control plane first.

If shell access is unavailable, apply the preflight checklist and final
`AGENT.md` checks manually.

In no-filesystem mode, simulate the same finalization privately and output only
the final promoted `AGENT.md`, not the raw working source.

Optional human-support artifacts may also be installed if the user wants them:

- `reader/`
- `beginning/STARTER-DIFF.md`

Do not install framework-repository residue into the destination project.

**Scenario B — no filesystem access**

Produce:

- the directory tree
- the list of files to create
- the contents of each file ready to copy

If the structure outcome is `structure_override`, simulate `.starter-work/`
privately in your own reasoning and output only the final derived files.

### Step 13 — Install set check

Before handoff, state explicitly which files belong in the destination project.

The required install set is:

- `AGENT.md`
- `authorities/PROJECT-OVERLAY.md`
- `authorities/TRACEABILITY_MATRIX.md`
- `authorities/flow-of-work-contract/*`
- `authorities/manual/*`
- `authorities/directions/vision.md`
- `authorities/directions/VISION-TEMPLATE.md`
- `authorities/directions/index.md`
- `IMPL-INDEX.md` at the final `impl` location
- `REQUIREMENTS_DIFF_INDEX.md` at the final diff-index location
- `REQUIREMENTS-DIFF-TEMPLATE.md` at the final `diffs` location
- `IMPL-TEMPLATE.md` at the final `impl` location
- `REVIEW-INDEX.md` at the final `reviews` location
- `REVIEW-TEMPLATE.md` at the final `reviews` location
- `TEST-CAMPAIGN-INDEX.md` at the final `campaigns` location
- `TEST-CAMPAIGN-TEMPLATE.md` at the final `campaigns` location
- `TEST-ENVIRONMENT-STARTUP.md` at the final `campaigns` location
- `CODE-BOOTSTRAP.md`
- `CODE-WORKFLOW-CONTRACT.md`
- `tools/flowctl.sh`
- `authorities/index.md` and the cataloged directory indexes
- any minimum operational docs explicitly created during adoption

When filesystem shell access is available on macOS, Linux, or Windows through
Git Bash, the starter must run `chmod +x tools/flowctl.sh` in the destination
project before handoff. If executable-bit activation cannot be verified, the
handoff must state that the supported invocation is `bash tools/flowctl.sh ...`.

The Python validator remains available in the framework repository for
operators who prefer Python 3. It is not part of the required installed
workspace set unless the user explicitly asks to copy both `tools/flowctl.py`
and its helper `tools/control_plane_lint.py`.

The optional human-support set is:

- `reader/`
- `beginning/STARTER-DIFF.md`

The non-install set is:

- `STARTER.md`
- `README.md`
- `WHY.md`
- `LLM-CONTRIBUTORS.md`
- `.starter-work/`
- any temporary review, preparation, probe, or transient adaptation note that
  belongs only to this framework repository

If the user wants to keep an additional framework file, require an explicit
decision and state that it is being kept as a human-support artifact, not as
part of the operational control plane.

### Step 14 — Beginning record

If filesystem access is available, offer:

"Would you like me to save a record of this adoption in a `beginning/`
folder? It is optional and not part of the operational structure."

If accepted, create:

- `beginning/STARTER-DIFF.md`

Include:

- all answers collected
- structure decisions
- adoption mode
- migration shape if relevant
- files created
- files intentionally deferred

### Step 15 — End-state summary

At the end, produce an explicit summary containing:

- project identity
- adoption mode
- adoption procedure
- confirmed vision path
- selected languages
- perimeter
- protected subsystems
- behavioral reference
- persisted runtime context, if any
- structure adopted
- whether direct template copy or `structure_override` was used
- whether `.starter-work/` was created
- whether `.starter-work/` was removed
- whether `AGENT.md` was copied directly or derived privately
- whether `00-INDEX.md` was copied directly or derived privately
- whether `05-PROJECT-STRUCTURE.md` was copied directly or derived privately
- whether `CODE-BOOTSTRAP.md` was copied directly or derived privately
- whether `CODE-WORKFLOW-CONTRACT.md` was copied directly
- files created
- files deferred
- optional human-support artifacts retained
- framework files intentionally excluded
- exact location of the destination repository
- first document to use in the next working session

### Step 16 — Handoff

If `adoption mode = code_first`, conclude with:

"Your project is adopted for this flow of work. Start the first working session
from `AGENT.md` at the project root. If overlay sec. 8 still declares manual
onboarding pending or in progress, `AGENT.md` will first route that session
into `authorities/manual/MANUAL-BOOTSTRAP.md`. After manual onboarding is
completed or explicitly skipped, the same `AGENT.md` routing chain evaluates
overlay sec. 9. If it still declares
`code bootstrap mode = local_code_first_derivation` and
`code bootstrap status = pending`, `AGENT.md` runs `CODE-BOOTSTRAP.md` before
normal initiative work begins. Normal code work after bootstrap is governed by
`CODE-WORKFLOW-CONTRACT.md`."

Otherwise conclude with:

"Your project is adopted for this flow of work. From now on, start new
sessions from `AGENT.md` at the project root. If overlay sec. 8 still declares
manual onboarding pending or in progress, `AGENT.md` will first route the
session into `authorities/manual/MANUAL-BOOTSTRAP.md`; if manual onboarding is
completed or explicitly skipped, resolve the current route from the control plane in
`authorities/`. `CODE-BOOTSTRAP.md` remains installed as a dormant integration
artifact unless later operational state activates it. Normal code work is
governed by `CODE-WORKFLOW-CONTRACT.md`."

---

## 4. What Not To Do

- Do not invent product requirements during adoption.
- Do not open `IMPL-*` packets during adoption unless the user explicitly
  asks to migrate an active initiative immediately.
- Do not update a traceability matrix with implementation claims during
  adoption.
- Do not silently migrate historical documents into authoritative folders.
- Do not treat old project notes as canonical without explicit user mapping.
- Do not confuse this repository with the destination project.
- Do not persist adoption-only conversational notes into the overlay.
- Do not store runtime context in both overlay and entrypoint files.
- Do not copy the entire framework repository into the destination project by
  default.
- Do not leave `STARTER.md` in the destination project as an operational file.
- Do not leave `.starter-work/` or transient adaptation notes in the
  destination project.
- Do not run `CODE-BOOTSTRAP.md` during the adoption session itself.

---

## 5. Adoption Note

This starter intentionally separates:

- adoption procedure ownership
- persistent project configuration
- runtime entrypoint behavior
- structural contract finalization
- post-adoption code integration work

The adoption procedure belongs here.
Persistent project facts belong in `PROJECT-OVERLAY.md`.
Runtime operating rules belong in `AGENT.md`.
The final structural contract of the adopted project belongs in the installed
`05-PROJECT-STRUCTURE.md`.
Code integration and code-first derivation belong in `CODE-BOOTSTRAP.md` and
begin only after adoption has completed or when later operational state
explicitly activates that tool. Code development execution discipline belongs
in `CODE-WORKFLOW-CONTRACT.md` and is read by the installed `AGENT.md` during
normal runtime work.
