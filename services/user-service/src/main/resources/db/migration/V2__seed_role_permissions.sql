-- V2: Link roles to permissions via role_permissions junction table
-- ADMIN  → all permissions
-- MEMBER → users:read + teams:read + teams:write
-- VIEWER → users:read + teams:read only

INSERT INTO users.role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM users.roles r, users.permissions p
WHERE r.name = 'ADMIN';

INSERT INTO users.role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM users.roles r, users.permissions p
WHERE r.name = 'MEMBER'
  AND (p.resource = 'users'  AND p.action = 'read'
    OR p.resource = 'teams'  AND p.action IN ('read', 'write'))
ON CONFLICT (role_id, permission_id) DO NOTHING;

INSERT INTO users.role_permissions (role_id, permission_id)
SELECT r.id, p.id FROM users.roles r, users.permissions p
WHERE r.name = 'VIEWER'
  AND p.action = 'read'
ON CONFLICT (role_id, permission_id) DO NOTHING;
