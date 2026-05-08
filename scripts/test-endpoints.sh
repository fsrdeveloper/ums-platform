#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# UMS Platform — Interactive endpoint tester
# Run: bash scripts/test-endpoints.sh
# Use UP/DOWN arrows to pick an endpoint, ENTER to run it
# ─────────────────────────────────────────────────────────────────────────────

BASE="http://localhost:8080"

# ── Colours ───────────────────────────────────────────────────────────────────
G='\033[0;32m'; R='\033[0;31m'; Y='\033[0;33m'
B='\033[0;34m'; C='\033[0;36m'; W='\033[1;37m'; N='\033[0m'

# ── State — persisted across calls within the session ─────────────────────────
TOKEN=""
REFRESH_TOKEN=""
USER_ID=""
ALICE_ID=""
ALICE_TOKEN=""
TEAM_ID=""

# ── Helpers ───────────────────────────────────────────────────────────────────
banner() {
  clear
  echo -e "${B}╔══════════════════════════════════════════════════════╗${N}"
  echo -e "${B}║${W}        UMS Platform — API Tester                     ${B}║${N}"
  echo -e "${B}╚══════════════════════════════════════════════════════╝${N}"
  echo -e "  base : ${C}$BASE${N}"
  echo -e "  token: ${C}${TOKEN:0:30}...${N}" 2>/dev/null || echo -e "  token: ${Y}(not set — register or login first)${N}"
  echo -e "  user : ${C}${USER_ID:-not set}${N}"
  echo -e "  alice: ${C}${ALICE_ID:-not set}${N}"
  echo -e "  team : ${C}${TEAM_ID:-not set}${N}"
  echo ""
}

pretty() {
  echo -e "\n${W}── Response ─────────────────────────────────────────${N}"
  if command -v jq &>/dev/null; then
    echo "$1" | jq . 2>/dev/null || echo "$1"
  else
    echo "$1"
  fi
  echo -e "${W}─────────────────────────────────────────────────────${N}"
}

pause() { echo -e "\n${Y}Press ENTER to continue...${N}"; read; }

run() {
  local label="$1" cmd="$2"
  echo -e "\n${C}▶  $label${N}"
  echo -e "${B}$cmd${N}\n"
  RESPONSE=$(eval "$cmd")
  pretty "$RESPONSE"
  echo "$RESPONSE"
}

# ── Endpoint functions ────────────────────────────────────────────────────────

