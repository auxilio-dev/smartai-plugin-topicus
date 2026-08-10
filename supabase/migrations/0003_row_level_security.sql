-- 0003_row_level_security.sql

alter table public.click_events enable row level security;
alter table public.clickmaps enable row level security;

-- Defense in depth: start from zero grants, then add back exactly what's needed.
revoke all on public.click_events from anon, authenticated;
revoke all on public.clickmaps from anon, authenticated;

grant usage on schema public to anon;
grant insert on public.click_events to anon;

create policy "anon can insert click events"
  on public.click_events
  for insert
  to anon
  with check (true);

-- No policies are created for anon on clickmaps: it has zero grants and zero
-- policies, so anon cannot read, insert, update, or delete it at all. Only the
-- SECURITY DEFINER trigger from Task 2 (running as the function owner) can
-- write to it.
