# UMS Platform API

The UMS platform exposes three versioned REST APIs — Auth, User, and Team — all behind a single gateway. You call **one base URL** regardless of which service you need.

**Hosted API documentation:** [https://user-system-management.redocly.app](https://user-system-management.redocly.app)

## Auth Service

Handles everything identity-related: registration, login, JWT tokens, MFA setup, and the JWKS endpoint for token verification.

Start here. You need a token from this API before you can call anything else.

```bash
curl -X POST http://localhost:8080/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email": "alice@example.com", "password": "SecurePass123!"}'
```

The response includes an `accessToken` (15-minute JWT) and a `refreshToken` (30 days). Pass the access token as `Authorization: Bearer <token>` on every subsequent request.

## User Service

Manages user profiles, roles, and account status. Profiles are created **asynchronously** — after `POST /v1/auth/register` returns, the User Service picks up a `USER_REGISTERED` event from Kinesis and creates the profile within a few seconds.

Role assignment lives here too. Assigning `ADMIN` to a user takes effect on their next login — the JWT embeds permissions at issuance, not at request time.

## Team Service

Teams are first-class objects. Every team has an owner and a member list, each member carrying their own **per-team role** — a user can be `ADMIN` in one team and `MEMBER` in another, independent of their global platform role.

```bash
curl -X POST http://localhost:8080/v1/teams \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name": "Platform Engineering", "maxMembers": 25}'
```

## Running locally

Clone the repo and start the full stack — PostgreSQL, Redis, LocalStack (Kinesis, S3), OpenSearch, and Jaeger. No cloud account needed.

```bash
git clone https://github.com/org/ums-platform
cd ums-platform
docker compose up -d
./scripts/db-migrate.sh
```

API docs and tools available once running:

| URL | What it is |
|-----|-----------|
| `http://localhost:8080/v1` | API Gateway — all requests go here |
| `http://localhost:8080/swagger-ui.html` | Swagger UI |
| [user-system-management.redocly.app](https://user-system-management.redocly.app) | Hosted API portal (Redocly) |
| `http://localhost:16686` | Jaeger distributed tracing |

## Running without any services

Use the Redocly mock server. It returns the example values from the specs — no Docker required.

```bash
cd docs/api
npm install
npm run mock
```

All three APIs respond on `http://localhost:8080`.
