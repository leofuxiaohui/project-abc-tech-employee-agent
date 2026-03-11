# Session-to-CSV Pipeline — Observing Real Agent Sessions

## 1. Overview

Query the last 7 days of real agent sessions from Salesforce Data Cloud's Session Trace Data Model (STDM), extract per-turn data, and write a CSV file capturing what *actually happened* in production.

- **Output:** `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` (Pacific Time in filename)
- **Uses existing** `AgentforceOptimizeService` Apex class — no new Apex needed
- **Sessions ordered** most-recent-first (descending by `start_time`)
- **Each turn** in a multi-turn session = separate CSV row
- This captures *actual* behavior (not expected/golden values), so real conversations become ground truth for future regression testing

## 2. Prerequisites

| Requirement | How to Verify |
|-------------|---------------|
| Org authenticated | `sf org display -o my-org --json` |
| `AgentforceOptimizeService` deployed | `sf data query --query "SELECT Id, Name FROM ApexClass WHERE Name = 'AgentforceOptimizeService'" -o my-org --json` |
| Data Cloud enabled | Org has Data Cloud provisioned (required for `ConnectApi.CdpQuery`) |
| STDM activated | Verified in Step 0 below |
| `batch-test/` directory exists | `ls batch-test/` (create with `mkdir -p batch-test/` if missing) |

## 3. Output CSV Schema

6 columns extracted from `ConversationData` JSON:

| Column | Source in ConversationData | Description |
|--------|---------------------------|-------------|
| `sessionId` | `session_id` (top-level) | STDM session ID |
| `timestamp` | `turn.start_time` | UTC timestamp when the turn began |
| `utterance` | First `message_type == "Input"` message `.text` in the turn | User's input message |
| `actualTopic` | `turn.topic` | Topic the agent routed to |
| `actualActions` | `steps` filtered to `step_type == "ACTION_STEP"`, comma-joined `.name` | ACTION_STEP names in execution order |
| `actualAgentResponse` | Last `message_type == "Output"` message `.text` in the turn | Agent's response |

**Header line:**
```csv
"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"
```

## 4. Step 0 — Discover Data Space & Verify STDM

### 4a. Discover the Data Space API name

```bash
sf api request rest "/services/data/v66.0/ssot/data-spaces" -o my-org
```

> Note: `sf api request rest` is a beta command — do **not** add `--json` (that flag is unsupported and causes an error).

Response shape:
```json
{
  "dataSpaces": [
    { "id": "...", "label": "default", "name": "default", "status": "Active" }
  ],
  "totalSize": 1
}
```

**Decision logic:**
- If the command fails (404 or permission error), fall back to `'default'` and note it as an assumption.
- Filter to only `status: "Active"` entries.
- If exactly one active Data Space → use it automatically: "Using Data Space: `<name>`".
- If multiple active Data Spaces → show the list and ask the user which to use.

Store the selected `name` value as `DATA_SPACE` for all subsequent steps.

### 4b. Verify STDM DMOs exist

Run anonymous Apex to probe the STDM table:

```bash
sf apex run -o my-org -f /dev/stdin << 'APEX'
ConnectApi.CdpQueryInput qi = new ConnectApi.CdpQueryInput();
qi.sql = 'SELECT ssot__Id__c FROM "ssot__AiAgentSession__dlm" LIMIT 1';
try {
    ConnectApi.CdpQueryOutputV2 out = ConnectApi.CdpQuery.queryAnsiSqlV2(qi, 'DATA_SPACE');
    System.debug('STDM_CHECK:OK rows=' + (out.data != null ? out.data.size() : 0));
} catch (Exception e) {
    System.debug('STDM_CHECK:FAIL ' + e.getMessage());
}
APEX
```

Replace `DATA_SPACE` with the actual value from Step 4a.

**If `STDM_CHECK:FAIL`:** STDM is not activated. Inform the user:
> STDM is not available in this org. Enable it in Setup → Data Cloud → Data Streams ("Agentforce Activity") or Setup → Einstein → Agentforce → Settings. Wait ~15 minutes after enabling.

**If `STDM_CHECK:OK`:** Proceed to Step 1.

## 5. Step 1 — Find Sessions (Last 7 Days)

