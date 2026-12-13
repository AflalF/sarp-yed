-- Performance advisor items: evaluate auth.uid() once per query in the profiles policy; index foreign keys.
drop policy own_or_admin on public.profiles;
create policy own_or_admin on public.profiles for select to authenticated using (user_id = (select auth.uid()) or (select public.me_role()) in ('AD','MG'));
create index if not exists location_alias_sarp_code on public.location_alias (sarp_code);
create index if not exists profiles_district_scope on public.profiles (district_scope);
