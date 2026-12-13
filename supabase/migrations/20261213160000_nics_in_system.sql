-- Upload check: which of these NIC numbers are already on a (not withdrawn) record anywhere?
-- Field Officers only see their own district, so the browser cannot answer this itself.
-- Returns only the NIC numbers that match (no names or other details). Data-entry roles only.
create or replace function public.nics_in_system(p_nics text[]) returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct a.nic), '{}')
  from public.applicants a
  where public.me_role() in ('FO','ST','MG','AD') and a.status <> 'WDN' and a.nic = any(p_nics)
$$;
revoke execute on function public.nics_in_system(text[]) from anon, public;
grant execute on function public.nics_in_system(text[]) to authenticated;
