-- SARP YED multi-district access QA (Change 01). Runs as real signed-in roles (row-level security + triggers),
-- then raises an exception on purpose so everything it created is rolled back. The report is the exception text.
do $qa$
declare
  rep text := ''; n int := 0; f int := 0; ok boolean; v_txt text; v_cnt int; v_arr text[]; v_sc text;
  u_fo uuid := gen_random_uuid(); u_foall uuid := gen_random_uuid(); u_min uuid := gen_random_uuid(); u_minall uuid := gen_random_uuid(); u_go uuid := gen_random_uuid();
  tag text := 'QA-DIST-' || substr(md5(random()::text), 1, 6);
  v_all int; v_put int;
  loc jsonb := '{"VAV":{"district":"VAV","ds":"Vavuniya South","gn":"Asikulam","sarpCode":"VAU01"},"MAN":{"district":"MAN","ds":"Madhu","gn":"Madhu","sarpCode":"MAN01"},"PUT":{"district":"PUT","ds":"Arachchikattuwa","gn":"Arachchikattuwa East","sarpCode":"PUT01"}}';
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (u_fo, 'qa-d-fo@qa.invalid', '{"full_name":"QA FO VAV MAN"}'), (u_foall, 'qa-d-foall@qa.invalid', '{"full_name":"QA FO All"}'),
    (u_min, 'qa-d-min@qa.invalid', '{"full_name":"QA MIN VAV"}'), (u_minall, 'qa-d-minall@qa.invalid', '{"full_name":"QA MIN All"}'),
    (u_go, 'qa-d-go@qa.invalid', '{"full_name":"QA GO MAN PUT"}');
  update public.profiles set roles = '{FO}', role = 'FO', districts = '{MAN,VAV,MAN}', active = true where user_id = u_fo;
  update public.profiles set roles = '{FO}', role = 'FO', districts = null, active = true where user_id = u_foall;
  update public.profiles set roles = '{MIN}', role = 'MIN', districts = '{VAV}', active = true where user_id = u_min;
  update public.profiles set roles = '{MIN}', role = 'MIN', districts = null, active = true where user_id = u_minall;
  update public.profiles set roles = '{GO}', role = 'GO', districts = '{PUT,MAN}', active = true where user_id = u_go;

  -- D-01 list is sorted and de-duplicated; single-district column follows
  n:=n+1; select districts, district_scope into v_arr, v_sc from public.profiles where user_id = u_fo;
  ok := v_arr = '{MAN,VAV}' and v_sc is null;
  rep := rep || format(E'D-%s %s Several districts saved sorted, without duplicates (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_arr); if not ok then f:=f+1; end if;
  n:=n+1; select district_scope into v_sc from public.profiles where user_id = u_min; ok := v_sc = 'VAV';
  rep := rep || format(E'D-%s %s One district also fills the single-district column (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_sc); if not ok then f:=f+1; end if;

  -- D-03/04 invalid lists refused
  n:=n+1; begin update public.profiles set districts = '{}' where user_id = u_foall; ok := false; v_txt := 'accepted';
  exception when others then ok := sqlerrm like '%profiles_districts_valid%'; v_txt := sqlerrm; end;
  rep := rep || format(E'D-%s %s Empty district list refused (use All instead)\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;
  n:=n+1; begin update public.profiles set districts = '{VAV,XYZ}' where user_id = u_foall; ok := false; v_txt := 'accepted';
  exception when others then ok := sqlerrm like '%profiles_districts_valid%'; v_txt := sqlerrm; end;
  rep := rep || format(E'D-%s %s Unknown district code refused\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- D-05 older screens that set only the single district still work
  n:=n+1; update public.profiles set district_scope = 'KUR' where user_id = u_foall;
  select districts into v_arr from public.profiles where user_id = u_foall; ok := v_arr = '{KUR}';
  update public.profiles set district_scope = null where user_id = u_foall;
  select districts into v_arr from public.profiles where user_id = u_foall; ok := ok and v_arr is null;
  rep := rep || format(E'D-%s %s Setting the single district (older screens) updates the list, and clearing it means all\n', n, case when ok then 'PASS' else 'FAIL' end); if not ok then f:=f+1; end if;

  -- base records (as the database owner): drafts in VAV, MAN, PUT; verified (stv) and submitted copies
  insert into public.applicants (rec, data) values
    ('TMP-a', (loc->'VAV') || jsonb_build_object('status','DRF','name',tag)),
    ('TMP-b', (loc->'MAN') || jsonb_build_object('status','DRF','name',tag)),
    ('TMP-c', (loc->'PUT') || jsonb_build_object('status','DRF','name',tag));

  -- Field Officer with VAV + MAN
  perform set_config('request.jwt.claims', json_build_object('sub', u_fo, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n:=n+1; begin
    insert into public.applicants (rec, data) values ('TMP-1', (loc->'VAV') || jsonb_build_object('status','DRF','name',tag));
    insert into public.applicants (rec, data) values ('TMP-2', (loc->'MAN') || jsonb_build_object('status','DRF','name',tag)); ok := true; v_txt := 'both saved';
  exception when others then ok := false; v_txt := sqlerrm; end;
  rep := rep || format(E'D-%s %s Field Officer with Vavuniya + Mannar registers in both (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-3', (loc->'PUT') || jsonb_build_object('status','DRF','name',tag)); ok := false; v_txt := 'accepted';
  exception when others then ok := sqlerrm like '%Outside your district%'; v_txt := sqlerrm; end;
  rep := rep || format(E'D-%s %s Same officer cannot register in Puttalam (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;
  n:=n+1; select count(*), count(*) filter (where district = 'PUT') into v_all, v_put from public.applicants where name = tag;
  ok := v_all = 4 and v_put = 0;
  rep := rep || format(E'D-%s %s Same officer sees only Vavuniya + Mannar records (%s seen, %s Puttalam)\n', n, case when ok then 'PASS' else 'FAIL' end, v_all, v_put); if not ok then f:=f+1; end if;
  n:=n+1; begin update public.profiles set districts = null where user_id = u_fo; get diagnostics v_cnt = row_count;
    select districts into v_arr from public.profiles where user_id = u_fo; ok := v_arr = '{MAN,VAV}'; v_txt := coalesce(array_to_string(v_arr, ','), 'all');
  exception when others then ok := true; v_txt := sqlerrm; end;
  rep := rep || format(E'D-%s %s A user cannot widen their own district access (%s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_txt); if not ok then f:=f+1; end if;
  execute 'reset role';

  -- Field Officer with all districts
  perform set_config('request.jwt.claims', json_build_object('sub', u_foall, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n:=n+1; begin insert into public.applicants (rec, data) values ('TMP-4', (loc->'PUT') || jsonb_build_object('status','DRF','name',tag)); ok := true; v_txt := 'saved';
  exception when others then ok := false; v_txt := sqlerrm; end;
  select count(*) into v_all from public.applicants where name = tag; ok := ok and v_all = 6;
  rep := rep || format(E'D-%s %s Field Officer with all districts registers in Puttalam and sees every district (%s records, %s)\n', n, case when ok then 'PASS' else 'FAIL' end, v_all, v_txt); if not ok then f:=f+1; end if;
  execute 'reset role';

  perform set_config('request.jwt.claims', '{}', true);
  -- release VAV and PUT records to the Ministry (Senior Team Verified) and submit MAN + PUT
  update public.applicants set data = data || jsonb_build_object('stv', '{"by":"QA"}'::jsonb, '_rv', row_version::text) where name = tag and district in ('VAV','PUT');
  update public.applicants set data = data || jsonb_build_object('_rv', row_version::text, 'status', 'SUB') where name = tag and district in ('MAN','PUT');

  perform set_config('request.jwt.claims', json_build_object('sub', u_min, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n:=n+1; select count(*), count(*) filter (where district <> 'VAV') into v_all, v_put from public.applicants where name = tag;
  ok := v_all >= 1 and v_put = 0;
  rep := rep || format(E'D-%s %s Ministry Official with Vavuniya sees only verified Vavuniya records (%s seen, %s other)\n', n, case when ok then 'PASS' else 'FAIL' end, v_all, v_put); if not ok then f:=f+1; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', u_minall, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n:=n+1; select count(*), count(*) filter (where not stv) into v_all, v_put from public.applicants where name = tag;
  ok := v_all >= 2 and v_put = 0 and (select count(distinct district) from public.applicants where name = tag) = 2;
  rep := rep || format(E'D-%s %s Ministry Official with all districts sees verified records in every district, nothing unverified (%s seen)\n', n, case when ok then 'PASS' else 'FAIL' end, v_all); if not ok then f:=f+1; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', u_go, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  n:=n+1; select count(*), count(*) filter (where district not in ('MAN','PUT') or status <> 'SUB') into v_all, v_put from public.applicants where name = tag;
  ok := v_all >= 2 and v_put = 0;
  rep := rep || format(E'D-%s %s Government Official with Mannar + Puttalam sees submitted records in those two only (%s seen)\n', n, case when ok then 'PASS' else 'FAIL' end, v_all); if not ok then f:=f+1; end if;
  execute 'reset role';

  raise exception E'DISTRICT QA (rolled back): % of % passed\n%', n - f, n, rep;
end $qa$;
