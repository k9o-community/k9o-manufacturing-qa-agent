#!/bin/sh
# Erase every approved disposition of one defect.
# Fill in <gateway-url> and <project-slug>; set K9O_OPERATOR_TOKEN to an operator token with the PROJECT_ADMIN role.
set -eu
: "${K9O_OPERATOR_TOKEN:?Set K9O_OPERATOR_TOKEN}"

curl --fail-with-body -sS -X DELETE \
  "<gateway-url>/@<project-slug>/extensions/manufacturing-qa-agent/api/defects/d-1001/assessments" \
  -H "Authorization: Bearer ${K9O_OPERATOR_TOKEN}"
