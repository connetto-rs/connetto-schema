-- persona: broad_admin
-- class: bulk write
INSERT INTO resources (id, kind, organization_namespace_id, organization_id, parent_id, parent_kind, created_by_id) SELECT gen_random_uuid(), 'ownable', {organization_namespace}, {organization}, {project}, 'project', current_setting('app.user_id')::uuid FROM generate_series(1, 50)