Write and execute anonymous Apex calling `AgentforceOptimizeService.findSessions()`:

```bash
sf apex run -o my-org -f /dev/stdin << 'APEX'
Datetime endDt = Datetime.now();
Datetime startDt = endDt.addDays(-7);
String startIso = startDt.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
String endIso = endDt.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');

String result = AgentforceOptimizeService.findSessions(
    'DATA_SPACE',
    startIso,
    endIso,
    50,
    'ABC_Tech_Employee_Agent'
);
System.debug('STDM_RESULT:' + result);
APEX
```

Replace `DATA_SPACE` with the actual value from Step 0.

### Parsing the debug log

Search for `DEBUG|STDM_RESULT:` (not just `STDM_RESULT:` — the first occurrence is in the source echo) and extract the JSON that follows on that line.

The result is a JSON array of `SessionSummary` objects:
```json
[
  {
    "session_id": "abc123",
    "start_time": "2026-03-08T10:30:00.000Z",
    "end_time": "2026-03-08T10:35:00.000Z",
    "channel": "API",
    "duration_ms": 300000,
    "end_type": "USER_ENDED"
  }
]
```

Extract the `session_id` values into a list for Step 2.

**If zero sessions returned:** No sessions exist for this agent in the last 7 days. Inform the user and stop.

## 6. Step 2 — Get Conversation Details

Call `getMultipleConversationDetails()` in batches of ≤10 session IDs (to avoid Apex CPU limits):

```bash
sf apex run -o my-org -f /dev/stdin << 'APEX'
String result = AgentforceOptimizeService.getMultipleConversationDetails(
    'DATA_SPACE',
    new List<String>{
        'SESSION_ID_1',
        'SESSION_ID_2',
        'SESSION_ID_3'
    }
);
System.debug('STDM_RESULT:' + result);
APEX
```

- Replace `DATA_SPACE` with the actual value from Step 0.
- Replace `SESSION_ID_*` with actual session IDs from Step 1.
- If >10 sessions, run multiple Apex executions with batches of 10, then merge the resulting JSON arrays.

Parse using the same `DEBUG|STDM_RESULT:` pattern. Each element is a `ConversationData` object:

```json
{
  "session_id": "abc123",
  "start_time": "...", "end_time": "...",
  "turn_count": 2,
  "action_error_count": 0,
  "turns": [
    {
      "interaction_id": "...",
      "topic": "general_crm",
      "messages": [
        { "message_type": "Input",  "text": "What is Ken Bell's phone number?" },
        { "message_type": "Output", "text": "Ken Bell's phone number is (425) 555-0001." }
      ],
      "steps": [
        { "step_type": "TOPIC_STEP",  "name": "general_crm" },
        { "step_type": "ACTION_STEP", "name": "identify_record", "error": null },
        { "step_type": "ACTION_STEP", "name": "get_record_details", "error": null }
      ]
    }
  ]
}
```

## 7. Step 3 — Extract CSV Rows

Transform each `ConversationData` → rows using this logic:

```
For each ConversationData (ordered by start_time descending — most recent session first):
  For each turn (ordered chronologically within the session):

    utterance = first message where message_type == "Input" → .text
    IF no Input message exists → SKIP this turn (no user utterance)

    actualTopic = turn.topic
    IF null → empty string ""

    timestamp = turn.start_time
    IF null → empty string ""

    actualActions = steps filtered to step_type == "ACTION_STEP"
                    → comma-join their .name values in order
    IF no ACTION_STEPs → empty string ""

    actualAgentResponse = last message where message_type == "Output" → .text
    IF no Output message → empty string ""

    Emit CSV row: sessionId, timestamp, utterance, actualTopic, actualActions, actualAgentResponse
```

### Edge cases

| Scenario | Handling |
|----------|----------|
| Turn has no Input message | Skip the turn entirely (no CSV row) |
| Turn has multiple Output messages | Use the **last** Output message |
| Turn has no Output message | `actualAgentResponse` = empty string |
| Turn has no ACTION_STEPs | `actualActions` = empty string |
| `turn.topic` is null | `actualTopic` = empty string |
| Newlines in message text | Replace with single space (CSV-safe) |
| Double quotes in message text | Escape as `""` (standard CSV quoting) |

### Action name format

