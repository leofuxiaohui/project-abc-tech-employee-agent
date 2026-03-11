# Testing Center CLI — Batch Testing SOP

## 1. Overview

Manual smoke tests via `sf agent preview` are useful for exploratory testing but don't scale. The Salesforce Testing Center CLI (`sf agent test`) provides:

- **Repeatable batch execution** — run 10+ test cases in one command
- **Structured evaluation** — automated pass/fail on Topic, Action, and Agent Response dimensions
- **JSON output** — machine-readable results for report generation and trend tracking
- **CI/CD integration** — tests can run in pipelines

This SOP covers the end-to-end workflow: creating test cases, running them via CLI, and generating analysis reports.

## 2. Prerequisites

| Requirement | How to Verify |
|-------------|---------------|
| Org authenticated | `sf org display -o my-org --json` |
| Agent published | `sf agent publish authoring-bundle --api-name ABC_Tech_Employee_Agent -o my-org --json` |
| Agent activated | `sf agent activate --api-name ABC_Tech_Employee_Agent -o my-org` |
| Apex classes deployed | `sf project deploy start --source-dir force-app/main/default/classes -o my-org --json` |
| Permission set assigned | `ABCT_Agent_CRM_Access` with `<classAccesses>` for all 12 `ABCT_*` classes |
| Test data seeded | Real records (e.g., Ken Bell, Ty Krier) exist in org |

## 3. Step 1: Use the latest Golden Test Cases

### Locating the Golden Test Cases

Find the latest `golden-test-cases-*.csv` in `batch-test/` by the timestamp in the filename (format: `YYYYMMDD-HHMM`).

**If no golden test cases CSV exists**, create one named `golden-test-cases-YYYYMMDD-HHMM.csv` (timestamp in **Pacific Time PST/PDT**) with 10 test cases covering all topics and actions:

- **`general_crm` topic:** identify_record + get_record_details, query_records, query_records_with_aggregate, update flow (identify_record + extract_fields_and_values + update_record), get_activities_timeline, draft_or_revise_email, answer_with_knowledge
- **`single_record_summary` topic:** identify_record + summarize_record

> **Note:** Action names in the CSV must use the `invoke_` prefix at runtime (e.g., `invoke_identify_record`), but the CSV and YAML specs use the bare names without the prefix. The Testing Center adds the prefix automatically during evaluation.

**Columns:**

| Column | Description |
|--------|-------------|
| `utterance` | The user message to send to the agent |
| `expectedTopic` | Expected topic: `general_crm` or `single_record_summary` |
| `expectedActions` | Comma-separated list of expected actions (in execution order) |
| `expectedOutcome` | Natural language description of the expected agent response |

**Example row:**
```csv
"What is Ken Bell's phone number?",general_crm,"identify_record,get_record_details","The agent identifies Ken Bell's lead record and returns his phone number."
```

### Real-Test-Cases CSV (from Observing Pipeline)

CSVs produced by the observing-specs pipeline (`batch-test/real-test-cases-YYYYMMDD-HHMM.csv`) are also valid inputs. They have 6 columns:

```csv
"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"
```

**Column mapping to test spec fields:**

| Real-Test-Cases Column | Maps To | Notes |
|------------------------|---------|-------|
| `utterance` | `utterance` | Direct |
| `actualTopic` | `expectedTopic` | Becomes the expected topic |
| `actualActions` | `expectedActions` | Becomes the expected action sequence |
| `actualAgentResponse` | `expectedOutcome` | Becomes the expected response |
| `sessionId` | *(dropped)* | Not used in test specs |
| `timestamp` | *(dropped)* | Not used in test specs |

**Filtering guidance:** Context-dependent follow-up turns (e.g., "why you don't know the return policy?" after a failed knowledge search) should be removed before generating test specs — they depend on prior turn state that single-turn tests cannot reproduce.

### Design Rationale

The golden test cases were designed with these principles:

