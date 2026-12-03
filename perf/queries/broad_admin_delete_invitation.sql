-- persona: broad_admin
-- class: single-row write
DELETE FROM invitations WHERE namespace_id = {invitation_namespace} AND id = {invitation}
