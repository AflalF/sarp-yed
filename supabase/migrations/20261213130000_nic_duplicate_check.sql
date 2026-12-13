-- Duplicate NIC check on the server: a Field Officer only sees their own district, so the browser cannot see every NIC.
-- A new record whose NIC is already on another (not withdrawn) record goes to Eligibility review instead of Registered.
create or replace function public.applicants_nic_check() returns trigger language plpgsql security definer set search_path = public as $$
declare other text;
begin
  -- the status column is derived later, so read the status from the record itself
  if coalesce(new.data->>'nic','') = '' or coalesce(new.data->>'status','') <> 'REG' then return new; end if;
  if tg_op = 'UPDATE' and old.nic is not distinct from (new.data->>'nic') and old.status <> 'DRF' then return new; end if; -- a Senior Team decision on an eligibility review is not overridden
  select coalesce(a.beneficiary_id, a.rec) into other from public.applicants a
   where a.nic = new.data->>'nic' and a.rec is distinct from new.rec and a.status <> 'WDN' limit 1;
  if other is not null then
    new.data := jsonb_set(new.data, '{status}', '"ELR"')
      || jsonb_build_object('eligibility', coalesce(new.data->'eligibility','[]'::jsonb) || to_jsonb(format('E3 NIC already exists on record %s (possible duplicate or data-entry error; server check)', other)));
  end if;
  return new;
end $$;
-- runs before applicants_before_write (triggers fire in name order), so the status it sets is the one checked
create trigger a0_applicants_nic_check before insert or update on public.applicants for each row execute function public.applicants_nic_check();
revoke execute on function public.applicants_nic_check() from anon, public;