Action names from STDM `steps[].name` are returned as they appear in the trace (e.g., `identify_record`, `get_record_details`). These do **not** have the `invoke_` prefix — that prefix only appears in Testing Center results. Write the names as-is from the STDM data.

## 8. Step 4 — Write the CSV File

- **Filename:** `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` using Pacific Time (PDT/PST) with timezone-aware formatting
- **Header:** `"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"`
- **All text fields** double-quoted, internal quotes escaped as `""`
- **Row order:** sessions descending by `start_time` (most recent first), turns chronological within each session

Example write:
```javascript
// Pseudocode for CSV generation
const header = '"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"';
const rows = extractedRows.map(r =>
  `"${esc(r.sessionId)}","${esc(r.timestamp)}","${esc(r.utterance)}","${esc(r.actualTopic)}","${esc(r.actualActions)}","${esc(r.actualAgentResponse)}"`
);
const csv = [header, ...rows].join('\n') + '\n';
// esc(s) = s.replace(/"/g, '""').replace(/\n/g, ' ')
```

## 9. Windows CLI Workarounds

### `"C:\Program" is not recognized` error

All `sf` commands may fail on Windows due to spaces in `C:\Program Files\sf\`. Use node.exe directly:

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" apex run -o my-org -f /dev/stdin << 'APEX'
...
APEX
```

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" api request rest "/services/data/v66.0/ssot/data-spaces" -o my-org
```

```bash
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" data query --query "SELECT Id, Name FROM ApexClass WHERE Name = 'AgentforceOptimizeService'" -o my-org --json
```

### Temp file alternative for heredocs

If heredoc (`<< 'APEX'`) doesn't work in your shell, write Apex to a temp file first:

```bash
# Write Apex to a temp file
cat > /tmp/stdm_query.apex << 'APEX'
... apex code ...
APEX

# Execute it
"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" apex run -o my-org -f /tmp/stdm_query.apex --json
```

### Exit code 1 on success

`sf apex run`, `sf api request rest`, and `sf data query` may return exit code 1 even on success. Always parse the output/JSON and check the actual content rather than relying on exit codes.

## 10. Quick Reference Checklist

1. **Discover Data Space** — `sf api request rest "/services/data/v66.0/ssot/data-spaces" -o my-org` → store `DATA_SPACE`
2. **Verify STDM** — anonymous Apex probe on `ssot__AiAgentSession__dlm` with `LIMIT 1`
3. **Find sessions** — `AgentforceOptimizeService.findSessions(DATA_SPACE, startIso, endIso, 50, 'ABC_Tech_Employee_Agent')` → extract `session_id` list
4. **Get conversation details** — `AgentforceOptimizeService.getMultipleConversationDetails(DATA_SPACE, sessionIds)` in batches of ≤10
5. **Extract CSV rows** — for each turn: first Input → utterance, topic, ACTION_STEPs → actions, last Output → response
6. **Write CSV** — `batch-test/real-test-cases-YYYYMMDD-HHMM.csv` (Pacific Time), all fields double-quoted
7. **Verify** — confirm CSV has header + data rows, spot-check a few rows against raw JSON

## 11. Example Output

A realistic 2-session, 3-turn CSV:

```csv
"sessionId","timestamp","utterance","actualTopic","actualActions","actualAgentResponse"
"sess_abc123","2026-03-10 10:30:15.123 UTC","What is Ken Bell's phone number?","general_crm","identify_record,get_record_details","Ken Bell's phone number is (425) 555-0001."
"sess_abc123","2026-03-10 10:31:02.456 UTC","Update his phone to 425-555-9999","general_crm","identify_record,extract_fields_and_values","I found Ken Bell's record. The current phone number is (425) 555-0001. Would you like me to update it to 425-555-9999?"
"sess_def456","2026-03-10 09:15:33.789 UTC","Summarize the lead for Ty Krier","single_record_summary","identify_record,summarize_record","Here is a summary of Ty Krier's lead record: Ty Krier is a lead from Acme Corp, created on 2026-02-15. Status: Open - Not Contacted. Industry: Technology."
```

Note: `sess_abc123` has 2 turns (2 rows with the same `sessionId`), while `sess_def456` has 1 turn. Sessions are ordered most-recent-first; turns within a session are chronological.
