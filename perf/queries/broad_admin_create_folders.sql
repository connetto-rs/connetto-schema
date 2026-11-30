-- persona: broad_admin
-- class: bulk write
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind) SELECT gen_random_uuid(), 'folder', {organization_namespace}, {organization}, {folder}, 'folder' FROM generate_series(1, 50)
