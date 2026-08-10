-- 0001_click_events_schema.sql

create table if not exists public.click_events (
  id bigint generated always as identity primary key,
  source text not null check (source in ('topicus', 'healthconnected')),
  session_id text not null,
  gp_name text,
  category text not null check (category in ('abcd', 'triagecriteria', 'ingangsklachten', 'urgency')),
  field_key text not null,
  value text not null,
  client_timestamp timestamptz not null,
  created_at timestamptz not null default now()
);

create index if not exists click_events_session_idx
  on public.click_events (source, session_id);

create table if not exists public.clickmaps (
  source text not null,
  session_id text not null,
  gp_name text,
  clickmap jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (source, session_id)
);
