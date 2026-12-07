# Usage guide: Manufacturing QA Agent

For integrators and operators. Each task starts from a project with the extension installed and ends in a result you can check. Placeholders: `<gateway-url>`, `<project-slug>`, `<assessment-id>`, and the environment variable `K9O_OPERATOR_TOKEN` (an operator token). Routes, fields and errors are in the [API reference](api-reference.md).

Operators reach this extension only through the extension forwarder, signed in with a Console or CLI session. A personal access token is refused.

## Contents

1. [Send the first defect report and read the proposal](#1-send-the-first-defect-report-and-read-the-proposal)
2. [Approve the proposal and read the disposition](#2-approve-the-proposal-and-read-the-disposition)
3. [Check a lot against control limits](#3-check-a-lot-against-control-limits)
4. [Change what the agent is told](#4-change-what-the-agent-is-told)
5. [Erase a defect's dispositions](#5-erase-a-defects-dispositions)

A concept first: every result of this agent is a proposal. A proposal is a change waiting for an admin to approve it in the platform approval queue. Until then it is not stored, and the read routes do not return it.

## 1. Send the first defect report and read the proposal

**Goal**: Send one defect report and see the proposed disposition that waits for approval.

**Before you start**

- The extension is installed in the project.
- You hold an operator token with the `PROJECT_EDITOR` role or higher, in `K9O_OPERATOR_TOKEN`.
- An admin of the project can approve the proposal in the platform approval queue (task 2).
- You have the report: product line, inspection point, lot, shift, inspector, sample size, defective count, a description and observations.

**Steps**

1. Create the collections. The agent uses one collection, `qa_dispositions`. An operator creates it in the Console (Data > Collections) before first use. Until it exists, every route answers 409 `COLLECTION_MISSING` and names the collection.
2. Call [`POST /units/assess`](api-reference.md#post-unitsassess) with the report: a bore diameter over its limit on 4 of 50 housings in lot `L-2041`. The required fields are `defect_id`, `source`, `product_line_id`, `product_line_name`, `inspection_point_id`, `description`, `observations`, `sample_size`, `defective_count`, `lot_number`, `shift_code`, `inspector_id` and `reported_at`. The call is shown in `snippets/illustrative/assess-defect.sh` (curl twin: `snippets/illustrative/assess-defect.sh`).
3. Read the answer: status 200 with `assessment_id`, `defect_id`, `status`, `defect_class`, `severity`, `suggested_disposition`, `estimated_cost_impact`, `confidence` and `root_cause_hypotheses`. The fields are in the [reference](api-reference.md#post-unitsassess).
4. Keep the `assessment_id`.

**Check**: `status` is `queued`. A proposal for the `qa_dispositions` collection is waiting in Approvals. Reading the record now answers 404, which is expected.

**When it goes wrong**

- 400 `K9O_VALIDATION_ERROR`: the text names the field, for example `defective_count must be a non-negative integer no larger than sample_size`. Fix that field.
- 422 `MANUFACTURING_QA_AGENT_MODEL_OUTPUT_INVALID`: the model's answer broke a rule, for example `critical` severity with `rework`. Nothing was proposed. Send the report again.
- 502 `MANUFACTURING_QA_AGENT_HISTORY_FAILED`, `..._INFERENCE_FAILED` or `..._WRITE_FAILED`: send again.

**Next**: approve the proposal (task 2).

## 2. Approve the proposal and read the disposition

**Goal**: Turn the proposal into a stored record and read it back.

**Before you start**: a proposal from task 1, and an admin of the project who approves it in the platform approval queue.

**Steps**

1. An admin opens Approvals in the Console and approves the proposal for `qa_dispositions`.
2. Read the record with [`GET /units/:assessment_id`](api-reference.md#get-unitsassessment_id), using your `<assessment-id>` (snippet: `snippets/illustrative/read-dispositions.sh`, curl twin: `snippets/illustrative/read-dispositions.sh`). Before approval it answers 404 `MANUFACTURING_QA_AGENT_NOT_FOUND`. After approval it answers 200 with the record: the ids, `defect_class`, `severity`, `root_cause_hypotheses`, `suggested_disposition`, `estimated_cost_impact`, `confidence`, `model`, `qa_at`, `sample_size` and `defective_count`.

   `snippets/illustrative/read-dispositions.sh`

   Illustrative: shows the shape of the call. Replace the placeholders for your project.

   ```sh
   #!/bin/sh
   # Read one approved disposition, then list a lot's critical dispositions.
   # Fill in <gateway-url>, <project-slug> and <assessment-id>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_VIEWER role or higher.
   set -eu
   : "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"
   BASE="<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api"

   curl --fail-with-body -sS "${BASE}/units/<assessment-id>" \
     -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"

   curl --fail-with-body -sS "${BASE}/units?severity=critical&batch_id=L-2041&limit=10" \
     -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"
   ```

3. List a lot's critical dispositions with [`GET /units`](api-reference.md#get-units) (`severity=critical`, `batch_id=L-2041`, `limit=10`). The answer has `items`, the records, and `next_cursor` when more exist. Send `next_cursor` back as `cursor` for the next page.

4. Send a second report for the same product line and inspection point. Before it calls the model, the agent reads this line and point's approved dispositions from the last 30 days and gives the newest 10 to the model. What the model does with them is its decision; the agent does not require a particular answer.

**Check**: the single read answers 200 with your `assessment_id`. A record's `qa_at` is when the assessment was made, not when it was approved.

**When it goes wrong**

- 404 after approval: the id is not the one `assess` returned, or the proposal was rejected. A rejected proposal never becomes a record; send the report again.
- 502 `..._READ_FAILED`: send the read again.

**Next**: check a lot against control limits (task 3).

## 3. Check a lot against control limits

**Goal**: Count a lot's approved dispositions and see which of your limits it breaks.

**Before you start**: approved dispositions for one lot (task 2). The batch id is the `lot_number` of the reports. Decide the limits: the agent stores none, so you send them each time.

**Steps**

1. Call [`GET /batches/:batch_id/defect-summary`](api-reference.md#get-batchesbatch_iddefect-summary) with the lot number as the batch id (snippet: `snippets/illustrative/batch-defect-summary.sh`, curl twin: `snippets/illustrative/batch-defect-summary.sh`). Send `max_defective_count=6`, `max_critical_count=0` and `max_class_count=1`. Each limit is an inclusive maximum.

   `snippets/illustrative/batch-defect-summary.sh`

   Illustrative: shows the shape of the call. Replace the placeholders for your project.

   ```sh
   #!/bin/sh
   # Count one lot's approved dispositions and compare them with control limits you supply.
   # Fill in <gateway-url> and <project-slug>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_VIEWER role or higher.
   set -eu
   : "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"

   curl --fail-with-body -sS \
     "<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api/batches/L-2041/defect-summary?max_defective_count=6&max_critical_count=0&max_class_count=1" \
     -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"
   ```

2. Read the answer (status 200): `batch_id`, `assessment_count`, `sample_size_total`, `defective_total`, `by_severity`, `by_defect_class`, `by_disposition`, `truncated` and, when you sent a limit, `control_limit_breaches`. The fields are in the [reference](api-reference.md#get-batchesbatch_iddefect-summary).
3. Each entry of `control_limit_breaches` reads `<limit>:<observed>><maximum>`; the three label forms are in the reference. Without limits the answer has no `control_limit_breaches`. With limits that all hold it is `[]`.
4. Add `require_limits=true` when a caller must never get a summary without limits: it answers 412 when none is sent.

**Check**: `assessment_count` equals the dispositions you approved for the lot, and `truncated` is `false`.

**When it goes wrong**

- 404 `MANUFACTURING_QA_AGENT_NOT_FOUND`: no approved disposition has this lot number yet. Approve the proposals first.
- 412 `MANUFACTURING_QA_AGENT_CONTROL_LIMITS_NOT_CONFIGURED`: `require_limits=true` and no limit was sent.
- 400 `K9O_VALIDATION_ERROR`: a limit is not an integer from 0 to 1000000000, for example `max_defective_count must be a non-negative integer`.
- `truncated` is `true`: the lot has more than 1000 approved dispositions and only the first 1000 were counted.

**Next**: change what the agent is told (task 4).

## 4. Change what the agent is told

**Goal**: Steer an assessment with the report's own fields, and narrow the defect classes.

**Before you start**: nothing is stored for this. The agent has no stored taxonomy or prompt settings; its five install settings (image types and size, models, audit switch) are described in the API reference. What it is told is the report, and it is sent with each call.

**Steps**

1. To narrow the classes, add `defect_classes` to the report, for example `["dimensional", "functional"]`. The model may then choose only those; an answer outside them is refused. An empty array is refused with 412 `MANUFACTURING_QA_AGENT_TAXONOMY_EMPTY`.
2. To give the model more evidence, add entries to `observations` (up to 50) and write a fuller `description` (the first 1200 characters are used).
3. To record an inspection image, add `image_file_id`, `image_format` and `image_size_bytes`. The answer then carries `"image_file_id": "file-77"` and `"image_analysed": false`. The reference is stored on the proposal; the file is not opened and the model does not see it.
4. A type the `enabled_image_formats` setting does not allow (`image/jpeg` and `image/png` until it is changed; `image/webp` can be added) answers 415 `MANUFACTURING_QA_AGENT_IMAGE_FORMAT_UNSUPPORTED`, and a size above the `max_image_size_mb` setting (10485760 bytes at most) answers 413 `MANUFACTURING_QA_AGENT_IMAGE_TOO_LARGE`.

**Check**: the answer is 200 and `defect_class` is one of the classes you allowed.

**When it goes wrong**

- 422 `..._MODEL_OUTPUT_INVALID` after you narrowed the classes: the model chose a class you did not allow. Send again, or widen the list.
- 400 `K9O_VALIDATION_ERROR` with `defect_classes entries must be one of ...`: a name is not a defect class.
- 400 for an image: send `image_file_id`, `image_format` and `image_size_bytes` together.

**Next**: erase a defect's dispositions (task 5).

## 5. Erase a defect's dispositions

**Goal**: Remove every approved disposition of one defect, for example to answer an erasure request.

**Before you start**: the `PROJECT_ADMIN` role. Know that proposals still waiting for approval are not reached: reject them in Approvals.

**Steps**

1. Call [`DELETE /defects/:defect_id/assessments`](api-reference.md#delete-defectsdefect_idassessments) for the defect (snippet: `snippets/illustrative/erase-defect-dispositions.sh`, curl twin: `snippets/illustrative/erase-defect-dispositions.sh`).

   `snippets/illustrative/erase-defect-dispositions.sh`

   Illustrative: shows the shape of the call. Replace the placeholders for your project.

   ```sh
   #!/bin/sh
   # Erase every approved disposition of one defect.
   # Fill in <gateway-url> and <project-slug>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_ADMIN role.
   set -eu
   : "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"

   curl --fail-with-body -sS -X DELETE \
     "<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api/defects/d-1001/assessments" \
     -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"
   ```

2. Read the answer (status 200): `defect_id` and `deleted`, the number of records removed.
3. Read the record by its `assessment_id`. It answers 404.

**Check**: `deleted` is the number of records removed. A second erase answers `"deleted": 0`.

**When it goes wrong**

- 409 `MANUFACTURING_QA_AGENT_ERASE_QUEUED`: a project approval policy queued the delete, so nothing was removed by it and the erasure is not complete. Approve the queued deletion or lift the policy, then call again; running it again is safe.
- 502 `..._ERASE_FAILED`: it failed part way. Call again; records already deleted stay deleted.
