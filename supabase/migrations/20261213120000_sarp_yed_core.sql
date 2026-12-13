-- SARP YED Management System: core schema, row-level security and server-side checks
-- Every rule the browser applies is applied again here, so a modified browser cannot bypass it.

-- ---------- reference data ----------
create table public.districts (
  code text primary key check (code ~ '^[A-Z]{3}$'),
  name text not null unique,
  quota int not null default 0
);
insert into public.districts (code, name, quota) values
 ('VAV','Vavuniya',267),('MAN','Mannar',267),('PUT','Puttalam',267),('ANU','Anuradhapura',267),('KUR','Kurunegala',266),('MAT','Matale',266);

create table public.location_master (
  sarp_code text primary key check (sarp_code ~ '^[A-Z]{2,5}[0-9]{1,5}$'),
  district text not null references public.districts(name),
  ds text not null,
  gnd_name text not null,
  gnd_no text check (gnd_no is null or gnd_no ~ '^[A-Za-z0-9][A-Za-z0-9 /-]{0,19}$'),
  updated_at timestamptz not null default now()
);
create index location_master_ds on public.location_master (district, ds);
create table public.location_alias (
  alias text primary key,
  sarp_code text not null references public.location_master(sarp_code) on delete cascade
);

-- ---------- users ----------
create table public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text not null default '',
  role text check (role in ('FO','ST','FL','RV','MG','SL','GO','MIN','PMU','AD')),
  district_scope text references public.districts(code),
  active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- a profile is created for every new login; it has no role and no access until an administrator activates it
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (user_id, email, full_name) values (new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name', ''))
  on conflict (user_id) do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

create function public.me_role() returns text language sql stable security definer set search_path = public as
$$ select role from public.profiles where user_id = auth.uid() and active $$;
create function public.me_scope() returns text language sql stable security definer set search_path = public as
$$ select district_scope from public.profiles where user_id = auth.uid() and active $$;
create function public.me_name() returns text language sql stable security definer set search_path = public as
$$ select full_name from public.profiles where user_id = auth.uid() and active $$;

-- ---------- applicants (one row per applicant; the full record is kept in data) ----------
create sequence public.rec_seq;
create table public.id_counters (district text primary key references public.districts(code), n int not null default 0);
insert into public.id_counters (district) select code from public.districts;

create table public.applicants (
  rec text primary key,
  beneficiary_id text unique,
  district text references public.districts(code),
  ds text, gn text, sarp_code text,
  status text not null,
  name text, nic text,
  stv boolean not null default false,
  freelancer text,
  data jsonb not null,
  row_version int not null default 1,
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);
create index applicants_district on public.applicants (district);
create index applicants_status on public.applicants (status);
create index applicants_nic on public.applicants (nic);
create index applicants_updated on public.applicants (updated_at);

-- which role may move a record INTO each status (same-status edits are allowed to anyone who can see the record)
create table public.status_rules (status text primary key, roles text[] not null);
insert into public.status_rules values
 ('DRF','{FO,ST,MG,AD}'),('ELR','{FO,ST,MG,AD}'),('REG','{FO,ST,MG,AD}'),('INE','{ST,MG}'),('WDN','{FO,ST}'),
 ('STV','{ST,MIN}'),('SCR','{MIN}'),('PHV','{MIN}'),('CFP','{MIN}'),('OHD','{MIN}'),('REJ','{MIN}'),
 ('ISC','{ST}'),('INT','{ST,FO}'),('SHL','{ST}'),('NSL','{ST}'),('HLD','{ST}'),('ASG','{ST,MG}'),
 ('PIP','{FL,RV,MG,SL,PMU}'),('FNF','{FL}'),('UVR','{FL}'),('RFC','{RV,MG,SL,PMU,GO}'),('PMA','{RV}'),('AFS','{MG}'),
 ('SUB','{SL}'),('USR','{GO,SL,PMU}'),('SAP','{SL,PMU}'),('SRJ','{SL,PMU}');

create function public.can_see(a public.applicants) returns boolean language sql stable security definer set search_path = public as $$
  select case public.me_role()
    when 'FO'  then a.district = public.me_scope()
    when 'FL'  then a.freelancer = public.me_name()
    when 'GO'  then a.district = public.me_scope() and a.status in ('SUB','USR','SAP','SRJ')
    when 'PMU' then a.status in ('AFS','SUB','USR','SAP','SRJ') or (a.status = 'RFC' and coalesce((a.data->>'version')::int,1) > 1)
    when 'MIN' then a.stv
    when 'AD'  then false
    when 'ST' then true when 'RV' then true when 'MG' then true when 'SL' then true
    else false end
$$;

-- location mapping check (FR-LOC-006): district → DS → GND → SARP code must match the master data
create function public.location_errors(p_district text, p_ds text, p_gn text, p_sarp text, p_gnno text) returns text language plpgsql stable security definer set search_path = public as $$
declare dname text; m public.location_master; v_code text;
begin
  select d.name into dname from public.districts d where d.code = p_district;
  if dname is null then return 'District is missing or not a programme district'; end if;
  if coalesce(p_ds,'') = '' then return 'DS division is required'; end if;
  if not exists (select 1 from public.location_master lm where lm.district = dname and lm.ds = p_ds) then return format('DS division %s is not in %s', p_ds, dname); end if;
  if coalesce(p_sarp,'') = '' then return 'GND name and SARP code are required'; end if;
  v_code := coalesce((select la.sarp_code from public.location_alias la where la.alias = p_sarp), p_sarp);
  select * into m from public.location_master lm where lm.sarp_code = v_code;
  if m.sarp_code is null then return format('SARP code %s is not on the master data', p_sarp); end if;
  if m.district <> dname or m.ds <> p_ds or (coalesce(p_gn,'') <> '' and m.gnd_name <> p_gn) then
    return format('SARP code %s belongs to %s, %s, %s', m.sarp_code, m.gnd_name, m.ds, m.district); end if;
  if m.gnd_no is not null and coalesce(p_gnno,'') <> '' and p_gnno <> m.gnd_no then return format('GND number %s does not match the master data (%s)', p_gnno, m.gnd_no); end if;
  return null;
end $$;

create function public.applicants_before_write() returns trigger language plpgsql security definer set search_path = public as $$
declare r text := public.me_role(); err text; v_n int; allowed text[];
begin
  if r is null and auth.uid() is not null then raise exception 'Your account has no active role. Ask the System Administrator.'; end if;
  -- key columns always come from the record itself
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
  if r = 'FO' and new.district is distinct from public.me_scope() then raise exception 'Outside your district'; end if;
  if new.status <> 'DRF' then
    err := public.location_errors(new.district, new.ds, new.gn, new.sarp_code, new.data->>'gnNo');
    if err is not null then raise exception 'Location: %', err; end if;
  end if;
  -- beneficiary ID is issued here (never by the browser) once the applicant is registered
  if new.beneficiary_id is null and new.status not in ('DRF','ELR','INE','WDN') then
    update public.id_counters c set n = c.n + 1 where c.district = new.district returning c.n into v_n;
    new.beneficiary_id := format('SARP-%s-%s', new.district, lpad(v_n::text, 4, '0'));
  end if;
  new.data := new.data || jsonb_build_object('rec', new.rec, 'id', new.beneficiary_id, '_rv', new.row_version);
  new.updated_at := now(); new.updated_by := auth.uid();
  return new;
end $$;
create trigger applicants_before_write before insert or update on public.applicants for each row execute function public.applicants_before_write();

-- ---------- audit (append-only) ----------
create table public.audit_log (
  id bigserial primary key,
  at timestamptz not null default now(),
  user_id uuid default auth.uid(),
  user_name text, role text, action text not null, ref text
);
create function public.audit_before_insert() returns trigger language plpgsql security definer set search_path = public as $$
begin new.at := now(); new.user_id := auth.uid(); if auth.uid() is not null then new.user_name := public.me_name(); new.role := public.me_role(); end if; return new; end $$;
create trigger audit_before_insert before insert on public.audit_log for each row execute function public.audit_before_insert();
-- status changes are also logged by the server itself
create function public.applicants_after_write() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' or new.status is distinct from old.status then
    insert into public.audit_log (action, ref) values (format('Server: status %s → %s', case when tg_op = 'INSERT' then 'new' else old.status end, new.status), coalesce(new.beneficiary_id, new.rec));
  end if; return null;
end $$;
create trigger applicants_after_write after insert or update on public.applicants for each row execute function public.applicants_after_write();

-- ---------- settings ----------
create table public.settings (key text primary key, value jsonb not null, updated_at timestamptz not null default now(), updated_by uuid default auth.uid());
insert into public.settings (key, value) values
 ('cfg', '{"ageMin":18,"ageMax":35,"maxGrant":900000,"projectValue":2000000,"projectRule":"ceiling","aiEnabled":false,"aiTestPassed":false}'),
 ('people', '{"st":[],"fl":[]}');

-- ---------- location master replace (administrator) ----------
create function public.replace_location(p_districts text[], p_rows jsonb, p_aliases jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare removed int; added int;
begin
  if public.me_role() is distinct from 'AD' then raise exception 'Only the System Administrator can change the location master data'; end if;
  delete from public.location_master where district = any(p_districts) and sarp_code not in (select x->>4 from jsonb_array_elements(p_rows) x);
  get diagnostics removed = row_count;
  insert into public.location_master (district, ds, gnd_name, gnd_no, sarp_code, updated_at)
    select x->>0, x->>1, x->>2, nullif(x->>3,''), x->>4, now() from jsonb_array_elements(p_rows) x
  on conflict (sarp_code) do update set district = excluded.district, ds = excluded.ds, gnd_name = excluded.gnd_name, gnd_no = excluded.gnd_no, updated_at = now();
  get diagnostics added = row_count;
  insert into public.location_alias (alias, sarp_code) select k, v #>> '{}' from jsonb_each(coalesce(p_aliases,'{}'::jsonb)) as e(k, v)
    where exists (select 1 from public.location_master where sarp_code = v #>> '{}')
  on conflict (alias) do update set sarp_code = excluded.sarp_code;
  insert into public.audit_log (action) values (format('Location master data replaced for %s: %s rows written, %s removed', array_to_string(p_districts, ', '), added, removed));
  return jsonb_build_object('written', added, 'removed', removed);
end $$;

-- ---------- row-level security ----------
alter table public.districts enable row level security;
alter table public.location_master enable row level security;
alter table public.location_alias enable row level security;
alter table public.profiles enable row level security;
alter table public.applicants enable row level security;
alter table public.status_rules enable row level security;
alter table public.id_counters enable row level security;
alter table public.audit_log enable row level security;
alter table public.settings enable row level security;

create policy read_active on public.districts for select to authenticated using (public.me_role() is not null);
create policy read_active on public.location_master for select to authenticated using (public.me_role() is not null);
create policy read_active on public.location_alias for select to authenticated using (public.me_role() is not null);
create policy read_active on public.status_rules for select to authenticated using (public.me_role() is not null);
create policy read_active on public.settings for select to authenticated using (public.me_role() is not null);
create policy admin_write on public.settings for update to authenticated using (public.me_role() = 'AD') with check (public.me_role() = 'AD');
create policy admin_gnno on public.location_master for update to authenticated using (public.me_role() = 'AD') with check (public.me_role() = 'AD');

create policy own_or_admin on public.profiles for select to authenticated using (user_id = auth.uid() or public.me_role() in ('AD','MG'));
create policy admin_update on public.profiles for update to authenticated using (public.me_role() = 'AD') with check (public.me_role() = 'AD');
create function public.profiles_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.user_id = auth.uid() and (new.role is distinct from old.role or new.active is distinct from old.active) then raise exception 'You cannot change your own role or access'; end if;
  new.updated_at := now();
  insert into public.audit_log (action, ref) values (format('User %s: role %s, district %s, %s', new.email, coalesce(new.role,'none'), coalesce(new.district_scope,'all'), case when new.active then 'active' else 'inactive' end), new.email);
  return new;
end $$;
create trigger profiles_guard before update on public.profiles for each row execute function public.profiles_guard();

create policy see_in_scope on public.applicants for select to authenticated using (public.can_see(applicants));
create policy register on public.applicants for insert to authenticated with check (public.me_role() in ('FO','ST','MG','AD'));
create policy update_in_scope on public.applicants for update to authenticated using (public.can_see(applicants)) with check (public.me_role() is not null and public.me_role() <> 'AD');

create policy write_own on public.audit_log for insert to authenticated with check (public.me_role() is not null);
create policy read_mg_ad on public.audit_log for select to authenticated using (public.me_role() in ('MG','AD'));

revoke all on all tables in schema public from anon;
revoke execute on all functions in schema public from anon, public;
grant execute on function public.me_role(), public.me_scope(), public.me_name(), public.can_see(public.applicants), public.location_errors(text,text,text,text,text), public.replace_location(text[], jsonb, jsonb) to authenticated;
