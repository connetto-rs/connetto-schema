-- persona: broad_admin
-- class: single-row write
INSERT INTO installation_permissions (installation_namespace_id, installation_id, organization_namespace_id, organization_id, kind, max_role) VALUES ({installation_namespace}, {installation}, {organization_namespace}, {organization}, 'organization', 'admin') ON CONFLICT DO NOTHING
