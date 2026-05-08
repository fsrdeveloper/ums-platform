# Running the UMS Platform

This guide covers running the full platform locally, running individual services,
and deploying to AWS. Read it top to bottom the first time.

---

## Prerequisites

Install these before anything else.

| Tool | Version | Install |
|---|---|---|
| Java | 21 | `sdk install java 21-tem` via [SDKMAN](https://sdkman.io) |
| Maven | 3.9+ | `sdk install maven` |
| Node.js | 20+ | [nvm](https://github.com/nvm-sh/nvm): `nvm install 20 && nvm use 20` |
| Docker Desktop | Latest | [docker.com/products/docker-desktop](https://docker.com/products/docker-desktop) |
| AWS CLI | v2 | `brew install awscli` |
| Terraform | 1.7+ | `brew install terraform` |
| kubectl | Latest | `brew install kubectl` |

Verify everything is installed:

```bash
java --version           # openjdk 21.x.x
mvn --version            # Apache Maven 3.x.x
node --version           # v20.x.x
docker --version         # Docker version 25.x.x
aws --version            # aws-cli/2.x.x
terraform --version      # Terraform v1.7.x
kubectl version --client # Client Version: v1.x.x
```

Docker Desktop must be running before any of the steps below.

---

## What runs where (local vs production)

| AWS service (production) | Local replacement |
|---|---|
| RDS PostgreSQL | postgres:16-alpine |
| ElastiCache Redis | redis:7-alpine |
| Kinesis Data Streams | LocalStack (free tier) |
| S3 | LocalStack (free tier) |
| OpenSearch | opensearchproject/opensearch |
| EKS | Docker containers |
| Secrets Manager | Environment variables |

---

## Option A — Full platform via Docker Compose (recommended)

The fastest way to get everything running. One command starts all 8 containers.

```bash
# Clone the repo
git clone https://github.com/fsrdeveloper/ums-platform
cd ums-platform

# Build all Java services and start everything
docker compose up --build

# Or run in the background
docker compose up --build -d
```

The first build takes **5–8 minutes** — Maven downloads all dependencies inside
the containers. Every subsequent start takes **30–60 seconds**.

Services start in this order (enforced by `depends_on`):

```
1. postgres       → PostgreSQL (all three schemas)
2. redis          → Redis (sessions, cache, rate limiting)
3. localstack     → Kinesis + S3 emulation
4. opensearch     → Audit log search
5. auth-service   → Waits for postgres + redis + localstack
6. user-service   → Waits for auth-service to be healthy
7. team-service   → Waits for postgres + redis + localstack
8. api-gateway    → Waits for all three services
```

Verify everything is up:

```bash
docker compose ps

---

## Option B — Run services locally (Java on host)

Use this when you want faster iteration on a single service — edit, save, reload
without waiting for a Docker rebuild.

### Step 1 — Clone and build shared packages

```bash
git clone https://github.com/fsrdeveloper/ums-platform
cd ums-platform

cd packages/domain-events
npm run build
cd ../..
```

### Step 2 — Start infrastructure for each service

Each service has its own `docker-compose.yml` for its dependencies.
Open a separate terminal for each.

```bash
# Auth Service deps: PostgreSQL :5432, Redis :6379, LocalStack :4566
cd services/auth-service && docker compose up -d

# User Service deps: PostgreSQL :5433, Redis :6380, LocalStack :4567
cd services/user-service && docker compose up -d

# Team Service deps: PostgreSQL :5434, Redis :6381, LocalStack :4568
cd services/team-service && docker compose up -d
```

Wait for all containers to show `healthy` or `running`:

```bash
docker compose ps
```

### Step 3 — Run the Java services

Each service needs its own terminal. Wait for the `Started ...Application` log
before starting the next one.

```bash
# Terminal 1
cd services/auth-service && mvn spring-boot:run
# → Started AuthServiceApplication in X.XXX seconds → http://localhost:8081

# Terminal 2
cd services/user-service && mvn spring-boot:run
# → Started UserServiceApplication in X.XXX seconds → http://localhost:8082

# Terminal 3
cd services/team-service && mvn spring-boot:run
# → Started TeamServiceApplication in X.XXX seconds → http://localhost:8083

# Terminal 4
cd services/api-gateway && mvn spring-boot:run
# → Started GatewayApplication in X.XXX seconds → http://localhost:8080
```

All traffic goes through the gateway. You do not need to call services directly.

---

## Quick start — register a user and log in

```bash
# 1. Register
curl -s -X POST http://localhost:8080/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"SecurePass123!","firstName":"Admin","lastName":"User"}' \
  | jq .

# 2. Log in — copy the accessToken from the response
curl -s -X POST http://localhost:8080/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@example.com","password":"SecurePass123!"}' \
  | jq .

# 3. Set token
TOKEN="eyJhbGci..."

# 4. List users
curl -s http://localhost:8080/v1/users \
  -H "Authorization: Bearer $TOKEN" | jq .

# 5. Create a team
curl -s -X POST http://localhost:8080/v1/teams \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name":"Engineering","description":"Core engineering team"}' \
  | jq .
```

---

## API documentation (local)

Once services are running, Swagger UI is available per service:

| Service | Swagger UI | OpenAPI JSON |
|---|---|---|
| Auth Service | http://localhost:8081/swagger-ui.html | http://localhost:8081/api-docs |
| User Service | http://localhost:8082/swagger-ui.html | http://localhost:8082/api-docs |
| Team Service | http://localhost:8083/swagger-ui.html | http://localhost:8083/api-docs |

Hosted API portal: **https://user-system-management.redocly.app**

---

## Running tests

### Java services — unit + integration

Integration tests use **Testcontainers** (real PostgreSQL) and **LocalStack**
(Kinesis). Docker must be running.

```bash
cd services/auth-service  && mvn verify
cd services/user-service  && mvn verify
cd services/team-service  && mvn verify

# Unit tests only (faster)
mvn test -Dskip.integration.tests=true
```

### TypeScript lambdas

```bash
cd packages/domain-events && npm run build

cd lambdas/audit-query    && npm install && npm test
```

### All packages at once (Turborepo)

```bash
npm run test       # all TypeScript tests in dependency order
npm run build      # all TypeScript packages
npm run typecheck  # TypeScript check with no compilation
```

---

## Troubleshooting

**Port already in use**
```bash
lsof -i :8081   # find the process
kill -9 <PID>
# or
docker compose down
```

**Cannot connect to Docker** — Start Docker Desktop and wait 30 seconds.

**"MEMBER role not found" on registration** — Flyway migration failed. Fix:
```bash
docker compose down -v   # -v removes volumes, destroys local data
docker compose up -d
mvn spring-boot:run
```

**LocalStack connection refused** — LocalStack takes 20–30 seconds to be ready.
Check it: `curl http://localhost:4566/_localstack/health`

**User profile not appearing after registration** — This is expected. The Auth
Service publishes `USER_REGISTERED` to Kinesis. The User Service picks it up
asynchronously. Wait 2–3 seconds and retry `GET /v1/users`.

**Java build fails with "could not find artifact"**
```bash
mvn dependency:resolve
mvn clean install -DskipTests
```

---

## Option C — Deploy to AWS (staging)

### Prerequisites

1. AWS account with admin access
2. S3 bucket for Terraform state: `ums-terraform-state`
3. DynamoDB table for state locking: `ums-terraform-locks`
4. GitHub secrets configured:
   - `AWS_DEPLOY_ROLE_ARN` — staging deploys (OIDC)
   - `AWS_PROD_DEPLOY_ROLE_ARN` — production deploys
   - `AWS_PLAN_ROLE_ARN` — Terraform plan (read-only)
   - `REDOCLY_API_KEY` — API docs publishing

### Step 1 — Bootstrap infrastructure

```bash
cd terraform/environments/staging
terraform init
terraform plan    # read carefully
terraform apply   # ~15–20 minutes first time
```

Creates: VPC, EKS, RDS Aurora Multi-AZ, ElastiCache, OpenSearch, Kinesis + Firehose,
ECR, Secrets Manager, IRSA roles.

### Step 2 — Configure kubectl

```bash
aws eks update-kubeconfig --name ums-eks-staging --region us-east-1
kubectl get nodes   # should show 2 nodes in Ready state
```

### Step 3 — Install cluster add-ons

```bash
helm repo add external-secrets https://charts.external-secrets.io
helm install external-secrets external-secrets/external-secrets \
  -n external-secrets --create-namespace

kubectl apply -f services/k8s/external-secrets-store.yaml
kubectl create namespace monitoring
kubectl apply -f services/k8s/adot-collector.yaml
```

### Step 4 — Populate secrets

```bash
aws secretsmanager put-secret-value \
  --secret-id ums/auth-service/staging \
  --secret-string '{
    "db-url":       "jdbc:postgresql://<RDS_ENDPOINT>:5432/ums",
    "db-user":      "ums_admin",
    "db-password":  "<from RDS master secret>",
    "redis-host":   "<REDIS_ENDPOINT>",
    "redis-password": "<from ElastiCache auth token>",
    "jwt-secret":   "<openssl rand -base64 64>"
  }'
```

Get endpoints: `terraform output rds_endpoint` and `terraform output redis_endpoint`

### Step 5 — Deploy

```bash
git push origin main          # auto-deploys to staging
kubectl get pods -n ums-staging -w
```

### Step 6 — Deploy to production

```bash
git tag auth-service/v1.0.0
git push origin auth-service/v1.0.0
# Requires manual approval in GitHub Actions before deploying
```

---

## Environment variables reference

### Auth Service

| Variable | Default | Description |
|---|---|---|
| `DB_URL` | `jdbc:postgresql://localhost:5432/ums_auth` | PostgreSQL connection URL |
| `DB_USER` | `ums` | Database username |
| `DB_PASSWORD` | `ums` | Database password |
| `REDIS_HOST` | `localhost` | Redis hostname |
| `REDIS_PORT` | `6379` | Redis port |
| `REDIS_PASSWORD` | _(empty)_ | Required in production |
| `JWT_SECRET` | `change-me-...` | **Must change in production** — min 32 chars |
| `AWS_REGION` | `us-east-1` | AWS region |
| `KINESIS_STREAM_NAME` | `ums-domain-events` | Kinesis stream name |
| `AWS_ENDPOINT_URL` | _(not set)_ | LocalStack override: `http://localhost:4566` |

### User Service

Same as Auth Service plus:

| Variable | Default | Description |
|---|---|---|
| `DB_URL` | `jdbc:postgresql://localhost:5433/ums_users` | Note: port 5433 locally |

### Team Service

Same pattern, port 5434 for PostgreSQL locally.

---

## Ports reference

| Service | Port |
|---|---|
| API Gateway | 8080 |
| Auth Service | 8081 |
| User Service | 8082 |
| Team Service | 8083 |
| PostgreSQL (auth) | 5432 |
| PostgreSQL (user) | 5433 |
| PostgreSQL (team) | 5434 |
| Redis (auth) | 6379 |
| Redis (user) | 6380 |
| Redis (team) | 6381 |
| LocalStack (auth) | 4566 |
| LocalStack (user) | 4567 |
| LocalStack (team) | 4568 |
| OpenSearch | 9200 |
| Jaeger UI | 16686 |

---

## Development workflow

```
1. Make your change
2. Write or update tests
3. Run tests locally:    mvn verify  (Java)  or  npm test  (TypeScript)
4. Open a PR
5. CI runs:              tests + lint + Trivy + OWASP
6. Get 2 approvals
7. Merge to main         → auto-deploys to staging
8. Verify staging
9. Tag for production when ready
```

The golden rule: **if it works on your machine but not in CI, the CI is right.**

---

## Debugging tips

### See why user profiles aren't created (Kinesis pipeline)
```bash
# Check if auth-service published events
docker logs ums-auth-service | grep -E "Kinesis|circuit|USER_REGISTERED|OPEN|dropping|Published"

# Check if user-service consumed them  
docker logs ums-user-service | grep -E "Kinesis|profile|CREATED|ERROR" | tail -30

# Check LocalStack received the records
docker exec ums-localstack awslocal kinesis get-records \
  --shard-iterator $(docker exec ums-localstack awslocal kinesis get-shard-iterator \
    --stream-name ums-domain-events \
    --shard-id shardId-000000000000 \
    --shard-iterator-type TRIM_HORIZON \
    --query ShardIterator --output text) \
  --query 'Records[*].Data' --output text \
  | base64 -d 2>/dev/null | python3 -m json.tool
```

### See full stack trace for 500 errors
```bash
docker logs ums-user-service 2>&1 | grep -A 20 "Unhandled exception"
docker logs ums-auth-service 2>&1 | grep -A 20 "Unhandled exception"
```

### Manually trigger a profile creation (if Kinesis is stuck)
```bash
# Get the auth user ID from a register response, then inject the event directly
docker exec ums-localstack awslocal kinesis put-record \
  --stream-name ums-domain-events \
  --partition-key test \
  --data "$(echo '{"eventType":"USER_REGISTERED","source":"auth-service","version":"1.0","timestamp":"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'","payload":{"userId":"REPLACE_WITH_AUTH_ID","email":"admin@example.com","firstName":"Admin","lastName":"User"}}' | base64)"
```
