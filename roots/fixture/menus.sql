-- A second root in a schema of its own, whose courses each may name a published recipe.
CREATE SCHEMA "Menus";
GRANT USAGE ON SCHEMA "Menus" TO authenticated;
-- A kitchen follows the archive state of its resource.
ALTER TABLE kitchens ADD COLUMN archived BOOLEAN NOT NULL DEFAULT FALSE, ADD UNIQUE (namespace_id, id, archived),
  ADD FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, archived)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, archived) ON UPDATE CASCADE ON DELETE CASCADE;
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
  kitchen_namespace_id UUID,
  kitchen_id UUID,
  kitchen_archived BOOLEAN,
  PRIMARY KEY (namespace_id, "Id"),
  UNIQUE (namespace_id, "Id", kind, organization_namespace_id, organization_id),
  FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, "Id", kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  FOREIGN KEY (kitchen_namespace_id, kitchen_id, kitchen_archived) REFERENCES kitchens (namespace_id, id, archived) ON UPDATE CASCADE,
  FOREIGN KEY (live_namespace_id, live_id, live_kind, organization_namespace_id, organization_id)
    REFERENCES "Menus"."order" (namespace_id, "Id", kind, organization_namespace_id, organization_id) DEFERRABLE INITIALLY DEFERRED
);
ALTER TABLE "Menus"."order" ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ("Title", kitchen_namespace_id, kitchen_id, kitchen_archived) ON "Menus"."order" TO authenticated;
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
  UNIQUE (menu_namespace_id, menu_id, namespace_id, id, recipe_namespace_id, recipe_id),
  CHECK ((recipe_namespace_id IS NULL) = (recipe_id IS NULL)),
  FOREIGN KEY (menu_namespace_id, menu_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES "Menus"."order" (namespace_id, "Id", kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  CONSTRAINT courses_recipe_fkey FOREIGN KEY (recipe_namespace_id, recipe_id, recipe_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id)
);
ALTER TABLE "Menus".courses ENABLE ROW LEVEL SECURITY;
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
GRANT SELECT, INSERT, UPDATE (recipe_namespace_id, recipe_id), DELETE ON "Menus".courses TO authenticated;
-- The step of its recipe a course stops at, which follows the recipe the course names.
CREATE TABLE "Menus".course_stops (
  menu_namespace_id UUID NOT NULL,
  menu_id UUID NOT NULL,
  course_namespace_id UUID NOT NULL,
  course_id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  step_namespace_id UUID NOT NULL,
  step_id UUID NOT NULL,
  PRIMARY KEY (menu_namespace_id, menu_id, course_namespace_id, course_id),
  FOREIGN KEY (menu_namespace_id, menu_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES "Menus"."order" (namespace_id, "Id", kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  FOREIGN KEY (menu_namespace_id, menu_id, course_namespace_id, course_id, recipe_namespace_id, recipe_id)
    REFERENCES "Menus".courses (menu_namespace_id, menu_id, namespace_id, id, recipe_namespace_id, recipe_id)
    ON UPDATE CASCADE ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (recipe_namespace_id, recipe_id, step_namespace_id, step_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) DEFERRABLE INITIALLY DEFERRED
);
ALTER TABLE "Menus".course_stops ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON "Menus".course_stops TO authenticated;
