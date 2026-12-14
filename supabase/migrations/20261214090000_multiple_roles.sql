-- Multiple roles per user. `roles` = every role the System Administrator gave the person; `role` = the role they are
-- working in now (one of `roles`). All row-level security and triggers keep reading the active role (me_role()),
-- so each action is checked, and logged, under the role the person chose for it.
alter table public.profiles add column if not exists roles text[] not null default '{}';
update public.profiles set roles = array[role] where role is not null and roles = '{}';
alter table public.profiles add constraint profiles_roles_valid check (roles <@ array['FO','ST','FL','RV','MG','SL','GO','MIN','PMU','AD']::text[]);
alter table public.profiles add constraint profiles_active_role check (role is null or role = any(roles));

create or replace function public.profiles_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare self boolean := new.user_id = auth.uid();
begin
  -- nobody changes their own roles, district or access; they may only switch between roles they already have
  if self and (new.roles is distinct from old.roles or new.active is distinct from old.active or new.district_scope is distinct from old.district_scope) then
    raise exception 'You cannot change your own role or access'; end if;
  if self and new.role is distinct from old.role and not (new.role = any(old.roles)) then
    raise exception 'You do not have that role'; end if;
  new.roles := array(select distinct r from unnest(new.roles) r order by r);
  if new.role is null or not (new.role = any(new.roles)) then
    new.role := (select r from unnest(new.roles) with ordinality u(r, i) order by array_position(array['AD','MG','ST','FO','MIN','RV','FL','SL','GO','PMU'], r) limit 1);
  end if;
  new.updated_at := now();
  if self and new.role is distinct from old.role and new.roles = old.roles then
    insert into public.audit_log (action, ref) values (format('Switched role: %s → %s', old.role, new.role), new.email);
  else
    insert into public.audit_log (action, ref) values (format('User %s: roles %s, district %s, %s', new.email,
      coalesce(nullif(array_to_string(new.roles, ', '), ''), 'none'), coalesce(new.district_scope, 'all'), case when new.active then 'active' else 'inactive' end), new.email);
  end if;
  return new;
end $$;
revoke execute on function public.profiles_guard() from anon, public, authenticated;

-- switch the active role (only to a role the person has; the update goes through profiles_guard)
create or replace function public.set_active_role(p_role text) returns text language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set role = p_role where user_id = auth.uid() and active and p_role = any(roles);
  if not found then raise exception 'You do not have that role'; end if;
  return p_role;
end $$;
revoke execute on function public.set_active_role(text) from anon, public;
grant execute on function public.set_active_role(text) to authenticated;
