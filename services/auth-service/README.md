# Auth Service

Owns user credentials. Issues JWT tokens. Handles MFA.

## Responsibilities
- Registration and login
- JWT access tokens (15 min) + refresh tokens (30 days)  
- TOTP MFA setup and verification
- OAuth2 social login (Google, GitHub)
- Token blacklisting on logout via Redis
- Redis rate limiting — cluster-wide (10 req/min login)

## Database schema
`auth.credentials` — email, password_hash, mfa_secret, mfa_enabled
`auth.refresh_tokens` — token lifecycle

## Events published to Kinesis
- `USER_REGISTERED` — triggers user profile creation in User Service
- `USER_LOGGED_IN` — audit trail
- `MFA_ENABLED` — audit trail

## Run locally
```bash
docker compose up -d   # PostgreSQL + Redis + LocalStack
mvn spring-boot:run
open http://localhost:8081/swagger-ui.html
```

## Test
```bash
mvn verify   # unit + integration via Testcontainers + LocalStack
```
