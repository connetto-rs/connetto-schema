-- persona: broad_admin
-- class: bulk write
UPDATE resources SET writers_can_share = TRUE WHERE parent_namespace_id = {wide_folder_namespace} AND parent_id = {wide_folder}
