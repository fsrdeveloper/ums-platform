# Email Notification Lambda

TypeScript Lambda triggered by Kinesis Data Streams.
Sends transactional emails via AWS SES.

## Events handled
- `USER_REGISTERED` → welcome email
- `USER_SUSPENDED` → suspension notice

## Key design decisions
- Partial batch failure response — only failed records retried
- Malformed records skipped without retry (unrecoverable)
- Concurrent processing via Promise.allSettled
- DLQ for permanently failed records
- ARM64 (Graviton2) for ~20% cost reduction
- AWS Lambda Powertools for structured logging, metrics, X-Ray

## Development
```bash
npm install
npm test
npm run build   # esbuild bundles to dist/index.js (~80KB)
```
