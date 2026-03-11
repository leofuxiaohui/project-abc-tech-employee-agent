# ABC-tech-employee-agent — Input from customer

## Always use salesforce CLI and Agentforce DX

## Agent Identity

| Property | Value |
|----------|-------|
| **Name** | `ABC_Tech_Employee_Agent` |
| **Type** | Employee Agent in AgentScript instead of Setup UI|
| **Business** | help internal employees search and update contacts, summarize lead status, search and update leads, draft emails for leads and so on |
| **Target Org** | `my-org` (`storm-d3a7a31f2f733b.my.salesforce.com`, API v66.0) |
| **Topics** | OOTB only — General CRM, Single Record Summary |
| **Actions** | OOTB only |

---

## OOTB Topics and Action Mapping

### Topic 1: General CRM

**Purpose**: Engages and interacts with the user about any request that could be CRM data related. This could be tasks such as identify and summarize records, answer queries, aggregate data, find and query objects, update records, or drafting and refining emails.

| OOTB Action | Purpose |
|-------------|---------|
| **Query Records with Aggregate** | Answers aggregation questions (such as count, sum, max, min, or average) about Salesforce CRM data based on the user input and specific conditions, such as field values. For example 'Find the number of open opportunities created in the last 5 days.'
| **Get Record Details** | Generates a text blob containing record details, including object fields and values and records from related lists.
| **Extract Fields And Values From User Input** | Extracts Salesforce CRM record fields and their corresponding field values from the user input. This action must run before updateRecord to convert user input to a Salesforce sObject. |
| **Query Records** | Finds and retrieves Salesforce CRM records based on user input and specific conditions, such as field values. This action automatically identifies the correct records and object type. e.g. 'Find all open opportunities created in the last 5 days sorted by created date.' |
| **Get Activities Timeline** | Retrieve a timeline of all CRM activities associated with one record, including past and future activities. |
| **Update Record** | Updates fields on a Salesforce CRM record. The action ExtractFieldsAndValuesFromUserInput must be called prior to this action to extract the record's fields and values. |
| **Identify Record by Name** | Searches for Salesforce CRM records by name and returns a list of matching Salesforce CRM record IDs. |
| **Draft or Revise Email** | Creates an email draft or revises the latest generated email based on user input. |
| **Answer Questions with Knowledge** | Answers questions about company policies and procedures, troubleshooting steps, or product information. For example: “What is your return policy?” “How do I fix an issue?” or “What features does a product have?” |


### Topic 2: Single Record Summary

**Purpose**: This topic is to help the user generate an out of the box summary for a SINGLE record. Use this topic when the user is requesting to summarize a single record without any additional instructions or specific filtering instructions.

| OOTB Action | Purpose |
|-------------|---------|
| **Query Records with Aggregate** | Answers aggregation questions (such as count, sum, max, min, or average) about Salesforce CRM data based on the user input and specific conditions, such as field values. For example 'Find the number of open opportunities created in the last 5 days.'
| **Query Records** | Finds and retrieves Salesforce CRM records based on user input and specific conditions, such as field values. This action automatically identifies the correct records and object type. e.g. 'Find all open opportunities created in the last 5 days sorted by created date.' |
| **Identify Record by Name** | Searches for Salesforce CRM records by name and returns a list of matching Salesforce CRM record IDs. |
| **Summarize Record** | Summarizes a single Salesforce CRM record. You must call summarizeRecord only if the user explicitly asks for a summary (e.g: 'Summary', 'Recap', 'Highlights'). This action should be called only when there isn't a more specific summarization action. |

---

## Smoke Test

After building or deploying the agent, run a quick smoke test to validate core functionality across both topics.

### Step 1: Ensure agent is published

```bash
sf agent validate authoring-bundle  
sf agent publish authoring-bundle 
sf agent activate --api-name ABC_Tech_Employee_Agent -o my-org
```

> **Note:** `sf agent validate` and `sf agent activate` return exit code 1 even on success — always check the JSON `status` field.

### Step 2: Start preview session

```bash
sf agent preview start --authoring-bundle ABC_Tech_Employee_Agent -o my-org --use-live-actions --json
```

Save the `sessionId` from the response for subsequent commands.

### Step 3: Send test utterances

Send two utterances covering both topics:

**Test 1 — General CRM**: "What is Ken Bell's phone number?"

```bash
sf agent preview send --authoring-bundle ABC_Tech_Employee_Agent -o my-org --session-id <SESSION_ID> --utterance "What is Ken Bell's phone number?" --json
```

- **Expected action chain**: `identify_record` → `get_record_details` → present phone number
- **Pass criteria**: Agent executes the lookup chain and returns a phone number (or reports not found) without asking unnecessary clarifying questions.

**Test 2 — Single Record Summary**: "Summarize the lead for Ty Krier"

```bash
sf agent preview send --authoring-bundle ABC_Tech_Employee_Agent -o my-org --session-id <SESSION_ID> --utterance "Summarize the lead for Ty Krier" --json
```

- **Expected action chain**: `identify_record` → `summarize_record` → present full summary
- **Pass criteria**: Agent identifies the lead and returns a complete summary without asking what type of summary or what details to include.

### Step 4: End session and record results

```bash
sf agent preview end --authoring-bundle ABC_Tech_Employee_Agent -o my-org --session-id <SESSION_ID> --json
```

### Output format

Save results to `smoke-test/test-YYYYMMDD-HHMM.md` (all timestamps in **Pacific Time PDT/PST**) using this structure:

```markdown
# ABC_Tech_Employee_Agent — Smoke Test

**Date**: YYYY-MM-DD HH:MM PDT
**Org**: my-org (storm-d3a7a31f2f733b.my.salesforce.com)
**Agent**: ABC_Tech_Employee_Agent
**Session ID**: <session-id>
**Agent Version**: <version description>
**Agent Status**: Active
**Purpose**: <what changed or why this smoke test is being run>

---

## Validate / Publish / Activate

| Step | Status |
|------|--------|
| Validate | SUCCESS / FAIL |
| Publish | SUCCESS / FAIL |
| Activate | SUCCESS / FAIL |

---

## Smoke Test Results

### Test 1: "What is Ken Bell's phone number?"

| Field | Value |
|-------|-------|
| **Expected Behavior** | Execute identify_record → get_record_details → present phone number |
| **Agent Response** | <actual agent response> |
| **Result** | **PASS** / **PARTIAL** / **FAIL** — <explanation> |

### Test 2: "Summarize the lead for Ty Krier"

| Field | Value |
|-------|-------|
| **Expected Behavior** | Execute identify_record → summarize_record → present full summary |
| **Agent Response** | <actual agent response> |
| **Result** | **PASS** / **PARTIAL** / **FAIL** — <explanation> |

---

## Summary

<overall result and observations>
```
 