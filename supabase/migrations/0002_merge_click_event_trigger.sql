-- 0002_merge_click_event_trigger.sql

create or replace function public.merge_click_event_into_clickmap()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  existing jsonb;
  category_map jsonb;
begin
  -- Materialize the row first so there is always something to lock, even for
  -- the very first event of a brand-new (source, session_id). Without this,
  -- concurrent first-events (e.g. HealthConnected's auto-scan burst) can each
  -- compute their own "existing = null" base and race on the insert below,
  -- with the loser silently discarding the winner's fields.
  insert into public.clickmaps (source, session_id, gp_name, call_id, triagist_name, triagist_practice)
  values (new.source, new.session_id, new.gp_name, new.call_id, new.triagist_name, new.triagist_practice)
  on conflict (source, session_id) do nothing;

  select clickmap into existing
  from public.clickmaps
  where source = new.source and session_id = new.session_id
  for update;

  -- Guard on key presence, not nullness of the whole row: clickmap defaults
  -- to '{}'::jsonb, which is non-null but still lacks 'meta'. jsonb_set below
  -- does not create missing intermediate parents, so checking `existing is
  -- null` alone would silently no-op and leave meta.updated_at unset forever.
  if not (existing ? 'meta') then
    existing := coalesce(existing, '{}'::jsonb)
      || jsonb_build_object('meta', jsonb_build_object('started_at', new.client_timestamp));
  end if;

  category_map := coalesce(existing -> new.category, '{}'::jsonb);

  if new.value = 'deselected' then
    category_map := category_map - new.field_key;
  else
    category_map := category_map || jsonb_build_object(
      new.field_key,
      jsonb_build_object('text', new.value, 'timestamp', new.client_timestamp)
    );
  end if;

  existing := jsonb_set(existing, array[new.category], category_map, true);
  existing := jsonb_set(existing, array['meta', 'updated_at'], to_jsonb(new.client_timestamp), true);

  insert into public.clickmaps (source, session_id, gp_name, call_id, triagist_name, triagist_practice, clickmap, updated_at)
  values (new.source, new.session_id, new.gp_name, new.call_id, new.triagist_name, new.triagist_practice, existing, new.client_timestamp)
  on conflict (source, session_id) do update
    set clickmap = excluded.clickmap,
        gp_name = coalesce(excluded.gp_name, public.clickmaps.gp_name),
        call_id = coalesce(excluded.call_id, public.clickmaps.call_id),
        triagist_name = coalesce(excluded.triagist_name, public.clickmaps.triagist_name),
        triagist_practice = coalesce(excluded.triagist_practice, public.clickmaps.triagist_practice),
        updated_at = excluded.updated_at;

  return new;
end;
$$;

drop trigger if exists click_events_merge_trigger on public.click_events;

create trigger click_events_merge_trigger
after insert on public.click_events
for each row execute function public.merge_click_event_into_clickmap();
