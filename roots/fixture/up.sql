-- A kitchen, an ownable without copies that recipes name by its live key.
CREATE TABLE kitchens (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  name TEXT NOT NULL CHECK (name <> '' AND length(name) <= 255),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (namespace_id, id, organization_namespace_id, organization_id),
  FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
ALTER TABLE kitchens ENABLE ROW LEVEL SECURITY;
ALTER TABLE kitchens FORCE ROW LEVEL SECURITY;
GRANT SELECT ON kitchens TO authenticated, bot_installation, delegated;
CREATE POLICY kitchens_select ON kitchens FOR SELECT TO authenticated, bot_installation, delegated
  USING ((organization_namespace_id, organization_id, kind) IN (SELECT * FROM authz.organization_kinds_with('reader'))
    OR EXISTS (SELECT 1 FROM authz.residual_reader_resources reached
      WHERE reached.namespace_id = kitchens.namespace_id AND reached.id = kitchens.id));
CREATE POLICY kitchens_scope_read ON kitchens AS RESTRICTIVE FOR SELECT TO bot_installation, delegated
  USING ((SELECT authz.scope_allows('kitchens', 'read'::authz.list_verb)));

-- The root, one row per live recipe, fork, savepoint, proposal and revision.
CREATE TABLE recipes (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  kind authz.resource_kind NOT NULL DEFAULT 'ownable'
    CHECK (kind IN ('ownable'::authz.resource_kind, 'fork'::authz.resource_kind, 'savepoint'::authz.resource_kind,
      'proposal'::authz.resource_kind, 'revision'::authz.resource_kind)),
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  live_namespace_id UUID NOT NULL,
  live_id UUID NOT NULL,
  live_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('ownable'::authz.resource_kind) STORED,
  project_namespace_id UUID NOT NULL,
  project_id UUID NOT NULL,
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  name VARCHAR(255) NOT NULL CHECK (name <> ''),
  description authz.co_edited_text CHECK (description <> '' AND length(description) <= 8192),
  weight NUMERIC(7, 3) CHECK (weight > 0 AND weight < 10000),
  PRIMARY KEY (namespace_id, id),
  UNIQUE (namespace_id, id, kind),
  UNIQUE (namespace_id, id, kind, organization_namespace_id, organization_id),
  UNIQUE (namespace_id, id, archived),
  CHECK ((kind = 'ownable'::authz.resource_kind) = ((live_namespace_id, live_id) = (namespace_id, id))),
  FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, kind, archived)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind, archived) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT recipes_live_fkey
    FOREIGN KEY (live_namespace_id, live_id, live_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) DEFERRABLE INITIALLY DEFERRED,
  FOREIGN KEY (organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, parent_namespace_id, parent_id) ON UPDATE CASCADE ON DELETE CASCADE
);
-- Supports finding the copies of a live recipe.
CREATE INDEX recipes_live_idx ON recipes (live_namespace_id, live_id, kind);
ALTER TABLE recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipes FORCE ROW LEVEL SECURITY;
GRANT SELECT,
  INSERT (namespace_id, id, kind, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id,
    archived, name, description, weight),
  UPDATE (name, description, weight)
  ON recipes TO authenticated, bot_installation, delegated;

-- A typed recipe, whose whole key is its recipe's and which holds no kind of its own.
CREATE TABLE baking_recipes (
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  oven_temperature INTEGER NOT NULL CHECK (oven_temperature BETWEEN 0 AND 500),
  -- As a probe measured it.
  oven_humidity DOUBLE PRECISION CHECK (oven_humidity >= 0 AND oven_humidity <= 1),
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (namespace_id, id),
  FOREIGN KEY (namespace_id, id) REFERENCES recipes (namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (organization_namespace_id, organization_id, namespace_id, id, archived)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, archived) ON UPDATE CASCADE ON DELETE CASCADE
);
ALTER TABLE baking_recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE baking_recipes FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE (oven_temperature, oven_humidity) ON baking_recipes TO authenticated, bot_installation, delegated;

