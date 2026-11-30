-- persona: broad_admin
-- class: single-row write
UPDATE resources SET writers_can_share = TRUE WHERE namespace_id = {ownable_namespace} AND id = {ownable}
