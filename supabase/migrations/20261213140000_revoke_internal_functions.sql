-- Trigger and internal helper functions are not meant to be called through the API.
-- (Triggers still run: PostgreSQL checks EXECUTE on a trigger function only when the trigger is created.)
-- me_role, me_scope and can_see stay callable because the row-level security policies use them;
-- replace_location stays callable and refuses anyone but the System Administrator.
revoke execute on function public.applicants_after_write() from authenticated;
revoke execute on function public.applicants_before_write() from authenticated;
revoke execute on function public.applicants_nic_check() from authenticated;
revoke execute on function public.audit_before_insert() from authenticated;
revoke execute on function public.handle_new_user() from authenticated;
revoke execute on function public.profiles_guard() from authenticated;
revoke execute on function public.location_errors(text, text, text, text, text) from authenticated;
revoke execute on function public.me_name() from authenticated;
-- id_counters: no policies on purpose (no direct access; only the beneficiary-ID trigger writes it)
comment on table public.id_counters is 'Beneficiary ID counters per district. No API access: RLS on with no policies; written only by applicants_before_write().';
