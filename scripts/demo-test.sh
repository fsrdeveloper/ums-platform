#!/bin/bash
# UMS Demo Test Script
# Run after: docker compose up --build
# Verifies the full flow works end to end

BASE="http://localhost:8080"
PASS=0
FAIL=0

ok()   { echo "  ✅ $1"; PASS=$((PASS+1)); }
fail() { echo "  ❌ $1"; FAIL=$((FAIL+1)); }
step() { echo ""; echo "── $1 ──────────────────────────"; }

step "1. Auth: Register"
RESP=$(curl -s -X POST "$BASE/v1/auth/register" \
  -H "Content-Type: application/json" \
  -d '{"email":"demo@example.com","password":"SecurePass123!","firstName":"Demo","lastName":"User"}')
TOKEN=$(echo $RESP | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('accessToken',''))" 2>/dev/null)
USER_ID=$(echo $RESP | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('userId',''))" 2>/dev/null)
[ -n "$TOKEN" ] && ok "Register → JWT returned" || fail "Register failed: $RESP"
[ -n "$USER_ID" ] && ok "userId=$USER_ID" || fail "No userId"

step "2. Auth: Login"
RESP2=$(curl -s -X POST "$BASE/v1/auth/login" \
  -H "Content-Type: application/json" \
  -d '{"email":"demo@example.com","password":"SecurePass123!"}')
TOKEN2=$(echo $RESP2 | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('accessToken',''))" 2>/dev/null)
FULL=$(echo $RESP2 | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('fullName',''))" 2>/dev/null)
[ -n "$TOKEN2" ] && ok "Login → JWT returned" || fail "Login failed"
[ -n "$FULL" ] && ok "fullName='$FULL'" || fail "fullName empty"

step "3. Auth: Duplicate email → 409"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/v1/auth/register" \
  -H "Content-Type: application/json" \
  -d '{"email":"demo@example.com","password":"SecurePass123!","firstName":"Dup","lastName":"User"}')
[ "$STATUS" = "409" ] && ok "Duplicate email → 409 CONFLICT" || fail "Expected 409, got $STATUS"

step "4. Kinesis: Wait for profile creation"
echo "  Waiting 5 seconds for Kinesis consumer..."
sleep 5
USERS=$(curl -s "$BASE/v1/users" -H "Authorization: Bearer $TOKEN")
COUNT=$(echo $USERS | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('totalElements',0))" 2>/dev/null)
[ "$COUNT" -gt "0" ] && ok "Users list has $COUNT profile(s) — Kinesis consumer working!" || fail "Users list empty — Kinesis consumer not working"

step "5. Teams: Create team"
TEAM=$(curl -s -X POST "$BASE/v1/teams" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"Engineering","description":"Core engineering team"}')
TEAM_ID=$(echo $TEAM | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('id',''))" 2>/dev/null)
[ -n "$TEAM_ID" ] && ok "Team created id=$TEAM_ID" || fail "Team creation failed: $TEAM"

step "6. Teams: List teams"
TLIST=$(curl -s "$BASE/v1/teams" -H "Authorization: Bearer $TOKEN")
TCOUNT=$(echo $TLIST | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('totalElements',0))" 2>/dev/null)
[ "$TCOUNT" -gt "0" ] && ok "Teams list: $TCOUNT team(s)" || fail "Teams list empty"

step "7. Services: Health checks"
for PORT in 8081 8082 8083; do
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:$PORT/actuator/health" 2>/dev/null || echo "000")
  [ "$STATUS" = "200" ] && ok "Service :$PORT healthy" || fail "Service :$PORT → $STATUS"
done

echo ""
echo "══════════════════════════════════════"
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq "0" ] && echo "🎉 All tests passed — ready to demo!" || echo "⚠️  Fix failures before presenting"
echo "══════════════════════════════════════"
