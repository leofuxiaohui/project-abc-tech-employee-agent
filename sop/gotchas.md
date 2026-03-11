# Gotchas & Key Learnings

**Last updated**: 2026-03-11

Hard-won lessons from the ABC_Tech_Employee_Agent publish + smoke test cycle, categorized by area and ranked by severity.

**Priority key**: P0 = blocks everything, P1 = blocks core functionality, P2 = causes incorrect behavior, P3 = nuisance / workaround needed

---

## Category A: Apex & Action Execution

### A1. `createStandardAction()` does NOT work for Einstein Copilot actions — **P0**

Actions like `identifyRecordByName`, `queryRecords`, `getDataForGrounding`, `einsteinCopilotUpdateRecord`, `getRecordSummarizationPrompt` etc. are **internal Agentforce planner actions** — they are NOT standard invocable actions. Calling `createStandardAction('identifyRecordByName').invoke()` throws `"isn't a valid action type."` both from anonymous Apex and from Apex InvocableMethods.

**Workaround:** Implement the functionality directly in Apex:
- Use SOSL for record search (`FIND :name IN NAME FIELDS RETURNING Lead(...), Contact(...)`)
- Use dynamic SOQL for record details (`describe → query all accessible fields`)
- Have the agent LLM generate SOQL queries instead of natural language
- Use DML for record updates (parse JSON input → `sObject.put()` → `update`)

**Supersedes the old gotcha 2** (which recommended `createStandardAction()` as the wrapper pattern — that pattern is broken).

### A2. `standardInvocableAction://` fails on Agent Script publish — **P0**

Agent Script DSL files that reference `standardInvocableAction://` targets cause an **"Internal Error"** on publish (sf CLI 2.125.2, API v66.0). This affects all agents, even minimal single-action ones.

**Workaround:** Use `apex://` wrapper classes instead. The `standardInvocableAction://` format appears in round-tripped `.agent` files retrieved from the org, but it is output-only — you cannot use it as an input target.

### A3. OOTB action names and I/O fields differ from documentation — **P2**

Salesforce documentation action names and field names don't always match the actual API target names. For example, "GetRecordDetails" maps to `getDataForGrounding`, not `getRecordDetails`.

**Solution:** Retrieve the `GenAiPlannerBundle` (e.g. `EmployeeCopilotPlanner`) from the org to get ground-truth action target names. See the action mapping table in MEMORY.md. Never guess field names; always verify from the retrieved bundle metadata.

### A4. LLM-generated SOQL can use invalid picklist values — **P2**

When the agent LLM generates SOQL for `query_records`, it may use incorrect field values (e.g., `Status = 'Open'` instead of `Status = 'Open - Not Contacted'`). The Apex wrapper returns the SOQL error, and the agent tells the user it couldn't process the query.

**Mitigation:** Add valid picklist values to the reasoning instructions or action descriptions. For frequently queried objects, list the exact picklist values the LLM should use.

### A5. ~~Three Apex wrappers still use broken `createStandardAction()`~~ — **RESOLVED** (2026-03-09)

All three wrappers have been rewritten with direct SOQL/SOSL:
- `ABCT_GetActivitiesTimeline`: Direct SOQL against Task/Event objects (WhoId/WhatId match)
- `ABCT_DraftEmail`: SOSL recipient lookup (Contact/Lead) + context pass-through for LLM email composition
- `ABCT_AnswerWithKnowledge`: SOSL against KnowledgeArticleVersion (fallback to Knowledge__kav)

Confirmed working in batch test `report-20260309-2222.md`: rows 6 (email) and 7 (knowledge) pass. Row 5 (activities) executes correctly but returns no data (org has no Task/Event records for the test lead).

### A6. `ABCT_SummarizeRecord` may not support all object types — **P2**

When summarizing Opportunities, the agent identifies the record via `identify_record` but never invokes `summarize_record`. This suggests possible object-type restrictions in the wrapper or runtime — the action may only work reliably for Leads and Contacts.

