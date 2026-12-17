-- SARP YED database rules QA. Runs every check as real signed-in roles (row-level security + triggers)
-- (counts only the QA records it creates, so it also works once real applicants exist)
-- and then raises an exception on purpose, so EVERYTHING it created is rolled back: no data is left behind.
-- The report is the text of that final exception.
do $qa$
declare
  rep text := ''; n int := 0; f int := 0;
  u_fo uuid := gen_random_uuid(); u_fo2 uuid := gen_random_uuid(); u_st uuid := gen_random_uuid(); u_min uuid := gen_random_uuid();
  u_ad uuid := gen_random_uuid(); u_new uuid := gen_random_uuid(); u_fl uuid := gen_random_uuid(); u_mg uuid := gen_random_uuid();
  v_rec text; v_rec2 text; v_rec3 text; v_id text; v_rv int; v_cnt int; v_txt text; ok boolean;
  vav jsonb := '{"district":"VAV","ds":"Vavuniya South","gn":"Asikulam","sarpCode":"VAU01"}';
  man jsonb := '{"district":"MAN","ds":"Madhu","gn":"Madhu","sarpCode":"MAN01"}';
  procedure_dummy int;
begin
  -- test accounts (rolled back at the end)
  insert into auth.users (id, email, raw_user_meta_data, aud, role) values
    (u_fo,'qa-fo@qa.invalid','{"full_name":"QA Field VAV"}','authenticated','authenticated'),
    (u_fo2,'qa-fo2@qa.invalid','{"full_name":"QA Field MAN"}','authenticated','authenticated'),
    (u_st,'qa-st@qa.invalid','{"full_name":"QA Senior"}','authenticated','authenticated'),
    (u_min,'qa-min@qa.invalid','{"full_name":"QA Ministry"}','authenticated','authenticated'),
    (u_ad,'qa-ad@qa.invalid','{"full_name":"QA Admin"}','authenticated','authenticated'),
    (u_new,'qa-new@qa.invalid','{"full_name":"QA Not Active"}','authenticated','authenticated'),
    (u_fl,'qa-fl@qa.invalid','{"full_name":"QA Freelancer"}','authenticated','authenticated'),
    (u_mg,'qa-mg@qa.invalid','{"full_name":"QA Manager"}','authenticated','authenticated');
  n:=n+1; select count(*) into v_cnt from public.profiles where user_id in (u_fo,u_new) and role is null and active = false;
  rep := rep || format(E'DB-%s %s New sign-up gets a profile with no role and no access\n', n, case when v_cnt=2 then 'PASS' else 'FAIL' end); if v_cnt<>2 then f:=f+1; end if;
  update public.profiles set roles='{FO}', role='FO', districts='{VAV}', active=true where user_id=u_fo;
  update public.profiles set roles='{FO}', role='FO', districts='{MAN}', active=true where user_id=u_fo2;
  update public.profiles set roles='{ST}', role='ST', active=true where user_id=u_st;
  update public.profiles set roles='{MIN}', role='MIN', active=true where user_id=u_min;
  update public.profiles set roles='{AD}', role='AD', active=true where user_id=u_ad;
  update public.profiles set roles='{FL}', role='FL', active=true where user_id=u_fl;
  update public.profiles set roles='{MG}', role='MG', active=true where user_id=u_mg;

  -- helper: act as a user
  -- (set_config with is_local=true lasts until the end of this transaction)
  perform set_config('request.jwt.claims', json_build_object('sub',u_fo,'role','authenticated')::text, true);
  execute 'set local role authenticated';

  -- 1 FO registers in own district: server assigns record number and beneficiary ID
  n:=n+1; begin
    insert into public.applicants (rec, data) values ('TMP-1', vav || '{"status":"REG","name":"QA One","nic":"QA0000000001V"}') returning rec, beneficiary_id, (data->>'_rv')::int into v_rec, v_id, v_rv;
    ok := v_rec ~ '^R\d{6}$' and v_id ~ '^SARP-VAV-\d{4}$' and v_rv = 1;
  exception when others then ok:=false; v_id:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Field Officer registers in own district; server issues record %s and ID %s\n', n, case when ok then 'PASS' else 'FAIL' end, v_rec, v_id); if not ok then f:=f+1; end if;

  -- 2 FO outside district refused
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-2', man || '{"status":"REG","name":"QA Two"}'); ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like '%Outside your district%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Field Officer cannot register outside own district (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 3 wrong SARP code for the DS refused
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-3', '{"district":"VAV","ds":"Vavuniya South","gn":"Asikulam","sarpCode":"MAN01","status":"REG","name":"QA Three"}'); ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like 'Location:%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Location that does not match the master data is refused (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 4 missing GND refused once registered
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-4', '{"district":"VAV","ds":"Vavuniya South","gn":"","sarpCode":"","status":"REG","name":"QA Four"}'); ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like 'Location:%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Registered record without a GND is refused (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 5 draft without location accepted, no ID
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-5', '{"district":"VAV","ds":"","status":"DRF","name":"QA Draft"}') returning beneficiary_id into v_id; ok := v_id is null;
  exception when others then ok:=false; v_id:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Draft without a location is accepted and gets no beneficiary ID\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 6 new record cannot start beyond Registered
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-6', vav || '{"status":"STV","name":"QA Six"}'); ok:=false; v_txt:='accepted';
  exception when others then ok := true; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s A new record cannot start at a later status (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 7 FO cannot verify (STV)
  n:=n+1; begin update public.applicants set data = data || '{"status":"STV","stv":{"by":"x"}}' where rec = v_rec; ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like '%cannot move a record to STV%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Field Officer cannot do the Senior Team verification (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 8 stale edit refused
  n:=n+1; begin update public.applicants set data = data || '{"_rv":99,"name":"Changed"}' where rec = v_rec; ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like 'conflict%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Edit based on an out-of-date copy is refused (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, left(v_txt,60)); if not ok then f:=f+1; end if;

  -- 9 correct edit bumps version
  n:=n+1; begin update public.applicants set data = data || '{"phone":"0770000000"}' where rec = v_rec returning (data->>'_rv')::int into v_rv; ok := v_rv = 2;
  exception when others then ok:=false; end;
  rep := rep || format(E'DB-%s %s Up-to-date edit is saved and the version goes to 2\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 10 FO cannot read the audit log but can write to it (name and role stamped by server)
  n:=n+1; insert into public.audit_log (action, ref) values ('QA entry', v_rec); select count(*) into v_cnt from public.audit_log; ok := v_cnt = 0;
  rep := rep || format(E'DB-%s %s Field Officer can add to but not read the audit log\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 11 FO cannot change settings or location master
  n:=n+1; update public.settings set value='{"x":1}' where key='cfg'; get diagnostics v_cnt = row_count;
  begin perform public.replace_location(array['Vavuniya'], '[]'::jsonb, '{}'::jsonb); ok := false; exception when others then ok := v_cnt = 0; end;
  rep := rep || format(E'DB-%s %s Field Officer cannot change settings or the location master data\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 12 FO cannot change own role
  n:=n+1; begin update public.profiles set roles='{AD}', role='AD' where user_id=u_fo; get diagnostics v_cnt = row_count; ok := v_cnt = 0; exception when others then ok := true; end;
  rep := rep || format(E'DB-%s %s Field Officer cannot give themselves another role\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 13 internal functions not callable
  n:=n+1; begin perform public.location_errors('VAV','a','b','c',null); ok:=false; exception when insufficient_privilege then ok:=true; when others then ok:=false; end;
  rep := rep || format(E'DB-%s %s Internal database functions cannot be called directly\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- 14 the other Field Officer (Mannar) cannot see the Vavuniya record
  perform set_config('request.jwt.claims', json_build_object('sub',u_fo2,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.applicants where name like 'QA %'; ok := v_cnt = 0;
  update public.applicants set data = data || '{"name":"hijack"}' where rec = v_rec; get diagnostics procedure_dummy = row_count; ok := ok and procedure_dummy = 0;
  rep := rep || format(E'DB-%s %s Field Officer in another district cannot see or change the record\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- Senior Team
  perform set_config('request.jwt.claims', json_build_object('sub',u_st,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.applicants where name like 'QA %'; ok := v_cnt = 2;
  rep := rep || format(E'DB-%s %s Senior Team sees records in all districts (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_cnt); if not ok then f:=f+1; end if;

  -- 16 duplicate NIC across districts -> eligibility review, no ID
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-7', man || '{"status":"REG","name":"QA Dup","nic":"QA0000000001V"}') returning rec, status, beneficiary_id into v_rec2, v_txt, v_id; ok := v_txt = 'ELR' and v_id is null;
  exception when others then ok:=false; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Same NIC in another district goes to eligibility review, no ID (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 17 Senior Team verifies
  n:=n+1; begin select (data->>'_rv')::int into v_rv from public.applicants where rec=v_rec;
    update public.applicants set data = data || jsonb_build_object('status','STV','stv',jsonb_build_object('by','QA Senior'),'_rv',v_rv) where rec = v_rec returning status into v_txt; ok := v_txt = 'STV';
  exception when others then ok:=false; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Senior Team verifies a registered record (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- 18 district cannot change after ID
  n:=n+1; begin select (data->>'_rv')::int into v_rv from public.applicants where rec=v_rec;
    update public.applicants set data = data || man || jsonb_build_object('_rv',v_rv) where rec = v_rec; ok:=false; v_txt:='accepted';
  exception when others then ok := sqlerrm like '%district cannot change%'; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s District cannot change once the beneficiary ID is issued\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- Ministry
  perform set_config('request.jwt.claims', json_build_object('sub',u_min,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.applicants where name like 'QA %'; ok := v_cnt = 1;
  rep := rep || format(E'DB-%s %s Ministry sees only Senior-Team-verified records (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_cnt); if not ok then f:=f+1; end if;
  n:=n+1; begin select (data->>'_rv')::int into v_rv from public.applicants where rec=v_rec;
    update public.applicants set data = data || jsonb_build_object('status','SCR','_rv',v_rv) where rec = v_rec returning status into v_txt; ok := v_txt = 'SCR';
  exception when others then ok:=false; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s Ministry records its screening decision (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;
  n:=n+1; update public.applicants set data = data || '{"name":"x"}' where rec = v_rec2; get diagnostics v_cnt = row_count; ok := v_cnt = 0;
  rep := rep || format(E'DB-%s %s Ministry cannot touch unverified records\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-8', vav || '{"status":"REG","name":"QA Min"}'); ok:=false; exception when others then ok:=true; end;
  rep := rep || format(E'DB-%s %s Ministry cannot register applicants\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- Freelancer
  perform set_config('request.jwt.claims', json_build_object('sub',u_fl,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.applicants; ok := v_cnt = 0;
  rep := rep || format(E'DB-%s %s Freelancer sees no records until one is assigned to them\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- Manager
  perform set_config('request.jwt.claims', json_build_object('sub',u_mg,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.audit_log where action = 'QA entry'; ok := v_cnt = 1;
  select count(*) into procedure_dummy from public.audit_log where action = 'QA entry' and user_name = 'QA Field VAV' and role = 'FO'; ok := ok and procedure_dummy = 1;
  rep := rep || format(E'DB-%s %s Manager reads the audit log; entries carry the server-stamped name and role\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; begin update public.audit_log set action='edited'; get diagnostics v_cnt = row_count; ok := v_cnt = 0; exception when others then ok := true; end;
  begin delete from public.audit_log; get diagnostics v_cnt = row_count; ok := ok and v_cnt = 0; exception when others then null; end;
  rep := rep || format(E'DB-%s %s Audit log cannot be edited or deleted\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; update public.settings set value=value where key='cfg'; get diagnostics v_cnt = row_count; ok := v_cnt = 0;
  rep := rep || format(E'DB-%s %s Only the System Administrator can change settings (Manager refused)\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- System Administrator
  perform set_config('request.jwt.claims', json_build_object('sub',u_ad,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.applicants; ok := v_cnt = 0;
  rep := rep || format(E'DB-%s %s System Administrator does not see applicant personal data\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; update public.settings set value=value where key='cfg'; get diagnostics v_cnt = row_count; ok := v_cnt = 1;
  rep := rep || format(E'DB-%s %s System Administrator can change settings\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; begin update public.profiles set active=false where user_id=u_ad; ok:=false; exception when others then ok := sqlerrm like '%own role%'; end;
  rep := rep || format(E'DB-%s %s System Administrator cannot remove their own access\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; update public.profiles set roles='{ST}', role='ST', active=true where user_id=u_new; get diagnostics v_cnt = row_count; ok := v_cnt = 1;
  rep := rep || format(E'DB-%s %s System Administrator activates another user\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; begin v_txt := public.replace_location(array['Vavuniya'], (select jsonb_agg(jsonb_build_array(district,ds,gnd_name,coalesce(gnd_no,''),sarp_code)) from public.location_master where district='Vavuniya'), '{}'::jsonb)::text; ok := v_txt like '%"removed": 0%';
  exception when others then ok:=false; v_txt:=sqlerrm; end;
  rep := rep || format(E'DB-%s %s System Administrator can reload location master data (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;

  -- inactive user (activated above, so deactivate again as admin first)
  update public.profiles set active=false where user_id=u_new;
  perform set_config('request.jwt.claims', json_build_object('sub',u_new,'role','authenticated')::text, true);
  n:=n+1; select count(*) into v_cnt from public.location_master; ok := v_cnt = 0;
  begin insert into public.applicants (rec, data) values ('TMP-9', vav || '{"status":"REG","name":"QA In"}'); ok:=false; exception when others then null; end;
  rep := rep || format(E'DB-%s %s Account without access sees nothing and cannot register\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- anonymous (not signed in)
  execute 'reset role'; execute 'set local role anon';
  n:=n+1; begin select count(*) into v_cnt from public.applicants; ok:=false; exception when insufficient_privilege then ok:=true; end;
  begin select count(*) into v_cnt from public.profiles; ok:=false; exception when insufficient_privilege then ok := ok; end;
  rep := rep || format(E'DB-%s %s Visitors who are not signed in cannot read any table\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  execute 'reset role';

  raise exception E'QA_REPORT %/% passed\n%', n - f, n, rep;
end $qa$;
