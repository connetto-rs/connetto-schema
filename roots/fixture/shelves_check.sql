-- A shelf moves only between kitchens no other editor holds, and the deletion of its supplier passes.
DO $$
DECLARE
  admin CONSTANT UUID := '10000000-0000-7000-8000-000000000001';
  editor CONSTANT UUID := '10000000-0000-7000-8000-000000000002';
  organization CONSTANT UUID := '20000000-0000-7000-8000-000000000001';
  project CONSTANT UUID := '40000000-0000-7000-8000-000000000001';
  held CONSTANT UUID := '70000000-0000-7000-8000-000000000001';
  free CONSTANT UUID := '70000000-0000-7000-8000-000000000002';
  supplier CONSTANT UUID := '70000000-0000-7000-8000-000000000003';
  inside CONSTANT UUID := 'b0000000-0000-7000-8000-000000000001';
  outside CONSTANT UUID := 'b0000000-0000-7000-8000-000000000002';
  namespace UUID;
  refused TEXT;
BEGIN
  PERFORM pg_temp.provision(admin, editor);
  namespace := pg_temp.namespace_of(admin);
  PERFORM pg_temp.act(admin::TEXT);
  PERFORM pg_temp.found_organization(namespace, organization);
  PERFORM pg_temp.add_member(namespace, organization, editor);
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  VALUES (namespace, project, 'project', namespace, organization, namespace, organization, 'organization', NULL);
  INSERT INTO resources (namespace_id, id, kind, organization_namespace_id, organization_id, parent_namespace_id, parent_id, parent_kind, created_by_id)
  SELECT namespace, kitchen, 'ownable', namespace, organization, namespace, project, 'project', admin FROM unnest(ARRAY[held, free, supplier]) kitchen;
  INSERT INTO kitchens (namespace_id, id, organization_namespace_id, organization_id, name)
  SELECT namespace, kitchen, namespace, organization, 'kitchen' FROM unnest(ARRAY[held, free, supplier]) kitchen;
  INSERT INTO shelves (namespace_id, id, kitchen_namespace_id, kitchen_id, supplier_namespace_id, supplier_id, label)
  VALUES (namespace, inside, namespace, held, namespace, supplier, 'Spices'), (namespace, outside, namespace, free, NULL, NULL, 'Jars');
  UPDATE shelves SET code = 'a1', former_codes = '{b2}', aliases = '{herbs}', spot = '(3,left)' WHERE id = inside;
  INSERT INTO edit_claims (namespace_id, id, organization_namespace_id, organization_id, resource_namespace_id, resource_id, resource_kind, user_id, holding)
  VALUES (namespace, uuidv7(), namespace, organization, namespace, held, 'ownable', editor, TRUE);
  PERFORM pg_temp.act(admin::TEXT);
  SET LOCAL ROLE authenticated;
  FOREACH refused IN ARRAY ARRAY[
    format('UPDATE shelves SET kitchen_id = %L WHERE id = %L', free, inside),
    format('UPDATE shelves SET kitchen_id = %L WHERE id = %L', held, outside),
    -- The `=` of each column holds both spellings for one value.
    format('UPDATE shelves SET label = %L WHERE id = %L', 'SPICES', inside),
    format('UPDATE shelves SET code = %L WHERE id = %L', 'A1', inside),
    format('UPDATE shelves SET former_codes = %L WHERE id = %L', '{B2}', inside),
    format('UPDATE shelves SET aliases = %L WHERE id = %L', '{HERBS}', inside),
    format('UPDATE shelves SET spot = %L WHERE id = %L', '(3,LEFT)', inside)
  ] LOOP
    BEGIN
      EXECUTE refused;
      RAISE EXCEPTION 'passes: %', refused;
    EXCEPTION WHEN object_in_use THEN
      NULL;
    END;
  END LOOP;
  UPDATE shelves SET note = 'dry', label = label, code = code, former_codes = former_codes, aliases = aliases, spot = spot WHERE id = inside;
  UPDATE shelves SET label = 'JARS' WHERE id = outside;
  DELETE FROM resources WHERE id = supplier;
  IF NOT EXISTS (SELECT 1 FROM shelves WHERE id = inside AND supplier_id IS NULL AND note = 'dry') THEN
    RAISE EXCEPTION 'the shelf of a held kitchen keeps a deleted supplier or loses its note';
  END IF;
  RESET ROLE;
  PERFORM pg_temp.act(editor::TEXT);
END
$$;
