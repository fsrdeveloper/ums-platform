# Team Service

Owns teams, memberships, and per-team roles.

## Responsibilities
- Team CRUD (create, get, list, archive)
- Membership management (add, remove, list members)
- Per-team role assignment (ADMIN, MEMBER, VIEWER)
- Capacity enforcement (max_members per team)

## Database schema
`teams.team_groups` — team definitions
`teams.team_members` — membership with role

## Events published to Kinesis
- `TEAM_CREATED`
- `TEAM_MEMBER_ADDED`
- `TEAM_MEMBER_REMOVED`

## API
- `GET  /v1/teams`
- `POST /v1/teams`
- `GET  /v1/teams/:id`
- `DELETE /v1/teams/:id`
- `GET  /v1/teams/:id/members`
- `POST /v1/teams/:id/members`
- `DELETE /v1/teams/:id/members/:userId`

## Run locally
```bash
docker compose up -d
mvn spring-boot:run
open http://localhost:8083/swagger-ui.html
```
