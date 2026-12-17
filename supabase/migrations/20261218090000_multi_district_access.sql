-- Change 01: district access for Field Officers, Government Officials and Ministry Officials:
-- one district, several districts, or all districts. profiles.districts: null = all districts; otherwise the list.
-- (Other roles are not limited by district.)
alter table public.profiles add column if not exists districts text[];
update public.profiles set districts = array[district_scope] where district_scope is not null and districts is null;
alter table public.profiles add constraint profiles_districts_valid check (districts is null or (cardinality(districts) > 0 and districts <@ array['VAV','MAN','PUT','ANU','KUR','MAT']::text[]));

create or replace function public.me_districts() returns text[] language sql stable security definer set search_path = public as
$$ select districts from public.profiles where user_id = auth.uid() and active $$;
create or replace function public.in_my_districts(d text) returns boolean language sql stable security definer set search_path = public as
$$ select exists (select 1 from public.profiles p where p.user_id = auth.uid() and p.active and (p.districts is null or d = any(p.districts))) $$;
revoke execute on function public.me_districts(), public.in_my_districts(text) from anon, public;
grant execute on function public.me_districts(), public.in_my_districts(text) to authenticated;

-- who sees which applicant (unchanged except district lists, and the Ministry now limited by district too)
create or replace function public.can_see(a public.applicants) returns boolean language sql stable security definer set search_path = public as $$
  select case public.me_role()
    when 'FO'  then public.in_my_districts(a.district)
    when 'FL'  then a.freelancer = public.me_name()
    when 'GO'  then public.in_my_districts(a.district) and a.status in ('SUB','USR','SAP','SRJ')
    when 'PMU' then a.status in ('AFS','SUB','USR','SAP','SRJ') or (a.status = 'RFC' and coalesce((a.data->>'version')::int,1) > 1)
    when 'MIN' then a.stv and public.in_my_districts(a.district)
    when 'AD'  then false
    when 'ST' then true when 'RV' then true when 'MG' then true when 'SL' then true
    else false end
$$;

create or replace function public.applicants_before_write() returns trigger language plpgsql security definer set search_path = public as $function$
declare r text := public.me_role(); err text; v_n int; allowed text[];
begin
  if r is null and auth.uid() is not null then raise exception 'Your account has no active role. Ask the System Administrator.'; end if;
  new.district := new.data->>'district'; new.ds := new.data->>'ds'; new.gn := new.data->>'gn'; new.sarp_code := nullif(new.data->>'sarpCode','');
  new.status := new.data->>'status'; new.name := new.data->>'name'; new.nic := new.data->>'nic';
  new.stv := coalesce(jsonb_typeof(new.data->'stv') = 'object', false); new.freelancer := new.data#>>'{assignment,freelancer}';
  if new.status is null or not exists (select 1 from public.status_rules where status = new.status) then raise exception 'Unknown status %', new.status; end if;
  if tg_op = 'INSERT' then
    new.rec := 'R' || lpad(nextval('public.rec_seq')::text, 6, '0');
    new.beneficiary_id := null; new.row_version := 1; new.created_by := auth.uid(); new.created_at := now();
    if r is not null and r not in ('FO','ST','MG','AD') then raise exception 'Your role cannot register applicants'; end if;
    if new.status not in ('DRF','ELR','REG') then raise exception 'A new record must start as Draft, Eligibility review or Registered'; end if;
  else
    if (new.data->>'_rv') is distinct from old.row_version::text then raise exception 'conflict: this record was changed by someone else; it has been reloaded' using errcode = '40001'; end if;
    new.rec := old.rec; new.created_by := old.created_by; new.created_at := old.created_at; new.row_version := old.row_version + 1;
    new.beneficiary_id := old.beneficiary_id;
    if new.district is distinct from old.district and old.beneficiary_id is not null then raise exception 'The district cannot change after the beneficiary ID is issued'; end if;
    if new.status <> old.status and r is not null then
      select sr.roles into allowed from public.status_rules sr where sr.status = new.status;
      if not (r = any(allowed)) then raise exception 'Your role (%) cannot move a record to %', r, new.status; end if;
    end if;
  end if;
  if r = 'FO' and not public.in_my_districts(new.district) then raise exception 'Outside your district'; end if;
  if new.status <> 'DRF' then
    err := public.location_errors(new.district, new.ds, new.gn, new.sarp_code, new.data->>'gnNo');
    if err is not null then raise exception 'Location: %', err; end if;
  end if;
  if new.beneficiary_id is null and new.status not in ('DRF','ELR','INE','WDN') then
    update public.id_counters c set n = c.n + 1 where c.district = new.district returning c.n into v_n;
    new.beneficiary_id := format('SARP-%s-%s', new.district, lpad(v_n::text, 4, '0'));
  end if;
  new.data := new.data || jsonb_build_object('rec', new.rec, 'id', new.beneficiary_id, '_rv', new.row_version);
  new.updated_at := now(); new.updated_by := auth.uid();
  return new;
end $function$;

create or replace function public.profiles_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare self boolean := new.user_id = auth.uid();
begin
  -- older screens set only the single district (district_scope): carry it over to the district list
  if new.district_scope is distinct from old.district_scope and new.districts is not distinct from old.districts then
    new.districts := case when new.district_scope is null then null else array[new.district_scope] end;
  end if;
  if self and (new.roles is distinct from old.roles or new.active is distinct from old.active or new.districts is distinct from old.districts) then
    raise exception 'You cannot change your own role or access'; end if;
  if self and new.role is distinct from old.role and not (new.role = any(old.roles)) then
    raise exception 'You do not have that role'; end if;
  new.roles := array(select distinct r from unnest(new.roles) r order by r);
  if new.districts is not null then new.districts := array(select distinct d from unnest(new.districts) d order by d); end if;
  new.district_scope := case when new.districts is not null and cardinality(new.districts) = 1 then new.districts[1] end;
  if new.role is null or not (new.role = any(new.roles)) then
    new.role := (select r from unnest(new.roles) with ordinality u(r, i) order by array_position(array['AD','MG','ST','FO','MIN','RV','FL','SL','GO','PMU'], r) limit 1);
  end if;
  new.updated_at := now();
  if self and new.role is distinct from old.role and new.roles = old.roles then
    insert into public.audit_log (action, ref) values (format('Switched role: %s → %s', old.role, new.role), new.email);
  else
    insert into public.audit_log (action, ref) values (format('User %s: roles %s, districts %s, %s', new.email,
      coalesce(nullif(array_to_string(new.roles, ', '), ''), 'none'), coalesce(array_to_string(new.districts, ', '), 'all'), case when new.active then 'active' else 'inactive' end), new.email);
  end if;
  return new;
end $$;
revoke execute on function public.profiles_guard() from anon, public, authenticated;
