-- persona: broad_admin
-- class: bulk write
WITH permissions AS (DELETE FROM installation_permissions WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND installation_namespace_id = {installation_namespace} AND installation_id = {installation}), installations AS (DELETE FROM app_installations WHERE namespace_id = {installation_namespace} AND id = {installation}) DELETE FROM apps WHERE namespace_id = {app_namespace} AND id = {app}
