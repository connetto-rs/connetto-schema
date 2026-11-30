-- persona: broad_admin
-- class: point read
SELECT email, expires_at FROM invitations WHERE namespace_id = {invitation_namespace} AND id = {invitation}