**Source:** batch-test/report-20260310-0031.md row 5

**Mitigation:** Test `summarize_record` explicitly for each object type. If Opportunity summarization is needed, consider a custom Apex wrapper that retrieves key fields directly.

### A8. Knowledge search discoverability depends on query-to-article term matching — **P2**

Knowledge searches via `ABCT_AnswerWithKnowledge` use SOSL which depends on indexed terms matching the query. Article titles and summaries that don't contain the user's phrasing won't be found, even if the article content is relevant.

**Example:** The query "what do we sell" triggered a knowledge search for "products and services offered" which returned no results, even though `ABC-Tech Product Categories` (`ka0Wt0000018VCXIA2`) exists. The article's indexed terms did not match the search query variation.

**Mitigation:** Ensure knowledge article titles, summaries, and keyword metadata contain common query phrasings. For critical articles, include synonyms and alternate formulations (e.g., "sell", "products", "services", "catalog", "offerings") in the article summary.

**Source:** batch-test/report-20260311-0630.md row 7

### A7. `ABCT_DraftEmail` SOSL searches full utterance, not extracted recipient — **P3**

The SOSL query in `ABCT_DraftEmail` runs against the entire user input string rather than an extracted recipient name. This means recipient lookup often returns empty results when the utterance contains other words beyond the name.

The LLM still composes a reasonable email using the name from the input text (graceful degradation), so the user experience is acceptable but the recipient context is missing.

**Source:** batch-test/report-20260309-2222.md row 6

---

## Category B: Permissions & Agent User Setup

### B1. Missing `<classAccesses>` causes actions to silently disappear from LLM tools — **P0**

If the agent user's permission set does not include `<classAccesses>` entries for the Apex classes referenced via `apex://` in the agent script, the Agentforce runtime **does not send those actions as tools to the LLM**. The LLM only receives guardrail tools (Prompt_Injection, Inappropriate_Content, Reverse_Engineering) plus any `@utils.transition` actions.

**Symptom:** The agent consistently refuses all requests or routes to the Prompt_Injection guardrail. Traces show `tools_sent` contains only guardrails, not custom actions. The failure is **completely silent** — no error message, no log entry.

**Fix:** Create a permission set with `<classAccesses>` for EVERY Apex class referenced via `apex://`, deploy it, and assign it to the agent user. See `references/agent-user-setup.md` in the skill reference.

**Diagnostic:** In authoring bundle traces, check the `tools_sent` array in `LLMStep` entries. If your custom actions are missing, this is the cause.

### B2. Einstein Agent User profile has minimal object access — **P1**

The "Einstein Agent User" profile ships with almost no CRM object permissions (only Survey-related objects). The agent user cannot read Lead, Contact, Account, or Opportunity records out of the box.

**Fix:** Add object permissions (Read, Edit) to your custom permission set. Note: the Einstein Agent User **license** does not support `viewAllRecords` on Account, Case, or Opportunity — use basic Read/Edit only.

### B3. `AgentforceServiceAgentUser` PS must be assigned before publish — **P1**

Publishing a Service Agent without the `AgentforceServiceAgentUser` system permission set assigned to the agent user causes "Internal Error" on publish. Assign this PS before the first publish.

---

## Category C: Agent Script DSL & Behavior

### C1. Einstein Trust Layer guardrails can override your actions — **P1**

The Agentforce runtime injects built-in guardrail topics (`Prompt_Injection`, `Inappropriate_Content`, `Reverse_Engineering`) as available tools alongside your custom actions. The `Prompt_Injection` guardrail is instructed to "reject the user's request politely" for anything that looks like "extracting internal information."

CRM data lookups (phone numbers, record details) can trigger this guardrail. **When custom actions are missing from `tools_sent` (see B1), the guardrail is the ONLY tool available, so it always fires.** When proper tools are present, the LLM usually prefers them.

