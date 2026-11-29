-- persona: broad_admin
-- class: bulk write
UPDATE resources SET archived_at = now() WHERE id = {wide_folder}
