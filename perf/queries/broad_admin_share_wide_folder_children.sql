-- persona: broad_admin
-- class: bulk write
UPDATE resources SET writers_can_share = TRUE WHERE parent_id = {wide_folder}
