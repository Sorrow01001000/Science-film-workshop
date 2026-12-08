-- CyberKids: Supabase setup
-- Run this once in: Supabase Dashboard -> SQL Editor -> New query -> Run

-- 1) Table: one row per finished game
create table if not exists public.results (
  id              uuid primary key default gen_random_uuid(),
  player_name     text        not null check (char_length(trim(player_name)) between 1 and 40),
  group_name      text        not null check (char_length(trim(group_name))  between 1 and 10),
  percentage      numeric(5,1) not null check (percentage between 0 and 100),
  decisions_count int         not null check (decisions_count between 1 and 30),
  created_at      timestamptz not null default now()
);

create index if not exists results_group_idx on public.results (lower(trim(group_name)));

-- 2) Row Level Security: the public (anon) key can ADD and READ results,
--    but can never edit or delete them.
alter table public.results enable row level security;

drop policy if exists "anon can insert results" on public.results;
create policy "anon can insert results"
  on public.results for insert to anon, authenticated
  with check (true);

drop policy if exists "anon can read results" on public.results;
create policy "anon can read results"
  on public.results for select to anon, authenticated
  using (true);

-- 3) Ranking: each kid's BEST attempt, ranked by percentage (ties share a rank)
create or replace view public.leaderboard
with (security_invoker = true) as
with best as (
  select distinct on (lower(trim(player_name)), lower(trim(group_name)))
         trim(player_name) as player_name,
         trim(group_name)  as group_name,
         percentage,
         created_at
  from public.results
  order by lower(trim(player_name)), lower(trim(group_name)), percentage desc, created_at asc
)
select rank() over (order by percentage desc) as rank,
       player_name,
       group_name,
       percentage,
       created_at
from best;

-- 4) Group statistics (based on each kid's best attempt)
create or replace view public.group_stats
with (security_invoker = true) as
select min(group_name)                 as group_name,
       count(*)                        as players,
       round(avg(percentage), 1)       as avg_percentage,
       max(percentage)                 as best_percentage
from public.leaderboard
group by lower(trim(group_name));

-- 5) Permissions for the public key
grant usage on schema public to anon, authenticated;
grant select, insert on public.results     to anon, authenticated;
grant select         on public.leaderboard to anon, authenticated;
grant select         on public.group_stats to anon, authenticated;
