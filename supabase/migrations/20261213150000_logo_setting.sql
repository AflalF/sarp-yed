-- Header logos (Government emblem, Ministry/SARP logo) shared with every signed-in user; the System Administrator uploads them in Settings.
insert into public.settings (key, value) values ('logos', '{}') on conflict (key) do nothing;
