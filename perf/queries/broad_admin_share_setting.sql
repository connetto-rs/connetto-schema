-- persona: broad_admin
-- class: single-row write
UPDATE resources SET writers_can_share = TRUE WHERE id = {ownable}
