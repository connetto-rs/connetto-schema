-- persona: broad_admin
-- class: list read
SELECT user_id, installation_id, holding, expires_at FROM edit_claims WHERE resource_namespace_id = {ownable_namespace} AND resource_id = {ownable}
