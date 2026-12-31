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
  cake CONSTANT UUID := '50000000-0000-7000-8000-000000000004';
  cellar CONSTANT UUID := '70000000-0000-7000-8000-000000000002';
  namespace UUID;
  fork RECORD;
  proposal RECORD;
  diverging TEXT;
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
  INSERT INTO recipe_labels (recipe_namespace_id, recipe_id, label, root_kind, organization_namespace_id, organization_id)
  VALUES (namespace, soup_revision, 'Spicy', 'revision', namespace, organization);
  INSERT INTO recipe_step_recipes (recipe_namespace_id, recipe_id, step_namespace_id, step_id, used_recipe_namespace_id, used_recipe_id, root_kind,
    organization_namespace_id, organization_id)
  VALUES (namespace, soup_revision, namespace, step, namespace, bread_revision, 'revision', namespace, organization);
  INSERT INTO parameters (owner_namespace_id, owner_id, namespace_id, id, owner_kind, organization_namespace_id, organization_id, unit)
  VALUES (namespace, bread_revision, pg_temp.namespace_of(reader), step, 'revision', namespace, organization, 'gram');
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id, archived_at)
  VALUES (namespace, kitchen, 'ownable', namespace, organization, namespace, project, 'project', admin, NULL),
    (namespace, cellar, 'ownable', namespace, organization, namespace, project, 'project', admin, now()),
    (pg_temp.namespace_of(reader), kitchen, 'ownable', namespace, organization, namespace, project, 'project', reader, NULL);
  INSERT INTO kitchens (namespace_id, id, organization_namespace_id, organization_id, name, archived)
  VALUES (namespace, kitchen, namespace, organization, 'kitchen', FALSE), (namespace, cellar, namespace, organization, 'cellar', TRUE),
    (pg_temp.namespace_of(reader), kitchen, namespace, organization, 'annex', FALSE);
  SET LOCAL ROLE authenticated;
  -- The admin names a parameter the reader minted.
  INSERT INTO recipe_used_parameters (recipe_namespace_id, recipe_id, parameter_namespace_id, parameter_id, used_recipe_namespace_id, used_recipe_id,
    organization_namespace_id, organization_id)
  VALUES (namespace, soup, pg_temp.namespace_of(reader), step, namespace, bread_revision, namespace, organization);
  INSERT INTO "Menus"."order" (namespace_id, "Id", organization_namespace_id, organization_id, live_namespace_id, live_id, "Title",
    kitchen_namespace_id, kitchen_id, kitchen_archived, pantry_id)
  VALUES (namespace, menu, namespace, organization, namespace, menu, 'dinner', namespace, kitchen, FALSE, kitchen);
  INSERT INTO "Menus".courses (menu_namespace_id, menu_id, namespace_id, id, organization_namespace_id, organization_id, recipe_namespace_id, recipe_id)
  VALUES (namespace, menu, namespace, step, namespace, organization, namespace, soup_revision),
    (namespace, menu, namespace, soup, namespace, organization, NULL, NULL);
  UPDATE "Menus"."order" SET theme = 'Harvest', season = 'Autumn', location = 'POINT(6 46)' WHERE "Id" = menu;
  INSERT INTO "Menus".tags (menu_namespace_id, menu_id, word, organization_namespace_id, organization_id, color)
  VALUES (namespace, menu, 'Vegan', namespace, organization, 'green');
  PERFORM connetto_fork('order', namespace, menu, 9);
  IF (SELECT count(*) FROM "Menus"."order" WHERE kind = 'fork') <> 1 THEN
    RAISE EXCEPTION 'connetto_fork forks no menu';
  END IF;
  -- A refresh moves the archive state of a kitchen with the reference to it.
  SELECT namespace_id, "Id" AS id INTO fork FROM "Menus"."order" WHERE kind = 'fork';
  UPDATE "Menus"."order" SET kitchen_id = cellar, kitchen_archived = TRUE WHERE "Id" = menu;
  -- The fork spells three words in another case, which citext holds for the same words, and the live menu changes what they stand for.
  UPDATE "Menus"."order" SET theme = 'harvest', season = 'autumn' WHERE "Id" = fork.id;
  DELETE FROM "Menus".tags WHERE menu_id = fork.id;
  INSERT INTO "Menus".tags (menu_namespace_id, menu_id, word, root_kind, organization_namespace_id, organization_id, color)
  VALUES (fork.namespace_id, fork.id, 'vegan', 'fork', namespace, organization, 'green');
  UPDATE "Menus"."order" SET theme = 'Solstice', season = 'Winter', aliases = '{}', location = 'POINT(7 47)' WHERE "Id" = menu;
  UPDATE "Menus".tags SET color = 'red' WHERE menu_id = menu;
  INSERT INTO "Menus".tag_notes (menu_namespace_id, menu_id, namespace_id, id, organization_namespace_id, organization_id, word)
  VALUES (namespace, menu, namespace, step, namespace, organization, 'VEGAN'), (namespace, menu, namespace, soup, namespace, organization, NULL);
  PERFORM connetto_refresh('order', fork.namespace_id, fork.id);
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = fork.id AND theme::TEXT = 'Solstice' AND season::TEXT = 'Winter' AND aliases = '{}'
      AND ARRAY[location] = ARRAY['POINT(7 47)'::extensions.geography]) THEN
    RAISE EXCEPTION 'a refresh keeps the theme, season, aliases or location of the fork';
  END IF;
  IF (SELECT array_agg(word::TEXT || ' ' || color) FROM "Menus".tags WHERE menu_id = fork.id) <> ARRAY['vegan red'] THEN
    RAISE EXCEPTION 'a refresh does not match the tag of the fork with the live one';
  END IF;
  IF (SELECT count(*) FROM "Menus".tag_notes WHERE menu_id = fork.id) <> 2 THEN
    RAISE EXCEPTION 'a refresh leaves a note of a tag behind';
  END IF;
  IF EXISTS (SELECT 1 FROM "Menus".order_conflicts) OR EXISTS (SELECT 1 FROM "Menus".tags_conflicts) THEN
    RAISE EXCEPTION 'a refresh conflicts on two spellings of one word';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = fork.id AND kitchen_id = cellar AND kitchen_archived) THEN
    RAISE EXCEPTION 'a refresh leaves the archive state of a kitchen behind';
  END IF;
  -- The fork changes its pantry while the live menu moves its kitchen and pantry to the namespace of the reader.
  UPDATE "Menus"."order" SET pantry_id = cellar WHERE "Id" = fork.id;
  UPDATE "Menus"."order" SET kitchen_namespace_id = pg_temp.namespace_of(reader), kitchen_id = kitchen, kitchen_archived = FALSE WHERE "Id" = menu;
  PERFORM connetto_refresh('order', fork.namespace_id, fork.id);
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = fork.id
    AND (kitchen_namespace_id, kitchen_id, kitchen_archived, pantry_id) = (namespace, cellar, TRUE, cellar)) THEN
    RAISE EXCEPTION 'a refresh splits two references sharing a namespace';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM "Menus".order_conflicts conflict
    WHERE (conflict.live_kitchen_namespace_id, conflict.live_kitchen_id, conflict.live_pantry_id) = (pg_temp.namespace_of(reader), kitchen, kitchen)
      AND (conflict.fork_kitchen_namespace_id, conflict.fork_kitchen_id, conflict.fork_pantry_id) = (namespace, cellar, cellar)) THEN
    RAISE EXCEPTION 'a refresh records no conflict between references sharing a namespace';
  END IF;
  DELETE FROM "Menus".order_conflicts;
  -- A proposal changes what the live menu only spells in another case.
  UPDATE "Menus"."order" SET theme = 'Equinox', location = 'POINT(8 48)' WHERE "Id" = fork.id;
  UPDATE "Menus".tags SET color = 'blue' WHERE menu_id = fork.id;
  UPDATE "Menus"."order" SET theme = 'solstice' WHERE "Id" = menu;
  SELECT * INTO proposal FROM connetto_submit('order', fork.namespace_id, fork.id, ARRAY[admin], '{}', '{}');
  SELECT string_agg(concat_ws(' ', table_name, row_key, column_name), ', ') INTO diverging
  FROM connetto_accept('order', proposal.namespace_id, proposal.id);
  IF diverging IS NOT NULL THEN
    RAISE EXCEPTION 'accepting a menu answers %', diverging;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = menu AND theme::TEXT = 'Equinox'
      AND ARRAY[location] = ARRAY['POINT(8 48)'::extensions.geography])
    OR (SELECT array_agg(word::TEXT || ' ' || color) FROM "Menus".tags WHERE menu_id = menu) <> ARRAY['Vegan blue'] THEN
    RAISE EXCEPTION 'accepting a menu leaves a theme, location or tag behind';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM "Menus"."order" WHERE "Id" = menu
    AND (kitchen_namespace_id, kitchen_id, kitchen_archived, pantry_id) = (namespace, cellar, TRUE, cellar)) THEN
    RAISE EXCEPTION 'accepting a menu splits two references sharing a namespace';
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
  -- The course shows a label its recipe spells in another case since.
  BEGIN
    DELETE FROM "Menus".course_stops WHERE menu_id = menu;
    DELETE FROM recipe_used_parameters WHERE recipe_id = soup;
    INSERT INTO recipe_labels (recipe_namespace_id, recipe_id, label, organization_namespace_id, organization_id)
    VALUES (namespace, soup, 'SPICY', namespace, organization);
    INSERT INTO "Menus".course_labels (menu_namespace_id, menu_id, course_namespace_id, course_id, organization_namespace_id, organization_id,
      recipe_namespace_id, recipe_id, label)
    VALUES (namespace, menu, namespace, step, namespace, organization, namespace, soup_revision, 'spicy');
    PERFORM connetto_publish('order', namespace, menu);
    SET CONSTRAINTS ALL IMMEDIATE;
    RAISE EXCEPTION 'published';
  EXCEPTION WHEN OTHERS THEN
    refusal := SQLERRM;
  END;
  IF refusal <> 'published' THEN
    RAISE EXCEPTION 'publishing a menu that shows a respelled label says %', refusal;
  END IF;
  RESET ROLE;
  -- A deleted resource leaves the whole typed row in the audit log.
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (namespace, cake, 'ownable', namespace, organization, namespace, project, 'project', admin);
  INSERT INTO recipes (namespace_id, id, kind, organization_namespace_id, organization_id, live_namespace_id, live_id, project_namespace_id, project_id, name)
  VALUES (namespace, cake, 'ownable', namespace, organization, namespace, cake, namespace, project, 'cake');
  INSERT INTO baking_recipes (namespace_id, id, organization_namespace_id, organization_id, oven_temperature)
  VALUES (namespace, cake, namespace, organization, 180);
  DELETE FROM resources WHERE id = cake;
  IF (SELECT array_agg(old_row ->> 'oven_temperature') FROM audit_events
      WHERE resource_id = cake AND table_name = 'baking_recipes' AND operation = 'DELETE') IS DISTINCT FROM ARRAY['180'] THEN
    RAISE EXCEPTION 'the audit log misses a deleted typed row';
  END IF;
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
