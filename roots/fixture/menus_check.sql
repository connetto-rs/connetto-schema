-- A request reaches the root it names among several. A reader of a menu reads the published recipe its course names, and the published recipe that one's step names.
DO $$
DECLARE
  admin CONSTANT UUID := '10000000-0000-7000-8000-000000000001';
  reader CONSTANT UUID := '10000000-0000-7000-8000-000000000002';
  organization CONSTANT UUID := '20000000-0000-7000-8000-000000000001';
  project CONSTANT UUID := '40000000-0000-7000-8000-000000000001';
  menu CONSTANT UUID := '50000000-0000-7000-8000-000000000001';
  soup CONSTANT UUID := '50000000-0000-7000-8000-000000000002';
  bread CONSTANT UUID := '50000000-0000-7000-8000-000000000003';
  soup_revision CONSTANT UUID := '64000000-0000-7000-8000-000000000002';
  bread_revision CONSTANT UUID := '64000000-0000-7000-8000-000000000003';
  step CONSTANT UUID := 'b0000000-0000-7000-8000-000000000001';
  kitchen CONSTANT UUID := '70000000-0000-7000-8000-000000000001';
  cellar CONSTANT UUID := '70000000-0000-7000-8000-000000000002';
  namespace UUID;
  fork RECORD;
  found UUID[];
  refusal TEXT;