- **Both topics covered** — cases span `general_crm` and `single_record_summary`
- **Every action type exercised** — at least one case per action in the action reference table
- **Known-broken actions included** — `get_activities_timeline`, `draft_or_revise_email`, `answer_with_knowledge` validate failure detection
- **Real org data** — record names (e.g., Ken Bell, Ty Krier) are confirmed to exist in the org
- **Aggregate counts verified** — expected outcomes for aggregate queries were validated against live CRM data at authoring time

### Action Names Reference

These action names map to the agent script DSL (`ABC_Tech_Employee_Agent.agent`):

| Action Name | Apex Target | Topic(s) |
|-------------|-------------|----------|
| `identify_record` | `apex://ABCT_IdentifyRecord` | both |
| `get_record_details` | `apex://ABCT_GetRecordDetails` | `general_crm` |
| `extract_fields_and_values` | `apex://ABCT_ExtractFieldValues` | `general_crm` |
| `query_records` | `apex://ABCT_QueryRecords` | both |
| `query_records_with_aggregate` | `apex://ABCT_QueryRecordsAggregate` | both |
| `update_record` | `apex://ABCT_UpdateRecord` | `general_crm` |
| `get_activities_timeline` | `apex://ABCT_GetActivitiesTimeline` | `general_crm` |
| `draft_or_revise_email` | `apex://ABCT_DraftEmail` | `general_crm` |
| `answer_with_knowledge` | `apex://ABCT_AnswerWithKnowledge` | `general_crm` |
| `summarize_record` | `apex://ABCT_SummarizeRecord` | `single_record_summary` |

## 4. Step 2: Create Test Spec YAML

Convert the CSV to a YAML test spec. You can either:

**Option A: Generate from CLI**
```bash
sf agent generate test-spec --csv batch-test/golden-test-cases-YYYYMMDD-HHMM.csv -o my-org --json  # use the latest golden CSV in batch-test/
```

**Option B: Write manually**

Place YAML specs in `specs/` directory. Schema:

```yaml
# specs/ABC_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml
name: ABC_Tech_Employee_Agent_Test_YYYYMMDD_HHMM
testSetName: ABC_Tech_Employee_Agent_Test_YYYYMMDD_HHMM
subjectType: AGENT
subjectName: ABC_Tech_Employee_Agent
testCases:
  - utterance: "What is Ken Bell's phone number?"
    expectedTopic: general_crm
    expectedActions:
      - identify_record
      - get_record_details
    expectedOutcome: "The agent identifies Ken Bell's lead record and returns his phone number."
  - utterance: "Find all open leads"
    expectedTopic: general_crm
    expectedActions:
      - query_records
    expectedOutcome: "The agent executes a SOQL query for leads with open status and returns matching records."
```

### YAML Schema Reference

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `name` | string | Yes | Display name (becomes MasterLabel). Use same value as `testSetName`. |
| `testSetName` | string | Yes | Unique name for the test definition |
| `subjectType` | string | Yes | Always `AGENT` |
| `subjectName` | string | Yes | Agent API name (`ABC_Tech_Employee_Agent`) |
| `testCases` | array | Yes | List of test case objects |
| `testCases[].utterance` | string | Yes | User message |
| `testCases[].expectedTopic` | string | Yes | Expected topic name |
| `testCases[].expectedActions` | string[] | Yes | Expected action names in order |
| `testCases[].expectedOutcome` | string | Yes | Expected agent response (natural language) |

## 5. Step 3: Deploy Test Definition

```bash
sf agent test create --spec specs/ABC_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml -o my-org --json
```

This creates a `AiEvaluationDefinition` in the org. The response includes the test definition API name.

**Note:** On Windows, if you get `"C:\Program" is not recognized`, use the node.exe workaround:
```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent test create --spec specs/ABC_Tech_Employee_Agent-test-YYYYMMDD-HHMM.yaml -o my-org --json
```

## 6. Step 4: Run Tests

```bash
sf agent test run --api-name ABC_Tech_Employee_Agent_Test_YYYYMMDD_HHMM --wait 10 -o my-org --result-format json --output-dir ./test-results --json
```

