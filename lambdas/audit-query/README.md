# Audit Query Lambda

TypeScript Lambda behind API Gateway HTTP API.
Proxies compliance audit queries to OpenSearch.

Replaces what would have been a full Audit Service microservice.
Firehose handles all persistence — this Lambda only handles querying.

## API
`GET /v1/audit?userId=&eventType=&from=&to=&page=&size=`

Requires Bearer JWT with ROLE_ADMIN.

## Why Lambda not microservice?
One GET endpoint with no persistent state and no writes
does not justify a Spring Boot service on EKS with its own
Dockerfile, K8s deployment, HPA, PDB, CI/CD pipeline, and IRSA role.

## Development
```bash
npm install
npm test
npm run build
```
