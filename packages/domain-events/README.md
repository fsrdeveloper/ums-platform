# @ums/domain-events

Single source of truth for all domain event types published to Kinesis.

## Usage
```typescript
import type { DomainEvent, UserRegisteredPayload } from '@ums/domain-events';
```

## Consumers
- `lambdas/email-notification`
- `lambdas/audit-query`
- `apps/web` (React)
- `apps/mobile` (React Native)

## Event types
See `src/index.ts` for the complete list of EventType, payload interfaces,
and typed event constructors.

## Adding a new event
1. Add the EventType to the EventType union
2. Add a payload interface
3. Add a typed event alias
4. Run `npm run build` to regenerate declarations
5. Update the publishing service (Java) to use the same shape
