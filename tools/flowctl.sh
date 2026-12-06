#!/usr/bin/env bash
# Run 'bash tools/flowctl.sh --help' before using this tool.
#
# flowctl — deterministic flow-of-work governance CLI
# Validates document structure and gate records.
# Does not call models, judge product merit, or accept work.

set -uo pipefail

# ── issue tracking ─────────────────────────────────────────────────────────────

ERR_COUNT=0
WARN_COUNT=0
ISSUE_LOG=""

emit_error() {
  local code="$1" msg="$2"
  ISSUE_LOG="${ISSUE_LOG}ERROR: [${code}] ${msg}"$'\n'
  ERR_COUNT=$(( ERR_COUNT + 1 ))
}

emit_warning() {
  local code="$1" msg="$2"
  ISSUE_LOG="${ISSUE_LOG}WARNING: [${code}] ${msg}"$'\n'
  WARN_COUNT=$(( WARN_COUNT + 1 ))
}

emit_ok() { printf 'OK: %s\n' "$1"; }

print_issues() {
  local mode="$1" root="$2"
  printf '%s' "$ISSUE_LOG"
  printf 'SUMMARY: mode=%s root=%s errors=%d warnings=%d\n' \
    "$mode" "$root" "$ERR_COUNT" "$WARN_COUNT"
}

reset_issues() {
  ERR_COUNT=0; WARN_COUNT=0; ISSUE_LOG=""
}

# ── portable path resolution ───────────────────────────────────────────────────

resolve_dir() {
  local p="$1"
  ( cd "$p" 2>/dev/null && pwd ) || printf '%s' "$p"
}

resolve_target_dir() {
  local p="$1"
  [[ -d "$p" ]] || return 1
  ( cd -P -- "$p" && pwd -P )
}

resolve_file_path() {
  local p="$1"
  local d b
  d=$(dirname "$p")
  b=$(basename "$p")
  printf '%s/%s' "$(resolve_dir "$d")" "$b"
}

resolve_workspace_file() {
  local root="$1" p="$2"
  case "$p" in
    /*) printf '%s' "$p" ;;
    *)  printf '%s/%s' "$root" "$p" ;;
  esac
}

# ── string helpers ─────────────────────────────────────────────────────────────

normalize_label() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -s ' \t' ' ' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

clean_cell() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//;s/^`//;s/`$//'
}

document_cell() {
  local value pattern='^\[[^][]+\]\(<?([^<>]+)>?\)$'
  value=$(clean_cell "$1")
  if [[ "$value" =~ $pattern ]]; then
    value="${BASH_REMATCH[1]}"
  fi
  printf '%s' "${value#./}"
}

is_placeholder() {
  local v
  v=$(clean_cell "$1")
  case "$v" in
    "") return 0 ;;
    *"["*"]"*) return 0 ;;
    *) return 1 ;;
  esac
}

require_exists() {
  local root="$1" relpath="$2"
  [[ -e "$root/$relpath" ]] || emit_error "missing-file" "Expected path not found: $relpath"
}

# ── frontmatter ────────────────────────────────────────────────────────────────

get_frontmatter_field() {
  local text="$1" key="$2"
  printf '%s\n' "$text" | awk -v key="$key" '
    /^---$/ { if (in_fm) exit; in_fm=1; next }
    in_fm && /^---$/ { exit }
    in_fm {
      n = index($0, ":")
      if (n > 0) {
        k = substr($0, 1, n-1)
        v = substr($0, n+1)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
        if (k == key) { print v; exit }
      }
    }
  '
}

metadata_status() {
  local path="$1"
  local text status
  text=$(cat "$path" 2>/dev/null || printf '')
  status=$(get_frontmatter_field "$text" "status")
  if [[ -z "$status" ]]; then
    status=$(get_strong_field "$text" "status")
  fi
  printf '%s' "${status:-unknown}"
}

# ── strong fields: **key:** value ──────────────────────────────────────────────

get_strong_field() {
  local text="$1" key="$2"
  local nkey
  nkey=$(normalize_label "$key")
  printf '%s\n' "$text" | awk -v nkey="$nkey" '
    /^\*\*[^:]+:\*\*/ {
      k = $0; v = $0
      gsub(/^\*\*/, "", k); gsub(/:\*\*.*$/, "", k)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", k)
      k = tolower(k); gsub(/[[:space:]]+/, " ", k)
      if (k == nkey) {
        gsub(/^\*\*[^:]*:\*\*[[:space:]]*/, "", v)
        gsub(/[[:space:]]+$/, "", v)
        print v; exit
      }
    }
  '
}

has_strong_field() {
  local text="$1" key="$2"
  local val
  val=$(get_strong_field "$text" "$key")
  [[ -n "$val" ]]
}

# ── section extraction ─────────────────────────────────────────────────────────

extract_section() {
  local text="$1" heading="$2"
  printf '%s\n' "$text" | awk -v h="$heading" '
    $0 == h   { found=1; next }
    found && /^## / { exit }
    found     { print }
  '
}

# ── markdown table helpers ─────────────────────────────────────────────────────

table_rows() {
  local text="$1"
  printf '%s\n' "$text" | grep '^|' | grep -v '^|[-: |]*$'
}

get_cell() {
  local row="$1" n="$2"
  printf '%s' "$row" | sed 's/^|//;s/|$//' | awk -F'|' -v n="$n" '{ gsub(/^[[:space:]]+|[[:space:]]+$/, "", $n); print $n }'
}

count_cells() {
  local row="$1"
  printf '%s' "$row" | sed 's/^|//;s/|$//' | awk -F'|' '{ print NF }'
}

# ── mode detection ─────────────────────────────────────────────────────────────

detect_mode() {
  local root="$1"
  if [[ -d "$root/flow-of-work-contract" && -d "$root/templates" ]]; then
    printf 'framework'
  elif [[ -d "$root/authorities/flow-of-work-contract" ]]; then
    printf 'workspace'
  else
    printf 'unknown'
  fi
}

# ── overlay location map ───────────────────────────────────────────────────────

# outputs lines of: doc_type TAB default_loc TAB actual_loc
parse_overlay_map() {
  local section="$1"
  table_rows "$section" | tail -n +2 | while IFS= read -r row; do
    local n
    n=$(count_cells "$row")
    [[ "$n" -lt 3 ]] && continue
    local dt dl al
    dt=$(get_cell "$row" 1)
    dl=$(get_cell "$row" 2)
    al=$(get_cell "$row" 3)
    printf '%s\t%s\t%s\n' "$dt" "$dl" "$al"
  done
}

