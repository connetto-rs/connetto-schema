-- persona: broad_admin
-- class: point read
SELECT expires_at, revoked_at FROM share_links WHERE namespace_id = {link_namespace} AND id = {link}
