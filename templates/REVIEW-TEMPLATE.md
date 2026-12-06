# REVIEW-[ID]-[SLUG]

**Status:** [active / answered / closed]
**Created:** YYYY-MM-DD
**Scope:** [diff / IMPL / campaign / subsystem]
**Blocking level:** [global block / targeted hold / advisory]
**Related documents:** [paths]

> This is a review and clarification artifact.
> It is not an implementation plan, requirements diff, or campaign evidence.

---

## 1. Purpose

State why this review exists.

Examples:

- unresolved architectural question;
- suspected cross-packet defect;
- acceptance hold;
- packet-boundary concern;
- documentation conflict.

---

## 2. Review Trigger

| Trigger | Evidence |
|---|---|
| [campaign result / code review / user question / doc conflict] | [short factual reference] |

---

## 3. Findings / Questions

| ID | Finding or question | Severity | Blocking? |
|---|---|---|---|
| R1 | [finding or question] | [High / Medium / Low] | [yes / no] |

Lead with risks, not summaries.

---

## 4. Affected Scope

| Layer | Impact |
|---|---|
| Requirements diff | [none / path] |
| IMPL packet | [none / path] |
| Test campaign | [none / path] |
| Traceability | [none / possible conservative update only after evidence] |
| Runtime/code | [none / paths] |

---

## 5. Decision / Answer

Record the answer when the review is resolved.

| Question / finding | Decision | Authority |
|---|---|---|
| [R1] | [decision] | [user / accepted diff / campaign / code evidence] |

---

## 6. Required Follow-Up

| Follow-up | Owner | Destination |
|---|---|---|
| [action] | [user / model / future packet] | [same IMPL / follow-up / successor diff / docs update / none] |

When a finding restores existing behavior, link the corrective IMPL and retain
the finding and decision here. Use a successor diff for a change of intent.
An unresolved finding is not execution approval. Do not maintain a second
findings register.

---

## 7. Closure

**Current status:** [active / answered / closed]

**Closure condition:** [what must be true before status becomes closed]

**Closed date:** [YYYY-MM-DD / none]

**Residual risk:** [none / short note]