do_register_admin() {
  banner
  echo -e "${W}POST /v1/auth/register — Register admin user${N}\n"
  RES=$(curl -s -X POST $BASE/v1/auth/register \
    -H "Content-Type: application/json" \
    -d '{"email":"admin@example.com","password":"SecurePass123!","firstName":"Admin","lastName":"User"}')
  pretty "$RES"
  TOKEN=$(echo $RES | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
  REFRESH_TOKEN=$(echo $RES | grep -o '"refreshToken":"[^"]*"' | cut -d'"' -f4)
  USER_ID=$(echo $RES | grep -o '"userId":"[^"]*"' | cut -d'"' -f4)
  [ -n "$TOKEN" ] && echo -e "\n${G}✓ TOKEN saved${N}" || echo -e "\n${R}✗ No token in response${N}"
  pause
}

do_register_alice() {
  banner
  echo -e "${W}POST /v1/auth/register — Register second user (Alice)${N}\n"
  RES=$(curl -s -X POST $BASE/v1/auth/register \
    -H "Content-Type: application/json" \
    -d '{"email":"alice@example.com","password":"SecurePass123!","firstName":"Alice","lastName":"Smith"}')
  pretty "$RES"
  ALICE_TOKEN=$(echo $RES | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
  ALICE_ID=$(echo $RES | grep -o '"userId":"[^"]*"' | cut -d'"' -f4)
  [ -n "$ALICE_ID" ] && echo -e "\n${G}✓ ALICE_ID saved: $ALICE_ID${N}" || echo -e "\n${R}✗ No userId in response${N}"
  pause
}

do_login() {
  banner
  echo -e "${W}POST /v1/auth/login${N}\n"
  echo -e "${Y}Login as: [1] seeded admin (admin@ums.local / Admin123!)  [2] custom  [ENTER=1]:${N} "
  read CHOICE
  if [[ "$CHOICE" == "2" ]]; then
    echo -e "${Y}Email:${N} "; read EMAIL
    echo -e "${Y}Password:${N} "; read -s PWD; echo
  else
    EMAIL="admin@ums.local"; PWD="Admin123!"
  fi
  RES=$(curl -s -X POST $BASE/v1/auth/login \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$EMAIL\",\"password\":\"$PWD\"}")
  pretty "$RES"
  TOKEN=$(echo $RES | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
  REFRESH_TOKEN=$(echo $RES | grep -o '"refreshToken":"[^"]*"' | cut -d'"' -f4)
  USER_ID=$(echo $RES | grep -o '"userId":"[^"]*"' | cut -d'"' -f4)
  [ -n "$TOKEN" ] && echo -e "\n${G}✓ TOKEN saved${N}" || echo -e "\n${R}✗ No token in response${N}"
  pause
}

do_refresh() {
  banner
  echo -e "${W}POST /v1/auth/refresh${N}\n"
  [ -z "$REFRESH_TOKEN" ] && echo -e "${R}No refresh token — login first${N}" && pause && return
  RES=$(curl -s -X POST $BASE/v1/auth/refresh \
    -H "Content-Type: application/json" \
    -d "{\"refreshToken\":\"$REFRESH_TOKEN\"}")
  pretty "$RES"
  TOKEN=$(echo $RES | grep -o '"accessToken":"[^"]*"' | cut -d'"' -f4)
  REFRESH_TOKEN=$(echo $RES | grep -o '"refreshToken":"[^"]*"' | cut -d'"' -f4)
  [ -n "$TOKEN" ] && echo -e "\n${G}✓ TOKEN rotated${N}"
  pause
}

do_logout() {
  banner
  echo -e "${W}POST /v1/auth/logout — Blacklists token in Redis${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s -o /dev/null -w "%{http_code}" -X POST $BASE/v1/auth/logout \
    -H "Authorization: Bearer $TOKEN")
  echo -e "HTTP status: ${G}$RES${N}"
  echo -e "\n${Y}Token is now blacklisted — next request with it will return 401${N}"
  TOKEN=""
  pause
}

do_jwks() {
  banner
  echo -e "${W}GET /.well-known/jwks.json — Public keys for JWT verification${N}\n"
  RES=$(curl -s $BASE/.well-known/jwks.json)
  pretty "$RES"
  pause
}

do_mfa_setup() {
  banner
  echo -e "${W}POST /v1/auth/mfa/setup — Generate TOTP secret${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s -X POST $BASE/v1/auth/mfa/setup \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_list_users() {
  banner
  echo -e "${W}GET /v1/users — Paginated user list${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s "$BASE/v1/users?page=0&size=10" \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_get_user() {
  banner
  echo -e "${W}GET /v1/users/{id}${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using USER_ID: ${C}${USER_ID:-not set}${N}"
  echo -e "${Y}Press ENTER to use saved ID, or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$USER_ID}"
  [ -z "$ID" ] && echo -e "${R}No user ID${N}" && pause && return
  RES=$(curl -s $BASE/v1/users/$ID \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_patch_user() {
  banner
  echo -e "${W}PATCH /v1/users/{id} — Update user fields${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER to use Alice's ID, or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  [ -z "$ID" ] && echo -e "${R}No user ID${N}" && pause && return
  RES=$(curl -s -X PATCH $BASE/v1/users/$ID \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{"firstName":"Alicia","phone":"+1234567890"}')
  pretty "$RES"
  pause
}

do_list_roles() {
  banner
  echo -e "${W}GET /v1/users/{id}/roles${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  RES=$(curl -s $BASE/v1/users/$ID/roles \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_assign_role() {
  banner
  echo -e "${W}POST /v1/users/{id}/roles — Assign role (ADMIN/MEMBER/VIEWER)${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  RES=$(curl -s -X POST $BASE/v1/users/$ID/roles \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{"roleName":"ADMIN"}')
  pretty "$RES"
  pause
}

do_revoke_role() {
  banner
  echo -e "${W}DELETE /v1/users/{id}/roles/{roleName}${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE $BASE/v1/users/$ID/roles/ADMIN \
    -H "Authorization: Bearer $TOKEN")
  echo -e "HTTP status: ${G}$STATUS${N}"
  pause
}

do_suspend_user() {
  banner
  echo -e "${W}POST /v1/users/{id}/suspend${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  RES=$(curl -s -X POST $BASE/v1/users/$ID/suspend \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_activate_user() {
  banner
  echo -e "${W}POST /v1/users/{id}/activate${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  RES=$(curl -s -X POST $BASE/v1/users/$ID/activate \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_delete_user() {
  banner
  echo -e "${W}DELETE /v1/users/{id} — Soft delete (status → DELETED)${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using ALICE_ID: ${C}${ALICE_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$ALICE_ID}"
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE $BASE/v1/users/$ID \
    -H "Authorization: Bearer $TOKEN")
  echo -e "HTTP status: ${G}$STATUS${N}"
  pause
}

do_create_user_admin() {
  banner
  echo -e "${W}POST /v1/users — Create user directly (admin only)${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s -X POST $BASE/v1/users \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{"email":"bob@example.com","firstName":"Bob","lastName":"Jones","role":"MEMBER"}')
  pretty "$RES"
  pause
}

do_list_teams() {
  banner
  echo -e "${W}GET /v1/teams — All active teams (paginated)${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s "$BASE/v1/teams?page=0&size=10" \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_my_teams() {
  banner
  echo -e "${W}GET /v1/teams/my — Teams the current user belongs to${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s $BASE/v1/teams/my \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_create_team() {
  banner
  echo -e "${W}POST /v1/teams — Create a new team${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  RES=$(curl -s -X POST $BASE/v1/teams \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d '{"name":"Engineering","description":"Core engineering team","maxMembers":50}')
  pretty "$RES"
  TEAM_ID=$(echo $RES | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
  [ -n "$TEAM_ID" ] && echo -e "\n${G}✓ TEAM_ID saved: $TEAM_ID${N}"
  pause
}

do_get_team() {
  banner
  echo -e "${W}GET /v1/teams/{id}${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using TEAM_ID: ${C}${TEAM_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$TEAM_ID}"
  [ -z "$ID" ] && echo -e "${R}No team ID${N}" && pause && return
  RES=$(curl -s $BASE/v1/teams/$ID \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_add_member() {
  banner
  echo -e "${W}POST /v1/teams/{id}/members — Add member to team${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  [ -z "$TEAM_ID" ] && echo -e "${R}No team ID — create a team first${N}" && pause && return
  [ -z "$ALICE_ID" ] && echo -e "${R}No alice ID — register Alice first${N}" && pause && return
  RES=$(curl -s -X POST $BASE/v1/teams/$TEAM_ID/members \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"userId\":\"$ALICE_ID\",\"role\":\"MEMBER\"}")
  pretty "$RES"
  pause
}

do_list_members() {
  banner
  echo -e "${W}GET /v1/teams/{id}/members${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using TEAM_ID: ${C}${TEAM_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$TEAM_ID}"
  [ -z "$ID" ] && echo -e "${R}No team ID${N}" && pause && return
  RES=$(curl -s $BASE/v1/teams/$ID/members \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_remove_member() {
  banner
  echo -e "${W}DELETE /v1/teams/{id}/members/{userId}${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  [ -z "$TEAM_ID" ] && echo -e "${R}No team ID${N}" && pause && return
  [ -z "$ALICE_ID" ] && echo -e "${R}No alice ID${N}" && pause && return
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" \
    -X DELETE $BASE/v1/teams/$TEAM_ID/members/$ALICE_ID \
    -H "Authorization: Bearer $TOKEN")
  echo -e "HTTP status: ${G}$STATUS${N}"
  pause
}

do_archive_team() {
  banner
  echo -e "${W}DELETE /v1/teams/{id} — Archive team (status → ARCHIVED)${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "Using TEAM_ID: ${C}${TEAM_ID:-not set}${N}"
  echo -e "${Y}Press ENTER or type a different UUID:${N} "
  read INPUT
  ID="${INPUT:-$TEAM_ID}"
  [ -z "$ID" ] && echo -e "${R}No team ID${N}" && pause && return
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE $BASE/v1/teams/$ID \
    -H "Authorization: Bearer $TOKEN")
  echo -e "HTTP status: ${G}$STATUS${N}"
  pause
}

do_audit() {
  banner
  echo -e "${W}GET /v1/audit — Query OpenSearch audit log${N}\n"
  [ -z "$TOKEN" ] && echo -e "${R}No token — login first${N}" && pause && return
  echo -e "${Y}Date filter (ENTER for 2024-01-01, or type ISO date like 2026-05-01T00:00:00Z):${N} "
  read DATE
  DATE="${DATE:-2024-01-01T00:00:00Z}"
  RES=$(curl -s "$BASE/v1/audit?from=$DATE&size=10" \
    -H "Authorization: Bearer $TOKEN")
  pretty "$RES"
  pause
}

do_redis_check() {
  banner
  echo -e "${W}Redis — inspect keys (requires docker)${N}\n"
  echo -e "${C}Rate limiting keys:${N}"
  docker exec ums-redis redis-cli KEYS "rate:*" 2>/dev/null || echo "  (docker exec failed — is Redis running?)"
  echo -e "\n${C}Blacklisted tokens:${N}"
  docker exec ums-redis redis-cli KEYS "token:blacklist:*" 2>/dev/null
  echo -e "\n${C}All keys count:${N}"
  docker exec ums-redis redis-cli DBSIZE 2>/dev/null
  pause
}

do_set_token() {
  banner
  echo -e "${W}Set token manually${N}\n"
  echo -e "${Y}Paste your Bearer token:${N} "
  read INPUT
  [ -n "$INPUT" ] && TOKEN="$INPUT" && echo -e "${G}✓ Token set${N}"
  pause
}

# ── Menu ──────────────────────────────────────────────────────────────────────
ITEMS=(
  "── AUTH ─────────────────────────────────"
  "1.  POST /v1/auth/register       (admin@example.com)"
  "2.  POST /v1/auth/register       (alice@example.com)"
  "3.  POST /v1/auth/login"
  "4.  POST /v1/auth/refresh"
  "5.  POST /v1/auth/logout         (blacklists token)"
  "6.  GET  /.well-known/jwks.json"
  "7.  POST /v1/auth/mfa/setup"
  "── USERS ────────────────────────────────"
  "8.  GET  /v1/users               (list)"
  "9.  POST /v1/users               (admin create)"
  "10. GET  /v1/users/{id}"
  "11. PATCH /v1/users/{id}         (update)"
  "12. GET  /v1/users/{id}/roles"
  "13. POST /v1/users/{id}/roles    (assign ADMIN)"
  "14. DELETE /v1/users/{id}/roles  (revoke ADMIN)"
  "15. POST /v1/users/{id}/suspend"
  "16. POST /v1/users/{id}/activate"
  "17. DELETE /v1/users/{id}        (soft delete)"
  "── TEAMS ────────────────────────────────"
  "18. GET  /v1/teams               (list)"
  "19. GET  /v1/teams/my"
  "20. POST /v1/teams               (create)"
  "21. GET  /v1/teams/{id}"
  "22. POST /v1/teams/{id}/members  (add Alice)"
  "23. GET  /v1/teams/{id}/members  (list)"
  "24. DELETE /v1/teams/{id}/members (remove Alice)"
  "25. DELETE /v1/teams/{id}        (archive)"
  "── AUDIT ────────────────────────────────"
  "26. GET  /v1/audit               (OpenSearch query)"
  "── TOOLS ────────────────────────────────"
  "27. Inspect Redis keys"
  "28. Set token manually"
  "q.  Quit"
)

DISPATCH=(
  ""                    # placeholder for separator
  do_register_admin     # 1
  do_register_alice     # 2
  do_login              # 3
  do_refresh            # 4
  do_logout             # 5
  do_jwks               # 6
  do_mfa_setup          # 7
  ""                    # separator
  do_list_users         # 8
  do_create_user_admin  # 9
  do_get_user           # 10
  do_patch_user         # 11
  do_list_roles         # 12
  do_assign_role        # 13
  do_revoke_role        # 14
  do_suspend_user       # 15
  do_activate_user      # 16
  do_delete_user        # 17
  ""                    # separator
  do_list_teams         # 18
  do_my_teams           # 19
  do_create_team        # 20
  do_get_team           # 21
  do_add_member         # 22
  do_list_members       # 23
  do_remove_member      # 24
  do_archive_team       # 25
  ""                    # separator
  do_audit              # 26
  ""                    # separator
  do_redis_check        # 27
  do_set_token          # 28
)

SEL=1
while true; do
  banner
  echo -e "${W}Use UP/DOWN arrows + ENTER, or type a number:${N}\n"

  for i in "${!ITEMS[@]}"; do
    item="${ITEMS[$i]}"
    if [[ "$item" == ──* ]]; then
      echo -e "  ${Y}$item${N}"
    elif [ "$i" -eq "$SEL" ]; then
      echo -e "  ${G}▶ $item${N}"
    else
      echo -e "    $item"
    fi
  done

  # Read input
  IFS= read -rsn1 KEY
  if [[ "$KEY" == $'\x1b' ]]; then
    read -rsn2 REST
    case "$REST" in
      "[A") # UP
        ((SEL--))
        while [[ "${ITEMS[$SEL]}" == ──* ]] || [[ -z "${ITEMS[$SEL]}" ]]; do ((SEL--)); done
        [[ $SEL -lt 1 ]] && SEL=1
        ;;
      "[B") # DOWN
        ((SEL++))
        while [[ "${ITEMS[$SEL]}" == ──* ]] || [[ -z "${ITEMS[$SEL]}" ]]; do ((SEL++)); done
        [[ $SEL -ge ${#ITEMS[@]} ]] && SEL=$(( ${#ITEMS[@]} - 1 ))
        ;;
    esac
  elif [[ "$KEY" == "" ]]; then   # ENTER
    fn="${DISPATCH[$SEL]}"
    [[ -n "$fn" ]] && $fn
  elif [[ "$KEY" == "q" || "$KEY" == "Q" ]]; then
    echo -e "\n${G}Bye!${N}\n"
    exit 0
  elif [[ "$KEY" =~ ^[0-9]$ ]]; then
    # Handle number input (wait for more digits)
    NUM="$KEY"
    read -rsn1 -t 0.3 NEXT && NUM="$NUM$NEXT"
    # Find matching item
    for i in "${!ITEMS[@]}"; do
      if [[ "${ITEMS[$i]}" =~ ^"$NUM." ]]; then
        SEL=$i
        fn="${DISPATCH[$SEL]}"
        [[ -n "$fn" ]] && $fn
        break
      fi
    done
  fi
done
