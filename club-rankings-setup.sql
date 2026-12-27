-- ChessHub Pakistan — club rankings, founders, admin access
-- Run once in Supabase → SQL Editor. Safe to re-run.
-- Run AFTER supabase-rls-policies.sql.

-- ───────── 1. Founders (several per club) ─────────
alter table clubs add column if not exists founders text[] not null default '{}';

-- ───────── 2. Who may manage a club? ─────────
-- The site admin (your email) or the person who registered the club.
create or replace function is_club_manager(p_club text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(auth.jwt() ->> 'email','') = 'shafaysami16@gmail.com'
      or exists (select 1 from clubs c where c.id::text = p_club and c.user_id = auth.uid());
$$;

-- Admin can edit/delete ANY club (owner policies from before still apply)
drop policy if exists "Admin can update any club" on clubs;
create policy "Admin can update any club" on clubs for update
  using (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com')
  with check (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com');
drop policy if exists "Admin can delete any club" on clubs;
create policy "Admin can delete any club" on clubs for delete
  using (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com');
drop policy if exists "Admin can view any club" on clubs;
create policy "Admin can view any club" on clubs for select
  using (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com');

-- ───────── 3. Tables ─────────
-- club_id is created with the SAME type as clubs.id (uuid or bigint).
do $$
declare t text := (select format_type(atttypid, atttypmod) from pg_attribute
                   where attrelid = 'public.clubs'::regclass and attname = 'id');
begin
  execute format($f$
    create table if not exists club_members (
      id bigint generated always as identity primary key,
      club_id %s not null references clubs(id) on delete cascade,
      name text not null,
      chess_com_username text,
      fide_id text,
      created_at timestamptz not null default now()
    )$f$, t);
  execute format($f$
    create table if not exists club_arenas (
      id bigint generated always as identity primary key,
      club_id %s not null references clubs(id) on delete cascade,
      name text not null,
      played_on date not null default current_date,
      format text not null check (format in ('blitz','rapid','bullet')),
      created_at timestamptz not null default now()
    )$f$, t);
end $$;

create table if not exists club_arena_results (
  id bigint generated always as identity primary key,
  arena_id bigint not null references club_arenas(id) on delete cascade,
  member_id bigint not null references club_members(id) on delete cascade,
  points numeric not null default 0,
  rounds int not null default 0,          -- games the member played in this arena
  unique (arena_id, member_id)
);

create index if not exists club_members_club_idx on club_members(club_id);
create index if not exists club_arenas_club_idx  on club_arenas(club_id, played_on);
create index if not exists club_results_arena_idx  on club_arena_results(arena_id);
create index if not exists club_results_member_idx on club_arena_results(member_id);

-- ───────── 4. Row Level Security ─────────
alter table club_members       enable row level security;
alter table club_arenas        enable row level security;
alter table club_arena_results enable row level security;

drop policy if exists "read members" on club_members;
create policy "read members" on club_members for select using (true);
drop policy if exists "manage members" on club_members;
create policy "manage members" on club_members for all
  using (is_club_manager(club_id::text)) with check (is_club_manager(club_id::text));

drop policy if exists "read arenas" on club_arenas;
create policy "read arenas" on club_arenas for select using (true);
drop policy if exists "manage arenas" on club_arenas;
create policy "manage arenas" on club_arenas for all
  using (is_club_manager(club_id::text)) with check (is_club_manager(club_id::text));

drop policy if exists "read results" on club_arena_results;
create policy "read results" on club_arena_results for select using (true);
drop policy if exists "manage results" on club_arena_results;
create policy "manage results" on club_arena_results for all
  using (exists (select 1 from club_arenas a where a.id = arena_id and is_club_manager(a.club_id::text)))
  with check (exists (select 1 from club_arenas a where a.id = arena_id and is_club_manager(a.club_id::text)));

-- ───────── 5. Leaderboard ─────────
-- p_format: 'blitz' | 'rapid' | 'bullet' | null (all formats)
-- p_month : 'YYYY-MM' for a past/current month, or null for all-time ("current standings")
create or replace function club_leaderboard(p_club text, p_format text default null, p_month text default null)
returns table (member_id bigint, name text, fide_id text, chess_com_username text,
               points numeric, arenas bigint, rounds bigint)
language sql stable as $$
  select m.id, m.name, m.fide_id, m.chess_com_username,
         coalesce(sum(x.points),0), count(x.id), coalesce(sum(x.rounds),0)::bigint
  from club_members m
  left join (
    select r.id, r.member_id, r.points, r.rounds
    from club_arena_results r
    join club_arenas a on a.id = r.arena_id
    where (p_format is null or a.format = p_format)
      and (p_month  is null or to_char(a.played_on,'YYYY-MM') = p_month)
  ) x on x.member_id = m.id
  where m.club_id::text = p_club
  group by m.id
  order by 5 desc, 7 desc, m.name;
$$;


-- ───────── 6. Extra club managers (by Gmail) ─────────
do $$
declare t text := (select format_type(atttypid, atttypmod) from pg_attribute
                   where attrelid = 'public.clubs'::regclass and attname = 'id');
begin
  execute format($f$
    create table if not exists club_managers (
      id bigint generated always as identity primary key,
      club_id %s not null references clubs(id) on delete cascade,
      email text not null,
      created_at timestamptz not null default now(),
      unique (club_id, email)
    )$f$, t);
end $$;
alter table club_managers enable row level security;

create or replace function is_club_owner(p_club text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(auth.jwt() ->> 'email','') = 'shafaysami16@gmail.com'
      or exists (select 1 from clubs c where c.id::text = p_club and c.user_id = auth.uid());
$$;

-- a manager = site admin, the club's registrar, or an added Gmail
create or replace function is_club_manager(p_club text)
returns boolean language sql stable security definer set search_path = public as $$
  select is_club_owner(p_club)
      or exists (select 1 from club_managers m
                 where m.club_id::text = p_club
                   and lower(m.email) = lower(coalesce(auth.jwt() ->> 'email','')));
$$;

drop policy if exists "owner manages managers" on club_managers;
create policy "owner manages managers" on club_managers for all
  using (is_club_owner(club_id::text)) with check (is_club_owner(club_id::text));
drop policy if exists "manager sees own row" on club_managers;
create policy "manager sees own row" on club_managers for select
  using (lower(email) = lower(coalesce(auth.jwt() ->> 'email','')));

-- managers may edit (not delete) the club itself
drop policy if exists "Managers can update club" on clubs;
create policy "Managers can update club" on clubs for update
  using (is_club_manager(id::text)) with check (is_club_manager(id::text));
drop policy if exists "Managers can view club" on clubs;
create policy "Managers can view club" on clubs for select
  using (is_club_manager(id::text));
