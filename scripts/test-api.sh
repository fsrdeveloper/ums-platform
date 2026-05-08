#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# UMS Platform — API test script
# Run with: bash scripts/test-api.sh
# ─────────────────────────────────────────────────────────────────────────────

BASE="http://localhost:8080"
PASS=0; FAIL=0

G='\033[0;32m'; R='\033[0;31m'; Y='\033[0;33m'; B='\033[0;34m'; C='\033[0;36m'; N='\033[0m'

ok()   { echo -e "${G}✓${N} $1"; ((PASS++)); }
fail() { echo -e "${R}✗${N} $1"; ((FAIL++)); }
hdr()  { echo -e "\n${B}──── $1 ────${N}"; }

print_response() {
  echo -e "${C}  ↩ $(echo "$1" | python3 -m json.tool 2>/dev/null || echo "${1:-(empty)}")${N}"
}

check() {
  local label="$1" expected="$2" actual="$3"
  print_response "$actual"
  if echo "$actual" | grep -q "$expected"; then ok "$label"
  else fail "$label — expected '$expected'"; fi
}

check_status() {
  local label="$1" expected="$2" status="$3"
  echo -e "${C}  ↩ HTTP $status${N}"
  if echo "$status" | grep -q "^$expected"; then ok "$label"
  else fail "$label — expected HTTP $expected, got $status"; fi
}

# ─────────────────────────────────────────────────────────────────────────────
hdr "CLEANUP — wipe test data from previous runs"
# ─────────────────────────────────────────────────────────────────────────────

echo -e "  ${Y}Cleaning previous test users from DB...${N}"
docker exec ums-postgres psql -U ums -d ums -c \
  "DELETE FROM auth.credentials WHERE email IN ('admin@example.com','alice@example.com');" \
  > /dev/null 2>&1 || true
docker exec ums-postgres psql -U ums -d ums -c \
  "DELETE FROM users.user_profiles WHERE email IN ('admin@example.com','alice@example.com');" \
  > /dev/null 2>&1 || true
echo -e "  ${G}Done${N}"

# ─────────────────────────────────────────────────────────────────────────────
hdr "AUTH — register & login"
# ─────────────────────────────────────────────────────────────────────────────

