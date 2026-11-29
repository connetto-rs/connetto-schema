-- persona: broad_admin
-- class: single-row write
INSERT INTO user_grants (resource_id, organization_namespace_id, organization_id, user_id, role) VALUES ({other_project}, {organization_namespace}, {organization}, {user}, 'reader') ON CONFLICT DO NOTHING