-- Parameters of any ownable, a recipe's among them.
CREATE TABLE parameters (
  owner_namespace_id UUID NOT NULL,
  owner_id UUID NOT NULL,
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  owner_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  unit TEXT NOT NULL CHECK (unit <> '' AND length(unit) <= 63),
  minimum INTEGER,
  maximum INTEGER,
  CHECK (minimum <= maximum),
  PRIMARY KEY (owner_namespace_id, owner_id, namespace_id, id),
  UNIQUE (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id),
  UNIQUE (owner_namespace_id, owner_id, namespace_id, id, unit, organization_namespace_id, organization_id),
  FOREIGN KEY (organization_namespace_id, organization_id, owner_namespace_id, owner_id, owner_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE
);
ALTER TABLE parameters ENABLE ROW LEVEL SECURITY;
ALTER TABLE parameters FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE (unit, minimum, maximum), DELETE ON parameters TO authenticated, bot_installation, delegated;

-- The values a parameter offers, copied with it.
CREATE TABLE parameter_choices (
  owner_namespace_id UUID NOT NULL,
  owner_id UUID NOT NULL,
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  owner_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  parameter_namespace_id UUID NOT NULL,
  parameter_id UUID NOT NULL,
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  choice TEXT NOT NULL CHECK (choice <> '' AND length(choice) <= 255),
  rank INTEGER CHECK (rank >= 0),
  PRIMARY KEY (owner_namespace_id, owner_id, namespace_id, id),
  CONSTRAINT parameter_choices_choice_key UNIQUE (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id, choice),
  CONSTRAINT parameter_choices_rank_key UNIQUE (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id, rank),
  CONSTRAINT parameter_choices_owner_fkey
    FOREIGN KEY (organization_namespace_id, organization_id, owner_namespace_id, owner_id, owner_kind)
    REFERENCES resources (organization_namespace_id, organization_id, namespace_id, id, kind) ON DELETE CASCADE,
  CONSTRAINT parameter_choices_parameter_fkey
    FOREIGN KEY (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id, organization_namespace_id, organization_id)
    REFERENCES parameters (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id) ON DELETE CASCADE
);
-- Supports the parameter's foreign key.
CREATE INDEX parameter_choices_parameter_idx
  ON parameter_choices (owner_namespace_id, owner_id, parameter_namespace_id, parameter_id, organization_namespace_id, organization_id);
ALTER TABLE parameter_choices ENABLE ROW LEVEL SECURITY;
ALTER TABLE parameter_choices FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE (choice, rank, parameter_namespace_id, parameter_id), DELETE ON parameter_choices TO authenticated, bot_installation, delegated;

CREATE TABLE recipe_parameters (
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  label TEXT NOT NULL CHECK (label <> '' AND length(label) <= 255),
  PRIMARY KEY (recipe_namespace_id, recipe_id, namespace_id, id),
  CONSTRAINT recipe_parameters_root_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  CONSTRAINT recipe_parameters_parameter_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id)
    REFERENCES parameters (owner_namespace_id, owner_id, namespace_id, id, organization_namespace_id, organization_id) ON DELETE CASCADE
);
ALTER TABLE recipe_parameters ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipe_parameters FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE (label), DELETE ON recipe_parameters TO authenticated, bot_installation, delegated;

