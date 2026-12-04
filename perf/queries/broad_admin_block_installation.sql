-- persona: broad_admin
-- class: single-row write
INSERT INTO installation_blocks (organization_namespace_id, organization_id, installation_namespace_id, installation_id) VALUES ({organization_namespace}, {organization}, {installation_namespace}, {installation}) ON CONFLICT DO NOTHING