| Flag | Description |
|------|-------------|
| `--api-name` | Test definition name from Step 3 |
| `--wait 10` | Wait up to 10 minutes for completion |
| `-o my-org` | Target org alias |
| `--result-format json` | Output format |
| `--output-dir ./test-results` | Directory for result files |
| `--json` | Structured CLI output |

**Exit code caveat:** Like other `sf agent` commands, this may return exit code 1 even on success. Always check the JSON `status` field.

## 7. Step 5: Retrieve Results

If the test didn't complete within `--wait`, retrieve results by job ID:

```bash
sf agent test results --job-id <JOB_ID> -o my-org --json
```

### JSON Output Structure

```json
{
  "status": 0,
  "result": {
    "testSetName": "ABC_Tech_Employee_Agent_Test_YYYYMMDD_HHMM",
    "status": "COMPLETED",
    "startTime": "2026-03-09T12:00:00.000Z",
    "endTime": "2026-03-09T12:05:00.000Z",
    "testCases": [
      {
        "utterance": "What is Ken Bell's phone number?",
        "expectedTopic": "general_crm",
        "actualTopic": "general_crm",
        "topicResult": "SUCCESS",
        "expectedActions": ["identify_record", "get_record_details"],
        "actualActions": ["identify_record", "get_record_details"],
        "actionResult": "SUCCESS",
        "expectedOutcome": "The agent identifies Ken Bell...",
        "actualResponse": "Ken Bell's phone number is...",
        "agentResponseResult": "SUCCESS",
        "agentResponseScore": 5,
        "latencyMs": 4200,
        "qualityScores": {
          "completeness": 5,
          "coherence": 5,
          "conciseness": 5
        }
      }
    ]
  }
}
```

**Key fields per test case:**

| Field | Description |
|-------|-------------|
| `topicResult` | `SUCCESS` or `FAILED` — did the agent route to the expected topic? |
| `actionResult` | `SUCCESS` or `FAILED` — did the agent invoke the expected actions? |
| `agentResponseResult` | `SUCCESS` or `FAILED` — did the response match the expected outcome? |
| `agentResponseScore` | 1–5 score (3+ = pass) |
| `latencyMs` | End-to-end response time in milliseconds |
| `qualityScores` | Sub-dimensions: completeness, coherence, conciseness |

## 8. Step 6: Generate Reports

After retrieving JSON results, produce both MD and HTML reports.

### Workflow

1. Read the JSON results file from `./test-results/`
2. Parse each test case result
3. Classify failures by root cause category
4. Generate MD report → `batch-test/report-YYYYMMDD-HHMM.md`
5. Generate HTML report → `batch-test/report-YYYYMMDD-HHMM.html`

### Root Cause Categories

| Category | Description |
|----------|-------------|
| **Data Ambiguity** | Record name matches multiple entities (Contact vs User) |
| **Agent Config Gap** | Missing or insufficient instructions in agent script |
| **Knowledge Gap** | Knowledge infrastructure not configured (DataKnowledgeSpace) |
| **Evaluator Gap** | Expected response doesn't match live CRM data |
| **Broken Action** | Action uses `createStandardAction()` which doesn't work |
| **Platform / Runtime Issue** | Timeout, API error, or infrastructure failure |

## 9. Report Template

Both MD and HTML reports follow this structure (modeled after the reference report format).

**HTML `<h1>` title:** `Batch Test Report — ABC_Tech_Employee_Agent`

**Result column format:**
- HTML: Single badge per row — `<span class="badge badge-pass">PASS</span>` if ALL three metrics pass, `<span class="badge badge-fail">FAIL</span>` if any metric fails. Append `(topic, actions)` or similar parenthetical listing which metrics failed.
- Markdown: Single overall emoji — ✅ (all 3 pass) or ❌ (any fail)

**Executive Summary metadata:** Use a `<table>` in HTML (not inline `<p><strong>` format).

