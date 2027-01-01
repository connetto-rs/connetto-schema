-- Shelves that callers move between kitchens, each beside the kitchen supplying it, whose deletion empties the reference.
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS citext SCHEMA extensions;
CREATE TABLE shelves (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kitchen_namespace_id UUID NOT NULL,
  kitchen_id UUID NOT NULL,
  supplier_namespace_id UUID,
  supplier_id UUID,
  label extensions.citext NOT NULL,
  note authz.co_edited_text,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (kitchen_namespace_id, kitchen_id) REFERENCES kitchens (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (supplier_namespace_id, supplier_id) REFERENCES kitchens (namespace_id, id) ON DELETE SET NULL
);
GRANT SELECT, UPDATE (kitchen_namespace_id, kitchen_id, label, note) ON shelves TO authenticated;
