# ABC Tech Employee Agent

Employee-facing Agentforce service agent for internal CRM tasks — search/update records, summarize leads, draft emails, and answer knowledge-based policy questions.

## Overview

**ABC Tech Employee Agent** is a Salesforce Agentforce service agent built with the Agent Script DSL and 10 custom Apex wrappers (`ABCT_*`). It runs on Salesforce API v66.0 and uses hub-and-spoke routing to handle a wide range of CRM operations for internal employees.

Key capabilities:
- **Record search & lookup** — find records across Lead, Contact, Account, and Opportunity objects
- **Record updates** — modify CRM fields with confirmation before write operations
- **SOQL queries** — execute standard and aggregate queries against CRM data
- **Email drafting** — compose emails with automatic recipient lookup
- **Knowledge search** — surface relevant Knowledge Articles for policy questions
- **Record summarization** — generate summaries of any CRM record
- **Activity timeline** — retrieve tasks and events associated with a record

## Architecture

Hub-and-spoke routing with a topic selector that dispatches to two specialized topics:

```
                    ┌──────────────────┐
                    │  topic_selector  │
                    └────────┬─────────┘
                             │
              ┌──────────────┴──────────────┐
              ▼                             ▼
   ┌──────────────────┐         ┌────────────────────────┐
   │   general_crm    │         │ single_record_summary  │
   │   (9 actions)    │         │      (4 actions)       │
   └──────────────────┘         └────────────────────────┘
    identify_record              identify_record
    get_record_details           query_records
    extract_fields_and_values    query_records_with_aggregate
    query_records                summarize_record
    query_records_with_aggregate
    update_record
    get_activities_timeline
    draft_or_revise_email
    answer_with_knowledge
```

All actions use `apex://ABCT_*` wrappers (not `standardInvocableAction://`) with Request/Response inner classes and JSON I/O.

## Project Structure

```
├── force-app/main/default/
│   ├── aiAuthoringBundles/     # Agent Script DSL definition
│   ├── classes/                # 10 ABCT_* Apex wrapper classes
│   ├── permissionsets/         # ABCT_Agent_CRM_Access permission set
│   ├── genAiFunctions/         # Custom prompt functions
│   ├── genAiPlannerBundles/    # Planner configurations
│   ├── genAiPlugins/           # Plugin definitions
│   ├── bots/                   # Bot definitions
│   └── datacategorygroups/     # Knowledge article categories
├── specs/                      # Batch test YAML specs
├── batch-test/                 # Golden test cases and reports
├── smoke-test/                 # Interactive preview test logs
├── sop/                        # Standard operating procedures & gotchas
└── test-results/               # Historical test reports
```

## Apex Actions Reference

| Class | Purpose | Key Input | Key Output |
|-------|---------|-----------|------------|
| `ABCT_IdentifyRecord` | Search for records by name across Lead, Contact, Account, Opportunity (SOSL) | `recordName` | `searchResults` — matched records with objectType, recordId, name |
| `ABCT_GetRecordDetails` | Retrieve all accessible fields for a record by ID (dynamic SOQL) | `recordId` | `snapshot` — objectType, recordId, all field key-value pairs |
| `ABCT_ExtractFieldValues` | Get current field values before an update, with user input context | `recordId`, `objectType`, `userInput` | `recordDetails` — current fields map with user context |
| `ABCT_QueryRecords` | Execute arbitrary SOQL queries and return results as JSON | `query` | `result` — array of records or error |
| `ABCT_QueryRecordsAggregate` | Execute SOQL aggregate queries (GROUP BY, COUNT, SUM, etc.) | `query` | `result` — array of aggregate results or error |
| `ABCT_UpdateRecord` | Update fields on a CRM record via DML | `recordDetailInput` (JSON) | `recordDetailOutput` — success/failure status and message |
| `ABCT_GetActivitiesTimeline` | Retrieve Tasks and Events for a record, ordered by date | `recordId` | `activitiesList` — array of Task/Event objects |
| `ABCT_DraftEmail` | Draft or revise emails; searches Contact/Lead for recipients via SOSL | `userInput` | `generatedEmail` — recipients array and composition instructions |
| `ABCT_AnswerWithKnowledge` | Search Knowledge Articles via SOSL for matching content | `query` | `knowledgeSummary` — array of articles with id, title, summary |
| `ABCT_SummarizeRecord` | Retrieve all record fields for LLM-based summarization | `recordId` | `recordSummary` — full record snapshot for summarization |

## Prerequisites