### Section 0: Changes *(optional — follow-up runs only)*

List changes between runs as a numbered list (not a table).
Each item: **Bold label:** description with `code` for technical names.

When a prior batch test report exists, include a brief section documenting what changed in the agent since the last run (e.g., Apex fixes, instruction edits, test spec updates). Omit this section for the first run.

MD format: Standard numbered list.
HTML format: `<div class="changes-list"><ol>` with `<li><strong>Label:</strong> description</li>`.

### Section 1: Executive Summary

```
- Agent name, bot version, test case count
- Pass rates: Agent Response / Topic / Action
- One-paragraph narrative of key findings
- Count of confirmed agent failures vs evaluator recalibrations
```

### Section 2: Metrics

```
2.1 Pass/Fail Summary  (use exactly "Pass/Fail Summary" — no spaces around slash)
    Table: Row | Utterance | Exp Topic | Act Topic | Exp Action | Act Action | Exp Response | Act Response | Result
    Exp Response and Act Response columns MUST show the full untruncated text — never use "..." ellipsis.
    HTML colgroup widths: 5% | 14% | 7% | 7% | 9% | 9% | 18% | 22% | 9%
    HTML class: t21 (table-layout:fixed with word-wrap)

2.2 Pass Rates
    Table: Metric | Passed | Total | Rate

2.3 Latency Summary
    Table: Stat | Value
    Row references inline in Value column, e.g. "29 s (Row 3)"

2.4 Quality Scores
    Note: The MD heading MUST use "Quality Scores" (no filter suffix).
    Include ALL rows — both passes and failures — to give a complete quality picture.
    Table: Row | Utterance | Score | Result
    Result column: ✅ (MD) or badge-pass (HTML) for score ≥ 3, ❌ (MD) or badge-fail (HTML) for score < 3.
    (Exp Response and Act Response are NOT repeated here — they're already in §2.1)
```

### Section 3: Error Analysis — Failures Grouped by Root Cause

For each root cause category that has failures:
- Group header with affected row numbers
- Explanation of the common root cause
- A table summarizing the affected rows — structure is flexible per root-cause group. Common patterns:
  - `Row | Expected Actions | Actual Actions` (for action mismatches)
  - `Row | Utterance | Broken Wrapper | Actual Response` (for broken actions)
  - Prose paragraphs with inline references (for complex multi-factor issues)
- Impact statement (which pass rates are affected)

### Section 4: Root Cause Deep Triage — Failures

For each failed test case:

```
### Row N — Short Description

| Field | Detail |
|-------|--------|
| **Utterance** | Full text quoted |
| **Expected** | Topic: X, Action: [a,b], Response: full expected outcome text |
| **Actual** | Topic: Y, Action: [c], Response: full actual bot response text |
| **Evidence** | *(optional)* SOQL queries, CRM snapshots, trace excerpts |
| **Root Cause** | Classification from root cause categories |
| **Proposed Fix** | Concrete action to resolve |
```

### Section 5: A/B Testing — Before vs. After Comparison *(conditional — only when a prior batch test report exists)*

When before and after test sets use different test cases (e.g., golden vs real-session), replace §5.1 with a caveat explaining why row-by-row comparison is not applicable, and use "See note" in the Verdict column of §5.2.

When a prior batch test report exists, compare the current run against the most recent previous run. Omit this entire section for the first run.

```
5.1 Aggregate Metrics Comparison
    Table: Metric | Run N-1 (HHMM) | Run N (HHMM) | Delta
    Delta format: "+Xpp" or "-Xpp" (percentage points)
    HTML: use .ab-table class, .arrow-up/.arrow-down/.arrow-same CSS

5.2 Row-by-Row Comparison
    Table: Row | Utterance | Run N-1 Actions | Run N Actions | Run N-1 Score | Run N Score | Delta
    Delta column values: FIXED, IMPROVED, SAME, REGRESSED (as badges in HTML)

5.3 Row-by-Row Change Details
    HTML: Use <details>/<summary> expandable sections, one per row.
    Each section: Before state, After state, Fix attribution (which gotcha fixed it).
    MD: Use ### sub-headings per row with Before/After/Fix attribution.

5.4 Fix Attribution Summary
    Table: Fix | Gotcha | Rows Fixed | Impact
    Maps each change to the specific rows it fixed.

5.5 Regressions
    Table: Row | Metric | Run N-1 | Run N | Analysis
    Only include rows where a metric went from PASS → FAIL.
    If no regressions, state "No regressions detected."
```

