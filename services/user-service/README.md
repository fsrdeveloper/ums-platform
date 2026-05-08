# User Service

Owns user profiles, roles, and permissions.

## Responsibilities
- User profile CRUD (firstName, lastName, phone, avatarUrl)
- Role assignment and revocation (ADMIN, MEMBER, VIEWER)
- User status management (ACTIVE, SUSPENDED, DELETED)
- Listens to Auth Service events to create profiles automatically

## Database
Schema: `users` on shared RDS instance
Tables: `user_profiles`, `roles`, `permissions`, `user_roles`, `role_permissions`

## Kinesis events consumed
- `USER_REGISTERED` → creates user_profiles record
- `USER_SUSPENDED` → sets status = SUSPENDED
- `USER_DELETED` → sets status = DELETED

## Kinesis events published
- `USER_UPDATED`, `USER_DELETED`, `USER_SUSPENDED`
- `ROLE_ASSIGNED`, `ROLE_REVOKED`

## API
- `GET /v1/users` — paginated list with search
- `POST /v1/users`
- `GET /v1/users/:id`
- `PATCH /v1/users/:id`
- `DELETE /v1/users/:id`
- `POST /v1/users/:id/roles`
- `DELETE /v1/users/:id/roles/:roleName`
- `POST /v1/users/:id/suspend`
- `POST /v1/users/:id/activate`

## Local development
```bash
docker compose up -d
mvn spring-boot:run
open http://localhost:8082/swagger-ui.html
```
