-- persona: broad_admin
-- class: point read
SELECT app_namespace_id, app_id FROM app_installations WHERE namespace_id = {installation_namespace} AND id = {installation}
