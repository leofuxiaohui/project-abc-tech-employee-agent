# CLAUDE.md

## Project Overview

Salesforce Agentforce employee agent (`ABC_Tech_Employee_Agent`) built with Agent Script DSL and custom Apex wrappers. Helps employees search/update CRM records, summarize leads, draft emails, and answer knowledge-based policy questions.

**Target Org:** `my-org` (`storm-d3a7a31f2f733b.my.salesforce.com`, API v66.0)
**Agent Type:** `AgentforceServiceAgent` (not EmployeeAgent — see gotchas A2/C4)
**Agent User:** `agentforce_service_agent@00dwt000006gwkx.ext`

## Architecture

Hub-and-spoke routing: **`topic_selector`** → **`general_crm`** (9 actions) | **`single_record_summary`** (4 actions). All actions use custom `apex://ABCT_*` wrappers (not `standardInvocableAction://` — gotcha A2). Apex classes use Request/Response inner classes with JSON I/O.

### Key File Locations

| What | Where |
|------|-------|
| Agent script (DSL) | `force-app/main/default/aiAuthoringBundles/ABC_Tech_Employee_Agent.agent` |
| Apex wrappers (10 classes) | `force-app/main/default/classes/ABCT_*.cls` |
| Permission set | `force-app/main/default/permissionsets/ABCT_Agent_CRM_Access.permissionset-meta.xml` |
| Test spec YAML | `specs/ABC_Tech_Employee_Agent-test-*.yaml` |
| Gotchas & SOPs | `sop/gotchas.md`, `sop/*.md` |

## Common Commands

### Deploy & Publish

```bash
sf project deploy start --source-dir force-app/main/default/classes -o my-org --json  # Apex only
sf project deploy start --source-dir force-app -o my-org --json                       # Full metadata

# Publish: validate → publish → activate
sf agent validate authoring-bundle --api-name ABC_Tech_Employee_Agent -o my-org --json
sf agent publish authoring-bundle --api-name ABC_Tech_Employee_Agent -o my-org --json
sf agent activate --api-name ABC_Tech_Employee_Agent -o my-org
# NOTE: sf CLI returns exit code 1 even on success — always parse JSON output (gotcha E2)
```

### Smoke Testing (Interactive Preview)

```bash
sf agent preview start --authoring-bundle --api-name ABC_Tech_Employee_Agent --use-live-actions -o my-org --json
sf agent preview send --session-id <id> --authoring-bundle --api-name ABC_Tech_Employee_Agent --utterance "What is Ken Bell's phone number?" -o my-org --json
```

**Windows workaround (gotcha E1):** Use `node.exe` directly:
```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent preview send ...
```

### Batch Testing

```bash
# Use golden test cases (batch-test/golden-test-cases-*.csv), NOT real-session cases
# Use invoke_ prefix for all expectedActions in YAML specs (gotcha F2)
sf agent test create --spec specs/ABC_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml --api-name Your_Test_Name -o my-org --json
sf agent test run --name Your_Test_Name -o my-org --json
sf agent test results --job-id <jobId> -o my-org --json
# Save reports to batch-test/report-YYYYMMDD-HHMM.md; update sop/gotchas.md with new learnings
```

## Critical Gotchas (full list: sop/gotchas.md)

1. **P0 — Actions silently disappear** if permission set lacks `<classAccesses>` for each Apex class. Check `tools_sent` in authoring bundle traces (B1).
2. **P0 — `standardInvocableAction://` breaks publish.** Always use `apex://ABCT_*` targets (A2).
3. **P1 — Action assertions need `invoke_` prefix** in YAML test specs (F2).
4. **P1 — Windows path bug** in sf CLI — use node.exe workaround (E1).

## Conventions

- **Timestamps:** All filenames use Pacific Time (PDT/PST) with explicit timezone label (gotcha E4)
- **Apex class naming:** `ABCT_<ActionName>` prefix
- **Two-step publish** required for brand-new agents: bootstrap with 1 action first, then full publish (C3)
