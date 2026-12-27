-- ChessHub Swiss Pairing — run in Supabase → SQL editor. Safe to re-run (also upgrades the first version).
-- Rules enforced HERE (not just in the browser):
--   • only signed-in users can create a tournament
--   • "through a club" is only allowed for a club the user owns (clubs.user_id = auth.uid())
--   • editing needs the organizer's login OR the private organizer key link
create table if not exists public.swiss_events (
  id         text primary key default substr(replace(gen_random_uuid()::text,'-',''),1,10),
  edit_key   text not null default replace(gen_random_uuid()::text,'-',''),
  data       jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.swiss_events
  add column if not exists owner_id   uuid,
  add column if not exists club_id    text,
  add column if not exists club_name  text,
  add column if not exists organizer  text,
  add column if not exists listed     boolean not null default true,
  add column if not exists title      text,
  add column if not exists event_date date,
  add column if not exists rounds     int,
  add column if not exists played     int  not null default 0,
  add column if not exists players    int  not null default 0,
  add column if not exists done       boolean not null default false;
alter table public.swiss_events enable row level security;      -- no policies: table is only reachable via the functions below
create index if not exists swiss_events_club_idx on public.swiss_events(club_id);
create index if not exists swiss_events_owner_idx on public.swiss_events(owner_id);

drop function if exists public.swiss_create(jsonb);
drop function if exists public.swiss_get(text);

create or replace function public.swiss_create(p_data jsonb, p_club_id text, p_organizer text, p_listed boolean)
returns json language plpgsql security definer set search_path = public as $$
declare r public.swiss_events; v_club text;
begin
  if auth.uid() is null then raise exception 'Please sign in to create a tournament'; end if;
  if pg_column_size(p_data) > 300000 then raise exception 'too large'; end if;
  if p_club_id is not null and p_club_id <> '' then
    select name into v_club from public.clubs where id::text = p_club_id and user_id = auth.uid();
    if v_club is null then raise exception 'You can only create tournaments for a club you own'; end if;
  end if;
  insert into public.swiss_events(data, owner_id, club_id, club_name, organizer, listed, title, event_date, rounds, players)
  values (p_data, auth.uid(), nullif(p_club_id,''), v_club, left(coalesce(p_organizer,''),80), coalesce(p_listed,true),
          left(p_data->>'name',80), (p_data->>'date')::date, (p_data->>'rounds')::int, jsonb_array_length(p_data->'players'))
  returning * into r;
  return json_build_object('id', r.id, 'key', r.edit_key);
end $$;

create or replace function public.swiss_get(p_id text) returns json
language sql security definer stable set search_path = public as $$
  select json_build_object('data', data, 'club_id', club_id, 'club_name', club_name, 'organizer', organizer,
         'mine', coalesce(owner_id = auth.uid(), false),
         'key', case when owner_id = auth.uid() then edit_key end)
  from public.swiss_events where id = p_id $$;

create or replace function public.swiss_save(p_id text, p_key text, p_data jsonb) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if pg_column_size(p_data) > 300000 then raise exception 'too large'; end if;
  update public.swiss_events
     set data = p_data, updated_at = now(), title = left(p_data->>'name',80), event_date = (p_data->>'date')::date,
         rounds = (p_data->>'rounds')::int, players = jsonb_array_length(p_data->'players'),
         played = jsonb_array_length(p_data->'rds'), done = coalesce((p_data->>'done')::boolean,false)
   where id = p_id and (edit_key = p_key or owner_id = auth.uid());
  return found;
end $$;

-- Public list (only tournaments the organizer chose to list). p_club filters to one club.
create or replace function public.swiss_list(p_club text default null, p_limit int default 40) returns json
language sql security definer stable set search_path = public as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select id, title, event_date, club_id, club_name, organizer, rounds, played, players, done
    from public.swiss_events
    where listed and (p_club is null or club_id = p_club)
    order by event_date desc nulls last, created_at desc limit least(coalesce(p_limit,40),100)) x $$;

-- The signed-in user's own tournaments
create or replace function public.swiss_mine() returns json
language sql security definer stable set search_path = public as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select id, edit_key as key, title, event_date, club_id, club_name, rounds, played, players, done
    from public.swiss_events where owner_id = auth.uid() and auth.uid() is not null
    order by created_at desc limit 50) x $$;

-- How many listed Swiss tournaments each club has run (for badges on the Clubs page)
create or replace function public.swiss_club_counts() returns json
language sql security definer stable set search_path = public as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select club_id, count(*)::int as n from public.swiss_events
    where listed and club_id is not null group by club_id) x $$;

revoke all on function public.swiss_create(jsonb,text,text,boolean) from public, anon;
grant execute on function public.swiss_create(jsonb,text,text,boolean) to authenticated;
grant execute on function public.swiss_get(text), public.swiss_save(text,text,jsonb), public.swiss_list(text,int),
                          public.swiss_club_counts() to anon, authenticated;
revoke all on function public.swiss_mine() from public, anon;
grant execute on function public.swiss_mine() to authenticated;
