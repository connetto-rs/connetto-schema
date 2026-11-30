-- persona: broad_admin
-- class: bulk write
DELETE FROM resources WHERE namespace_id = {archived_folder_namespace} AND id = {archived_folder}
