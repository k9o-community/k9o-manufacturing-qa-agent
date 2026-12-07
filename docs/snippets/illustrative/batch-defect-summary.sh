#!/bin/sh
# Count one lot's approved dispositions and compare them with control limits you supply.
# Fill in <gateway-url> and <project-slug>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_VIEWER role or higher.
set -eu
: "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"

curl --fail-with-body -sS \
  "<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api/batches/L-2041/defect-summary?max_defective_count=6&max_critical_count=0&max_class_count=1" \
  -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"