resolve_declared_path() {
  local root="$1" default_loc="$2" actual_loc="$3" row_name="$4"
  local chosen
  actual_loc=$(clean_cell "$actual_loc")
  default_loc=$(clean_cell "$default_loc")
  if [[ "$(printf "%s" "$actual_loc" | tr '[:upper:]' '[:lower:]')" == "default" ]]; then
    chosen="$default_loc"
  else
    chosen="$actual_loc"
  fi
  if [[ -z "$chosen" ]] || is_placeholder "$chosen"; then
    emit_error "overlay-map-placeholder" \
      "Document location map row '$row_name' is still placeholder-like: $actual_loc"
    printf ''; return
  fi
  case "$chosen" in
    /*) printf '%s' "$chosen" ;;
    *)  printf '%s/%s' "$root" "$chosen" ;;
  esac
}

# ── diff index ─────────────────────────────────────────────────────────────────

overlay_location() {
  local root="$1" row_name="$2"
  local overlay="$root/authorities/PROJECT-OVERLAY.md"
  [[ ! -f "$overlay" ]] && return
  local text map_section nrow
  text=$(cat "$overlay")
  map_section=$(extract_section "$text" "## 10. Document Location Map")
  [[ -z "$map_section" ]] && return
  nrow=$(normalize_label "$row_name")
  while IFS=$'\t' read -r dt dl al; do
    [[ "$(normalize_label "$dt")" == "$nrow" ]] || continue
    resolve_declared_path "$root" "$dl" "$al" "$row_name"
    return
  done < <(parse_overlay_map "$map_section")
}

read_scope_fields() {
  local section="$1" row key value seen='|'
  scope_diff="" scope_state="" scope_family="" scope_direction="" scope_corrective="" scope_diff_path=""
  while IFS= read -r row; do
    key=$(normalize_label "$(get_cell "$row" 1)")
    value=$(clean_cell "$(get_cell "$row" 2)")
    case "$key" in
      "active diff") scope_diff=$(document_cell "$value") ;;
      "active state") scope_state="$value" ;;
      "implementation family") scope_family="$value" ;;
      "direction in definition") scope_direction=$(document_cell "$value") ;;
      "review corrective") scope_corrective=$(document_cell "$value") ;;
      *) continue ;;
    esac
    if [[ "$seen" == *"|$key|"* ]]; then
      emit_error "diff-index-duplicate-field" "Current Active Diff repeats '$key'; keep a single row."
    fi
    seen="$seen$key|"
  done < <(table_rows "$section" | tail -n +2)
  [[ "$(normalize_label "$scope_direction")" == "none" ]] && scope_direction=""
  [[ "$(normalize_label "$scope_corrective")" == "none" ]] && scope_corrective=""
}

# ── substring order ────────────────────────────────────────────────────────────

check_substring_order() {
  local text="$1" first="$2" second="$3" code="$4" msg="$5"
  local fi si
  fi=$(printf '%s\n' "$text" | grep -nF "$first"  | head -1 | cut -d: -f1)
  si=$(printf '%s\n' "$text" | grep -nF "$second" | head -1 | cut -d: -f1)
  if [[ -z "$fi" || -z "$si" ]] || [[ "$fi" -gt "$si" ]]; then
    emit_error "$code" "$msg"
  fi
}

# ── overlay field validation ───────────────────────────────────────────────────

valid_values_for() {
  local key="$1"
  case "$key" in
    "adoption mode")
      printf 'greenfield migration code_first unknown' ;;
    "adoption procedure")
      printf 'starter_guided unknown' ;;
    "manual bootstrap status")
      printf 'pending in-progress completed skipped_by_user unknown' ;;
    "manual readiness level")
      printf 'not_started basic operational unknown' ;;
    "manual override acknowledged")
      printf 'yes no unknown' ;;
    "code bootstrap mode")
      printf 'not_required local_code_first_derivation external_source_integration unknown' ;;
    "code bootstrap status")
      printf 'not_required pending in-progress completed unknown' ;;
    "code bootstrap source type")
      printf 'local_project filesystem_repo git_repo url web_research archive pasted_code none unknown' ;;
    "code bootstrap requested output")
      printf 'not_required bootstrap_docs_only understanding_only integration_recommendation new_impl_required implementation_candidate unknown' ;;
  esac
}

check_allowed_value() {
  local text="$1" key="$2"
  local value
  value=$(get_strong_field "$text" "$key")
  value=$(clean_cell "$value")
  if [[ -z "$value" ]]; then
    emit_error "missing-overlay-field" "Missing overlay field: $key"
    return
  fi
  local valid found=0
  valid=$(valid_values_for "$key")
  local v
  for v in $valid; do
    [[ "$v" == "$value" ]] && found=1 && break
  done
  [[ "$found" -eq 0 ]] && emit_error "invalid-overlay-value" "Invalid value for '$key': $value"
}

# ── validate diff index ────────────────────────────────────────────────────────

validate_diff_index() {
  local index_path="$1" diff_dir="$2"
  [[ ! -f "$index_path" ]] && return
  local fname
  fname=$(basename "$index_path")
  [[ "$fname" != "REQUIREMENTS_DIFF_INDEX.md" ]] && \
    emit_error "diff-index-wrong-name" \
      "Requirement diff index must be named REQUIREMENTS_DIFF_INDEX.md: $index_path"

  local text
  text=$(cat "$index_path")
  local f
  for f in "current active diff" "current implementation family"; do
    has_strong_field "$text" "$f" && \
      emit_error "diff-index-duplicate-state" \
        "REQUIREMENTS_DIFF_INDEX.md duplicates active state in header field: $f"
  done

  local active_section
  active_section=$(extract_section "$text" "## 3. Current Active Diff")
  if [[ -z "$active_section" ]]; then
    emit_error "diff-index-active-section-missing" \
      "REQUIREMENTS_DIFF_INDEX.md missing section: ## 3. Current Active Diff"
    return
  fi

  read_scope_fields "$active_section"
  local active_diff="$scope_diff" active_state="$scope_state"

  [[ -z "$active_diff" ]] && \
    emit_error "diff-index-active-diff-missing" \
      "Current Active Diff table does not define Active diff" && return
  [[ -z "$active_state" ]] && \
    emit_error "diff-index-active-state-missing" \
      "Current Active Diff table does not define Active state" && return

  local ad_lower as_lower
  ad_lower=$(printf "%s" "$active_diff" | tr '[:upper:]' '[:lower:]')
  as_lower=$(printf "%s" "$active_state" | tr '[:upper:]' '[:lower:]')

  [[ "$ad_lower" == "none" && "$as_lower" != "none" ]] && \
    emit_error "diff-index-state-mismatch" "Active state must be none when Active diff is none"
  [[ "$ad_lower" != "none" && "$as_lower" != "active head" ]] && \
    emit_error "diff-index-state-mismatch" "Active state must be active head when Active diff names a diff"

  if [[ "$ad_lower" != "none" ]]; then
    if is_placeholder "$active_diff"; then
      emit_error "diff-index-active-placeholder" \
        "Active diff is still placeholder-like: $active_diff"
    else
      local active_path
      case "$active_diff" in
        /*) active_path="$active_diff" ;;
        *)  active_path="$diff_dir/$active_diff" ;;
      esac
      scope_diff_path="$active_path"
      [[ ! -f "$active_path" ]] && \
        emit_error "diff-index-active-missing" \
          "Active diff declared by REQUIREMENTS_DIFF_INDEX.md does not exist: $active_path"
    fi
  fi

  local ledger_section
  ledger_section=$(extract_section "$text" "## 4. Diff Ledger")
  if [[ -z "$ledger_section" ]]; then
    emit_error "diff-index-ledger-missing" \
      "REQUIREMENTS_DIFF_INDEX.md missing section: ## 4. Diff Ledger"
    return
  fi

  local active_head_count=0 active_heads="" has_active_ledger=0 active_name row n st entry
  active_name=$(basename "$active_diff")
  while IFS= read -r row; do
    n=$(count_cells "$row")
    [[ "$n" -lt 3 ]] && continue
    st=$(normalize_label "$(clean_cell "$(get_cell "$row" 3)")")
    [[ "$st" == "active head" ]] || continue
    entry=$(document_cell "$(get_cell "$row" 1)")
    active_head_count=$(( active_head_count + 1 ))
    active_heads="${active_heads:+$active_heads, }$entry"
    [[ "$entry" == "$active_diff" || "$entry" == "$active_name" ]] && has_active_ledger=1
  done < <(table_rows "$ledger_section" | tail -n +2)

  [[ "$active_head_count" -gt 1 ]] && \
    emit_error "diff-index-multiple-active-heads" \
      "Diff ledger has multiple active heads: $active_heads. Reconcile them with the Current Active Diff table."

  if [[ "$ad_lower" == "none" ]]; then
    [[ "$active_head_count" -ne 0 ]] && \
      emit_error "diff-index-idle-with-head" \
        "Active diff is none but the ledger marks $active_heads active. Reconcile the pointer and ledger."
    [[ -n "$scope_corrective" ]] && \
      emit_error "diff-index-idle-with-corrective" "No review corrective is executable while Active diff is none."
  else
    [[ "$has_active_ledger" -eq 0 ]] && \
      emit_error "diff-index-ledger-mismatch" \
        "Active diff '$active_diff' is not registered as active head (ledger: ${active_heads:-none})."
    [[ -n "$scope_direction" ]] && \
      emit_error "diff-index-direction-with-head" "Clear Direction in definition before admitting an active head. The direction document is preserved."
  fi
  return 0
}

# Scope pointers are worktree-relative, unlike historical overlay locations.
scope_document() {
  local root="$1" value="$2" base="$3" pattern="$4" path parent
  [[ "$value" =~ ^[^/].*\.md$ && "$value" != *$'\n'* && "$value" != *$'\r'* && "$value" != *$'\t'* ]] || return 1
  path="$root/$value"
  [[ -f "$path" && ! -L "$path" ]] || return 1
  parent=$(cd -P -- "$(dirname "$path")" && pwd -P) || return 1
  [[ -n "$base" && "$base" == "$root/"* && ( "$parent" == "$base" || "$parent" == "$base/"* ) ]] || return 1
  [[ "$(basename "$path")" == $pattern ]] || return 1
  printf '%s/%s' "$parent" "$(basename "$path")"
}

scope_category() {
  local root="$1" label="$2" fallback="$3" path
  path=$(overlay_location "$root" "$label")
  ( cd -P -- "${path:-$root/$fallback}" 2>/dev/null && pwd -P )
}

scope_value_present() {
  local value pattern='^\[[^][]+\]$'
  value=$(clean_cell "$1")
  [[ -n "$value" && ! "$value" =~ $pattern ]]
}

validate_scope_links() {
  local root="$1" base packet packet_text review review_text finding row field decision=0 found=0
  if [[ -n "$scope_direction" ]]; then
    base=$(scope_category "$root" Directions authorities/directions)
    if ! scope_direction_path=$(scope_document "$root" "$scope_direction" "$base" 'DIRECTION-*.md') ||
      [[ "$(basename "$scope_direction_path")" == "DIRECTION-TEMPLATE.md" ]]; then
      emit_error "direction-pointer-invalid" "Direction in definition must name an existing DIRECTION-*.md under the declared directions directory, not its template."
    fi
  fi
  [[ -n "$scope_corrective" ]] || return 0
  base=$(scope_category "$root" "Implementation packets" authorities/impl)
  if ! packet=$(scope_document "$root" "$scope_corrective" "$base" 'IMPL-*.md') ||
    [[ "$(basename "$packet")" == "IMPL-TEMPLATE.md" || "$(basename "$packet")" == "IMPL-INDEX.md" ]]; then
    emit_error "review-corrective-invalid" "Review corrective must name one existing IMPL packet under the declared implementation directory."
    return
  fi
  packet_text=$(cat "$packet")
  field=$(extract_section "$packet_text" "## 4. Behavioral Definition Gate")
  if [[ "$(normalize_label "$(get_strong_field "$field" "gate status")")" != "clear" ]]; then
    emit_error "review-corrective-gate" "Clear the corrective packet's Behavioral Definition Gate before selecting it."
  fi
  if ! scope_value_present "$(get_strong_field "$field" "authority reference")"; then
    emit_error "review-corrective-authority" "The corrective packet's gate must cite the authority for the behavior to restore."
  fi
  case "$(normalize_label "$(get_strong_field "$packet_text" "execution status")")" in
    implemented|merged|closed|"closed after empirical validation"|cancelled|deferred|superseded)
      emit_error "review-corrective-terminal" "Remove $scope_corrective from the selection: its execution state is terminal."
      ;;
  esac
  field=$(extract_section "$packet_text" "## Review Corrective")
  finding=$(clean_cell "$(get_strong_field "$field" "review finding")")
  if ! scope_value_present "$finding" || ! scope_value_present "$(get_strong_field "$field" "behavior to restore")"; then
    emit_error "review-corrective-fields" "Record the Review finding ID and Behavior to restore in the corrective packet."
    return
  fi
  base=$(scope_category "$root" "Review records" authorities/reviews)
  if ! review=$(scope_document "$root" "$(document_cell "$(get_strong_field "$field" "review record")")" "$base" '*.md'); then
    emit_error "review-corrective-review" "Review record must point to an existing review in the declared review directory."
    return
  fi
  review_text=$(cat "$review")
  while IFS= read -r row; do
    [[ "$(clean_cell "$(get_cell "$row" 1)")" == "$finding" ]] && found=$(( found + 1 ))
  done < <(table_rows "$(extract_section "$review_text" "## 3. Findings / Questions")" | tail -n +2)
  while IFS= read -r row; do
    [[ "$(clean_cell "$(get_cell "$row" 1)")" == "$finding" ]] &&
      scope_value_present "$(get_cell "$row" 2)" && scope_value_present "$(get_cell "$row" 3)" && decision=$(( decision + 1 ))
  done < <(table_rows "$(extract_section "$review_text" "## 5. Decision / Answer")" | tail -n +2)
  if [[ "$found" -ne 1 || "$decision" -ne 1 ]]; then
    emit_error "review-corrective-decision" "Record exactly one finding '$finding' and its decision and authority in $review before selecting $packet."
  fi
  scope_review_path="$review"
  scope_finding="$finding"
  local impl_index status registered=0 entries=0
  impl_index=$(overlay_location "$root" "Implementation packet index")
  impl_index="${impl_index:-$root/authorities/impl/IMPL-INDEX.md}"
  if ! local_scope_file "$root" "$impl_index"; then
    emit_error "review-corrective-not-open" "Use an IMPL index inside the current worktree to register $scope_corrective."
    return
  fi
  while IFS= read -r row; do
    field=$(document_cell "$(get_cell "$row" 1)")
    [[ "$field" == "$(basename "$packet")" || "$field" == "$scope_corrective" ]] || continue
    entries=$(( entries + 1 ))
    status=$(normalize_label "$(clean_cell "$(get_cell "$row" 3)")")
    case "$status" in open|"in progress"|planned|scaffolded) registered=1 ;; esac
  done < <(table_rows "$(extract_section "$(cat "$impl_index")" "## 5. Packet Index")" | tail -n +2)
  [[ "$entries" -eq 1 && "$registered" -eq 1 ]] || \
    emit_error "review-corrective-not-open" "Register one row for $scope_corrective in the IMPL index with a non-terminal execution state."
}

# ── check framework mode ───────────────────────────────────────────────────────

check_framework_mode() {
  local root="$1"

  local f
  for f in \
    "README.md" "STARTER.md" "CODE-BOOTSTRAP.md" "CODE-WORKFLOW-CONTRACT.md" "WHY.md" \
    "tools/CONTROL-PLANE-LINT-SPEC.md" "tools/flowctl.sh" "tools/flowctl.py" \
    "tools/control_plane_lint.py" \
    "templates/AGENT-TEMPLATE.md" "templates/PROJECT-OVERLAY.md" \
    "templates/IMPL-INDEX.md" "templates/TRACEABILITY_MATRIX.md" \
    "templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md" \
    "templates/REQUIREMENTS-DIFF-TEMPLATE.md" \
    "templates/IMPL-TEMPLATE.md" "templates/REVIEW-INDEX-TEMPLATE.md" \
    "templates/REVIEW-TEMPLATE.md" "templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md" \
    "templates/TEST-CAMPAIGN-TEMPLATE.md" \
    "templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md" \
    "manual/MANUAL-BOOTSTRAP.md" "manual/REACHING-THE-LLMS.md" \
    "flow-of-work-contract/00-INDEX.md" \
    "flow-of-work-contract/01-LLM-SESSION-CONTRACT.md" \
    "flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md" \
    "flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md" \
    "flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md" \
    "flow-of-work-contract/05-PROJECT-STRUCTURE.md" \
    "flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md"
  do
    require_exists "$root" "$f"
  done

  [[ -f "$root/MANUAL-STARTER.md" ]] && \
    emit_error "legacy-manual-starter" "MANUAL-STARTER.md still exists in the framework repo"

  local core_docs=(
    "README.md" "STARTER.md" "CODE-BOOTSTRAP.md" "CODE-WORKFLOW-CONTRACT.md" "WHY.md"
    "templates/AGENT-TEMPLATE.md" "templates/PROJECT-OVERLAY.md"
    "templates/IMPL-INDEX.md" "templates/TRACEABILITY_MATRIX.md"
    "templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md"
    "templates/REQUIREMENTS-DIFF-TEMPLATE.md"
    "templates/IMPL-TEMPLATE.md" "templates/REVIEW-INDEX-TEMPLATE.md"
    "templates/REVIEW-TEMPLATE.md" "templates/TEST-CAMPAIGN-INDEX-TEMPLATE.md"
    "templates/TEST-CAMPAIGN-TEMPLATE.md"
    "templates/TEST-ENVIRONMENT-STARTUP-TEMPLATE.md"
    "manual/MANUAL-BOOTSTRAP.md" "manual/REACHING-THE-LLMS.md"
    "flow-of-work-contract/00-INDEX.md"
    "flow-of-work-contract/01-LLM-SESSION-CONTRACT.md"
    "flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md"
    "flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md"
    "flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md"
    "flow-of-work-contract/05-PROJECT-STRUCTURE.md"
    "flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md"
  )

  local relpath text
  for relpath in "${core_docs[@]}"; do
    [[ ! -f "$root/$relpath" ]] && continue
    text=$(cat "$root/$relpath")
    local forbidden code
    for forbidden in \
      "MANUAL-STARTER.md:legacy-manual-starter-ref" \
      "starter_manual:legacy-starter-manual-value" \
      "templates/AGENT.md:old-agent-template-path" \
      "AGENT-TEMPORARY-COMPACT.md:temporary-agent-ref" \
      "PROJECT-OVERLAY-TEMPORARY-CODE-BOOTSTRAP.md:temporary-overlay-ref" \
      "CODE-BOOTSTRAP-TEMPORARY-INTEGRATION.md:temporary-bootstrap-ref"
    do
      local fstr="${forbidden%%:*}" fcode="${forbidden##*:}"
      [[ "$text" == *"$fstr"* ]] && \
        emit_error "$fcode" "Forbidden reference '$fstr' still present in $relpath"
    done
  done

  local readme
  readme=$(cat "$root/README.md" 2>/dev/null || printf '')
  [[ "$readme" == *'`manual/MANUAL-BOOTSTRAP.md`'* ]] || \
    emit_error "missing-readme-manual-bootstrap" \
      "README.md does not point to manual/MANUAL-BOOTSTRAP.md"
  [[ "$readme" == *'`STARTER.md`'* ]] || \
    emit_error "missing-readme-starter" "README.md does not point to STARTER.md"

  local agent_template
  agent_template=$(cat "$root/templates/AGENT-TEMPLATE.md" 2>/dev/null || printf '')
  check_substring_order "$agent_template" "overlay sec. 8" "overlay sec. 9" \
    "agent-ordering" "AGENT-TEMPLATE.md must inspect overlay sec. 8 before sec. 9"
  [[ "$agent_template" == *"authorities/manual/MANUAL-BOOTSTRAP.md"* ]] || \
    emit_error "agent-manual-bootstrap" \
      "AGENT-TEMPLATE.md does not route to authorities/manual/MANUAL-BOOTSTRAP.md"
  [[ "$agent_template" == *"CODE-BOOTSTRAP.md"* ]] || \
    emit_error "agent-code-bootstrap" "AGENT-TEMPLATE.md does not route to CODE-BOOTSTRAP.md"
  [[ "$agent_template" == *"CODE-WORKFLOW-CONTRACT.md"* ]] || \
    emit_error "agent-code-workflow-contract" \
      "AGENT-TEMPLATE.md does not reference CODE-WORKFLOW-CONTRACT.md"
  [[ "$agent_template" == *"REQUIREMENTS_DIFF_INDEX.md"* ]] || \
    emit_error "agent-diff-index" \
      "AGENT-TEMPLATE.md does not reference active diff selection through REQUIREMENTS_DIFF_INDEX.md"
  [[ "$agent_template" == *"authorities/diffs/REQUIREMENTS_DIFF_INDEX.md"* ]] && \
    emit_error "agent-hardcoded-diff-index" \
      "AGENT-TEMPLATE.md hardcodes the diff index path instead of resolving it from the overlay"

  local overlay_template
  overlay_template=$(cat "$root/templates/PROJECT-OVERLAY.md" 2>/dev/null || printf '')
  local heading
  for heading in \
    "## 8. Manual Onboarding State" \
    "## 9. Code Bootstrap State" \
    "## 10. Document Location Map" \
    "## 11. Operational Tooling"
  do
    [[ "$overlay_template" == *"$heading"* ]] || \
      emit_error "overlay-missing-section" "PROJECT-OVERLAY.md missing section: $heading"
  done
  local field
  for field in \
    "Manual bootstrap status" "Manual readiness level" "Manual override acknowledged" \
    "Code bootstrap mode" "Code bootstrap status" \
    "Code bootstrap source type" "Code bootstrap requested output"
  do
    [[ "$overlay_template" == *"**${field}:**"* ]] || \
      emit_error "overlay-missing-field" "PROJECT-OVERLAY.md missing field template: $field"
  done
  local tooling_spec required command
  for tooling_spec in \
    "runtime state command:state" \
    "route command:route" \
    "location command:where" \
    "governance status command:status" \
    "active diff command:active-diff" \
    "workspace doctor command:doctor" \
    "handoff command:handoff" \
    "impl check command:check impl" \
    "traceability check command:check matrix" \
    "diff check command:check diff" \
    "campaign check command:check campaign" \
    "sync check command:sync-check"
  do
    field="${tooling_spec%%:*}"
    required="${tooling_spec#*:}"
    command=$(clean_cell "$(get_strong_field "$overlay_template" "$field")")
    if [[ -z "$command" ]]; then
      emit_error "overlay-missing-field" \
        "PROJECT-OVERLAY.md missing operational tooling field template: $field"
      continue
    fi
    [[ "$command" != *"flowctl.sh"* ]] && \
      emit_error "operational-tool-command-invalid" \
        "Operational tooling command '$field' must use flowctl.sh"
    [[ "$command" != *"$required"* ]] && \
      emit_error "operational-tool-command-invalid" \
        "Operational tooling command '$field' must contain '$required'"
  done

  local starter
  starter=$(cat "$root/STARTER.md" 2>/dev/null || printf '')
  [[ "$starter" == *'- `authorities/manual/*`'* ]] || \
    emit_error "starter-install-set-manual" \
      "STARTER.md required install set does not include authorities/manual/*"
  [[ "$starter" == *"CODE-WORKFLOW-CONTRACT.md"* ]] || \
    emit_error "starter-install-set-code-workflow" \
      "STARTER.md required install set does not include CODE-WORKFLOW-CONTRACT.md"
  [[ "$starter" == *"tools/flowctl.sh"* ]] || \
    emit_error "starter-install-set-flowctl-sh" \
      "STARTER.md required install set does not include tools/flowctl.sh"
  [[ "$starter" == *"chmod +x tools/flowctl.sh"* ]] || \
    emit_error "starter-flowctl-chmod" \
      "STARTER.md does not activate tools/flowctl.sh with chmod +x during filesystem adoption"
  [[ "$starter" == *"REQUIREMENTS_DIFF_INDEX.md"* ]] || \
    emit_error "starter-install-set-diff-index" \
      "STARTER.md required install set does not include REQUIREMENTS_DIFF_INDEX.md"
  [[ "$starter" == *"REQUIREMENTS-DIFF-INDEX-TEMPLATE.md"* ]] || \
    emit_error "starter-install-set-diff-index-template" \
      "STARTER.md required install set does not include REQUIREMENTS-DIFF-INDEX-TEMPLATE.md"
  local tname
  for tname in \
    "REQUIREMENTS-DIFF-TEMPLATE.md" "IMPL-TEMPLATE.md" \
    "REVIEW-INDEX-TEMPLATE.md" "REVIEW-TEMPLATE.md" \
    "TEST-CAMPAIGN-INDEX-TEMPLATE.md" "TEST-CAMPAIGN-TEMPLATE.md" \
    "TEST-ENVIRONMENT-STARTUP-TEMPLATE.md"
  do
    [[ "$starter" == *"$tname"* ]] || \
      emit_error "starter-install-set-category-template" \
        "STARTER.md required install set does not include $tname"
  done
  [[ "$starter" == *'- `STARTER.md`'* ]] || \
    emit_error "starter-non-install-set" \
      "STARTER.md non-install set does not include STARTER.md"
  check_substring_order "$starter" "overlay sec. 8" "overlay sec. 9" \
    "starter-handoff-ordering" \
    "STARTER.md must describe overlay sec. 8 routing before overlay sec. 9 routing"

  local structure_doc
  structure_doc=$(cat "$root/flow-of-work-contract/05-PROJECT-STRUCTURE.md" 2>/dev/null || printf '')
  [[ "$structure_doc" == *'`authorities/manual/`'* ]] || \
    emit_error "structure-manual-folder" \
      "05-PROJECT-STRUCTURE.md does not declare authorities/manual/"
  [[ "$structure_doc" == *"CODE-WORKFLOW-CONTRACT.md"* ]] || \
    emit_error "structure-code-workflow-contract" \
      "05-PROJECT-STRUCTURE.md does not declare CODE-WORKFLOW-CONTRACT.md"
  [[ "$structure_doc" == *"REQUIREMENTS_DIFF_INDEX.md"* ]] || \
    emit_error "structure-diff-index" \
      "05-PROJECT-STRUCTURE.md does not declare REQUIREMENTS_DIFF_INDEX.md"
  [[ "$structure_doc" == *"06-VALIDATION-EXECUTION-CONTRACT.md"* ]] || \
    emit_error "structure-validation-contract" \
      "05-PROJECT-STRUCTURE.md does not declare 06-VALIDATION-EXECUTION-CONTRACT.md"
  for tname in \
    "REQUIREMENTS-DIFF-TEMPLATE.md" "IMPL-TEMPLATE.md" \
    "REVIEW-INDEX.md" "REVIEW-TEMPLATE.md" \
    "TEST-CAMPAIGN-INDEX.md" "TEST-CAMPAIGN-TEMPLATE.md" \
    "TEST-ENVIRONMENT-STARTUP.md"
  do
    [[ "$structure_doc" == *"$tname"* ]] || \
      emit_error "structure-category-template" \
        "05-PROJECT-STRUCTURE.md does not declare $tname"
  done
  { [[ "$structure_doc" == *"Temporary adoption-only root files"* ]] && \
    [[ "$structure_doc" == *'`STARTER.md`'* ]]; } || \
    emit_error "structure-temporary-root" \
      "05-PROJECT-STRUCTURE.md does not describe STARTER.md as the temporary adoption-only root file"

  local diff_index_template
  diff_index_template=$(cat "$root/templates/REQUIREMENTS-DIFF-INDEX-TEMPLATE.md" 2>/dev/null || printf '')
  for f in "current active diff" "current implementation family"; do
    has_strong_field "$diff_index_template" "$f" && \
      emit_error "diff-index-template-duplicate-state" \
        "REQUIREMENTS-DIFF-INDEX-TEMPLATE.md duplicates active state in header field: $f"
  done
}

# ── check workspace mode ───────────────────────────────────────────────────────

check_workspace_mode() {
  local root="$1"

  local relpath
  for relpath in \
    "AGENT.md" "CODE-BOOTSTRAP.md" "CODE-WORKFLOW-CONTRACT.md" \
    "tools/flowctl.sh" \
    "authorities/PROJECT-OVERLAY.md" "authorities/TRACEABILITY_MATRIX.md" \
    "authorities/flow-of-work-contract/00-INDEX.md" \
    "authorities/flow-of-work-contract/01-LLM-SESSION-CONTRACT.md" \
    "authorities/flow-of-work-contract/02-DOCSET-GOVERNANCE-CONTRACT.md" \
    "authorities/flow-of-work-contract/03-BEHAVIORAL-DEFINITION-GATE.md" \
    "authorities/flow-of-work-contract/04-TEST-AND-HANDOFF-CONTRACT.md" \
    "authorities/flow-of-work-contract/05-PROJECT-STRUCTURE.md" \
    "authorities/flow-of-work-contract/06-VALIDATION-EXECUTION-CONTRACT.md" \
    "authorities/manual/MANUAL-BOOTSTRAP.md" \
    "authorities/manual/REACHING-THE-LLMS.md"
  do
    require_exists "$root" "$relpath"
  done

  local agent_text
  agent_text=$(cat "$root/AGENT.md" 2>/dev/null || printf '')
  [[ "$agent_text" == *"## 1. Initialization Check"* ]] && \
    emit_error "runtime-agent-template-leak" \
      "AGENT.md still contains the template-only Initialization Check section"
  { [[ "$agent_text" == *"route the user to the framework repo"* ]] || \
    [[ "$agent_text" == *"STARTER.md"* ]]; } && \
    emit_error "runtime-agent-adoption-fallback" \
      "AGENT.md still contains adoption fallback text or STARTER.md references"
  [[ "$agent_text" == *"[Project Name]"* ]] && \
    emit_error "runtime-agent-placeholder" \
      "AGENT.md still contains [Project Name] placeholder text"
  [[ "$agent_text" == *"CODE-WORKFLOW-CONTRACT.md"* ]] || \
    emit_error "runtime-agent-code-workflow-contract" \
      "AGENT.md does not reference CODE-WORKFLOW-CONTRACT.md"

  local overlay_text
  overlay_text=$(cat "$root/authorities/PROJECT-OVERLAY.md" 2>/dev/null || printf '')
  [[ "$overlay_text" == *"[Project Name]"* ]] && \
    emit_error "overlay-placeholder" \
      "PROJECT-OVERLAY.md still contains [Project Name] placeholder text"

  local key
  for key in \
    "adoption mode" "adoption procedure" \
    "manual bootstrap status" "manual readiness level" "manual override acknowledged" \
    "code bootstrap mode" "code bootstrap status" \
    "code bootstrap source type" "code bootstrap requested output"
  do
    check_allowed_value "$overlay_text" "$key"
  done

  local tooling_spec key required command
  for tooling_spec in \
    "runtime state command:state" \
    "route command:route" \
    "location command:where" \
    "governance status command:status" \
    "active diff command:active-diff" \
    "workspace doctor command:doctor" \
    "handoff command:handoff" \
    "impl check command:check impl" \
    "traceability check command:check matrix" \
    "diff check command:check diff" \
    "campaign check command:check campaign" \
    "sync check command:sync-check"
  do
    key="${tooling_spec%%:*}"
    required="${tooling_spec#*:}"
    command=$(clean_cell "$(get_strong_field "$overlay_text" "$key")")
    if [[ -z "$command" ]]; then
      emit_error "operational-tool-command-missing" \
        "PROJECT-OVERLAY.md missing operational tooling command: $key"
      continue
    fi
    [[ "$command" != *"flowctl.sh"* ]] && \
      emit_error "operational-tool-command-invalid" \
        "Operational tooling command '$key' must use flowctl.sh"
    [[ "$command" != *"$required"* ]] && \
      emit_error "operational-tool-command-invalid" \
        "Operational tooling command '$key' must contain '$required'"
  done

  local manual_status manual_level manual_override adoption_mode
  local code_mode code_status code_source code_output
  manual_status=$(clean_cell "$(get_strong_field "$overlay_text" "manual bootstrap status")")
  manual_level=$(clean_cell "$(get_strong_field "$overlay_text" "manual readiness level")")
  manual_override=$(clean_cell "$(get_strong_field "$overlay_text" "manual override acknowledged")")
  adoption_mode=$(clean_cell "$(get_strong_field "$overlay_text" "adoption mode")")
  code_mode=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap mode")")
  code_status=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap status")")
  code_source=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap source type")")
  code_output=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap requested output")")

  [[ "$manual_status" == "skipped_by_user" && "$manual_override" != "yes" ]] && \
    emit_error "manual-skip-override" \
      "manual bootstrap status is skipped_by_user but manual override acknowledged is not yes"
  [[ "$manual_status" == "completed" && "$manual_level" != "basic" && \
     "$manual_level" != "operational" ]] && \
    emit_error "manual-completed-level" \
      "manual bootstrap status is completed but readiness level is not basic or operational"
  [[ "$manual_status" == "pending" && "$manual_level" == "operational" ]] && \
    emit_warning "manual-pending-operational" \
      "manual bootstrap is pending but readiness is already operational"

  [[ "$code_mode" == "not_required" && \
     "$code_status" != "not_required" && "$code_status" != "unknown" ]] && \
    emit_error "code-bootstrap-state-mismatch" \
      "code bootstrap mode is not_required but status is still active"
  [[ "$code_status" == "not_required" && \
     "$code_mode" != "not_required" && "$code_mode" != "unknown" ]] && \
    emit_error "code-bootstrap-status-mismatch" \
      "code bootstrap status is not_required but mode still declares an active bootstrap type"
  [[ "$code_mode" == "local_code_first_derivation" && "$adoption_mode" != "code_first" ]] && \
    emit_error "code-first-mode-mismatch" \
      "local_code_first_derivation is declared outside adoption mode = code_first"
  [[ "$code_mode" == "local_code_first_derivation" && \
     "$code_source" != "local_project" && "$code_source" != "unknown" ]] && \
    emit_error "code-source-mismatch" \
      "local_code_first_derivation must use code bootstrap source type local_project"
  [[ "$code_mode" == "external_source_integration" && \
     ( "$code_source" == "none" || "$code_source" == "local_project" ) ]] && \
    emit_error "external-source-mismatch" \
      "external_source_integration must not use source type none or local_project"
  [[ "$code_mode" == "not_required" && \
     "$code_output" != "not_required" && "$code_output" != "unknown" ]] && \
    emit_warning "code-output-stale" \
      "code bootstrap mode is not_required but requested output is still specific"
  [[ "$adoption_mode" == "code_first" && "$code_mode" == "not_required" && \
     "$code_status" == "not_required" ]] && \
    emit_ok "code_first project appears to have completed or reset its code bootstrap state"

  local map_section
  map_section=$(extract_section "$overlay_text" "## 10. Document Location Map")
  if [[ -z "$map_section" ]]; then
    emit_error "overlay-map-missing" \
      "PROJECT-OVERLAY.md does not contain section 10 Document Location Map"
    return
  fi

  local row_name
  for row_name in \
    "Requirements baseline" "Interactions" "Requirement diffs" "Requirement diff index" \
    "Implementation packets" "Implementation packet index" \
    "Review records" "Review index" "Test campaigns" "Test campaign index" \
    "Test environment startup helper" "Traceability matrix"
  do
    local found=0
    local nrow
    nrow=$(normalize_label "$row_name")
    while IFS=$'\t' read -r dt _ _; do
      [[ "$(normalize_label "$dt")" == "$nrow" ]] && found=1 && break
    done < <(parse_overlay_map "$map_section")
    [[ "$found" -eq 0 ]] && \
      emit_error "overlay-map-row-missing" "Document location map missing row: $row_name"
  done

  while IFS=$'\t' read -r dt _ al; do
    [[ "$(normalize_label "$dt")" == "traceability matrix" ]] || continue
    local actual
    actual=$(clean_cell "$al")
    [[ "$(printf "%s" "$actual" | tr '[:upper:]' '[:lower:]')" != "default" ]] && \
      emit_error "traceability-location-not-fixed" \
        "Traceability matrix must remain at authorities/TRACEABILITY_MATRIX.md with Actual location = default"
    break
  done < <(parse_overlay_map "$map_section")

  while IFS=$'\t' read -r dt dl al; do
    local path
    path=$(resolve_declared_path "$root" "$dl" "$al" "$dt")
    [[ -z "$path" ]] && continue
    [[ ! -e "$path" ]] && \
      emit_error "overlay-map-path-missing" "Declared path for '$dt' does not exist: $path"
  done < <(parse_overlay_map "$map_section")

  local required_template
  for required_template in \
    "Requirement diffs:REQUIREMENTS-DIFF-TEMPLATE.md" \
    "Implementation packets:IMPL-TEMPLATE.md" \
    "Review records:REVIEW-TEMPLATE.md" \
    "Test campaigns:TEST-CAMPAIGN-TEMPLATE.md"
  do
    local rrow="${required_template%%:*}" tfile="${required_template##*:}"
    local nrrow
    nrrow=$(normalize_label "$rrow")
    while IFS=$'\t' read -r dt dl al; do
      [[ "$(normalize_label "$dt")" != "$nrrow" ]] && continue
      local cat_path
      cat_path=$(resolve_declared_path "$root" "$dl" "$al" "$rrow")
      [[ -z "$cat_path" ]] && break
      [[ ! -f "$cat_path/$tfile" ]] && \
        emit_error "category-template-missing" \
          "Missing category template at resolved '$rrow' location: $cat_path/$tfile"
      break
    done < <(parse_overlay_map "$map_section")
  done

  local index_path=""
  while IFS=$'\t' read -r dt dl al; do
    [[ "$(normalize_label "$dt")" == "requirement diff index" ]] || continue
    index_path=$(resolve_declared_path "$root" "$dl" "$al" "Requirement diff index")
    break
  done < <(parse_overlay_map "$map_section")

  if [[ -n "$index_path" ]]; then
    [[ ! -f "$index_path" ]] && \
      emit_error "diff-index-missing" \
        "Missing REQUIREMENTS_DIFF_INDEX.md at resolved location: $index_path"
    local diff_dir
    diff_dir=$(dirname "$index_path")
    while IFS=$'\t' read -r dt dl al; do
      [[ "$(normalize_label "$dt")" == "requirement diffs" ]] || continue
      local dpath
      dpath=$(resolve_declared_path "$root" "$dl" "$al" "Requirement diffs")
      [[ -n "$dpath" ]] && diff_dir="$dpath"
      break
    done < <(parse_overlay_map "$map_section")
    local prior_errors="$ERR_COUNT"
    validate_diff_index "$index_path" "$diff_dir"
    [[ -f "$index_path" && "$ERR_COUNT" -eq "$prior_errors" ]] && validate_scope_links "$root"
  fi
}

# ── check impl ─────────────────────────────────────────────────────────────────

AUTHORITY_TYPES="requirements_diff use_case sequence user_instruction working_code_reference not_applicable"

check_impl_file() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    emit_error "impl-missing" "IMPL file does not exist: $path"
    return
  fi

  local text section
  text=$(cat "$path")
  section=$(extract_section "$text" "## 4. Behavioral Definition Gate")
  if [[ -z "$section" ]]; then
    emit_error "impl-behavior-gate-missing" "Missing section: ## 4. Behavioral Definition Gate"
    return
  fi

  local field
  for field in \
    "gate status" "authority type" "authority reference" \
    "runtime/user-visible behavior affected" "fallback/error behavior affected"
  do
    local val
    val=$(get_strong_field "$section" "$field")
    [[ -z "$val" ]] && emit_error "impl-gate-field-missing" "Missing gate field: $field"
  done
  [[ "$ERR_COUNT" -gt 0 ]] && return

  local doc_status
  doc_status=$(get_frontmatter_field "$text" "status")
  [[ -z "$doc_status" ]] && doc_status=$(get_strong_field "$text" "status")
  doc_status=$(clean_cell "$doc_status")
  printf '%s' "$doc_status" | grep -qi "template" && return

  local completion_section execution_status handoff_status
  completion_section=$(extract_section "$text" "### 7.1 Completion Criteria Ledger")
  execution_status=$(clean_cell "$(get_strong_field "$text" "execution status")")
  execution_status=$(printf "%s" "$execution_status" | tr '[:upper:]' '[:lower:]')
  handoff_status=$(clean_cell "$(get_strong_field "$text" "handoff status")")
  handoff_status=$(printf "%s" "$handoff_status" | tr '[:upper:]' '[:lower:]')
  if [[ -z "$completion_section" ]]; then
    if [[ "$execution_status" == "implemented" ]]; then
      emit_error "impl-completion-ledger-missing" \
        "Implemented packet requires section: ### 7.1 Completion Criteria Ledger"
    else
      emit_warning "impl-completion-ledger-missing" \
        "Missing completion criteria ledger; packet cannot be treated as implemented"
    fi
  else
    local completion_field
    for completion_field in \
      "completion claim" \
      "movement-bias guard completed" \
      "skeleton/stub-only changes present"
    do
      [[ -z "$(get_strong_field "$completion_section" "$completion_field")" ]] && \
        emit_error "impl-completion-field-missing" \
          "Missing completion field: $completion_field"
    done

    local completion_claim movement_guard skeleton_present
    completion_claim=$(clean_cell "$(get_strong_field "$completion_section" "completion claim")")
    completion_claim=$(printf "%s" "$completion_claim" | tr '[:upper:]' '[:lower:]')
    movement_guard=$(clean_cell "$(get_strong_field "$completion_section" "movement-bias guard completed")")
    movement_guard=$(printf "%s" "$movement_guard" | tr '[:upper:]' '[:lower:]')
    skeleton_present=$(clean_cell "$(get_strong_field "$completion_section" "skeleton/stub-only changes present")")
    skeleton_present=$(printf "%s" "$skeleton_present" | tr '[:upper:]' '[:lower:]')

    case "$completion_claim" in
      "not started"|scaffolded|partial|implemented|blocked) ;;
      *)
        emit_error "impl-completion-claim-invalid" \
          "Completion claim must be not started, scaffolded, partial, implemented, or blocked"
        ;;
    esac

    local concrete_rows=0 incomplete_residuals="" invalid_residuals=""
    while IFS= read -r row; do
      local n c1 c2 c3 c4 residual
      n=$(count_cells "$row")
      [[ "$n" -lt 4 ]] && continue
      c1=$(clean_cell "$(get_cell "$row" 1)")
      c2=$(clean_cell "$(get_cell "$row" 2)")
      c3=$(clean_cell "$(get_cell "$row" 3)")
      c4=$(clean_cell "$(get_cell "$row" 4)")
      if is_placeholder "$c1" && is_placeholder "$c2" && \
         is_placeholder "$c3" && is_placeholder "$c4"; then
        continue
      fi
      concrete_rows=$(( concrete_rows + 1 ))
      residual=$(printf "%s" "$c4" | tr '[:upper:]' '[:lower:]')
      case "$residual" in
        complete|partial|blocked|deferred|not_applicable) ;;
        *) invalid_residuals="${invalid_residuals}${invalid_residuals:+, }${residual:-<empty>}" ;;
      esac
      case "$residual" in
        complete|not_applicable) ;;
        *) incomplete_residuals="${incomplete_residuals}${incomplete_residuals:+, }${residual:-<empty>}" ;;
      esac
    done < <(table_rows "$completion_section" | tail -n +2)

    if [[ "$completion_claim" == "implemented" ]]; then
      [[ "$movement_guard" != "yes" ]] && \
        emit_error "impl-movement-bias-guard-not-complete" \
          "Implemented packet requires movement-bias guard completed = yes"
      [[ "$skeleton_present" == "yes" ]] && \
        emit_error "impl-skeleton-present-implemented" \
          "Packet cannot claim implemented while skeleton/stub-only changes are present"
      [[ "$concrete_rows" -eq 0 ]] && \
        emit_error "impl-completion-ledger-empty" \
          "Implemented packet requires concrete completion criteria rows"
      [[ -n "$incomplete_residuals" ]] && \
        emit_error "impl-completion-ledger-incomplete" \
          "Implemented packet has non-complete residual statuses: $incomplete_residuals"
    fi
    if [[ "$completion_claim" == "scaffolded" ]]; then
      [[ "$concrete_rows" -eq 0 ]] && \
        emit_error "impl-scaffolded-ledger-empty" \
          "Scaffolded packet requires concrete completion criteria rows"
      [[ -z "$incomplete_residuals" ]] && \
        emit_error "impl-scaffolded-without-residual-work" \
          "Scaffolded packet must leave at least one incomplete residual row"
      case "$execution_status" in
        implemented|merged|closed|"closed after empirical validation"|cancelled|deferred)
          emit_error "impl-scaffolded-terminal-status" \
            "Scaffolded packet cannot have terminal execution status: $execution_status"
          ;;
      esac
      case "$handoff_status" in
        ready*)
          emit_error "impl-scaffolded-ready-handoff" \
            "Scaffolded packet is not ready for validation handoff as implemented"
          ;;
      esac
    fi
    if [[ "$execution_status" == "implemented" && "$completion_claim" != "implemented" ]]; then
      emit_error "impl-execution-status-contradicts-completion" \
        "Execution status is implemented but completion claim is not implemented"
    fi
    [[ -n "$invalid_residuals" ]] && \
      emit_error "impl-completion-residual-invalid" \
        "Invalid completion residual status: $invalid_residuals"
  fi

  local gate_status authority_type authority_reference runtime_affected fallback_affected
  gate_status=$(clean_cell "$(get_strong_field "$section" "gate status")")
  gate_status=$(printf "%s" "$gate_status" | tr '[:upper:]' '[:lower:]')
  authority_type=$(clean_cell "$(get_strong_field "$section" "authority type")")
  authority_type=$(printf "%s" "$authority_type" | tr '[:upper:]' '[:lower:]')
  authority_reference=$(clean_cell "$(get_strong_field "$section" "authority reference")")
  runtime_affected=$(clean_cell "$(get_strong_field "$section" "runtime/user-visible behavior affected")")
  runtime_affected=$(printf "%s" "$runtime_affected" | tr '[:upper:]' '[:lower:]')
  fallback_affected=$(clean_cell "$(get_strong_field "$section" "fallback/error behavior affected")")
  fallback_affected=$(printf "%s" "$fallback_affected" | tr '[:upper:]' '[:lower:]')

  [[ "$gate_status" != "clear" && "$gate_status" != "blocked" ]] && \
    emit_error "impl-gate-status-invalid" "Gate status must be clear or blocked"

  if [[ "$gate_status" == "clear" ]]; then
    local found_at=0 at
    for at in $AUTHORITY_TYPES; do
      [[ "$at" == "$authority_type" ]] && found_at=1 && break
    done
    [[ "$found_at" -eq 0 ]] && \
      emit_error "impl-authority-type-invalid" "Authority type is missing or invalid"

    if [[ "$authority_type" == "not_applicable" ]]; then
      [[ "$runtime_affected" == "yes" || "$fallback_affected" == "yes" ]] && \
        emit_error "impl-authority-not-applicable-invalid" \
          "Authority type cannot be not_applicable when behavior is affected"
    else
      is_placeholder "$authority_reference" && \
        emit_error "impl-authority-reference-missing" "Clear gate requires authority reference"
    fi

    [[ "$runtime_affected" != "yes" && "$runtime_affected" != "no" ]] && \
      emit_error "impl-runtime-affected-invalid" \
        "Runtime/user-visible behavior affected must be yes or no"
    [[ "$fallback_affected" != "yes" && "$fallback_affected" != "no" && \
       "$fallback_affected" != "out_of_scope" ]] && \
      emit_error "impl-fallback-affected-invalid" \
        "Fallback/error behavior affected must be yes, no, or out_of_scope"
  fi

  if [[ "$gate_status" == "blocked" ]]; then
    local data_rows=0
    while IFS= read -r row; do
      local n
      n=$(count_cells "$row")
      [[ "$n" -lt 3 ]] && continue
      local c1 c2 c3
      c1=$(clean_cell "$(get_cell "$row" 1)")
      c2=$(clean_cell "$(get_cell "$row" 2)")
      c3=$(clean_cell "$(get_cell "$row" 3)")
      if ! { is_placeholder "$c1" && is_placeholder "$c2" && is_placeholder "$c3"; }; then
        data_rows=$(( data_rows + 1 ))
      fi
    done < <(table_rows "$section" | tail -n +2)
    [[ "$data_rows" -eq 0 ]] && \
      emit_error "impl-blocked-missing-decision" \
        "Blocked gate requires at least one concrete missing-behavior row"
  fi
}

# ── check matrix ───────────────────────────────────────────────────────────────

check_matrix_file() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    emit_error "matrix-missing" "Traceability matrix does not exist: $path"
    return
  fi

  local text section
  text=$(cat "$path")
  section=$(extract_section "$text" "## 2. Functional Traceability")
  if [[ -z "$section" ]]; then
    emit_error "matrix-functional-section-missing" \
      "Missing section: ## 2. Functional Traceability"
    return
  fi

  local all_rows
  all_rows=$(table_rows "$section")
  if [[ -z "$all_rows" ]]; then
    emit_error "matrix-table-missing" "Functional traceability table is missing"
    return
  fi

  local header_row
  header_row=$(printf '%s\n' "$all_rows" | head -1)
  local n_cols
  n_cols=$(count_cells "$header_row")

  local idx_id=0 idx_impl=0 idx_gate=0 idx_evidence=0 idx_status=0 i
  for (( i=1; i<=n_cols; i++ )); do
    local cell
    cell=$(normalize_label "$(get_cell "$header_row" "$i")")
    case "$cell" in
      "id(s)")            idx_id=$i ;;
      "impl packet(s)")   idx_impl=$i ;;
      "behavior gate")    idx_gate=$i ;;
      "primary evidence") idx_evidence=$i ;;
      "status")           idx_status=$i ;;
    esac
  done

  local cname cvar
  for cname in "id(s):$idx_id" "impl packet(s):$idx_impl" "behavior gate:$idx_gate" \
               "primary evidence:$idx_evidence" "status:$idx_status"
  do
    local cn="${cname%%:*}" cv="${cname##*:}"
    [[ "$cv" -eq 0 ]] && emit_error "matrix-column-missing" "Missing matrix column: $cn"
  done
  [[ "$ERR_COUNT" -gt 0 ]] && return

  local row_number=2
  while IFS= read -r row; do
    local n
    n=$(count_cells "$row")
    if [[ "$n" -lt "$n_cols" ]]; then
      emit_error "matrix-row-short" "Row $row_number has too few columns"
      row_number=$(( row_number + 1 ))
      continue
    fi
    local req_id gate evidence status
    req_id=$(clean_cell "$(get_cell "$row" "$idx_id")")
    gate=$(clean_cell "$(get_cell "$row" "$idx_gate")"); gate=$(printf "%s" "$gate" | tr '[:upper:]' '[:lower:]')
    evidence=$(clean_cell "$(get_cell "$row" "$idx_evidence")")
    status=$(clean_cell "$(get_cell "$row" "$idx_status")"); status=$(printf "%s" "$status" | tr '[:upper:]' '[:lower:]')

    [[ "$gate" != "clear" && "$gate" != "blocked" && "$gate" != "not_applicable" ]] && \
      emit_error "matrix-behavior-gate-invalid" \
        "Row $row_number ($req_id) has invalid behavior gate: $gate"
    [[ "$status" == "implemented" && "$gate" == "blocked" ]] && \
      emit_error "matrix-implemented-blocked" \
        "Row $row_number ($req_id) is Implemented but behavior gate is blocked"
    if [[ "$status" == "implemented" || "$status" == "partial" ]]; then
      [[ -z "$evidence" || "$evidence" == "—" || "$evidence" == "-" ]] && \
        emit_error "matrix-evidence-missing" \
          "Row $row_number ($req_id) is $status but primary evidence is missing"
    fi
    row_number=$(( row_number + 1 ))
  done < <(printf '%s\n' "$all_rows" | tail -n +2)
}

# ── check diff ─────────────────────────────────────────────────────────────────

check_diff_file() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    emit_error "diff-missing" "Requirements diff file does not exist: $path"
    return
  fi

  local text
  text=$(cat "$path")

  local heading
  for heading in \
    "## 1. Purpose" \
    "## 2. Authority And Succession" \
    "## 3. Scope" \
    "## 4. Requirement Changes" \
    "## 5. Interaction And Sequence Impact" \
    "## 6. Concept Closure" \
    "## 7. Behavioral Definition" \
    "## 8. Propagation Impact" \
    "## 9. Acceptance Criteria" \
    "## 10. Open Questions"
  do
    [[ -z "$(extract_section "$text" "$heading")" ]] && \
      emit_error "diff-section-missing" "Missing section: $heading"
  done

  local doc_status
  doc_status=$(metadata_status "$path")
  printf '%s' "$doc_status" | grep -qi "template" && return

  local open_questions
  open_questions=$(extract_section "$text" "## 10. Open Questions")
  while IFS= read -r row; do
    local n question blocking
    n=$(count_cells "$row")
    [[ "$n" -lt 3 ]] && continue
    question=$(clean_cell "$(get_cell "$row" 1)")
    blocking=$(clean_cell "$(get_cell "$row" 3)")
    blocking=$(printf '%s' "$blocking" | tr '[:upper:]' '[:lower:]')
    if [[ "$blocking" == "yes" || "$blocking" == "true" || "$blocking" == "blocking" ]]; then
      emit_error "diff-blocking-open-question" \
        "Blocking open question remains in diff: $question"
    fi
  done < <(table_rows "$open_questions" | tail -n +2)
}

# ── check campaign ─────────────────────────────────────────────────────────────

check_campaign_file() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    emit_error "campaign-missing" "Test campaign file does not exist: $path"
    return
  fi

  local text
  text=$(cat "$path")

  local heading
  for heading in \
    "## 2. Readiness And Constructibility" \
    "## 5.1 Adversarial Validation Design" \
    "## 6. Test Matrix" \
    "## 7. Evidence Log" \
    "## 8. Failure Triage" \
    "## 8.1 Blocker Ledger" \
    "## 9. Result" \
    "## 10. Traceability Recommendation" \
    "## 11. Acceptance Record"
  do
    [[ -z "$(extract_section "$text" "$heading")" ]] && \
      emit_error "campaign-section-missing" "Missing section: $heading"
  done

  local readiness_section validation_section result_section acceptance_section
  readiness_section=$(extract_section "$text" "## 2. Readiness And Constructibility")
  validation_section=$(extract_section "$text" "## 5.1 Adversarial Validation Design")
  result_section=$(extract_section "$text" "## 9. Result")
  acceptance_section=$(extract_section "$text" "## 11. Acceptance Record")

  local field
  for field in \
    "readiness for validation handoff" \
    "campaign constructibility" \
    "packet completion state checked"
  do
    [[ -z "$(get_strong_field "$readiness_section" "$field")" ]] && \
      emit_error "campaign-readiness-field-missing" "Missing campaign field: $field"
  done
  for field in \
    "pass-bias guard completed" \
    "worst-case path included" \
    "negative/error path included" \
    "regression path included" \
    "real acceptance surface used"
  do
    [[ -z "$(get_strong_field "$validation_section" "$field")" ]] && \
      emit_error "campaign-validation-field-missing" "Missing campaign validation field: $field"
  done
  [[ -z "$(get_strong_field "$result_section" "campaign result")" ]] && \
    emit_error "campaign-result-field-missing" "Missing campaign field: campaign result"
  for field in "acceptance authority" "decision"; do
    [[ -z "$(get_strong_field "$acceptance_section" "$field")" ]] && \
      emit_error "campaign-acceptance-field-missing" "Missing campaign field: $field"
  done

  local doc_status
  doc_status=$(metadata_status "$path")
  printf '%s' "$doc_status" | grep -qi "template" && return

  local campaign_result decision must_have_blockers=0
  campaign_result=$(clean_cell "$(get_strong_field "$result_section" "campaign result")")
  campaign_result=$(printf '%s' "$campaign_result" | tr '[:upper:]' '[:lower:]')
  decision=$(clean_cell "$(get_strong_field "$acceptance_section" "decision")")
  decision=$(printf '%s' "$decision" | tr '[:upper:]' '[:lower:]')

  local packet_completion_checked pass_bias real_surface
  packet_completion_checked=$(clean_cell "$(get_strong_field "$readiness_section" "packet completion state checked")")
  packet_completion_checked=$(printf '%s' "$packet_completion_checked" | tr '[:upper:]' '[:lower:]')
  pass_bias=$(clean_cell "$(get_strong_field "$validation_section" "pass-bias guard completed")")
  pass_bias=$(printf '%s' "$pass_bias" | tr '[:upper:]' '[:lower:]')
  real_surface=$(clean_cell "$(get_strong_field "$validation_section" "real acceptance surface used")")
  real_surface=$(printf '%s' "$real_surface" | tr '[:upper:]' '[:lower:]')
  [[ "$packet_completion_checked" != "yes" ]] && \
    emit_error "campaign-packet-completion-not-checked" \
      "Campaign must check packet completion state before it can be authoritative"
  [[ "$pass_bias" != "yes" ]] && \
    emit_error "campaign-pass-bias-guard-not-complete" \
      "Campaign must complete the pass-bias guard before it can be authoritative"
  [[ "$real_surface" == "no" ]] && \
    emit_warning "campaign-real-surface-not-used" \
      "Campaign does not use the real acceptance surface; result may be support evidence only"

  case "$campaign_result" in
    fail|partial) must_have_blockers=1 ;;
  esac
  case "$decision" in
    *constraint*|rejected|deferred) must_have_blockers=1 ;;
  esac

  if [[ "$must_have_blockers" -eq 1 ]]; then
    local blocker_section concrete=0
    blocker_section=$(extract_section "$text" "## 8.1 Blocker Ledger")
    while IFS= read -r row; do
      local n c1 c2 c3 c4 c5
      n=$(count_cells "$row")
      [[ "$n" -lt 5 ]] && continue
      c1=$(clean_cell "$(get_cell "$row" 1)")
      c2=$(clean_cell "$(get_cell "$row" 2)")
      c3=$(clean_cell "$(get_cell "$row" 3)")
      c4=$(clean_cell "$(get_cell "$row" 4)")
      c5=$(clean_cell "$(get_cell "$row" 5)")
      if ! { is_placeholder "$c1" && is_placeholder "$c2" && is_placeholder "$c3" && is_placeholder "$c4" && is_placeholder "$c5"; }; then
        concrete=1
        break
      fi
    done < <(table_rows "$blocker_section" | tail -n +2)
    [[ "$concrete" -eq 0 ]] && \
      emit_error "campaign-blocker-ledger-missing" \
        "FAIL/PARTIAL/constrained campaign requires a concrete blocker ledger row"
  fi
}

# ── sync check ─────────────────────────────────────────────────────────────────

sync_compare_file() {
  local framework="$1" workspace="$2" fw_rel="$3" ws_rel="$4"
  local fw_path="$framework/$fw_rel" ws_path="$workspace/$ws_rel"
  if [[ ! -f "$fw_path" ]]; then
    emit_error "sync-framework-file-missing" "Framework reference file missing: $fw_rel"
    return
  fi
  if [[ ! -f "$ws_path" ]]; then
    emit_error "sync-workspace-file-missing" "Workspace installed file missing: $ws_rel"
    return
  fi
  if ! cmp -s "$fw_path" "$ws_path"; then
    emit_warning "sync-file-drift" "Installed file differs from framework: $ws_rel"
  fi
}

check_workspace_sync() {
  local workspace="$1" framework="$2"
  if [[ ! -d "$workspace" ]]; then
    emit_error "sync-workspace-missing" "Workspace path does not exist: $workspace"
    return
  fi
  if [[ ! -d "$framework" ]]; then
    emit_error "sync-framework-missing" "Framework path does not exist: $framework"
    return
  fi
  if [[ "$workspace" == "$framework" ]]; then
    emit_warning "sync-self-compare" \
      "Workspace and framework paths are identical; pass --framework when running sync-check from an adopted workspace"
    return
  fi

  sync_compare_file "$framework" "$workspace" "tools/flowctl.sh" "tools/flowctl.sh"
  sync_compare_file "$framework" "$workspace" "tools/CONTROL-PLANE-LINT-SPEC.md" "tools/CONTROL-PLANE-LINT-SPEC.md"
  sync_compare_file "$framework" "$workspace" "CODE-WORKFLOW-CONTRACT.md" "CODE-WORKFLOW-CONTRACT.md"
  sync_compare_file "$framework" "$workspace" "CODE-BOOTSTRAP.md" "CODE-BOOTSTRAP.md"
  sync_compare_file "$framework" "$workspace" "manual/MANUAL-BOOTSTRAP.md" "authorities/manual/MANUAL-BOOTSTRAP.md"
  sync_compare_file "$framework" "$workspace" "manual/REACHING-THE-LLMS.md" "authorities/manual/REACHING-THE-LLMS.md"

  local name
  for name in \
    "00-INDEX.md" "01-LLM-SESSION-CONTRACT.md" "02-DOCSET-GOVERNANCE-CONTRACT.md" \
    "03-BEHAVIORAL-DEFINITION-GATE.md" "04-TEST-AND-HANDOFF-CONTRACT.md" \
    "05-PROJECT-STRUCTURE.md" "06-VALIDATION-EXECUTION-CONTRACT.md"
  do
    sync_compare_file "$framework" "$workspace" \
      "flow-of-work-contract/$name" "authorities/flow-of-work-contract/$name"
  done

  sync_compare_file "$framework" "$workspace" \
    "templates/IMPL-TEMPLATE.md" "authorities/impl/IMPL-TEMPLATE.md"
  sync_compare_file "$framework" "$workspace" \
    "templates/REQUIREMENTS-DIFF-TEMPLATE.md" "authorities/diffs/REQUIREMENTS-DIFF-TEMPLATE.md"
  sync_compare_file "$framework" "$workspace" \
    "templates/REVIEW-TEMPLATE.md" "authorities/reviews/REVIEW-TEMPLATE.md"
  sync_compare_file "$framework" "$workspace" \
    "templates/TEST-CAMPAIGN-TEMPLATE.md" "authorities/campaigns/TEST-CAMPAIGN-TEMPLATE.md"

  if [[ ! -f "$workspace/AGENT.md" && -f "$workspace/AGENTS.md" ]]; then
    emit_warning "sync-agent-entrypoint-legacy" \
      "Workspace uses AGENTS.md while the current framework standard is AGENT.md"
  fi

  local overlay="$workspace/authorities/PROJECT-OVERLAY.md"
  if [[ -f "$overlay" ]]; then
    local overlay_text
    overlay_text=$(cat "$overlay")
    [[ "$overlay_text" == *"## 11. Operational Tooling"* ]] || \
      emit_warning "sync-overlay-tooling-old" \
        "Workspace overlay does not use current sec. 11 Operational Tooling shape"
  else
    emit_error "sync-overlay-missing" "Workspace overlay missing: authorities/PROJECT-OVERLAY.md"
  fi
}

# ── commands ───────────────────────────────────────────────────────────────────

cmd_doctor() {
  local target="${1:-.}" mode="${2:-auto}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }

  [[ "$mode" == "auto" ]] && mode=$(detect_mode "$root")

  case "$mode" in
    framework) check_framework_mode "$root" ;;
    workspace) check_workspace_mode "$root" ;;
    *) emit_error "mode-undetected" "Could not detect framework or workspace mode" ;;
  esac

  print_issues "$mode" "$root"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_status() {
  local target="${1:-.}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }
  local mode
  mode=$(detect_mode "$root")

  printf 'Mode: %s\n' "$mode"
  printf 'Target: %s\n' "$root"

  if [[ "$mode" == "framework" ]]; then
    printf 'Contracts:\n'
    local name
    for name in \
      "00-INDEX.md" "01-LLM-SESSION-CONTRACT.md" "02-DOCSET-GOVERNANCE-CONTRACT.md" \
      "03-BEHAVIORAL-DEFINITION-GATE.md" "04-TEST-AND-HANDOFF-CONTRACT.md" \
      "05-PROJECT-STRUCTURE.md" "06-VALIDATION-EXECUTION-CONTRACT.md"
    do
      local p="$root/flow-of-work-contract/$name" status
      [[ -f "$p" ]] && status=$(metadata_status "$p") || status="missing"
      printf '%s\n' "- ${name}: ${status}"
    done
    return 0
  fi

  load_workspace_scope "$root" || return 1
  print_workspace_scope
}

load_workspace_scope() {
  local root="$1" overlay="$1/authorities/PROJECT-OVERLAY.md"
  local overlay_text manual code_mode code_status diff_dir
  if [[ "$(detect_mode "$root")" != "workspace" || ! -f "$overlay" ]]; then
    printf 'ERROR: %s is not an adopted workspace; check its overlay and worktree.\n' "$root"
    return 1
  fi
  if [[ "${2:-}" == "local" ]] && ! local_scope_file "$root" "$overlay"; then
    printf 'ERROR: recovery requires a local workspace overlay.\n'
    return 1
  fi
  scope_index=$(overlay_location "$root" "Requirement diff index")
  if [[ ! -f "$scope_index" ]]; then
    printf 'ERROR: The declared REQUIREMENTS_DIFF_INDEX.md could not be read in %s. Check overlay section 10.\n' "$root"
    return 1
  fi
  diff_dir=$(overlay_location "$root" "Requirement diffs")
  if [[ ! -d "$diff_dir" ]]; then
    printf 'ERROR: The declared Requirement diffs directory does not exist in %s. Check overlay section 10.\n' "$root"
    return 1
  fi
  if [[ "${2:-}" == "local" ]] && ! local_scope_file "$root" "$scope_index"; then
    printf 'ERROR: recovery requires a local diff index.\n'
    return 1
  fi
  scope_direction_path="" scope_review_path="" scope_finding="" scope_route_doc=""
  validate_diff_index "$scope_index" "${diff_dir%/}"
  [[ "$ERR_COUNT" -ne 0 ]] || validate_scope_links "$root"
  if [[ "$ERR_COUNT" -ne 0 ]]; then
    print_issues "scope" "$root"
    return 1
  fi
  overlay_text=$(cat "$overlay")
  manual=$(clean_cell "$(get_strong_field "$overlay_text" "manual bootstrap status")")
  code_mode=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap mode")")
  code_status=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap status")")
  if [[ "$manual" == "pending" || "$manual" == "in-progress" ]]; then
    scope_route="manual-bootstrap"
    scope_route_doc="$root/authorities/manual/MANUAL-BOOTSTRAP.md"
  elif [[ "$code_mode" != "not_required" && ( "$code_status" == "pending" || "$code_status" == "in-progress" ) ]]; then
    scope_route="code-bootstrap"
    scope_route_doc="$root/CODE-BOOTSTRAP.md"
  elif [[ -n "$scope_diff_path" ]]; then
    scope_route="normal-work"
    scope_route_doc="$scope_diff_path"
  elif [[ -n "$scope_direction_path" ]]; then
    scope_route="direction-definition"
    scope_route_doc="$scope_direction_path"
  else
    scope_route="idle"
  fi
}

local_scope_file() {
  local root="$1" path="$2" parent
  [[ -f "$path" && ! -L "$path" ]] || return 1
  parent=$(cd -P -- "$(dirname "$path")" && pwd -P) || return 1
  [[ "$parent" == "$root" || "$parent" == "$root/"* ]]
}

print_workspace_scope() {
  printf 'Requirement diff index: %s\nActive diff: %s\nActive state: %s\n' \
    "$scope_index" "$scope_diff" "$scope_state"
  if [[ -n "$scope_diff_path" ]]; then
    printf 'Active diff resolved path: %s\nActive diff exists: yes\n' "$scope_diff_path"
  fi
  [[ -z "$scope_direction_path" ]] || printf 'Direction in definition: %s\n' "$scope_direction_path"
  [[ -z "$scope_corrective" ]] || printf 'Review corrective: %s (%s in %s)\n' "$scope_corrective" "$scope_finding" "$scope_review_path"
}

cmd_state() {
  local target="${1:-.}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }
  local mode
  mode=$(detect_mode "$root")

  printf 'Mode: %s\n' "$mode"
  printf 'Target: %s\n' "$root"

  if [[ "$mode" != "workspace" ]]; then
    printf 'ERROR: state requires an adopted workspace target\n'
    return 1
  fi

  local overlay="$root/authorities/PROJECT-OVERLAY.md"
  if [[ ! -f "$overlay" ]]; then
    printf 'ERROR: PROJECT-OVERLAY.md not found under %s\n' "$root"
    return 1
  fi

  local overlay_text
  overlay_text=$(cat "$overlay")
  local manual_status manual_level code_mode code_status code_source code_output
  manual_status=$(clean_cell "$(get_strong_field "$overlay_text" "manual bootstrap status")")
  manual_level=$(clean_cell "$(get_strong_field "$overlay_text" "manual readiness level")")
  code_mode=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap mode")")
  code_status=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap status")")
  code_source=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap source type")")
  code_output=$(clean_cell "$(get_strong_field "$overlay_text" "code bootstrap requested output")")

  printf 'Manual bootstrap status: %s\n' "${manual_status:-unknown}"
  printf 'Manual readiness level: %s\n' "${manual_level:-unknown}"
  printf 'Code bootstrap mode: %s\n' "${code_mode:-unknown}"
  printf 'Code bootstrap status: %s\n' "${code_status:-unknown}"
  printf 'Code bootstrap source type: %s\n' "${code_source:-unknown}"
  printf 'Code bootstrap requested output: %s\n' "${code_output:-unknown}"

  load_workspace_scope "$root" || return 1
  print_workspace_scope
  printf 'Route: %s\n' "$scope_route"
}

cmd_active_diff_show() {
  local target="${1:-.}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }

  load_workspace_scope "$root" || return 1
  printf 'Index: %s\nActive diff: %s\nActive state: %s\n' "$scope_index" "$scope_diff" "$scope_state"
  [[ -z "$scope_diff_path" ]] || printf 'Resolved path: %s\nExists: yes\n' "$scope_diff_path"
}

cmd_context() {
  local target="${1:-.}" root impl_index base plan owner text rows state_col=3 version row ref path count=0 omitted=0
  local vision review_index campaign_index
  root=$(cd -P -- "$target" 2>/dev/null && pwd -P) || { printf 'ERROR: target path does not exist: %s\n' "$target"; return 1; }
  # A failed command never returns a profile that a host could mistake for authority.
  load_workspace_scope "$root" local >&2 || return 1
  printf 'schema\0flow-context-v1\0root\0%s\0route\0%s\0diff_index\0%s\0' "$root" "$scope_route" "$scope_index"
  vision="$root/authorities/directions/vision.md"
  local_scope_file "$root" "$vision" && printf 'vision\0%s\0' "$vision"
  [[ -z "$scope_route_doc" ]] || printf 'document\0%s\0' "$scope_route_doc"
  [[ "$scope_route" == "normal-work" ]] || return 0
  printf 'diff\0%s\0' "$scope_diff_path"
  [[ -z "$scope_family" || "$scope_family" == "none" ]] || printf 'family\0%s\0' "$scope_family"
  review_index=$(overlay_location "$root" "Review index")
  campaign_index=$(overlay_location "$root" "Test campaign index")
  local_scope_file "$root" "$review_index" && printf 'review_index\0%s\0' "$review_index"
  local_scope_file "$root" "$campaign_index" && printf 'campaign_index\0%s\0' "$campaign_index"
  if [[ -n "$scope_corrective" ]]; then
    printf 'corrective\0%s\0review\0%s\0finding\0%s\0' "$root/$scope_corrective" "$scope_review_path" "$scope_finding"
  fi
  impl_index=$(overlay_location "$root" "Implementation packet index")
  if ! local_scope_file "$root" "$impl_index"; then
    printf 'packet_projection\0index-unavailable\0'
    return 0
  fi
  printf 'impl_index\0%s\0' "$impl_index"
  text=$(cat "$impl_index")
  plan=$(extract_section "$text" "## 6. Active Diff Planning")
  owner=$(document_cell "$(printf '%s\n' "$plan" | sed -n 's/^Current active diff: //p')")
  if [[ "$owner" == "$scope_diff" || "$owner" == "$(basename "$scope_diff_path")" ]]; then
    rows=$(table_rows "$plan" | tail -n +2)
  else
    # The adopted registry may bind each packet directly to a named diff.
    version=$(basename "$scope_diff_path" | sed -nE 's/^REQUIREMENTS_DIFF_(v[0-9]+(\.[0-9]+)+)-.*\.md$/\1/p')
    state_col=4
    rows=$(printf '%s\n' "$text" | awk -F'|' -v diff="$(basename "$scope_diff_path")" -v version="$version" '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      !/^\|/ { table=0; next }
      trim($2)=="Packet" && trim($3)=="Authority" && trim($4)=="Scope" && trim($5)=="State" { table=1; next }
      table { owner=trim($3); gsub(/^`|`$/, "", owner) }
      table && (owner==diff || (version!="" && owner==version)) { print }
    ')
  fi
  if [[ -z "$rows" && "$state_col" -eq 4 ]]; then
    printf 'packet_projection\0no-active-plan\0'
    return 0
  fi
  base=$(scope_category "$root" "Implementation packets" authorities/impl)
  while IFS= read -r row; do
    ref=$(document_cell "$(get_cell "$row" 1)")
    [[ "$ref" == IMPL-*.md ]] && ! is_placeholder "$ref" || continue
    if [[ "$count" -ge 24 ]]; then
      omitted=$(( omitted + 1 ))
      continue
    fi
    path="$base/$ref"
    if [[ -n "$base" && "$path" == "$root/"* ]] &&
      path=$(scope_document "$root" "${path#"$root"/}" "$base" 'IMPL-*.md'); then
      printf 'packet\0%s\0packet_state\0%s\0' "$path" "$(clean_cell "$(get_cell "$row" "$state_col")")"
    else
      printf 'packet_unavailable\0%s\0' "$ref"
    fi
    count=$(( count + 1 ))
  done <<< "$rows"
  printf 'packet_projection\0active-plan\0packet_omitted\0%s\0' "$omitted"
}

where_row_for_alias() {
  local alias
  alias=$(normalize_label "$1")
  case "$alias" in
    baseline|"requirements baseline") printf 'Requirements baseline' ;;
    interactions) printf 'Interactions' ;;
    directions) printf 'Directions' ;;
    contracts|"product contracts") printf 'Product contracts' ;;
    diffs|"requirement diffs") printf 'Requirement diffs' ;;
    diff-index|"requirement diff index") printf 'Requirement diff index' ;;
    impl|"implementation packets") printf 'Implementation packets' ;;
    impl-index|"implementation packet index") printf 'Implementation packet index' ;;
    reviews|"review records") printf 'Review records' ;;
    review-index|"review index") printf 'Review index' ;;
    campaigns|"test campaigns") printf 'Test campaigns' ;;
    campaign-index|"test campaign index") printf 'Test campaign index' ;;
    startup-helper|"test environment startup helper") printf 'Test environment startup helper' ;;
    traceability|"traceability matrix") printf 'Traceability matrix' ;;
    *) printf '' ;;
  esac
}

cmd_where() {
  local target="${1:-.}" alias="${2:-}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }
  [[ "$(detect_mode "$root")" == "workspace" ]] || {
    printf 'ERROR: where requires an adopted workspace target\n'
    return 1
  }
  if [[ -z "$alias" ]]; then
    printf 'Known keys: baseline, interactions, directions, contracts, diffs, diff-index, impl, impl-index, reviews, review-index, campaigns, campaign-index, startup-helper, traceability\n'
    return 0
  fi
  local row path
  row=$(where_row_for_alias "$alias")
  if [[ -z "$row" ]]; then
    printf 'ERROR: unknown location key: %s\n' "$alias"
    return 1
  fi
  path=$(overlay_location "$root" "$row" 2>/dev/null || printf '')
  if [[ -z "$path" ]]; then
    printf 'ERROR: could not resolve overlay location for: %s\n' "$row"
    return 1
  fi
  printf '%s\n' "$path"
}

cmd_route() {
  local target="${1:-.}"
  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }
  load_workspace_scope "$root" || return 1
  printf 'Route: %s\n' "$scope_route"
  if [[ -n "$scope_route_doc" ]]; then
    printf 'Document: %s\n' "${scope_route_doc#"$root"/}"
  else
    printf 'Next: Define a direction when requested; no implementation packet is active.\n'
  fi
}

cmd_check_impl() {
  local path="$1"
  local abs_path
  abs_path=$(resolve_file_path "$path")
  check_impl_file "$abs_path"
  print_issues "impl" "$abs_path"
  [[ "$ERR_COUNT" -eq 0 ]]
}

check_catalog_links() {
  local catalog="$1" reference parent path
  if [[ "$catalog_seen" == *$'\n'"$catalog"$'\n'* ]]; then
    return 0
  fi
  catalog_seen="$catalog_seen$catalog"$'\n'
  while IFS= read -r reference; do
    reference=$(clean_cell "$reference")
    [[ -n "$reference" && "$reference" != /* ]] || {
      emit_error "catalog-link-invalid" "Use an authorities-relative wikilink in $catalog: $reference"
      continue
    }
    [[ "$reference" == *.md ]] || reference="$reference.md"
    path="$authority/$reference"
    parent=$(cd -P -- "$(dirname "$path")" 2>/dev/null && pwd -P)
    if [[ ( "$parent" != "$authority" && "$parent" != "$authority/"* ) || ! -f "$path" || -L "$path" ]]; then
      emit_error "catalog-link-unresolved" "$catalog links to '$reference'; link to an existing Markdown file inside authorities/."
      continue
    fi
    [[ "$(basename "$path")" != "index.md" ]] || check_catalog_links "$parent/index.md"
  done < <(awk '{
    while (match($0, /\[\[[^][]+\]\]/)) {
      link = substr($0, RSTART + 2, RLENGTH - 4)
      sub(/[|#].*$/, "", link)
      print link
      $0 = substr($0, RSTART + RLENGTH)
    }
  }' "$catalog")
}

cmd_check_catalog() {
  local root authority catalog_seen=$'\n' label base
  root=$(resolve_target_dir "${1:-.}") || { printf 'ERROR: catalog requires an existing workspace.\n'; return 1; }
  authority="$root/authorities"
  if [[ ! -f "$authority/index.md" || -L "$authority/index.md" || -L "$authority" ]]; then
    emit_error "catalog-missing" "Install authorities/index.md from the catalog template."
  else
    check_catalog_links "$authority/index.md"
    for label in "Directions" "Product contracts"; do
      base=$(overlay_location "$root" "$label")
      [[ -n "$base" && -d "$base" ]] || continue
      base=$(cd -P -- "$base" && pwd -P)
      [[ "$base" == "$authority/"* ]] || continue
      [[ "$catalog_seen" == *$'\n'"$base/index.md"$'\n'* ]] ||
        emit_error "catalog-extension-unlisted" "Link the $label index ($base/index.md) from authorities/index.md."
    done
  fi
  print_issues "catalog" "$root"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_check_matrix() {
  local path="$1"
  local abs_path
  abs_path=$(resolve_file_path "$path")
  check_matrix_file "$abs_path"
  print_issues "matrix" "$abs_path"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_check_diff() {
  local path="$1"
  local abs_path
  abs_path=$(resolve_file_path "$path")
  check_diff_file "$abs_path"
  print_issues "diff" "$abs_path"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_check_campaign() {
  local path="$1"
  local abs_path
  abs_path=$(resolve_file_path "$path")
  check_campaign_file "$abs_path"
  print_issues "campaign" "$abs_path"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_sync_check() {
  local workspace="${1:-.}" framework="${2:-}"
  if [[ -z "$framework" ]]; then
    framework=$(resolve_dir "$(dirname "$0")/..")
  fi
  local workspace_root framework_root
  workspace_root=$(resolve_target_dir "$workspace") || { printf 'ERROR: workspace path does not exist: %s\n' "$workspace"; exit 1; }
  framework_root=$(resolve_target_dir "$framework") || { printf 'ERROR: framework path does not exist: %s\n' "$framework"; exit 1; }
  check_workspace_sync "$workspace_root" "$framework_root"
  print_issues "sync-check" "$workspace_root"
  [[ "$ERR_COUNT" -eq 0 ]]
}

cmd_handoff() {
  local target="." matrix_path="" impl_paths=() diff_paths=() campaign_paths=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --impl)
        shift
        [[ $# -eq 0 ]] && { printf 'ERROR: --impl requires a path\n'; return 1; }
        impl_paths+=("$1")
        shift
        ;;
      --impl=*)
        impl_paths+=("${1#--impl=}")
        shift
        ;;
      --matrix)
        shift
        [[ $# -eq 0 ]] && { printf 'ERROR: --matrix requires a path\n'; return 1; }
        matrix_path="$1"
        shift
        ;;
      --matrix=*)
        matrix_path="${1#--matrix=}"
        shift
        ;;
      --diff)
        shift
        [[ $# -eq 0 ]] && { printf 'ERROR: --diff requires a path\n'; return 1; }
        diff_paths+=("$1")
        shift
        ;;
      --diff=*)
        diff_paths+=("${1#--diff=}")
        shift
        ;;
      --campaign)
        shift
        [[ $# -eq 0 ]] && { printf 'ERROR: --campaign requires a path\n'; return 1; }
        campaign_paths+=("$1")
        shift
        ;;
      --campaign=*)
        campaign_paths+=("${1#--campaign=}")
        shift
        ;;
      *)
        target="$1"
        shift
        ;;
    esac
  done

  local root
  root=$(resolve_target_dir "$target") || { printf 'ERROR: target path does not exist: %s\n' "$target"; exit 1; }
  check_workspace_mode "$root"

  local impl_path
  for impl_path in "${impl_paths[@]+"${impl_paths[@]}"}"; do
    check_impl_file "$(resolve_workspace_file "$root" "$impl_path")"
  done

  local diff_path
  for diff_path in "${diff_paths[@]+"${diff_paths[@]}"}"; do
    check_diff_file "$(resolve_workspace_file "$root" "$diff_path")"
  done

  local campaign_path
  for campaign_path in "${campaign_paths[@]+"${campaign_paths[@]}"}"; do
    check_campaign_file "$(resolve_workspace_file "$root" "$campaign_path")"
  done

  if [[ -n "$matrix_path" ]]; then
    check_matrix_file "$(resolve_workspace_file "$root" "$matrix_path")"
  fi

  print_issues "handoff" "$root"
  [[ "$ERR_COUNT" -eq 0 ]]
}

# ── help ───────────────────────────────────────────────────────────────────────

usage() {
  cat <<'EOF'
flowctl — deterministic flow-of-work governance CLI

USAGE
  bash tools/flowctl.sh <command> [options]

COMMANDS
  doctor [target] [--mode auto|framework|workspace]
      Run structural control-plane lint.
      Auto-detects framework or workspace mode from directory layout.
      Returns exit code 1 if errors are found.

  status [target]
      Show governance status: mode, target, contract states (framework)
      or active diff info (workspace).

  state [target]
      Show workspace runtime state: bootstrap flags, active diff, and route.

  route [target]
      Show the deterministic next route from overlay sec. 8 and sec. 9.

  where [target] <key>
      Resolve a document location from overlay sec. 10.

  active-diff show [target]
      Show the active requirement diff from REQUIREMENTS_DIFF_INDEX.md.

  context [target]
      Emit the versioned worktree context as NUL-delimited key/value pairs.

  handoff [target] [--impl path] [--diff path] [--campaign path] [--matrix path]
      Run workspace handoff checks, optionally including IMPL/diff/campaign/matrix artifacts.

  check impl <path>
      Validate the behavioral definition gate of an IMPL packet.

  check matrix <path>
      Validate the structure and consistency of a traceability matrix.

  check diff <path>
      Validate requirements-diff structure and blocking open questions.

  check campaign <path>
      Validate campaign readiness/result/acceptance and blocker-ledger structure.

  check catalog [target]
      Validate authority-catalog wikilinks and declared extension indexes.

  sync-check [workspace] [--framework path]
      Compare an adopted workspace's installed flow files against this framework.

OPTIONS
  --help, -h    Show this help message.

EXAMPLES
  bash tools/flowctl.sh doctor .
  bash tools/flowctl.sh doctor . --mode workspace
  bash tools/flowctl.sh status .
  bash tools/flowctl.sh state /path/to/adopted/project
  bash tools/flowctl.sh route /path/to/adopted/project
  bash tools/flowctl.sh where /path/to/adopted/project diff-index
  bash tools/flowctl.sh active-diff show /path/to/adopted/project
  bash tools/flowctl.sh handoff /path/to/adopted/project --impl authorities/impl/IMPL-1.md --campaign authorities/campaigns/TestCampaign-1.md --matrix authorities/TRACEABILITY_MATRIX.md
  bash tools/flowctl.sh check impl authorities/impl/IMPL-1.md
  bash tools/flowctl.sh check matrix authorities/TRACEABILITY_MATRIX.md
  bash tools/flowctl.sh check diff authorities/diffs/REQUIREMENTS_DIFF-1.md
  bash tools/flowctl.sh check campaign authorities/campaigns/TestCampaign-1.md
  bash tools/flowctl.sh sync-check /path/to/adopted/project --framework /path/to/flow-of-work

NOTES
  STARTER.md activates this file with: chmod +x tools/flowctl.sh
  Requires bash and standard POSIX tools (awk, grep, sed).
  Works on macOS, Linux, and Windows via Git Bash.
  The canonical invocation remains: bash tools/flowctl.sh ...
EOF
}

# ── main ───────────────────────────────────────────────────────────────────────

main() {
  [[ $# -eq 0 ]] && usage && exit 0

  case "$1" in
    --help|-h) usage; exit 0 ;;
    doctor)
      shift
      local target="." mode="auto"
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --mode)
            shift
            [[ $# -eq 0 ]] && { printf 'ERROR: --mode requires a value\n'; exit 1; }
            mode="$1"; shift ;;
          --mode=*) mode="${1#--mode=}"; shift ;;
          *)        target="$1"; shift ;;
        esac
      done
      cmd_doctor "$target" "$mode"
      ;;
    status)
      shift; cmd_status "${1:-.}"
      ;;
    state)
      shift; cmd_state "${1:-.}"
      ;;
    route)
      shift; cmd_route "${1:-.}"
      ;;
    context)
      shift; cmd_context "${1:-.}"
      ;;
    where)
      shift
      case "$#" in
        0) cmd_where "." "" ;;
        1) cmd_where "." "$1" ;;
        *) cmd_where "$1" "$2" ;;
      esac
      ;;
    active-diff)
      shift
      [[ "${1:-}" == "show" ]] && shift
      cmd_active_diff_show "${1:-.}"
      ;;
    handoff)
      shift; cmd_handoff "$@"
      ;;
    check)
      shift
      case "${1:-}" in
        impl)
          shift
          [[ -z "${1:-}" ]] && { printf 'ERROR: check impl requires a path\n'; exit 1; }
          cmd_check_impl "$1"
          ;;
        matrix)
          shift
          [[ -z "${1:-}" ]] && { printf 'ERROR: check matrix requires a path\n'; exit 1; }
          cmd_check_matrix "$1"
          ;;
        diff)
          shift
          [[ -z "${1:-}" ]] && { printf 'ERROR: check diff requires a path\n'; exit 1; }
          cmd_check_diff "$1"
          ;;
        campaign)
          shift
          [[ -z "${1:-}" ]] && { printf 'ERROR: check campaign requires a path\n'; exit 1; }
          cmd_check_campaign "$1"
          ;;
        catalog)
          shift; cmd_check_catalog "${1:-.}"
          ;;
        *)
          printf 'ERROR: unknown check subcommand: %s\n' "${1:-}"
          usage; exit 1
          ;;
      esac
      ;;
    sync-check)
      shift
      local workspace="${1:-.}" framework=""
      [[ $# -gt 0 ]] && shift
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --framework)
            shift
            [[ $# -eq 0 ]] && { printf 'ERROR: --framework requires a path\n'; exit 1; }
            framework="$1"
            shift
            ;;
          --framework=*)
            framework="${1#--framework=}"
            shift
            ;;
          *)
            printf 'ERROR: unknown sync-check option: %s\n' "$1"
            exit 1
            ;;
        esac
      done
      cmd_sync_check "$workspace" "$framework"
      ;;
    *)
      printf 'ERROR: unknown command: %s\n' "$1"
      usage; exit 1
      ;;
  esac
}

main "$@"
