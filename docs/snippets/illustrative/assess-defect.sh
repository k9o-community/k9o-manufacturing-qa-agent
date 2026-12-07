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
