-- A second root in a schema of its own, whose courses each may name a published recipe.
CREATE SCHEMA "Menus";
GRANT USAGE ON SCHEMA "Menus" TO authenticated;
CREATE TABLE "Menus"."order" (
  namespace_id UUID NOT NULL,
  "Id" UUID NOT NULL,
  kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  live_namespace_id UUID NOT NULL,
  live_id UUID NOT NULL,
  live_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  "Title" TEXT COLLATE "C" CHECK ("Title" <> ''),
  PRIMARY KEY (namespace_id, "Id"),
  UNIQUE (namespace_id, "Id", kind, organization_namespace_id, organization_id),
  FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, "Id", kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (live_namespace_id, live_id, live_kind, organization_namespace_id, organization_id)
    REFERENCES "Menus"."order" (namespace_id, "Id", kind, organization_namespace_id, organization_id) DEFERRABLE INITIALLY DEFERRED
);
ALTER TABLE "Menus"."order" ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ("Title") ON "Menus"."order" TO authenticated;
CREATE TABLE "Menus".courses (
  menu_namespace_id UUID NOT NULL,
  menu_id UUID NOT NULL,
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  recipe_namespace_id UUID,
  recipe_id UUID,
  recipe_kind authz.resource_kind GENERATED ALWAYS AS ('revision'::authz.resource_kind) STORED,
  PRIMARY KEY (menu_namespace_id, menu_id, namespace_id, id),
  CHECK ((recipe_namespace_id IS NULL) = (recipe_id IS NULL)),
  FOREIGN KEY (menu_namespace_id, menu_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES "Menus"."order" (namespace_id, "Id", kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  CONSTRAINT courses_recipe_fkey FOREIGN KEY (recipe_namespace_id, recipe_id, recipe_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id)
);
ALTER TABLE "Menus".courses ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON "Menus".courses TO authenticated;
-- The parameters of other recipes a recipe reads, each a row of another root under the key it was minted with.
CREATE TABLE recipe_used_parameters (
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  parameter_namespace_id UUID NOT NULL,
  parameter_id UUID NOT NULL,
  used_recipe_namespace_id UUID NOT NULL,
  used_recipe_id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  PRIMARY KEY (recipe_namespace_id, recipe_id, parameter_namespace_id, parameter_id),
  FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  FOREIGN KEY (used_recipe_namespace_id, used_recipe_id, parameter_namespace_id, parameter_id)
    REFERENCES parameters (owner_namespace_id, owner_id, namespace_id, id)
);
ALTER TABLE recipe_used_parameters ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON recipe_used_parameters TO authenticated;