BEGIN
  PERFORM pg_temp.provision(admin, reader);
  namespace := pg_temp.namespace_of(admin);
  PERFORM pg_temp.act(admin::TEXT);
  PERFORM pg_temp.found_organization(namespace, organization);
  PERFORM pg_temp.add_member(namespace, organization, reader);
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (namespace, project, 'project', namespace, organization, namespace, organization, 'organization', NULL),
    (namespace, menu, 'ownable', namespace, organization, namespace, project, 'project', admin),
    (namespace, soup, 'ownable', namespace, organization, namespace, project, 'project', admin),
    (namespace, bread, 'ownable', namespace, organization, namespace, project, 'project', admin),
    (namespace, soup_revision, 'revision', namespace, organization, namespace, soup, 'ownable', NULL),
    (namespace, bread_revision, 'revision', namespace, organization, namespace, bread, 'ownable', NULL);
  INSERT INTO revisions (namespace_id, id, root_namespace_id, root_id, number)
  VALUES (namespace, soup_revision, namespace, soup, 1), (namespace, bread_revision, namespace, bread, 1);
  INSERT INTO recipes (namespace_id, id, kind, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name)
  VALUES (namespace, soup, 'ownable', namespace, organization, namespace, soup, namespace, project, 'soup'),
    (namespace, bread, 'ownable', namespace, organization, namespace, bread, namespace, project, 'bread'),
    (namespace, soup_revision, 'revision', namespace, organization, namespace, soup, namespace, project, 'soup'),
    (namespace, bread_revision, 'revision', namespace, organization, namespace, bread, namespace, project, 'bread');
  INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, root_kind, organization_namespace_id, organization_id, instruction)
  VALUES (namespace, soup_revision, namespace, step, 'revision', namespace, organization, 'serve');
  INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind,
    organization_namespace_id, organization_id)
  VALUES (namespace, soup_revision, namespace, step, namespace, bread_revision, 'revision', namespace, organization);
  INSERT INTO parameters (owner_namespace_id, owner_id, namespace_id, id, owner_kind, organization_namespace_id, organization_id, unit)
  VALUES (namespace, bread_revision, pg_temp.namespace_of(reader), step, 'revision', namespace, organization, 'gram');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, archived_at)
  VALUES (namespace, kitchen, 'ownable', namespace, organization, namespace, project, 'project', admin, NULL),
    (namespace, cellar, 'ownable', namespace, organization, namespace, project, 'project', admin, now());
  INSERT INTO kitchens (namespace_id, id, organization_namespace_id, organization_id, name, archived)
  VALUES (namespace, kitchen, namespace, organization, 'kitchen', FALSE), (namespace, cellar, namespace, organization, 'cellar', TRUE);
  SET LOCAL ROLE authenticated;
  -- The admin names a parameter the reader minted.
  INSERT INTO recipe_used_parameters (recipe_namespace_id, recipe_id, parameter_namespace_id, parameter_id, used_recipe_namespace_id, used_recipe_id,
    organization_namespace_id, organization_id)
  VALUES (namespace, soup, pg_temp.namespace_of(reader), step, namespace, bread_revision, namespace, organization);
  INSERT INTO "Menus"."order" (namespace_id, "Id", organization_namespace_id, organization_id, live_namespace_id, live_id, "Title",
    kitchen_namespace_id, kitchen_id, kitchen_archived)
  VALUES (namespace, menu, namespace, organization, namespace, menu, 'dinner', namespace, kitchen, FALSE);
  INSERT INTO "Menus".courses (menu_namespace_id, menu_id, namespace_id, id, organization_namespace_id, organization_id, recipe_namespace_id, recipe_id)
  VALUES (namespace, menu, namespace, step, namespace, organization, namespace, soup_revision),
    (namespace, menu, namespace, soup, namespace, organization, NULL, NULL);
  PERFORM connetto_fork('order', namespace, menu, 9);
  IF (SELECT count(*) FROM "Menus"."order" WHERE kind = 'fork') <> 1 THEN
    RAISE EXCEPTION 'connetto_fork forks no menu';
  END IF;
  -- A refresh moves the archive state of a kitchen with the reference to it.
  SELECT namespace_id, "Id" AS id INTO fork FROM "Menus"."order" WHERE kind = 'fork';
  UPDATE "Menus"."order" SET kitchen_id = cellar, kitchen_archived = TRUE WHERE "Id" = menu;
  PERFORM connetto_refresh('order', fork.namespace_id, fork.id);
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = fork.id AND kitchen_id = cellar AND kitchen_archived) THEN
    RAISE EXCEPTION 'a refresh leaves the archive state of a kitchen behind';
  END IF;
  -- The course stops at a step its recipe dropped since.
  INSERT INTO "Menus".course_stops (menu_namespace_id, menu_id, course_namespace_id, course_id, organization_namespace_id, organization_id,
    recipe_namespace_id, recipe_id, step_namespace_id, step_id)
  VALUES (namespace, menu, namespace, step, namespace, organization, namespace, soup_revision, namespace, step);
  INSERT INTO recipe_steps (recipe_namespace_id, recipe_id, namespace_id, id, organization_namespace_id, organization_id, instruction)
  VALUES (namespace, soup, namespace, soup, namespace, organization, 'serve');
  BEGIN
    PERFORM connetto_publish('order', namespace, menu);
    SET CONSTRAINTS ALL IMMEDIATE;
  EXCEPTION WHEN OTHERS THEN
    refusal := SQLERRM;
  END;
  IF refusal IS NULL OR refusal NOT LIKE 'row %' || step || '% of course_stops names row %' || step || '% of recipe_steps%' THEN
    RAISE EXCEPTION 'publishing a menu that stops at a dropped step says %', refusal;
  END IF;
  RESET ROLE;
  INSERT INTO user_grants (resource_namespace_id, resource_id, resource_kind, organization_namespace_id, organization_id, user_id, role)
  VALUES (namespace, menu, 'ownable', namespace, organization, reader, 'reader');
  PERFORM pg_temp.act(reader::TEXT);
  SET LOCAL ROLE authenticated;
  SELECT array_agg(recipe.id ORDER BY recipe.id) INTO found FROM recipes recipe;
  RESET ROLE;
  IF found IS DISTINCT FROM ARRAY[soup_revision, bread_revision] THEN
    RAISE EXCEPTION 'a reader of the menu reads the recipes %', found;
  END IF;
END
$$;
