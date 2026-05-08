#!/bin/bash
# db-migrate.sh — runs Flyway migrations for local development
# In production, migrations run automatically on Spring Boot startup.
# Locally this script is provided as a convenience, but docker compose up
# already triggers Flyway on each service startup.

echo "Note: Flyway migrations run automatically when services start."
echo "This script is provided for manual/CI use only."
echo ""
echo "To run migrations manually against local PostgreSQL:"
echo "  docker exec ums-postgres psql -U ums -d ums -c '\dn'"
echo ""
echo "Services apply their own migrations on startup:"
echo "  auth-service  → auth schema (V1, V2, V3)"
echo "  user-service  → users schema (V1, V2, V3)"
echo "  team-service  → teams schema (V1)"
echo ""
echo "For a clean reset:"
echo "  docker compose down -v && docker compose up --build"