CREATE TABLE recipe_steps (
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  namespace_id UUID NOT NULL,
  id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  instruction authz.co_edited_text NOT NULL CHECK (instruction <> '' AND length(instruction) <= 8192),
  duration INTEGER CHECK (duration > 0),
  position INTEGER NOT NULL DEFAULT 0 CHECK (position >= 0),
  kitchen_namespace_id UUID,
  kitchen_id UUID,
  previous_step_namespace_id UUID,
  previous_step_id UUID,
  measured_namespace_id UUID,
  measured_id UUID,
  -- Repeats the unit of the measured parameter, which callers change.
  measured_unit TEXT CHECK (measured_unit <> '' AND length(measured_unit) <= 63),
  archived BOOLEAN NOT NULL DEFAULT FALSE,
  PRIMARY KEY (recipe_namespace_id, recipe_id, namespace_id, id),
  UNIQUE (recipe_namespace_id, recipe_id, namespace_id, id, position),
  UNIQUE (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id),
  CHECK ((kitchen_namespace_id IS NULL) = (kitchen_id IS NULL)),
  CHECK ((previous_step_namespace_id IS NULL) = (previous_step_id IS NULL)),
  CHECK ((measured_namespace_id IS NULL) = (measured_id IS NULL)),
  CHECK ((measured_id IS NULL) = (measured_unit IS NULL)),
  CONSTRAINT recipe_steps_measured_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, measured_namespace_id, measured_id, measured_unit, organization_namespace_id, organization_id)
    REFERENCES parameters (owner_namespace_id, owner_id, namespace_id, id, unit, organization_namespace_id, organization_id) ON UPDATE CASCADE ON DELETE NO ACTION,
  CONSTRAINT recipe_steps_previous_step_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, previous_step_namespace_id, previous_step_id, organization_namespace_id, organization_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id),
  CONSTRAINT recipe_steps_root_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  CONSTRAINT recipe_steps_archived_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, archived) REFERENCES recipes (namespace_id, id, archived)
    ON UPDATE CASCADE ON DELETE NO ACTION DEFERRABLE INITIALLY DEFERRED,
  -- A live reference, which follows the kitchen from every copy.
  CONSTRAINT recipe_steps_kitchen_fkey
    FOREIGN KEY (kitchen_namespace_id, kitchen_id, organization_namespace_id, organization_id)
    REFERENCES kitchens (namespace_id, id, organization_namespace_id, organization_id) ON DELETE RESTRICT
);
-- Supports the kitchen's foreign key.
CREATE INDEX recipe_steps_kitchen_idx ON recipe_steps (kitchen_namespace_id, kitchen_id, organization_namespace_id, organization_id);
-- Supports the previous step's foreign key.
CREATE INDEX recipe_steps_previous_step_idx ON recipe_steps (recipe_namespace_id, recipe_id, previous_step_namespace_id, previous_step_id,
  organization_namespace_id, organization_id);
-- Supports the measured parameter's foreign key.
CREATE INDEX recipe_steps_measured_idx ON recipe_steps (recipe_namespace_id, recipe_id, measured_namespace_id, measured_id, measured_unit,
  organization_namespace_id, organization_id);
ALTER TABLE recipe_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipe_steps FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE (instruction, duration, position, kitchen_namespace_id, kitchen_id, previous_step_namespace_id, previous_step_id,
  measured_namespace_id, measured_id, measured_unit), DELETE
  ON recipe_steps TO authenticated, bot_installation, delegated;

-- An order between two steps of one recipe, a row without data columns.
CREATE TABLE recipe_step_orders (
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  earlier_step_namespace_id UUID NOT NULL,
  earlier_step_id UUID NOT NULL,
  later_step_namespace_id UUID NOT NULL,
  later_step_id UUID NOT NULL,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  PRIMARY KEY (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id, later_step_namespace_id, later_step_id),
  CHECK ((earlier_step_namespace_id, earlier_step_id) <> (later_step_namespace_id, later_step_id)),
  CONSTRAINT recipe_step_orders_root_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  FOREIGN KEY (recipe_namespace_id, recipe_id, earlier_step_namespace_id, earlier_step_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) ON DELETE CASCADE,
  FOREIGN KEY (recipe_namespace_id, recipe_id, later_step_namespace_id, later_step_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) ON DELETE CASCADE
);
-- Supports the later step's foreign key.
CREATE INDEX recipe_step_orders_later_idx ON recipe_step_orders (recipe_namespace_id, recipe_id, later_step_namespace_id, later_step_id);
ALTER TABLE recipe_step_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipe_step_orders FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON recipe_step_orders TO authenticated, bot_installation, delegated;

