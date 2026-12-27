-- ChessHub Pakistan — ownership-based RLS policies
-- Run this in the Supabase SQL Editor (Project → SQL Editor → New query).
--
-- WHY THIS IS NEEDED:
-- The "Edit Club" button on club.html only decides whether to SHOW the
-- button — it does nothing to stop a signed-in user from calling the
-- Supabase update endpoint directly (e.g. from the browser console) with
-- someone else's club id. The only real enforcement point is the database
-- itself, via Row Level Security. Without these policies, if RLS is
-- currently disabled or permissive on `clubs`/`tournaments`, ANY
-- signed-in user can edit or delete ANY club or tournament today,
-- regardless of what the UI shows them.
--
-- This script is idempotent — safe to re-run.

-- ═══════════════════ CLUBS ═══════════════════

alter table clubs enable row level security;

-- Anyone can read approved clubs (matches existing public browsing behavior)
drop policy if exists "Public can view approved clubs" on clubs;
create policy "Public can view approved clubs"
  on clubs for select
  using (approved = true);

-- Owners can always see their own club, even if not yet approved
drop policy if exists "Owners can view their own club" on clubs;
create policy "Owners can view their own club"
  on clubs for select
  using (auth.uid() = user_id);

-- A signed-in user can only insert a club as themselves
drop policy if exists "Users can insert their own club" on clubs;
create policy "Users can insert their own club"
  on clubs for insert
  with check (auth.uid() = user_id);

-- Only the owner can update their own club — THIS is what makes the
-- Edit Club button actually safe.
drop policy if exists "Owners can update their own club" on clubs;
create policy "Owners can update their own club"
  on clubs for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Only the owner can delete their own club (matches the existing
-- deleteClub button in submit.html's My Listings tab)
drop policy if exists "Owners can delete their own club" on clubs;
create policy "Owners can delete their own club"
  on clubs for delete
  using (auth.uid() = user_id);


-- ═══════════════════ TOURNAMENTS ═══════════════════
-- Same ownership pattern already assumed by submit.html's edit/delete
-- buttons (tournaments.user_id). Included since it's the identical gap.

alter table tournaments enable row level security;

drop policy if exists "Public can view approved tournaments" on tournaments;
create policy "Public can view approved tournaments"
  on tournaments for select
  using (approved = true);

drop policy if exists "Owners can view their own tournament" on tournaments;
create policy "Owners can view their own tournament"
  on tournaments for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert their own tournament" on tournaments;
create policy "Users can insert their own tournament"
  on tournaments for insert
  with check (auth.uid() = user_id);

drop policy if exists "Owners can update their own tournament" on tournaments;
create policy "Owners can update their own tournament"
  on tournaments for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- IMPORTANT: submit.html's admin "Feature tournament" panel updates the
-- `featured` column on tournaments the admin does NOT own (it's gated only
-- by an ADMIN_EMAIL check in the frontend JS). Without this policy, the
-- owner-only rule above would silently block those updates under RLS —
-- the button would appear to work but change nothing in the database.
-- Multiple UPDATE policies are OR'd together, so this adds a second path
-- without weakening the owner-only rule.
drop policy if exists "Admin can feature any tournament" on tournaments;
create policy "Admin can feature any tournament"
  on tournaments for update
  using (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com')
  with check (auth.jwt() ->> 'email' = 'shafaysami16@gmail.com');

drop policy if exists "Owners can delete their own tournament" on tournaments;
create policy "Owners can delete their own tournament"
  on tournaments for delete
  using (auth.uid() = user_id);

-- ═══════════════════ VERIFY ═══════════════════
-- After running, test in the Supabase Table Editor or via the API that:
--   1. Signed OUT users can still see approved clubs/tournaments.
--   2. Signed-in User A can update/delete their own club, but a request
--      forged with User B's club id returns a permission error, not success.
