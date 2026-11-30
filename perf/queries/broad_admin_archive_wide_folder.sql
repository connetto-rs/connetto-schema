-- persona: broad_admin
-- class: bulk write
UPDATE resources SET archived_at = now() WHERE namespace_id = {wide_folder_namespace} AND id = {wide_folder}
