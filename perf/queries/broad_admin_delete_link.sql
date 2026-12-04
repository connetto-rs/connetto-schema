-- persona: broad_admin
-- class: single-row write
DELETE FROM share_links WHERE namespace_id = {link_namespace} AND id = {link}
