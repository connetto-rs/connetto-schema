-- persona: broad_admin
-- class: point read
SELECT max_role FROM installation_permissions WHERE organization_namespace_id = {organization_namespace} AND organization_id = {organization} AND installation_namespace_id = {installation_namespace} AND installation_id = {installation} AND kind = 'folder'