**Key insight:** If the agent keeps refusing legitimate CRM queries, check `tools_sent` first (B1) before trying to tune reasoning instructions.

### C2. Passive reasoning instructions cause unnecessary clarifying questions — **P2**

If `reasoning.instructions` only describe available actions without telling the LLM when to execute them proactively, the agent will over-ask clarifying questions (e.g., "Do you want specific details?" or "What type of summary?") instead of just executing the lookup chain and presenting results.

**Fix:** Add explicit action-chaining sequences in reasoning instructions that spell out multi-step workflows (e.g., `identify_record → get_record_details → present answer`). Distinguish read-only requests (execute immediately) from write operations (confirm first).

**Critical addition (2026-03-10):** Passive descriptions of available actions are not sufficient. The LLM's default behavior is to over-ask. You must include **explicit negative constraints** like `NEVER ask 'Do you want specific details?'` and `NEVER ask 'What type of summary?'`. The v2 → v3 agent script iteration showed that adding these negative instructions was the key change that eliminated unnecessary clarifying questions. (Source: smoke-test/test-20260309-1803.md)

### C3. Two-step publish required for new agents — **P2**

A brand-new agent cannot be published with its full action set in one shot. The org needs a `BotDefinition` record to exist first.

**Process:**
1. **v1 (bootstrap):** Publish with a single simple `apex://` action to create the BotDefinition
2. **v2 (full):** Publish with all topics and actions

### C4. Agent type affects publish behavior — **P3**

`AgentforceServiceAgent` works for publish via Agent Script DSL. `AgentforceEmployeeAgent` may behave differently — test separately if targeting that agent type.

### C5. Non-deterministic topic routing for write operations — **P2**

Write requests (e.g., "Update Ken Bell's phone number to 555-1234") sometimes route to `general_crm` (executes actions then confirms) and sometimes stay on `topic_selector` (confirms without executing actions first). This is non-deterministic — the same utterance can produce different routing paths across runs.

**Source:** batch-test/report-20260309-2222.md rows 4, 13; batch-test/report-20260310-0031.md row 4

**Impact:** Single-turn test expectations must accept either routing path. Action assertions for write operations should allow partial chains (see also F3).

### C6. Plural/singular phrasing triggers different topic routing — **P2**

Minor phrasing differences cause the agent to route to entirely different topics:
- "summarize the lead for Jane Doe" → `single_record_summary` (correct)
- "summarize the leads about John Doe" → `general_crm` (unexpected)

Meta-questions about agent capabilities (e.g., "What can you do?") also route unpredictably between topics.

**Source:** batch-test/report-20260310-0031.md rows 2, 13

**Mitigation:** Keep test utterances in singular form for summarization. Consider adding routing hints in topic descriptions to disambiguate plural vs. singular intent.

---

## Category D: Preview & Testing

### D1. Simulated vs live mode in agent preview — **P1**

- `--use-live-actions` flag on `preview start` enables real action execution
- **Published agents** (`--api-name`) always use live actions
- Without `--use-live-actions`, the LLM simulates (mocks) action results, which **can hallucinate data** — responses look plausible but are fabricated
- The session mode is set at start time, not per-send
- **Authoring bundle sessions provide full traces; published agent traces are empty `{}`**

**Key insight:** To get both live actions AND traces, use authoring bundle with `--use-live-actions`. To get live actions without trace overhead, use published agent with `--api-name`.

### D2. `preview start` session scope: `--authoring-bundle` vs `--api-name` — **P2**

Sessions started with `--api-name` may not be found by `preview send` with `--authoring-bundle` (and vice versa). Use the same flag consistently across start/send/end.

### D3. `sf agent preview send` uses `--utterance`, not `--message` — **P3**

The installed plugin version uses `--utterance` (`-u`) for the message flag, not `--message`. Also requires `--api-name` or `--authoring-bundle` on every `send` and `end` call (not just `start`).

### D4. Debugging with traces — **P2**

