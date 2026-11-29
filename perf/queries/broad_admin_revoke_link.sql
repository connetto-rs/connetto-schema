-- persona: broad_admin
-- class: single-row write
UPDATE share_links SET revoked_at = now() WHERE namespace_id = {link_namespace} AND id = {link}