### Section 6: Uplift Analysis

```
6.1 Agent Response Uplift
    Table: Scenario | Fixes Applied | Rows Fixed | New Pass Rate | Uplift
    Scenarios: Conservative / Base / Aggressive

6.2 Action Pass Rate Uplift
    Table: Fix | Rows Addressed | Actions Recovered

6.3 Topic Pass Rate Uplift
    Summary of topic routing fixes
```

### Section 7: Appendix — SOQL Queries and Results

```
Table: Query | Purpose | Result
All SOQL queries used during evidence gathering
```

### HTML Styling

The HTML report uses this exact CSS (matching the reference report):

```css
/* Base */
body{font-family:system-ui,sans-serif;max-width:1100px;margin:40px auto;padding:0 24px;color:#1a1a1a;line-height:1.6;background:#f5f6fa}
h1{font-size:1.8em;border-bottom:2px solid #0070d2;padding-bottom:8px}
h2{font-size:1.3em;color:#0070d2;margin-top:2em;border-bottom:1px solid #d8dde6;padding-bottom:6px}
h3{font-size:1.1em;color:#444}
table{border-collapse:collapse;width:100%;margin:1em 0;font-size:.9em}
th{background:#0070d2;color:#fff;padding:8px 12px;text-align:left}
td{border:1px solid #d8dde6;padding:7px 12px}
tr:nth-child(even)td{background:#f8f9fa}
code{background:#f4f5f7;padding:2px 6px;border-radius:3px;font-size:.9em}
pre{background:#f4f5f7;padding:16px;border-radius:6px;overflow-x:auto}
pre code{background:none;padding:0}
blockquote{border-left:4px solid #0070d2;margin:0;padding:4px 16px;color:#555}
table.t21{table-layout:fixed}
table.t21 td,table.t21 th{word-wrap:break-word;overflow-wrap:break-word}
table.t24{table-layout:fixed}
table.t24 td,table.t24 th{word-wrap:break-word;overflow-wrap:break-word}
.pass{color:#2e844a;font-weight:bold}
.fail{color:#c23934;font-weight:bold}
.delta-fixed{color:#2e844a}
.delta-regressed{color:#c23934}
.delta-stable{color:#706e6b}

/* Metric cards */
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:16px;margin:20px 0}
.card{background:#fff;border-radius:8px;padding:20px;box-shadow:0 1px 3px rgba(0,0,0,.12);border-left:4px solid #0070d2;text-align:center}
.card.green{border-left-color:#2e844a}
.card.red{border-left-color:#c23934}
.card.amber{border-left-color:#dd7a01}
.card .value{font-size:2em;font-weight:700;color:#1a1a1a}
.card .label{font-size:.85em;color:#706e6b;margin-top:4px}
.card .delta{font-size:.8em;margin-top:6px;font-weight:600}
.delta-up{color:#2e844a}
.delta-down{color:#c23934}
.delta-same{color:#706e6b}

/* Badges */
.badge{display:inline-block;padding:2px 10px;border-radius:12px;font-size:.8em;font-weight:600;letter-spacing:.3px}
.badge-pass{background:#e6f4ea;color:#2e844a;border:1px solid #2e844a}
.badge-fail{background:#fde7e7;color:#c23934;border:1px solid #c23934}
.badge-fixed{background:#e6f4ea;color:#2e844a}
.badge-same{background:#f3f3f3;color:#706e6b}
.badge-improved{background:#e6f4ea;color:#2e844a}
.badge-regressed{background:#fde7e7;color:#c23934}

/* Expandable rows (Section 4 + Section 5.3) */
details{margin:8px 0;background:#fff;border-radius:6px;box-shadow:0 1px 2px rgba(0,0,0,.08);overflow:hidden}
details summary{padding:12px 16px;cursor:pointer;font-weight:600;color:#3e3e3c;border-bottom:1px solid #eee;user-select:none}
details summary:hover{background:#f0f4f8}
details[open] summary{color:#0070d2}
details .detail-content{padding:12px 16px}
details .detail-content table{font-size:.85em}

/* A/B comparison */
.ab-table td,.ab-table th{text-align:center}
.ab-table td:first-child,.ab-table th:first-child{text-align:left}
.arrow-up::before{content:"▲ ";color:#2e844a}
.arrow-down::before{content:"▼ ";color:#c23934}
.arrow-same::before{content:"◆ ";color:#706e6b}

/* Changes list (Section 0) */
.changes-list{background:#fff;border-radius:8px;padding:16px 24px;box-shadow:0 1px 3px rgba(0,0,0,.12);margin:12px 0}
.changes-list ol{margin:0;padding-left:20px}
.changes-list li{margin:8px 0;line-height:1.5}

/* Responsive table wrapper */
.table-wrap{overflow-x:auto}
.table-wrap table{min-width:700px}
```

