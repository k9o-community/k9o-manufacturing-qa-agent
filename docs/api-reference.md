# API reference: Manufacturing QA Agent

For operators and integrators. Every route, collection, setting and error the extension exposes. The extension has no schedules, no functions an operator calls directly and no events the platform stores (the optional model-call audit is only attempted), so those headings are absent.

## Contents

1. [Routes](#1-routes)
2. [Tables](#2-tables)
3. [Settings](#3-settings)
4. [Errors](#4-errors)

All routes are served by one sandbox function, `bff`, under `<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api`. Every route takes an operator token as `Authorization: Bearer <token>`. The gateway checks the token and the role before the agent runs. A wrong token or role is answered by the gateway and is not listed in the error table.

An error body is always `{ "ok": false, "error": "<text>", "code": "<code>" }`. Branch on `code`. The `error` text is for people.

A failure also carries `message` (the same text as `error`) and `context` (the other fields of the failure).

The closed values used below:

| Name | Values |
|---|---|
| defect class | `surface_finish`, `dimensional`, `functional`, `cosmetic`, `material`, `assembly`, `electrical`, `other` |
| severity | `minor`, `major`, `critical` |
| disposition | `rework`, `scrap`, `accept_with_concession`, `hold_for_engineering_review`, `adjust_process_parameter` |
| cost impact | `low`, `medium`, `high` |

## 1. Routes

### `POST /units/assess`

Assesses one defect report and queues the proposed disposition.

| | |
|---|---|
| Called by | operator |
| Needs | role `PROJECT_EDITOR` or higher, in the project of the URL |
| Idempotent | no: each call creates a new `assessment_id` and a new proposal |
| Limits | one model call per request; field bounds below |

**Input** (one JSON object)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `defect_id` | string | yes | | 1 to 128 characters. |
| `source` | string | yes | | 1 to 64 characters. The system the report came from, such as `tulip`. |
| `product_line_id` | string | yes | | 1 to 128 characters. With `inspection_point_id`, it selects the prior dispositions used as context. |
| `product_line_name` | string | yes | | 1 to 200 characters. |
| `inspection_point_id` | string | yes | | 1 to 128 characters. |
| `description` | string | yes | | 1 to 4000 characters. The first 1200 go to the model. |
| `observations` | object | yes | | Up to 50 entries; each value is a string of up to 500 characters or a finite number. May be empty. |
| `sample_size` | integer | yes | | 0 to 1000000000. |
| `defective_count` | integer | yes | | 0 to `sample_size`. |
| `lot_number` | string | yes | | 1 to 128 characters. It is the batch id of the summary and the list filter. |
| `shift_code` | string | yes | | 1 to 64 characters. |
| `inspector_id` | string | yes | | 1 to 128 characters. |
| `reported_at` | ISO 8601 timestamp | yes | | |
| `image_file_id` | string | no | none | 1 to 128 characters. A reference; the file is never opened. Needs `image_format` and `image_size_bytes`. |
| `image_format` | string | with `image_file_id` | | The caller's statement of the media type: `image/jpeg`, `image/png` or `image/webp`, and it must be one the `enabled_image_formats` setting allows. |
| `image_size_bytes` | integer | with `image_file_id` | | The caller's statement of the size, 1 to 10485760, and no more than the `max_image_size_mb` setting allows. |
| `defect_classes` | array of string | no | all 8 classes | Narrows the classes the model may choose. 1 to 32 entries; each a defect class; duplicates are dropped. |

**Output** (status 200)

| Field | Type | Notes |
|---|---|---|
| `assessment_id` | string | The id to read the record with once it is approved. |
| `defect_id` | string | Echo of the input. |
| `image_file_id` | string | Present when the request carried an image reference. |
| `image_analysed` | boolean | Present with `image_file_id`. Always `false`. |
| `status` | string | `queued`. |
| `defect_class` | string | A defect class; one of `defect_classes` when you sent it. |
| `severity` | string | `minor`, `major` or `critical`. |
| `suggested_disposition` | string | A disposition. `critical` severity pairs only with `scrap` or `hold_for_engineering_review`; `accept_with_concession` pairs only with `minor` and `cosmetic`. |
| `estimated_cost_impact` | string | `low`, `medium` or `high`. |
| `confidence` | number | 0 to 1. |
| `root_cause_hypotheses` | array of object | 1 to 5 of `{ cause: string, likelihood: number (0 to 1), suggested_investigation: string }`. |
| `audit` | string | Present, as `failed`, only when `audit_inference_execution_enabled` is on and the platform refused the audit event. The assessment is not affected. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A field is missing or out of bounds, `defective_count` exceeds `sample_size`, an image field is sent without the others, or a `defect_classes` entry is not a defect class. The text names the field, not the value. | Fix the field. |
| `MANUFACTURING_QA_AGENT_TAXONOMY_EMPTY` | 412 | `defect_classes` is an empty array. | Name a class or omit the field. |
| `MANUFACTURING_QA_AGENT_IMAGE_TOO_LARGE` | 413 | `image_size_bytes` is above the `max_image_size_mb` setting (10485760 at most). | State a size within the setting. |
| `MANUFACTURING_QA_AGENT_IMAGE_FORMAT_UNSUPPORTED` | 415 | `image_format` is not a type the `enabled_image_formats` setting allows (`image/jpeg` and `image/png` until it is changed). | State an enabled type. |
| `MANUFACTURING_QA_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read, or one is not valid. Nothing was sent to the model. | Correct the setting, then send again. |
| `MANUFACTURING_QA_AGENT_SETTING_REFUSES_ASSESSMENT` | 409 | `default_inference_model` is not in `inference_models_allowlist`. Nothing was sent to the model. | Add the model or change the default. |
| `MANUFACTURING_QA_AGENT_MODEL_OUTPUT_INVALID` | 422 | The answer was not valid, a value was outside its set, `critical` or `accept_with_concession` broke its pairing rule, or the class was outside `defect_classes`. Not retried. | Send again. |
| `MANUFACTURING_QA_AGENT_HISTORY_FAILED` | 502 | The read of prior dispositions failed. Nothing was proposed. | Send again. |
| `MANUFACTURING_QA_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Send again. |
| `MANUFACTURING_QA_AGENT_WRITE_FAILED` | 502 | The proposal could not be made. | Send again. |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. The body names it in `collection`. | An operator creates the collection in the Console (Data > Collections), then send again. |

**Example**: `snippets/illustrative/assess-defect.sh`, `snippets/illustrative/assess-defect.sh`

### `GET /units/:assessment_id`

Reads one approved disposition.

| | |
|---|---|
| Called by | operator |
| Needs | role `PROJECT_VIEWER` or higher |
| Idempotent | yes (a read) |
| Limits | `assessment_id` is 1 to 128 characters |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `assessment_id` | string (path) | yes | | The id from `assess`. |

**Output** (status 200)

| Field | Type | Notes |
|---|---|---|
| `assessment_id`, `defect_id`, `lot_number`, `source`, `product_line_id`, `inspection_point_id` | string | As stored. |
| `defect_class`, `severity`, `suggested_disposition`, `estimated_cost_impact` | string | The approved decision. |
| `root_cause_hypotheses` | array of object | `{ cause, likelihood, suggested_investigation }`. |
| `confidence` | number | 0 to 1. |
| `model` | string | The model that made it: `phi-3-mini` unless `default_inference_model` says otherwise. |
| `qa_at` | ISO 8601 timestamp | When the assessment was made, not when it was approved. |
| `sample_size`, `defective_count` | integer | From the report. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | `assessment_id` is empty or longer than 128 characters. | Fix the id. |
| `MANUFACTURING_QA_AGENT_NOT_FOUND` | 404 | No approved record has this id: it waits for approval, was rejected, or was erased. | Approve the proposal, then read again. |
| `MANUFACTURING_QA_AGENT_READ_FAILED` | 502 | The read failed. | Send again. |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. The body names it in `collection`. | An operator creates the collection in the Console (Data > Collections), then send again. |

**Example**: `snippets/illustrative/read-dispositions.sh`, `snippets/illustrative/read-dispositions.sh`

### `GET /units`

Lists approved dispositions, optionally by severity or lot.

| | |
|---|---|
| Called by | operator |
| Needs | role `PROJECT_VIEWER` or higher |
| Idempotent | yes (a read) |
| Limits | 50 records a page by default, 500 at most |

**Input** (query string)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `severity` | string | no | all | `minor`, `major` or `critical`. |
| `batch_id` | string | no | all lots | 1 to 128 characters. The `lot_number` of the reports. |
| `limit` | integer | no | 50 | 1 to 500. |
| `cursor` | string | no | first page | 1 to 1024 characters. Pass the `next_cursor` of the previous page. |

**Output** (status 200)

| Field | Type | Notes |
|---|---|---|
| `items` | array of object | Each item has the fields of the single-record read. |
| `next_cursor` | string | Present when another page exists. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | `severity` is not one of the three, `limit` is not an integer from 1 to 500, or `batch_id` or `cursor` is out of bounds. | Fix the parameter. |
| `MANUFACTURING_QA_AGENT_READ_FAILED` | 502 | The read failed. | Send again. |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. The body names it in `collection`. | An operator creates the collection in the Console (Data > Collections), then send again. |

**Example**: `snippets/illustrative/read-dispositions.sh`, `snippets/illustrative/read-dispositions.sh`

### `GET /batches/:batch_id/defect-summary`

Counts one lot's approved dispositions. The batch id is the `lot_number` of the reports. With control limits it also reports which limits the lot breaks.

| | |
|---|---|
| Called by | operator |
| Needs | role `PROJECT_VIEWER` or higher |
| Idempotent | yes (a read) |
| Limits | counts at most 1000 approved dispositions, read 200 at a time |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `batch_id` | string (path) | yes | | 1 to 128 characters. |
| `max_defective_count` | integer (query) | no | none | 0 to 1000000000. Breach when the summed `defective_count` is above it. |
| `max_critical_count` | integer (query) | no | none | 0 to 1000000000. Breach when more dispositions than this have severity `critical`. |
| `max_class_count` | integer (query) | no | none | 0 to 1000000000. Breach for each defect class that has more dispositions than this. |
| `require_limits` | boolean (query) | no | `false` | `true` or `false`. When `true` and no limit is sent, the route answers 412. |

The limits are inclusive maximums. They are not stored.

**Output** (status 200)

| Field | Type | Notes |
|---|---|---|
| `batch_id` | string | |
| `assessment_count` | integer | Approved dispositions counted. |
| `sample_size_total`, `defective_total` | integer | Sums of `sample_size` and `defective_count`. |
| `by_severity`, `by_defect_class`, `by_disposition` | object of integer | Counts per value. A value with no disposition has no key. |
| `truncated` | boolean | `true` when the lot has more approved dispositions than the 1000 counted. |
| `control_limit_breaches` | array of string | Present when at least one limit was sent; empty when every limit holds. Labels: `defective_count:<observed>><max>`, `critical_count:<observed>><max>`, `class_count:<class>:<observed>><max>`. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | `batch_id` is out of bounds, a limit is not an integer from 0 to 1000000000, or `require_limits` is not `true` or `false`. | Fix the parameter. |
| `MANUFACTURING_QA_AGENT_CONTROL_LIMITS_NOT_CONFIGURED` | 412 | `require_limits=true` and no limit was sent. | Send a limit. |
| `MANUFACTURING_QA_AGENT_NOT_FOUND` | 404 | No approved disposition has this lot number. | Approve the proposals, then read again. |
| `MANUFACTURING_QA_AGENT_READ_FAILED` | 502 | The read failed. | Send again. |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. The body names it in `collection`. | An operator creates the collection in the Console (Data > Collections), then send again. |

**Example**: `snippets/illustrative/batch-defect-summary.sh`, `snippets/illustrative/batch-defect-summary.sh`

### `DELETE /defects/:defect_id/assessments`

Removes every approved disposition of one defect. It is for answering an erasure request.

| | |
|---|---|
| Called by | operator |
| Needs | role `PROJECT_ADMIN` |
| Idempotent | yes: a repeat deletes what remains and answers `deleted: 0` when nothing does |
| Limits | 100 records read and deleted per round, up to 50 rounds (5000 records) per call |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `defect_id` | string (path) | yes | | 1 to 128 characters. |

**Output** (status 200)

| Field | Type | Notes |
|---|---|---|
| `defect_id` | string | |
| `deleted` | integer | Records removed by this call. |

It deletes directly. Proposals that wait for approval are not records and are not reached.

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | `defect_id` is empty or longer than 128 characters. | Fix the id. |
| `MANUFACTURING_QA_AGENT_ERASE_QUEUED` | 409 | A project approval policy queued a delete instead of applying it. The erasure is not complete; records deleted before it stay deleted. | Approve the queued deletion or lift the policy, then call again. |
| `MANUFACTURING_QA_AGENT_ERASE_FAILED` | 502 | A read or a delete failed part way, or more than 5000 records exist. | Call again to continue. |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. The body names it in `collection`. | An operator creates the collection in the Console (Data > Collections), then send again. |

**Example**: `snippets/illustrative/erase-defect-dispositions.sh`, `snippets/illustrative/erase-defect-dispositions.sh`

## 2. Tables

### `qa_dispositions`

The agent's own collection. One document per approved disposition. The agent writes it only by proposal, reads it, and deletes from it on the erase route.

| Column | Type | Nullable | Notes |
|---|---|---|---|
| `assessment_id` | string | no | Returned as `assessment_id`. |
| `defect_id` | string | no | The caller's `defect_id`. The erase route matches on it. |
| `lot_number` | string | no | The summary and the `batch_id` filter match on it. |
| `source` | string | no | |
| `sample_size` | integer | no | |
| `defective_count` | integer | no | |
| `product_line_id` | string | no | Matched, with `inspection_point_id`, to read prior dispositions. |
| `inspection_point_id` | string | no | |
| `defect_class` | string | no | A defect class. |
| `severity` | string | no | `minor`, `major` or `critical`. |
| `root_cause_hypotheses` | array of object | no | `{ cause, likelihood, suggested_investigation }`. |
| `suggested_disposition` | string | no | A disposition. |
| `estimated_cost_impact` | string | no | `low`, `medium` or `high`. |
| `qa_confidence` | number | no | 0 to 1. |
| `qa_model` | string | no | The model that made the assessment (the `default_inference_model` setting at the time). |
| `qa_at` | ISO 8601 timestamp | no | Time of the assessment. |
| `image_file_id` | string | yes | Set when the report carried an image reference. Not returned by the routes. |

Reads filter on `assessment_id`, `defect_id`, `lot_number`, `product_line_id`, `inspection_point_id` and `severity`. A read returns at most 500 records; the summary reads 200 at a time; the erase route reads 100 at a time. Records stay until the erase route removes them. The extension grants `propose`, `read` and `delete` on this collection to itself and nothing else.

## 3. Settings

Five protected install settings, set by a project admin. Each is read again on every assessment; a request body never changes one. If the settings cannot be read, or one holds a value outside its bounds, the assessment is refused with 503 `MANUFACTURING_QA_AGENT_SETTINGS_UNAVAILABLE` and nothing is sent to the model; there is no fallback to a default.

| Setting | Type | Default | Bounds | Effect |
|---|---|---|---|---|
| `enabled_image_formats` | list | `["jpeg","png"]` | any of `jpeg`, `png`, `webp`; no repeats | The image types a report may state. Any other type is 415. An empty list refuses every report that carries an image. |
| `max_image_size_mb` | whole number | 10 | 1 to 10 | The largest image size a report may state. A larger one is 413. |
| `inference_models_allowlist` | list | `["phi-3-mini"]` | any of `phi-3-mini`, `mistral-7b` | The models this install may call. |
| `default_inference_model` | choice | `phi-3-mini` | `phi-3-mini` or `mistral-7b`; must be in the list above | The model every assessment uses and records as `qa_model`. Outside the list, 409 `MANUFACTURING_QA_AGENT_SETTING_REFUSES_ASSESSMENT`. |
| `audit_inference_execution_enabled` | on/off | off | | When on, each model call tries to emit one audit event (model, outcome, tokens used; no defect content). The platform stores none yet; a refused emit never changes the assessment and the answer carries `audit: failed`. |

The report, the defect classes and the control limits are request fields, not settings.

## 4. Errors

The envelope carries no `reason` field: one code means one condition.

| Code | Status | Condition | A retry can succeed |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A field, a query parameter or a path id is missing or out of bounds. | No, until the input changes |
| `MANUFACTURING_QA_AGENT_NOT_FOUND` | 404 | No approved record has the id (single read), or none has the lot number (summary). | Yes, once a proposal is approved |
| `MANUFACTURING_QA_AGENT_ERASE_QUEUED` | 409 | A queued delete was not applied; the erasure is not complete. | Yes, after approval |
| `MANUFACTURING_QA_AGENT_TAXONOMY_EMPTY` | 412 | `defect_classes` was an empty array. | No, until the input changes |
| `MANUFACTURING_QA_AGENT_CONTROL_LIMITS_NOT_CONFIGURED` | 412 | `require_limits=true` and no control limit was sent. | No, until a limit is sent |
| `MANUFACTURING_QA_AGENT_IMAGE_TOO_LARGE` | 413 | `image_size_bytes` is above 10485760. | No, until the input changes |
| `MANUFACTURING_QA_AGENT_IMAGE_FORMAT_UNSUPPORTED` | 415 | `image_format` is not `image/jpeg`, `image/png` or `image/webp`. | No, until the input changes |
| `MANUFACTURING_QA_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer did not pass validation: not JSON, a value outside its set, a class outside `defect_classes`, 0 or more than 5 hypotheses, a likelihood or confidence outside 0 to 1, `critical` without `scrap` or `hold_for_engineering_review`, or `accept_with_concession` without `minor` and `cosmetic`. | Yes |
| `MANUFACTURING_QA_AGENT_HISTORY_FAILED` | 502 | The read of prior dispositions failed. | Yes |
| `MANUFACTURING_QA_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Yes |
| `MANUFACTURING_QA_AGENT_WRITE_FAILED` | 502 | The proposal could not be made. | Yes |
| `MANUFACTURING_QA_AGENT_READ_FAILED` | 502 | A read failed. | Yes |
| `MANUFACTURING_QA_AGENT_ERASE_FAILED` | 502 | An erase read or delete failed, or more than 5000 records exist. | Yes: call again |
| `COLLECTION_MISSING` | 409 | The `qa_dispositions` collection does not exist in the project. | Yes, once an operator creates it |
