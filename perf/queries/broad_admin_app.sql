-- persona: broad_admin
-- class: point read
SELECT name FROM apps WHERE namespace_id = {app_namespace} AND id = {app}
