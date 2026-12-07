# Manufacturing QA Agent

Classifies one manufacturing defect report and proposes the QA disposition: the defect class, the severity, ranked root-cause hypotheses, a suggested action and a cost impact. You send the report in the request body. The agent asks the project's model service (`phi-3-mini` by default), checks the answer, and queues it as a proposal that an admin approves in the platform approval queue before it is stored. It connects to no external system.

For evaluators (sections 2, 3 and 6), integrators (sections 1, 4 and 8 and the usage guide) and operators (sections 5 and 7 and the API reference).

## Contents

1. [Quick start](#1-quick-start)
2. [What it does and does not do](#2-what-it-does-and-does-not-do)
3. [Requirements](#3-requirements)
4. [Install and configure](#4-install-and-configure)
5. [Troubleshooting](#5-troubleshooting)
6. [What it stores and where it sends data](#6-what-it-stores-and-where-it-sends-data)
7. [Limits](#7-limits)
8. [Placeholders](#8-placeholders)
9. [Where to go next](#9-where-to-go-next)

## 1. Quick start

The first call is [`POST /units/assess`](api-reference.md#post-unitsassess). Have these ready:

- The extension is installed and enabled in the project, and its grants (section 3) are approved.
- You hold an operator token with the `PROJECT_EDITOR` role or higher.
- An admin of the project is available. The proposal that `assess` queues is stored only after an admin approves it in the platform approval queue.
- The `qa_dispositions` collection exists in the project: the extension owns it, and it holds the approved dispositions.
- You have filled the placeholders in section 8: `<gateway-url>`, `<project-slug>` and the operator token.

The body requires `defect_id`, `source`, `product_line_id`, `product_line_name`, `inspection_point_id`, `description`, `observations`, `sample_size`, `defective_count` (0 to `sample_size`), `lot_number`, `shift_code`, `inspector_id` and `reported_at`. The call answers 200 with `status` `queued`. After approval, `GET /units/<assessment-id>` returns the record; before approval it answers 404 `MANUFACTURING_QA_AGENT_NOT_FOUND`. The full path is in the [usage guide](usage-guide.md).

Set `K9O_GATEWAY_URL`, `K9O_PROJECT_SLUG` and `K9O_OPERATOR_TOKEN` ([Placeholders](#8-placeholders)), then make the first call:

Illustrative: shows the shape of the call. Replace the placeholders for your project.

```sh
#!/bin/sh
# Assess one defect report and queue the proposed disposition for approval.
# Fill in <gateway-url> and <project-slug>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_EDITOR role or higher.
set -eu
: "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"

curl --fail-with-body -sS -X POST \
  "<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api/units/assess" \
  -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}" \
  -H "Content-Type: application/json" \
  -d '{
    "defect_id": "d-1001",
    "source": "tulip",
    "product_line_id": "line-a",
    "product_line_name": "Housing line A",
    "inspection_point_id": "ip-bore",
    "description": "Bore diameter 12.45 mm against a 12.40 mm limit on three of the 50 housings sampled.",
    "observations": { "bore_mm": 12.45, "spec_max_mm": 12.4, "gauge": "G-17" },
    "sample_size": 50,
    "defective_count": 4,
    "lot_number": "L-2041",
    "shift_code": "night",
    "inspector_id": "insp-12",
    "reported_at": "2026-03-02T22:10:00Z"
  }'
```

Next: the [usage guide](usage-guide.md) and the [snippets](snippets/).

## 2. What it does and does not do

It does:

- Assess one defect report (`POST /units/assess`). A report names the product line, the inspection point, the lot, the sample size, the number of defective units, a description and key-value observations.
- Return a defect class (`surface_finish`, `dimensional`, `functional`, `cosmetic`, `material`, `assembly`, `electrical` or `other`), a severity (`minor`, `major` or `critical`), 1 to 5 root-cause hypotheses with a likelihood from 0 to 1 and a suggested investigation, a suggested disposition (`rework`, `scrap`, `accept_with_concession`, `hold_for_engineering_review` or `adjust_process_parameter`), a cost impact (`low`, `medium` or `high`) and a confidence from 0 to 1.
- Use the approved dispositions of the same product line and inspection point from the last 30 days as context for the model (the newest 10).
- Narrow the defect classes for one assessment with `defect_classes`.
- Hold two rules on every answer: `critical` severity pairs only with `scrap` or `hold_for_engineering_review`, and `accept_with_concession` pairs only with `minor` and `cosmetic`. An answer that breaks a rule is refused.
- Queue each disposition as a proposal. A disposition exists as a stored record only after an admin approves it in the platform approval queue.
- Read approved dispositions back, one by id or as a list filtered by severity or lot.
- Count one lot's approved dispositions by severity, class and disposition, and compare them with control limits you send in the request.
- Erase every approved disposition of one defect (`PROJECT_ADMIN`).

It does not:

- Receive webhooks. It takes the report in the request body. It does not listen to Tulip, SAP QM, MasterControl or Greenlight Guru and does not pull reports from a source.
- Read images or sensor data. An image is a reference with a stated type and size; the file is never opened and the model never sees it (`image_analysed` is always `false`). Sensor readings are not processed.
- Stop a line, quarantine a lot, reject a batch or route a unit. It only proposes a suggested disposition. It has no severity matrix and no pass decision.
- Keep control limits. You send them with each summary request; nothing is stored. The summary counts approved dispositions against them; it does not run statistical rules on measurements.
- Approve anything by itself. Every assessment answers `queued` and waits for an admin to approve it in the platform approval queue.
- Let a request choose the model. It uses the model the `default_inference_model` install setting names (`phi-3-mini` unless you change it); a request body cannot select another model.
- Write audit events yet. With the `audit_inference_execution_enabled` setting on it tries to emit one per model call, and the platform stores none yet. It provides no Console page. Its only surface is the 5 routes in the API reference.
- Remove proposals that wait for approval. Erasure reaches approved records only.

### How a disposition moves

1. `assess` reads recent approved dispositions of the same product line and inspection point, calls the install's default model (`phi-3-mini` unless changed), checks the answer, and sends one proposal to the `qa_dispositions` collection. It answers `queued`.
2. An admin approves or rejects the proposal in the platform approval queue. A rejected proposal never becomes a record.
3. Once approved, the record is returned by `GET /units/:assessment_id`, by the list and by the lot summary, and it informs later assessments on the same line and point.

There is no step after approval: the agent does not act on a disposition.

## 3. Requirements

| Need | Detail |
|---|---|
| Project | A project with the extension installed. |
| Caller | An operator token: the access token from a Console sign-in or from CLI device login. A personal access token is refused. Assess needs the `PROJECT_EDITOR` role or higher. Reads and the summary need `PROJECT_VIEWER`. Erase needs `PROJECT_ADMIN`. |
| Approver | An admin of the project approves each proposal in the platform approval queue. |
| Model | The model the `default_inference_model` setting names (`phi-3-mini` by default) available to the project's model service, and listed in `inference_models_allowlist`. |
| Settings | Five protected install settings, read on every assessment: `enabled_image_formats`, `max_image_size_mb`, `inference_models_allowlist`, `default_inference_model`, `audit_inference_execution_enabled`. If they cannot be read or one is not valid, the assessment is refused with 503 and nothing is sent to the model. See the [API reference](api-reference.md#3-settings). |
| Grants | `documents propose`, `documents read` and `documents delete` on `qa_dispositions`; `ai generate`; the models it uses are `phi-3-mini` and `mistral-7b`. |
| To run the snippets | `curl`. |

## 4. Install and configure

Install the extension in the project from the catalogue. It has five protected install settings (image types, image size, allowed models, default model and the model-call audit switch), set by a project admin; the defaults need no change. The rest is in the request: the report, the narrowed defect classes and the control limits.

## 5. Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| 404 `MANUFACTURING_QA_AGENT_NOT_FOUND` right after assess | The proposal has not been approved, so there is no record yet. | Approve it in Approvals, then read again. |
| 422 `MANUFACTURING_QA_AGENT_MODEL_OUTPUT_INVALID` | The model's answer was not the expected JSON, named a class outside your `defect_classes`, paired `critical` with an action other than `scrap` or `hold_for_engineering_review`, or used `accept_with_concession` for anything but a minor cosmetic defect. It is not retried. | Send the report again. |
| 502 `MANUFACTURING_QA_AGENT_HISTORY_FAILED` | The read of prior dispositions failed. Nothing was proposed. | Send again. |
| 502 `MANUFACTURING_QA_AGENT_INFERENCE_FAILED` or `..._WRITE_FAILED` | The model call or the proposal failed. | Send again. |
| 412 `MANUFACTURING_QA_AGENT_TAXONOMY_EMPTY` | `defect_classes` was sent as an empty array. | Name at least one class, or leave the field out. |
| 415 `MANUFACTURING_QA_AGENT_IMAGE_FORMAT_UNSUPPORTED` or 413 `..._IMAGE_TOO_LARGE` | The stated image type or size is outside what the `enabled_image_formats` and `max_image_size_mb` settings allow. | State an enabled type and a size within the setting, or change the setting. |
| 503 `MANUFACTURING_QA_AGENT_SETTINGS_UNAVAILABLE` | The install settings could not be read, or one is not valid. Nothing was sent to the model. | Correct the setting, then send again. |
| 409 `MANUFACTURING_QA_AGENT_SETTING_REFUSES_ASSESSMENT` | `default_inference_model` is not in `inference_models_allowlist`. Nothing was sent to the model. | Add the model to the list or choose another default. |
| 412 `MANUFACTURING_QA_AGENT_CONTROL_LIMITS_NOT_CONFIGURED` | `require_limits=true` and no limit was sent. | Send at least one `max...Count` limit. |
| 409 `MANUFACTURING_QA_AGENT_ERASE_QUEUED` | A project approval policy queued the delete. The erasure is not complete. | Approve the queued deletion, then call again. |

Every code, with its status and reasons, is in the [API reference](api-reference.md#4-errors).

## 6. What it stores and where it sends data

Stored, in the agent's own collection `qa_dispositions`, one document per approved disposition:

| Field | Holds |
|---|---|
| `assessment_id`, `defect_id`, `lot_number`, `source` | The id the agent made, and the ids and source you sent. |
| `product_line_id`, `inspection_point_id` | From the report. |
| `sample_size`, `defective_count` | From the report. |
| `defect_class`, `severity`, `suggested_disposition`, `estimated_cost_impact` | The proposed decision. |
| `root_cause_hypotheses` | The ranked hypotheses. |
| `qa_confidence`, `qa_model`, `qa_at` | Confidence, the model used (`phi-3-mini` by default), and when the assessment was made (ISO 8601 timestamp). |
| `image_file_id` | Only when the report carried an image reference. The read routes do not return it. |

The description, the observations, the product line name, the shift, the inspector and `reported_at` are not stored. Records stay until you erase them by defect id; no schedule removes them.

Sent out: one call to the project's model service per assessment, with the defect id, source, product line name and id, inspection point, lot, shift, inspector id, sample size, defective count and rate, the first 1200 characters of the description, the observations, and up to 10 prior dispositions (class, severity, disposition, time, and the first 120 characters of the top cause). The image reference is not sent. The agent calls no host of its own and needs no outbound allow-list entry. The proposal carries the stored fields above and a one-line rationale.

## 7. Limits

| Limit | Value |
|---|---|
| `defect_id`, `product_line_id`, `inspection_point_id`, `lot_number`, `inspector_id` | 1 to 128 characters |
| `source`, `shift_code` | 1 to 64 characters |
| `product_line_name` | 1 to 200 characters |
| `description` | 1 to 4000 characters; the first 1200 go to the model |
| `observations` | up to 50 entries; each value is a string of up to 500 characters or a finite number |
| `sample_size` | integer from 0 to 1000000000 |
| `defective_count` | integer from 0 to `sample_size` |
| Image reference | `image_format` is `image/jpeg` or `image/png` (`image/webp` too once `enabled_image_formats` lists it); `image_size_bytes` is at most `max_image_size_mb` (10485760, 10 MiB, by default and at most). Both are what the caller states; neither is checked against a file. |
| Root-cause hypotheses | 1 to 5 per assessment |
| Prior dispositions read for context | up to 50 read, newest 10 from the last 30 days used |
| List | 50 by default, 500 at most; `cursor` up to 1024 characters |
| Lot summary | counts at most 1000 approved dispositions, read 200 at a time; `truncated` is `true` beyond that |
| Erase | removes up to 5000 records per call; call again for more |
| Attempts per assessment | 1: a failed assessment is not retried |

The agent sets no rate limit of its own.

## 8. Placeholders

Placeholders used in the snippets:

| Placeholder | Meaning |
|---|---|
| `<gateway-url>` | The base address of your gateway. |
| `<project-slug>` | The slug of the project the extension is installed in. |
| `K9O_OPERATOR_TOKEN` | Environment variable that holds an operator token. The snippets send it as a bearer token. |
| `<assessment-id>` | An `assessment_id` returned by `assess`. |

Every route is at `<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api`.

The snippets read these environment variables:

| Variable | Value |
|---|---|
| `K9O_GATEWAY_URL` | The value of `<gateway-url>`. |
| `K9O_PROJECT_SLUG` | The value of `<project-slug>`. |
| `K9O_OPERATOR_TOKEN` | An operator token for the project. |

## 9. Where to go next

- [Usage guide](usage-guide.md): send the first report, approve it, read it back, check a lot against control limits, change what the agent is told, erase a defect.
- [API reference](api-reference.md): every route, collection, setting and error.