-- A step that follows a published revision of another recipe, whose readers it admits.
CREATE TABLE recipe_step_recipes (
  recipe_namespace_id UUID NOT NULL,
  recipe_id UUID NOT NULL,
  step_namespace_id UUID NOT NULL,
  step_id UUID NOT NULL,
  used_recipe_namespace_id UUID NOT NULL,
  used_recipe_id UUID NOT NULL,
  used_recipe_kind authz.resource_kind NOT NULL GENERATED ALWAYS AS ('revision'::authz.resource_kind) STORED,
  root_kind authz.resource_kind NOT NULL DEFAULT 'ownable',
  organization_namespace_id UUID NOT NULL,
  organization_id UUID NOT NULL,
  factor INTEGER NOT NULL DEFAULT 1 CHECK (factor > 0),
  -- Repeats the position of the step, which callers change.
  step_position INTEGER NOT NULL DEFAULT 0,
  used_step_namespace_id UUID,
  used_step_id UUID,
  PRIMARY KEY (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id),
  CHECK ((used_step_namespace_id IS NULL) = (used_step_id IS NULL)),
  CONSTRAINT recipe_step_recipes_root_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, root_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE CASCADE,
  FOREIGN KEY (recipe_namespace_id, recipe_id, step_namespace_id, step_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) ON DELETE CASCADE,
  CONSTRAINT recipe_step_recipes_position_fkey
    FOREIGN KEY (recipe_namespace_id, recipe_id, step_namespace_id, step_id, step_position)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, position)
    ON UPDATE CASCADE ON DELETE NO ACTION DEFERRABLE INITIALLY DEFERRED,
  CONSTRAINT recipe_step_recipes_used_recipe_fkey
    FOREIGN KEY (used_recipe_namespace_id, used_recipe_id, used_recipe_kind, organization_namespace_id, organization_id)
    REFERENCES recipes (namespace_id, id, kind, organization_namespace_id, organization_id) ON DELETE RESTRICT,
  -- A step of the used recipe, a row of another root.
  CONSTRAINT recipe_step_recipes_used_step_fkey
    FOREIGN KEY (used_recipe_namespace_id, used_recipe_id, used_step_namespace_id, used_step_id)
    REFERENCES recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id) ON DELETE RESTRICT
);
-- Supports the foreign keys onto the used recipe and its step.
CREATE INDEX recipe_step_recipes_used_idx
  ON recipe_step_recipes (used_recipe_namespace_id, used_recipe_id, used_step_namespace_id, used_step_id);
-- One step of a recipe follows a given step of another.
CREATE UNIQUE INDEX recipe_step_recipes_used_step_key
  ON recipe_step_recipes (recipe_namespace_id, recipe_id, used_step_namespace_id, used_step_id) WHERE used_step_id IS NOT NULL;
ALTER TABLE recipe_step_recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipe_step_recipes FORCE ROW LEVEL SECURITY;
GRANT SELECT, INSERT (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind,
    organization_namespace_id, organization_id, factor, step_position, used_step_namespace_id, used_step_id),
  UPDATE (factor, used_step_namespace_id, used_step_id), DELETE ON recipe_step_recipes TO authenticated, bot_installation, delegated;

-- Hides the rows of organizations blocking the caller.
CREATE POLICY recipes_blocked_select ON recipes AS RESTRICTIVE FOR SELECT TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));
CREATE POLICY recipe_step_recipes_blocked_select ON recipe_step_recipes AS RESTRICTIVE FOR SELECT TO authenticated, bot_installation, delegated
  USING (NOT ((organization_namespace_id, organization_id) IN (SELECT * FROM authz.blocking_organizations())));

-- Refuses to freeze a recipe without a step.
CREATE FUNCTION require_publishable_recipe(namespace_id UUID, id UUID) RETURNS VOID
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.recipe_steps step
    WHERE step.recipe_namespace_id = $1 AND step.recipe_id = $2
  ) THEN
    RAISE EXCEPTION 'recipe % has no step', $2 USING ERRCODE = 'check_violation';
  END IF;
END
$$;
REVOKE EXECUTE ON FUNCTION require_publishable_recipe(UUID, UUID) FROM PUBLIC;
