#!/bin/bash
# smoke-test.sh — runs against staging or production
# Usage: ./scripts/smoke-test.sh [staging|production]
# Called by cd-staging.yml and cd-production.yml

ENV=${1:-staging}
BASE_URL=${UMS_BASE_URL:-"https://api-${ENV}.ums.company.com"}
PASS=0; FAIL=0

ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }

echo "Running smoke tests against $ENV ($BASE_URL)"

# Health checks
for path in /actuator/health /v1/teams /v1/audit; do
  CODE=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL$path" \
    -H "Authorization: Bearer ${SMOKE_TOKEN:-}")
  [ "$CODE" = "200" ] || [ "$CODE" = "401" ] && ok "$path → $CODE" || fail "$path → $CODE"
done

# Auth flow
RESP=$(curl -s -X POST "$BASE_URL/v1/auth/register" \
  -H "Content-Type: application/json" \
  -d "{\"email\":\"smoke-$$@ums-test.com\",\"password\":\"SmokeTest123!\",\"firstName\":\"Smoke\",\"lastName\":\"Test\"}")
TOKEN=$(echo $RESP | python3 -c "import sys,json; print(json.load(sys.stdin).get('accessToken',''))" 2>/dev/null)
[ -n "$TOKEN" ] && ok "Register → JWT" || fail "Register failed"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq "0" ] && exit 0 || exit 1
