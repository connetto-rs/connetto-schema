-- persona: broad_admin
-- class: bulk write
INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind) SELECT {namespace}, gen_random_uuid(), 'folder', {organization_namespace}, {organization}, {folder_namespace}, {folder}, 'folder' FROM generate_series(1, 50)
