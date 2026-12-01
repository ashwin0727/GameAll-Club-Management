-- ═══════════════════════════════════════════════════════════════════════════
-- Venue product tour: which people have already been shown which guided tours.
--
-- A tour is shown ONCE to someone who is new to the application, whichever device they first open (web or phone). "New" is decided
-- by the sign-in EMAIL, not by a device or a browser, so a person who has seen the tour on the web is not shown it again on the phone.
--
--   * One row per email (lower-cased). `active` = this email still gets tours; `seen_keys` = the tours already shown (one key per
--     page, plus 'welcome').
--   * Every email that already exists when this migration runs is written as active = false: people already using the application are
--     not walked through it. An email that has never been seen is new: the first time the app asks, its row is created active.
--   * Only the three functions below touch the table (no table access from the apps): a person can read and change only their own row.
--
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════

create table if not exists venue_tour_progress (
  email_key  text primary key,
  active     boolean not null default true,
  seen_keys  text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table venue_tour_progress enable row level security;
-- no policies: the table is reached only through the security-definer functions below

-- Everyone who already has an account is an existing user: no tour for them.
insert into venue_tour_progress (email_key, active)
select lower(u.email), false
from auth.users u
where u.email is not null
on conflict (email_key) do nothing;


-- The signed-in person's sign-in email, lower-cased.
create or replace function _tour_email()
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v text;
begin
  if auth.uid() is null then
    return null;
  end if;
  v := lower(nullif(auth.jwt() ->> 'email', ''));
  if v is null then
    select lower(u.email) into v from auth.users u where u.id = auth.uid();
  end if;
  return v;
end;
$$;


-- { "active": bool, "seen": [keys] }. An email not seen before is new: its row is created, active.
create or replace function get_my_tour_state()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := _tour_email();
  r venue_tour_progress;
begin
  if v_email is null then
    return jsonb_build_object('active', false, 'seen', '[]'::jsonb);
  end if;
  insert into venue_tour_progress (email_key) values (v_email) on conflict (email_key) do nothing;
  select * into r from venue_tour_progress where email_key = v_email;
  return jsonb_build_object('active', r.active, 'seen', to_jsonb(r.seen_keys));
end;
$$;


-- This tour has been shown (completed or closed): never show it again.
create or replace function mark_tour_seen(p_key text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := _tour_email();
  v_key text := left(btrim(coalesce(p_key, '')), 80);
begin
  if v_email is null or v_key = '' then
    return;
  end if;
  insert into venue_tour_progress (email_key, seen_keys) values (v_email, array[v_key])
  on conflict (email_key) do update
    set seen_keys = case when v_key = any (venue_tour_progress.seen_keys) then venue_tour_progress.seen_keys
                         else array_append(venue_tour_progress.seen_keys, v_key) end,
        updated_at = now();
end;
$$;


-- "Skip all tours": this person gets no more of them.
create or replace function dismiss_all_tours()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text := _tour_email();
begin
  if v_email is null then
    return;
  end if;
  insert into venue_tour_progress (email_key, active) values (v_email, false)
  on conflict (email_key) do update set active = false, updated_at = now();
end;
$$;

revoke all on function _tour_email() from public;
grant execute on function get_my_tour_state() to authenticated;
grant execute on function mark_tour_seen(text) to authenticated;
grant execute on function dismiss_all_tours() to authenticated;

notify pgrst, 'reload schema';