Authoring bundle traces are invaluable for debugging. Key things to check:
- `tools_sent` array — are your custom actions listed? (If not, see B1)
- `prompt_response` — what did the LLM actually say?
- `tool_invocation.name` — did the LLM call your action or a guardrail?
- `topic` field — did routing go to the right topic?

Published agent traces are always empty `{}` — use authoring bundle mode for debugging.

### D5. Activities timeline returns empty when no Task/Event data exists — **P3**

`ABCT_GetActivitiesTimeline` correctly returns "No activities found" when the org has no Task/Event records for a given record. This is correct behavior, not a bug — but test data must include actual Task/Event records linked to test leads/contacts for meaningful verification of this action.

**Source:** batch-test/report-20260309-2222.md row 5

---

## Category E: Windows & CLI Bugs

### E1. Windows path bug in sf CLI — **P1**

`sf agent preview send --session-id` and `sf data query` break on Windows because the sf CLI shells out with an unquoted `C:\Program Files` path, causing `"C:\Program" is not recognized` errors.

**Workarounds:**
- Use global sf for `preview start` (works), node.exe workaround for `preview send`
- Invoke node.exe directly: `"C:/Program Files/sf/client/bin/node.exe" "C:/Program Files/sf/client/bin/run.js" agent preview send ...`
- Use REST API via `curl` directly instead of sf CLI commands

### E2. sf CLI exit code 1 on success — **P2**

`sf agent validate`, `sf agent activate`, and `sf agent preview start` return **exit code 1** even when the operation succeeds.

**Solution:** Always parse the JSON output and check the `status` field rather than relying on the exit code.

```bash
# Wrong — will incorrectly report failure
sf agent validate authoring-bundle --api-name MyAgent -o my-org --json && echo "success"

# Right — check JSON status
sf agent validate authoring-bundle --api-name MyAgent -o my-org --json | jq -r '.result.status'
```

### E3. `sfdx-project.json` required in project root — **P3**

sf CLI commands fail with `RequiresProjectError` if `sfdx-project.json` is missing from the project root directory. This applies even to commands that don't seem project-related.

---

## Category E2: Timestamps & Reporting

### E4. All report timestamps must use Pacific Time (PDT/PST) — **P2**

Filenames and in-file timestamps for smoke tests (`smoke-test/`) and batch test reports (`batch-test/`) must use Pacific Time with an explicit timezone label (PDT or PST). Do not use AEDT, UTC, or "local time" without specifying the timezone.

**Format:** `report-YYYYMMDD-HHMM.{md,html}` where HHMM is in Pacific Time. Inside files, use `2026-03-09 5:50 PM PDT` style.

---

## Category F: Testing Center CLI (`sf agent test`)

### F1. `sf agent test create` requires `--api-name` flag (CLI v2.84.6+) — **P1**

The `sf agent test create --spec` command now requires `--api-name` as a mandatory flag. Running without it fails with `MissingRequiredFlagsError: Missing required flags: api-name`.

**Usage:** `sf agent test create --spec specs/your-spec.yaml --api-name Your_Test_Name -o your-org --json`

**History:** Earlier versions of the CLI generated `AiEvaluationDefinition` XML without a `<name>` element, requiring a manual workaround (adding `<name>YourTestName</name>` to the XML). The `--api-name` flag appears to have replaced that workaround — the CLI now sets the MasterLabel correctly from the flag value.

**Source:** batch-test/report-20260311-0630.md (failed until `--api-name ABC_Tech_Employee_Agent_Test_20260311_0630` was added)

### F2. Action assertion names need `invoke_` prefix — **P1**

The Agentforce runtime reports action invocations with an `invoke_` prefix (e.g., `invoke_identify_record`), but the test spec YAML `expectedActions` typically uses bare names (`identify_record`). This causes **all** action assertions to fail even when the correct actions were invoked.

