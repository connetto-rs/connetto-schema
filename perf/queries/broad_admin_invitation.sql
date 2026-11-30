-- persona: broad_admin
-- class: point read
SELECT email, expires_at FROM invitations WHERE id = {invitation}
