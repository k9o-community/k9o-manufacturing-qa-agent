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
