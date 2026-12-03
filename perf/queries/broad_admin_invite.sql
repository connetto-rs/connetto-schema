-- persona: broad_admin
-- class: single-row write
INSERT INTO invitations (namespace_id, id, organization_namespace_id, organization_id, email, expires_at, invited_by_id) VALUES ({namespace}, {new_id}, {organization_namespace}, {organization}, 'perf-invite@example.com', now() + interval '7 days', authz.caller_id())