Key styling rules:
- Salesforce blue: `#0070d2` for headings, table headers, blockquote borders
- System fonts: `system-ui, sans-serif`
- Max width: `1100px` centered with `background:#f5f6fa` on body
- Border color: `#d8dde6` for table cells and h2 bottom borders
- Alternating row backgrounds: `#f8f9fa` on even rows
- `<blockquote>` for current vs proposed instruction diffs
- Metric cards: `.cards` grid with `.card` items colored by threshold (green/amber/red)
- Badges: `.badge-pass`/`.badge-fail` pill-shaped labels for results
- Expandable rows: `<details>/<summary>` for deep triage and change details
- A/B tables: `.ab-table` with centered columns and arrow indicators
- Changes list: `.changes-list` styled `<ol>` for Section 0

### HTML Layout Patterns

**Metric Cards (top of report):**

```html
<div class="cards">
  <div class="card green|amber|red">
    <div class="value">80%</div>
    <div class="label">Topic Classification</div>
    <div class="delta delta-up|delta-down|delta-same">8/10 (was 9/10 = 90%) +Xpp</div>
  </div>
  <!-- repeat for Action, Response, Latency -->
</div>
```

Card color rules:
- `.green` — rate ≥ 80%
- `.amber` — rate 50-79% or regressed from previous run
- `.red` — rate < 50%
- No color class (default blue) — non-percentage metrics (latency)

Delta display rules:
- First run: no delta line
- Follow-up: show "was X/Y = Z%" and "+/-Npp"

**Subtitle bar:**

```html
<div class="subtitle">Run N | YYYY-MM-DD H:MM PM PDT | Test Set: ... | Run ID: ...</div>
```

## 10. Windows CLI Workarounds

### `"C:\Program" is not recognized` error

All `sf agent test` commands may fail on Windows due to spaces in `C:\Program Files\sf\`. Use node.exe directly:

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent test run --api-name <NAME> --wait 10 -o my-org --result-format json --output-dir ./test-results --json
```

### Exit code 1 on success

`sf agent test create`, `sf agent test run`, and `sf agent test results` may return exit code 1 even on success. Always parse the JSON output and check the `status` field rather than relying on the exit code.

```bash
# Example: check status from JSON output
result=$("C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent test run --api-name <NAME> --wait 10 -o my-org --json 2>&1)
echo "$result" | jq '.status'
```

### `sf data query` workaround

For SOQL queries used in evidence gathering during report generation:

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" data query -q "SELECT Id, Name FROM Lead LIMIT 5" -o my-org --json
```