- **Salesforce CLI** (`sf`) installed
- A **Salesforce org** with Agentforce enabled (API v66.0+)
- Permission set **`ABCT_Agent_CRM_Access`** assigned to the agent user
  - Must include `<classAccesses>` for every `ABCT_*` Apex class (see [Gotchas](#key-gotchas))

## Deploy & Publish

### Deploy Apex classes only

```bash
sf project deploy start --source-dir force-app/main/default/classes -o my-org --json
```

### Deploy full metadata

```bash
sf project deploy start --source-dir force-app -o my-org --json
```

### Validate, publish, and activate the agent

```bash
sf agent validate authoring-bundle --api-name ABC_Tech_Employee_Agent -o my-org --json
sf agent publish authoring-bundle --api-name ABC_Tech_Employee_Agent -o my-org --json
sf agent activate --api-name ABC_Tech_Employee_Agent -o my-org
```

> **Note:** The `sf` CLI may return exit code 1 even on success. Always parse the JSON output to determine actual status.

## Testing

### Smoke testing (interactive preview)

```bash
sf agent preview start \
  --authoring-bundle --api-name ABC_Tech_Employee_Agent \
  --use-live-actions -o my-org --json

sf agent preview send \
  --session-id <id> --authoring-bundle \
  --api-name ABC_Tech_Employee_Agent \
  --utterance "What is Ken Bell's phone number?" \
  -o my-org --json
```

**Windows workaround:** If `sf agent preview send` fails on Windows, invoke `node.exe` directly:

```bash
"C:/Program Files/sf/client/bin/node.exe" \
  "C:/Program Files/sf/client/bin/run.js" \
  agent preview send ...
```

### Batch testing

Use golden test cases from `batch-test/golden-test-cases-*.csv` (not real-session cases):

```bash
sf agent test create \
  --spec specs/ABC_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml \
  --api-name Your_Test_Name -o my-org --json

sf agent test run --name Your_Test_Name -o my-org --json

sf agent test results --job-id <jobId> -o my-org --json
```

Reports are saved to `batch-test/report-YYYYMMDD-HHMM.md`.

## Standard Operating Procedures

Detailed SOPs live in the `sop/` directory. Brief summaries below:

### 1. [Building Specs](sop/building-specs.md)

Defines the agent identity, OOTB topic-to-action mapping, and smoke test procedure. Covers both topics: General CRM (9 actions) and Single Record Summary (4 actions). Includes a 2-test smoke test protocol with expected action chains and pass criteria.

### 2. [Testing Specs](sop/testing-specs.md)

End-to-end batch testing workflow using the Testing Center CLI (`sf agent test`). Covers: golden test cases CSV → YAML spec → deploy → run → retrieve results → generate MD/HTML reports. Includes a report template with 7 sections: executive summary, metrics, error analysis, deep triage, A/B comparison, uplift analysis, and appendix.

### 3. [PDF to Knowledge Article](sop/pdf-to-knowledge-article.md)

Process for converting PDF content into `Knowledge__kav` records searchable by `ABCT_AnswerWithKnowledge`. Steps: extract content → check duplicates → archive stale articles → create records → publish → verify via agent preview. 6 articles created so far from 2 source PDFs.

### 4. [Observing Specs](sop/observing-specs.md)

Pipeline to extract real agent session data from Salesforce Data Cloud's Session Trace Data Model (STDM). Uses the `AgentforceOptimizeService` Apex class to query the last 7 days of sessions. Outputs `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` with 6 columns (sessionId, timestamp, utterance, actualTopic, actualActions, actualAgentResponse).

## Key Gotchas

| Priority | ID | Issue |
|----------|----|-------|
| **P0** | B1 | Actions silently disappear if the permission set is missing `<classAccesses>` for an Apex class. Always verify `tools_sent` in authoring bundle traces. |
| **P0** | A2 | `standardInvocableAction://` breaks agent publish. Always use `apex://ABCT_*` targets. |
| **P1** | F2 | Action assertions in YAML test specs require the `invoke_` prefix (e.g., `invoke_identify_record`). |
| **P1** | E1 | Windows path bug in `sf` CLI for `preview send`. Use the `node.exe` workaround above. |

See [`sop/gotchas.md`](sop/gotchas.md) for the full list of 27 documented gotchas across 8 categories.

## Conventions

- **Timestamps:** All filenames use Pacific Time (PDT/PST) with explicit timezone label
- **Apex naming:** All wrapper classes use the `ABCT_` prefix
- **Two-step publish:** Brand-new agents must be bootstrapped with 1 action first, then republished with the full action set
- **Agent type:** Uses `AgentforceServiceAgent` (not `AgentforceEmployeeAgent`)