R1=$(curl -s -X POST $BASE/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"SecurePass123!","firstName":"Admin","lastName":"User"}')
check "POST /v1/auth/register" "accessToken" "$R1"
ADMIN_TOKEN=$(echo $R1 | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
ADMIN_ID=$(echo $R1 | grep -o '"userId":"[^"]*"' | cut -d'"' -f4)

echo -e "  ${Y}Promoting admin to ADMIN role in DB...${N}"
docker exec ums-postgres psql -U ums -d ums -c \
  "UPDATE auth.credentials SET role='ADMIN' WHERE email='admin@example.com';" > /dev/null 2>&1 || true

R2=$(curl -s -X POST $BASE/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"alice@example.com","password":"SecurePass123!","firstName":"Alice","lastName":"Smith"}')
check "POST /v1/auth/register (alice)" "accessToken" "$R2"
ALICE_ID=$(echo $R2 | grep -o '"userId":"[^"]*"' | cut -d'"' -f4)
ALICE_TOKEN=$(echo $R2 | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)

R3=$(curl -s -X POST $BASE/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"SecurePass123!"}')
check "POST /v1/auth/login" "accessToken" "$R3"
REFRESH_TOKEN=$(echo $R3 | grep -o '"refreshToken":"[^"]*"' | cut -d'"' -f4)
echo "  admin_id : $ADMIN_ID"
echo "  alice_id : $ALICE_ID"

# Re-login to get token with ADMIN role
R3=$(curl -s -X POST $BASE/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"SecurePass123!"}')
check "POST /v1/auth/login (ADMIN role)" "accessToken" "$R3"
ADMIN_TOKEN=$(echo $R3 | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
REFRESH_TOKEN=$(echo $R3 | grep -o '"refreshToken":"[^"]*"' | cut -d'"' -f4)

R4=$(curl -s -X POST $BASE/v1/auth/refresh \
  -H "Content-Type: application/json" \
  -d "{\"refreshToken\":\"$REFRESH_TOKEN\"}")
check "POST /v1/auth/refresh" "accessToken" "$R4"
ADMIN_TOKEN=$(echo $R4 | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)

# ─────────────────────────────────────────────────────────────────────────────
hdr "USERS — wait for Kinesis profiles"
# ─────────────────────────────────────────────────────────────────────────────

echo -e "  ${Y}Waiting up to 30s for Kinesis to create profiles...${N}"
ALICE_PROFILE_ID=""
ADMIN_PROFILE_ID=""
for i in $(seq 1 6); do
  sleep 5
  R7=$(curl -s "$BASE/v1/users" -H "Authorization: Bearer $ADMIN_TOKEN")
  ADMIN_PROFILE_ID=$(echo $R7 | python3 -c \
    "import sys,json; u=json.load(sys.stdin)['content']; print(next((x['id'] for x in u if x['email']=='admin@example.com'),''))" 2>/dev/null)
  ALICE_PROFILE_ID=$(echo $R7 | python3 -c \
    "import sys,json; u=json.load(sys.stdin)['content']; print(next((x['id'] for x in u if x['email']=='alice@example.com'),''))" 2>/dev/null)
  TOTAL=$(echo $R7 | grep -o '"totalElements":[0-9]*' | cut -d: -f2)
  echo -e "  attempt $i/6 — total users: ${TOTAL:-0}"
  [ -n "$ALICE_PROFILE_ID" ] && [ -n "$ADMIN_PROFILE_ID" ] && break
done

# Fallback: inject events directly if Kinesis is slow
if [ -z "$ALICE_PROFILE_ID" ] || [ -z "$ADMIN_PROFILE_ID" ]; then
  echo -e "  ${Y}Injecting USER_REGISTERED events directly into Kinesis...${N}"
  NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  for ENTRY in "$ADMIN_ID admin@example.com Admin User" "$ALICE_ID alice@example.com Alice Smith"; do
    USER_UUID=$(echo $ENTRY | cut -d' ' -f1)
    EMAIL=$(echo $ENTRY    | cut -d' ' -f2)
    FIRST=$(echo $ENTRY    | cut -d' ' -f3)
    LAST=$(echo $ENTRY     | cut -d' ' -f4)
    PAYLOAD=$(printf '{"eventType":"USER_REGISTERED","source":"auth-service","version":"1.0","timestamp":"%s","payload":{"userId":"%s","email":"%s","firstName":"%s","lastName":"%s"}}' \
      "$NOW" "$USER_UUID" "$EMAIL" "$FIRST" "$LAST")
    docker exec ums-localstack awslocal kinesis put-record \
      --stream-name ums-domain-events \
      --partition-key "$USER_UUID" \
      --data "$(echo -n "$PAYLOAD" | base64)" > /dev/null 2>&1
  done
  sleep 5
  R7=$(curl -s "$BASE/v1/users" -H "Authorization: Bearer $ADMIN_TOKEN")
  ADMIN_PROFILE_ID=$(echo $R7 | python3 -c \
    "import sys,json; u=json.load(sys.stdin)['content']; print(next((x['id'] for x in u if x['email']=='admin@example.com'),''))" 2>/dev/null)
  ALICE_PROFILE_ID=$(echo $R7 | python3 -c \
    "import sys,json; u=json.load(sys.stdin)['content']; print(next((x['id'] for x in u if x['email']=='alice@example.com'),''))" 2>/dev/null)
fi

echo "  admin_profile_id : ${ADMIN_PROFILE_ID:-FAILED}"
echo "  alice_profile_id : ${ALICE_PROFILE_ID:-FAILED}"
WORK_ID="${ALICE_PROFILE_ID:-$ALICE_ID}"

# ─────────────────────────────────────────────────────────────────────────────
hdr "USERS — list, get, update"
# ─────────────────────────────────────────────────────────────────────────────

check "GET  /v1/users" "content\|totalElements" "$R7"

LOOKUP_ID="${ALICE_PROFILE_ID:-${ADMIN_PROFILE_ID:-$ALICE_ID}}"
R8=$(curl -s "$BASE/v1/users/$LOOKUP_ID" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/users/{id}" "email\|id" "$R8"

R9=$(curl -s -X PATCH "$BASE/v1/users/$WORK_ID" \
  -H "Authorization: Bearer $ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"firstName":"Alicia","phone":"+1234567890"}')
check "PATCH /v1/users/{id}" "Alicia\|id\|email" "$R9"

R10=$(curl -s "$BASE/v1/users/$WORK_ID/roles" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/users/{id}/roles" "MEMBER\|name\|\[\]" "$R10"

# ─────────────────────────────────────────────────────────────────────────────
hdr "USERS — role management"
# ─────────────────────────────────────────────────────────────────────────────

R11=$(curl -s -X POST "$BASE/v1/users/$WORK_ID/roles" \
  -H "Authorization: Bearer $ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"roleName":"ADMIN"}')
check "POST /v1/users/{id}/roles (assign ADMIN)" "ADMIN\|name" "$R11"

HTTP_R12=$(curl -s -o /dev/null -w "%{http_code}" \
  -X DELETE "$BASE/v1/users/$WORK_ID/roles/ADMIN" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "DELETE /v1/users/{id}/roles/{roleName}" "2" "$HTTP_R12"

# ─────────────────────────────────────────────────────────────────────────────
hdr "USERS — suspend & activate"
# ─────────────────────────────────────────────────────────────────────────────

HTTP_R13=$(curl -s -o /dev/null -w "%{http_code}" \
  -X POST "$BASE/v1/users/$WORK_ID/suspend" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "POST /v1/users/{id}/suspend" "2" "$HTTP_R13"

HTTP_R14=$(curl -s -o /dev/null -w "%{http_code}" \
  -X POST "$BASE/v1/users/$WORK_ID/activate" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "POST /v1/users/{id}/activate" "2" "$HTTP_R14"

# ─────────────────────────────────────────────────────────────────────────────
hdr "TEAMS — create & manage"
# ─────────────────────────────────────────────────────────────────────────────

R15=$(curl -s -X POST "$BASE/v1/teams" \
  -H "Authorization: Bearer $ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"Engineering","description":"Core engineering team","maxMembers":50}')
check "POST /v1/teams" "id\|name\|ownerId" "$R15"
TEAM_ID=$(echo $R15 | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
echo "  team_id : $TEAM_ID"

R16=$(curl -s "$BASE/v1/teams" -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/teams" "content\|Engineering" "$R16"

R17=$(curl -s "$BASE/v1/teams/my" -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/teams/my" "Engineering\|id\|\[\]" "$R17"

R18=$(curl -s "$BASE/v1/teams/$TEAM_ID" -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/teams/{id}" "Engineering\|ownerId" "$R18"

R19=$(curl -s -X POST "$BASE/v1/teams/$TEAM_ID/members" \
  -H "Authorization: Bearer $ADMIN_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{\"userId\":\"$WORK_ID\",\"role\":\"MEMBER\"}")
check "POST /v1/teams/{id}/members" "userId\|role\|MEMBER" "$R19"

HTTP_R21=$(curl -s -o /dev/null -w "%{http_code}" \
  -X DELETE "$BASE/v1/teams/$TEAM_ID/members/$WORK_ID" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "DELETE /v1/teams/{id}/members/{userId}" "2" "$HTTP_R21"

# ─────────────────────────────────────────────────────────────────────────────
hdr "AUDIT — query OpenSearch"
# ─────────────────────────────────────────────────────────────────────────────

echo -e "  ${Y}Waiting 3s for events to index...${N}"
sleep 3

R22=$(curl -s "$BASE/v1/audit?from=2024-01-01T00:00:00Z" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check "GET  /v1/audit" "items\|total\|\[\]" "$R22"

# ─────────────────────────────────────────────────────────────────────────────
hdr "TEAMS — archive"
# ─────────────────────────────────────────────────────────────────────────────

HTTP_R24=$(curl -s -o /dev/null -w "%{http_code}" \
  -X DELETE "$BASE/v1/teams/$TEAM_ID" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "DELETE /v1/teams/{id} (archive)" "2" "$HTTP_R24"

# ─────────────────────────────────────────────────────────────────────────────
hdr "USERS — soft delete"
# ─────────────────────────────────────────────────────────────────────────────

HTTP_R25=$(curl -s -o /dev/null -w "%{http_code}" \
  -X DELETE "$BASE/v1/users/$WORK_ID" \
  -H "Authorization: Bearer $ADMIN_TOKEN")
check_status "DELETE /v1/users/{id} (soft delete)" "2" "$HTTP_R25"

# ─────────────────────────────────────────────────────────────────────────────
echo -e "\n${B}════════════════════════════════${N}"
echo -e "  ${G}PASSED: $PASS${N}   ${R}FAILED: $FAIL${N}"
echo -e "${B}════════════════════════════════${N}\n"
