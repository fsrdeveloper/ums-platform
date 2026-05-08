# UMS Platform — API Documentation & Mock Server

Three OpenAPI 3.1 specs, one Redocly config, zero running services needed.

## Quick start

```bash
cd docs/api
npm install
```

### Preview docs (live reload)
```bash
npm run docs          # all three APIs, auto-select port
npm run docs:auth     # Auth Service only  → http://localhost:8091
npm run docs:users    # User Service only  → http://localhost:8092
npm run docs:teams    # Team Service only  → http://localhost:8093
```

### Run mock server (no real services needed)
```bash
npm run mock          # all three merged on :8080
```

The mock server reads the `example` values from each operation and returns
them as real HTTP responses. You can hit it with curl or Postman immediately:

```bash
# Register (returns mocked JWT)
curl -s -X POST http://localhost:8080/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"alice@example.com","password":"pass","firstName":"Alice","lastName":"Smith"}' \
  | jq .

# List users (returns mocked paginated list)
curl -s http://localhost:8080/v1/users \
  -H "Authorization: Bearer mock_token" \
  | jq .content[].email

# Create team
curl -s -X POST http://localhost:8080/v1/teams \
  -H "Authorization: Bearer mock_token" \
  -H "Content-Type: application/json" \
  -d '{"name":"Backend Squad","description":"Core services"}' \
  | jq .

# JWKS endpoint
curl -s http://localhost:8080/.well-known/jwks.json | jq .
```

### Run separate mocks per service (matches docker compose ports)
```bash
npm run mock:auth     # → http://localhost:8081
npm run mock:users    # → http://localhost:8082
npm run mock:teams    # → http://localhost:8083
```

Use these when you want to run one real service and mock the others.

### Lint specs
```bash
npm run lint
```

Fails on missing `summary`, warns on missing `description` and `tag-description`.

### Build static HTML docs
```bash
npm run build
# Output: dist/auth.html, dist/user.html, dist/team.html
```

### Bundle specs (for sharing / importing)
```bash
npm run bundle
# Output: dist/auth-bundled.yaml, dist/user-bundled.yaml, dist/team-bundled.yaml
```

---

## File structure

```
docs/api/
├── redocly.yaml              # Redocly config (lint rules, theme, mock port)
├── package.json              # npm scripts
├── README.md                 # this file
└── openapi/
    ├── auth-service.yaml     # Auth: register · login · JWT · MFA · JWKS
    ├── user-service.yaml     # Users: CRUD · roles · suspend/activate
    └── team-service.yaml     # Teams: create · membership · per-team roles
```

---

## Mock vs real services

| Scenario | Command |
|----------|---------|
| No services at all | `npm run mock` — everything mocked on :8080 |
| Auth real, rest mocked | Start auth-service via docker compose, run `npm run mock:users && npm run mock:teams` |
| All real (docker compose) | `docker compose up` — skip mock entirely, use :8080 gateway |

---

## Example values used in mocks

The specs ship with realistic example data:

| User | Role | UUID |
|------|------|------|
| `alice@example.com` | MEMBER | `55e8afa7-edad-440b-a444-de5179e00525` |
| `admin@example.com` | ADMIN (MFA on) | `f47ac10b-58cc-4372-a567-0e02b2c3d479` |
| `bob@example.com`   | MEMBER | `c2d3e4f5-a6b7-4c8d-9e0f-1a2b3c4d5e6f` |

| Team | UUID |
|------|------|
| Platform Engineering | `d4e5f6a7-b8c9-4d0e-af1b-2c3d4e5f6a7b` |
| Product Design       | `e5f6a7b8-c9d0-4e1f-b02c-3d4e5f6a7b8c` |