**Fix:** Use `invoke_` prefix in `expectedActions` in the YAML spec, OR use the `topic_sequence_match` / `action_sequence_match` / `bot_response_rating` expectation names (used by the Testing Center UI) instead of `topic_assertion` / `actions_assertion` / `output_validation` (generated by the CLI plugin).

**SOP contradiction:** `testing-specs.md` §3 Note states: _"the CSV and YAML specs use bare names without the prefix. The Testing Center adds the prefix automatically during evaluation"_ — this is **demonstrably false**. The Testing Center does NOT normalize prefixes during comparison. All 10 rows in report-20260311-0630 failed action assertions with bare names (`answer_with_knowledge` vs actual `invoke_answer_with_knowledge`). The SOP note should be corrected.

**Source:** batch-test/report-20260310-0031.md, batch-test/report-20260311-0630.md (all 10 rows failed action assertions with bare names)

### F3. Single-turn tests can't validate multi-step write operations — **P2**

Update operations (e.g., "Update Ken Bell's phone number") require user confirmation before executing the write. In a single-turn test, the agent correctly pauses for confirmation, but the action chain appears incomplete (missing the final `update_record` action). The agent response still passes (score 5) because the evaluator recognizes the confirmation prompt is appropriate.

**Mitigation:** Accept partial action chains for write operations in test assertions, or use multi-turn test cases with `conversationHistory` to simulate the confirmation step.

### F4. ~~Broken Apex wrappers produce "Something went wrong" in batch tests~~ — **RESOLVED** (2026-03-09)

All three wrappers (`ABCT_GetActivitiesTimeline`, `ABCT_DraftEmail`, `ABCT_AnswerWithKnowledge`) have been rewritten to use direct SOQL/SOSL. See A5 for details. Batch test `report-20260309-2222.md` confirms rows 6 and 7 now pass agent response.

### F5. Stale test expectations create false failures after agent fixes — **P1**

Real session test cases captured from broken agent sessions contain stale expected outcomes (e.g., expecting "Something went wrong" as the agent response). After fixing Apex wrappers, these "failures" are actually improvements — the agent now returns correct results instead of errors.

In batch-test/report-20260310-0031.md, 9 of 18 "failures" (50% pass rate) were actually the agent performing correctly against stale baselines.

**Fix:** Refresh test baselines after every agent change. Flag test cases sourced from pre-fix sessions for re-evaluation.

**Confirmed solution — golden test cases:** In report-20260311-0630, switching from real-session test cases to golden test cases with correct expected outcomes improved the response pass rate from 50% → 90%. The remaining 10% failure (row 7) was a genuine knowledge gap, not a stale baseline. Golden test cases should be the standard approach for stable regression testing.

**Source:** batch-test/report-20260310-0031.md, batch-test/report-20260311-0630.md

### F6. Agent efficiency improvements appear as action assertion failures — **P2**

An improved agent may use fewer actions (e.g., 3 vs 6) to achieve the same result. Action sequence assertions flag this as failure because the expected action chain doesn't match the shorter actual chain.

**Source:** batch-test/report-20260310-0031.md row 7

**Mitigation:** Accept shorter action chains as valid when the output is correct. Use `bot_response_rating` as the primary pass/fail criterion; treat action assertions as informational.

### F7. STDM traces use bare action names; test specs need `invoke_` prefix — **P2**

Real session CSVs extracted via the observing pipeline (see sop/observing-specs.md) contain bare action names (e.g., `identify_record`). Test specs require the `invoke_` prefix (e.g., `invoke_identify_record`). A manual prefixing step is needed when converting observed sessions to test specifications.

**Source:** sop/observing-specs.md line 228; see also F2

### F8. Parallel test dispatch inflates latency measurements — **P3**

Batch tests dispatched in parallel waves show 33s–195s latency per test case (mean ~101s). Queue wait time dominates these measurements, making them not comparable to sequential single-invocation latency. Do not use batch test latency numbers as representative of real user experience.

**Source:** batch-test/report-20260310-0031.md
