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
  select clickmap into existing
  from public.clickmaps
  where source = new.source and session_id = new.session_id
  for update;

  if existing is null then
    existing := jsonb_build_object(
      'meta', jsonb_build_object('started_at', new.client_timestamp)
    );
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

  insert into public.clickmaps (source, session_id, gp_name, clickmap, updated_at)
  values (new.source, new.session_id, new.gp_name, existing, new.client_timestamp)
  on conflict (source, session_id) do update
    set clickmap = excluded.clickmap,
        gp_name = coalesce(excluded.gp_name, public.clickmaps.gp_name),
        updated_at = excluded.updated_at;

  return new;
end;
$$;

drop trigger if exists click_events_merge_trigger on public.click_events;

create trigger click_events_merge_trigger
after insert on public.click_events
for each row execute function public.merge_click_event_into_clickmap();
