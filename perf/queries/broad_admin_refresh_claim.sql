-- persona: broad_admin
-- class: single-row write
-- warm: INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding) VALUES ({namespace}, {new_id}, {organization_namespace}, {organization}, {ownable_namespace}, {ownable}, 'ownable', current_setting('app.user_id')::uuid, TRUE)
UPDATE edit_claims SET expires_at = now() WHERE namespace_id = {namespace} AND id = {new_id}
