-- ═══════════════════════════════════════════════════════════════════════════
-- Coaching: several batches per program, court time that cannot be double-booked, and Start / End.
--
--   1. A program may have many batches (different days / times / courts), but two batches of the SAME program can never
--      use the same court on a shared day at an overlapping time. The same guard stops a batch from using a court (or a coach) that another
--      active program's batch, or a membership batch, already uses at that time.
--   2. A running or scheduled (ACTIVE) program keeps its court time: bookings (guest, public, admin, reschedules)
--      and membership batches are refused on a court at a time one of its batches is held, even before any
--      session row has been generated.
--   3. start_coaching_program / end_coaching_program. Starting on a day other than the start date can move the
--      start to today: the end date and the sessions are worked out again from today.
--   4. list_coaching_session_batches / list_coaching_batch_sessions: the Sessions page shows one entry per batch
--      (name + timings) and opens that batch's sessions. A batch whose program has not started yet is not listed.
--
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════


-- security definer + a fixed search_path: public availability reads this as an anonymous visitor, and the SQL editor's own
-- search_path does not include "public".
-- (plpgsql, not sql: a sql function's body is checked at creation against the editor's search_path.)
create or replace function _coaching_tz_for_facility(p_facility_id uuid) returns text
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return coalesce((select f.timezone from facilities f where f.id = p_facility_id), 'Asia/Kolkata');
end;
$$;


-- Two batches of one program may run side by side on two courts with the same coach, so the sessions a batch generates are not held to
-- the "one coach at a time" rule. (A coach clashing with ANOTHER program's batch is refused when that batch is saved, and a
-- one-off session is still checked against batch sessions by coach_has_active_coaching_session.)
alter table coaching_sessions drop constraint if exists coaching_sessions_coach_no_overlap;
alter table coaching_sessions add constraint coaching_sessions_coach_no_overlap exclude using gist (
  coach_id with =,
  tstzrange(start_at, end_at) with &&
) where (status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS') and batch_id is null);


-- ─────────────────────────────────────────────────────────────────────────
-- 1. Batch conflicts. Returns a plain-English reason, or null when the batch fits.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function _coaching_batch_conflict(
  p_batch_id uuid,
  p_program_id uuid,
  p_court_id uuid,
  p_coach_id uuid,
  p_days smallint[],
  p_start time,
  p_end time
) returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  prog coaching_programs;
  v_hit text;
begin
  select * into prog from coaching_programs where id = p_program_id;
  if prog.id is null then
    return null;
  end if;

  -- (a) Another batch of this same program on the SAME COURT on a shared day at an overlapping time. (Different courts at the
  --     same time are fine: a venue with two courts can run two batches side by side, even with the same coach.)
  select b.name into v_hit
  from coaching_program_batches b
  where b.program_id = p_program_id
    and b.court_id = p_court_id
    and b.status = 'ACTIVE'
    and b.id is distinct from p_batch_id
    and b.days_of_week && p_days
    and b.start_time < p_end
    and b.end_time > p_start
  limit 1;
  if v_hit is not null then
    return 'This program already has the batch "' || v_hit || '" on this court at that time. Choose another court, day or time.';
  end if;

  -- (b) The court, used by another program's batch whose dates overlap this program's dates.
  select op.name || ' (' || b.name || ')' into v_hit
  from coaching_program_batches b
  join coaching_programs op on op.id = b.program_id
  where b.court_id = p_court_id
    and b.status = 'ACTIVE'
    and op.status = 'ACTIVE'
    and op.id <> p_program_id
    and b.id is distinct from p_batch_id
    and b.days_of_week && p_days
    and b.start_time < p_end
    and b.end_time > p_start
    and (prog.start_date is null or op.end_date is null or prog.start_date <= op.end_date)
    and (prog.end_date is null or op.start_date is null or op.start_date <= prog.end_date)
  limit 1;
  if v_hit is not null then
    return 'That court is already held for ' || v_hit || ' at that time. Choose another court or time.';
  end if;

  -- (c) The coach, teaching another program's batch at that time.
  if p_coach_id is not null then
    select op.name || ' (' || b.name || ')' into v_hit
    from coaching_program_batches b
    join coaching_programs op on op.id = b.program_id
    where b.coach_id = p_coach_id
      and b.status = 'ACTIVE'
      and op.status = 'ACTIVE'
      and op.id <> p_program_id
      and b.id is distinct from p_batch_id
      and b.days_of_week && p_days
      and b.start_time < p_end
      and b.end_time > p_start
      and (prog.start_date is null or op.end_date is null or prog.start_date <= op.end_date)
      and (prog.end_date is null or op.start_date is null or op.start_date <= prog.end_date)
    limit 1;
    if v_hit is not null then
      return 'This coach is already teaching ' || v_hit || ' at that time.';
    end if;
  end if;

  -- (d) The court, reserved for a membership batch at that time.
  select mb.name into v_hit
  from membership_batches mb
  where mb.court_id = p_court_id
    and mb.is_active
    and mb.days_of_week && p_days
    and mb.start_time < p_end
    and mb.end_time > p_start
  limit 1;
  if v_hit is not null then
    return 'That court is reserved for the membership batch "' || v_hit || '" at that time. Choose another court or time.';
  end if;

  return null;
end;
$$;

create or replace function _coaching_batch_guard() returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_msg text;
  v_spw integer;
begin
  -- Coaching Days Per Week must equal the program's Sessions Per Week (3 sessions a week = exactly 3 days). Checked when a batch
  -- is added or its days change, so an older batch that is only being re-timed is not held to it.
  if new.status = 'ACTIVE' and (tg_op = 'INSERT' or new.days_of_week is distinct from old.days_of_week) then
    select cp.sessions_per_week into v_spw from coaching_programs cp where cp.id = new.program_id;
    if v_spw is not null and cardinality(new.days_of_week) <> v_spw then
      raise exception 'Select exactly % % to match % % per week. You have selected %.',
        v_spw, case when v_spw = 1 then 'day' else 'days' end, v_spw, case when v_spw = 1 then 'session' else 'sessions' end,
        cardinality(new.days_of_week)
        using errcode = '23514';
    end if;
  end if;
  if new.status = 'ACTIVE' then
    v_msg := _coaching_batch_conflict(new.id, new.program_id, new.court_id, new.coach_id, new.days_of_week, new.start_time, new.end_time);
    if v_msg is not null then
      raise exception '%', v_msg using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists coaching_program_batches_guard on coaching_program_batches;
create trigger coaching_program_batches_guard
  before insert or update of court_id, coach_id, days_of_week, start_time, end_time, status on coaching_program_batches
  for each row execute function _coaching_batch_guard();


-- A membership batch may not take court time a coaching batch holds.
create or replace function _membership_batch_coaching_guard() returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_hit text;
  v_today date;
begin
  if not new.is_active then
    return new;
  end if;
  v_today := (now() at time zone _coaching_tz_for_facility(new.facility_id))::date;
  select p.name || ' (' || b.name || ')' into v_hit
  from coaching_program_batches b
  join coaching_programs p on p.id = b.program_id
  where b.court_id = new.court_id
    and b.status = 'ACTIVE'
    and p.status = 'ACTIVE'
    and (p.end_date is null or p.end_date >= v_today)
    and b.days_of_week && new.days_of_week
    and b.start_time < new.end_time
    and b.end_time > new.start_time
  limit 1;
  if v_hit is not null then
    raise exception 'That court is already held for the coaching program % at that time. Choose another court or time.', v_hit
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists membership_batches_coaching_guard on membership_batches;
create trigger membership_batches_coaching_guard
  before insert or update of court_id, days_of_week, start_time, end_time, is_active on membership_batches
  for each row execute function _membership_batch_coaching_guard();


-- ─────────────────────────────────────────────────────────────────────────
-- 2. Court time held by an ACTIVE program's batches, even before any session row exists.
--    Folded into court_has_active_coaching_session, which the booking paths already call.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function court_has_coaching_batch_window(
  p_court_id uuid,
  p_start timestamptz,
  p_end timestamptz,
  p_exclude_session_id uuid default null
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_tz text;
  v_day date;
  v_excl_batch uuid;
begin
  select _coaching_tz_for_facility(ct.facility_id) into v_tz from courts ct where ct.id = p_court_id;
  if v_tz is null then
    return false;
  end if;
  v_day := (p_start at time zone v_tz)::date;
  if p_exclude_session_id is not null then
    select cs.batch_id into v_excl_batch from coaching_sessions cs where cs.id = p_exclude_session_id;
  end if;
  return exists (
    select 1
    from coaching_program_batches b
    join coaching_programs p on p.id = b.program_id
    where b.court_id = p_court_id
      and b.status = 'ACTIVE'
      and p.status = 'ACTIVE'
      and (v_excl_batch is null or b.id <> v_excl_batch)
      and extract(dow from v_day)::smallint = any (b.days_of_week)
      and (p.start_date is null or v_day >= p.start_date)
      and (p.end_date is null or v_day <= p.end_date)
      and tstzrange((v_day + b.start_time) at time zone v_tz, (v_day + b.end_time) at time zone v_tz) && tstzrange(p_start, p_end)
  );
end;
$$;
grant execute on function court_has_coaching_batch_window(uuid, timestamptz, timestamptz, uuid) to anon, authenticated;

create or replace function court_has_active_coaching_session(
  p_court_id uuid,
  p_start timestamptz,
  p_end timestamptz,
  p_exclude_session_id uuid default null
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return exists (
    select 1 from coaching_sessions cs
    where cs.court_id = p_court_id
      and cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS')
      and (p_exclude_session_id is null or cs.id <> p_exclude_session_id)
      and tstzrange(cs.start_at, cs.end_at) && tstzrange(p_start, p_end)
  ) or court_has_coaching_batch_window(p_court_id, p_start, p_end, p_exclude_session_id);
end;
$$;
grant execute on function court_has_active_coaching_session(uuid, timestamptz, timestamptz, uuid) to anon, authenticated;


-- Some booking paths only ever asked "is this court reserved for members?" and never about coaching. Wherever that is
-- the case, ask about coaching too (the same refusal the other paths already give). A function that already asks is left alone.
do $$
declare
  f record;
  v_def text;
  v_new text;
  v_n integer := 0;
begin
  for f in
    select p.oid, p.proname
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind = 'f'
       and p.prosrc like '%if court_has_active_membership_window(%'
       and p.prosrc not like '%court_has_active_coaching_session(%'
       and p.proname not in ('court_has_active_membership_window', 'court_has_active_coaching_session')
  loop
    v_def := pg_get_functiondef(f.oid);
    v_new := regexp_replace(
      v_def,
      'if court_has_active_membership_window\(\s*([^,()]+?)\s*,\s*([^,()]+?)\s*,\s*([^,()]+?)\s*,\s*([^()]+?)\s*\)\s*then',
      'if court_has_active_coaching_session(\1, \2, \3) then raise exception ''Please choose another time: this court is reserved for a coaching session then.'' using errcode = ''23514''; end if; if court_has_active_membership_window(\1, \2, \3, \4) then',
      'g'
    );
    if v_new <> v_def then
      begin
        execute v_new;
        v_n := v_n + 1;
        raise notice 'coaching court check added to %', f.proname;
      exception when others then
        raise notice 'coaching court check NOT added to % (%)', f.proname, sqlerrm;
      end;
    end if;
  end loop;
end $$;


-- ─────────────────────────────────────────────────────────────────────────
-- Sessions that fall before a (moved-later) start date are not part of the program any more.
-- Only generated, still-unrun sessions are removed.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function _coaching_trim_sessions_before_start() returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.start_date is not null and new.start_date is distinct from old.start_date then
    delete from coaching_sessions cs
    where cs.program_id = new.id
      and cs.batch_id is not null
      and cs.status = 'SCHEDULED'
      and cs.start_at >= now()
      and cs.start_at < (new.start_date::timestamp at time zone _coaching_tz_for_facility(new.facility_id));
  end if;
  return null;
end;
$$;

-- "a_" so it runs before the session sync trigger (triggers fire in name order).
drop trigger if exists coaching_programs_a_trim_sessions on coaching_programs;
create trigger coaching_programs_a_trim_sessions
  after update of start_date on coaching_programs
  for each row execute function _coaching_trim_sessions_before_start();


-- Editing a batch's days / time / court (or switching it off, or removing it) takes its upcoming unrun sessions away; the
-- session sync that follows an edit creates the right ones again. Sessions that have run, or that someone worked on, stay.
create or replace function _coaching_batch_reset_sessions() returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    delete from coaching_sessions cs
    where cs.batch_id = old.id and cs.status in ('SCHEDULED', 'CONFIRMED') and cs.start_at >= now();
    return old;
  end if;
  if (new.days_of_week, new.start_time, new.end_time, new.court_id, new.coach_id, new.status)
     is distinct from (old.days_of_week, old.start_time, old.end_time, old.court_id, old.coach_id, old.status) then
    delete from coaching_sessions cs
    where cs.batch_id = new.id and cs.status in ('SCHEDULED', 'CONFIRMED') and cs.start_at >= now();
  end if;
  return null;
end;
$$;

-- Before the delete (the batch id on a session is cleared by the foreign key once the batch is gone).
drop trigger if exists coaching_program_batches_b_cleanup on coaching_program_batches;
create trigger coaching_program_batches_b_cleanup
  before delete on coaching_program_batches
  for each row execute function _coaching_batch_reset_sessions();

-- "a_" so it runs before the session sync trigger (after-triggers fire in name order).
drop trigger if exists coaching_program_batches_a_reset_sessions on coaching_program_batches;
create trigger coaching_program_batches_a_reset_sessions
  after update on coaching_program_batches
  for each row execute function _coaching_batch_reset_sessions();


-- ─────────────────────────────────────────────────────────────────────────
-- 3. Start / End
-- ─────────────────────────────────────────────────────────────────────────

-- The date the n-th session falls on, counting every active batch's matching days from p_from.
create or replace function _coaching_end_date_for(p_program_id uuid, p_from date, p_sessions integer)
returns date
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_count integer := 0;
  v_day date := p_from;
  v_per_day integer;
begin
  if p_sessions is null or p_sessions <= 0 then
    return null;
  end if;
  for i in 0..1100 loop
    select count(*)::integer into v_per_day
    from coaching_program_batches b
    where b.program_id = p_program_id and b.status = 'ACTIVE'
      and extract(dow from v_day)::smallint = any (b.days_of_week);
    v_count := v_count + v_per_day;
    if v_count >= p_sessions then
      return v_day;
    end if;
    v_day := v_day + 1;
  end loop;
  return null;
end;
$$;


create or replace function start_coaching_program(p_program_id uuid, p_use_today boolean default false)
returns coaching_programs
language plpgsql
security definer
set search_path = public
as $$
declare
  prog coaching_programs;
  v_today date;
  v_start date;
  v_end date;
  v_planned integer;
  b coaching_program_batches;
  v_msg text;
begin
  select * into prog from coaching_programs where id = p_program_id for update;
  if prog.id is null then
    raise exception 'Program not found.' using errcode = 'P0002';
  end if;
  if not has_permission(prog.facility_id, 'COACHING_MANAGE_PROGRAMS') then
    raise exception 'You don''t have permission to manage programs.' using errcode = '42501';
  end if;
  if prog.status in ('COMPLETED', 'ARCHIVED') then
    raise exception 'This program has already ended.' using errcode = '22023';
  end if;
  if not exists (select 1 from coaching_program_batches where program_id = prog.id and status = 'ACTIVE') then
    raise exception 'Add at least one batch before starting the program.' using errcode = '22023';
  end if;

  -- The batches must still fit: nothing else may hold their court, coach or time now.
  for b in select * from coaching_program_batches where program_id = prog.id and status = 'ACTIVE' loop
    v_msg := _coaching_batch_conflict(b.id, prog.id, b.court_id, b.coach_id, b.days_of_week, b.start_time, b.end_time);
    if v_msg is not null then
      raise exception '%: %', b.name, v_msg using errcode = '23514';
    end if;
  end loop;

  v_today := (now() at time zone _coaching_tz_for_facility(prog.facility_id))::date;
  v_start := coalesce(prog.start_date, v_today);
  v_end := prog.end_date;

  if prog.start_date is not null and prog.start_date <> v_today and p_use_today then
    v_start := v_today;
    -- Keep the same number of sessions: work the end date out again from today.
    v_planned := coalesce(prog.planned_sessions, prog.session_count);
    v_end := _coaching_end_date_for(prog.id, v_today, v_planned);
    if v_end is null and prog.end_date is not null then
      v_end := prog.end_date + (v_today - prog.start_date);
    end if;
    -- The sessions generated for the old dates are replaced (only unrun ones).
    delete from coaching_sessions cs
    where cs.program_id = prog.id and cs.batch_id is not null and cs.status in ('SCHEDULED', 'CONFIRMED')
      and cs.start_at >= (v_today::timestamp at time zone _coaching_tz_for_facility(prog.facility_id));
  elsif prog.start_date is null then
    v_planned := coalesce(prog.planned_sessions, prog.session_count);
    v_end := coalesce(prog.end_date, _coaching_end_date_for(prog.id, v_today, v_planned));
  end if;

  update coaching_programs
  set status = 'ACTIVE', start_date = v_start, end_date = v_end
  where id = prog.id
  returning * into prog;

  perform log_coaching_event(prog.facility_id, 'PROGRAM_UPDATED', 'Program started: ' || prog.name, null, prog.id);
  return prog;
end;
$$;
grant execute on function start_coaching_program(uuid, boolean) to authenticated;


create or replace function end_coaching_program(p_program_id uuid)
returns coaching_programs
language plpgsql
security definer
set search_path = public
as $$
declare
  prog coaching_programs;
  v_today date;
begin
  select * into prog from coaching_programs where id = p_program_id for update;
  if prog.id is null then
    raise exception 'Program not found.' using errcode = 'P0002';
  end if;
  if not has_permission(prog.facility_id, 'COACHING_MANAGE_PROGRAMS') then
    raise exception 'You don''t have permission to manage programs.' using errcode = '42501';
  end if;
  if prog.status in ('COMPLETED', 'ARCHIVED') then
    return prog;
  end if;
  v_today := (now() at time zone _coaching_tz_for_facility(prog.facility_id))::date;

  -- Upcoming unrun sessions are cancelled; today's and earlier ones stay as they are.
  update coaching_sessions cs
  set status = 'CANCELLED', cancelled_at = now(), cancel_reason = 'The program was ended.'
  where cs.program_id = prog.id and cs.batch_id is not null and cs.status in ('SCHEDULED', 'CONFIRMED')
    and cs.start_at >= ((v_today + 1)::timestamp at time zone _coaching_tz_for_facility(prog.facility_id));

  update coaching_programs
  set status = 'COMPLETED',
      end_date = case when start_date is not null and start_date > v_today then start_date else least(coalesce(end_date, v_today), v_today) end
  where id = prog.id
  returning * into prog;

  perform log_coaching_event(prog.facility_id, 'PROGRAM_UPDATED', 'Program ended: ' || prog.name, null, prog.id);
  return prog;
end;
$$;
grant execute on function end_coaching_program(uuid) to authenticated;


-- ─────────────────────────────────────────────────────────────────────────
-- 4. The Sessions page, by batch. (list_coaching_session_batches lives in 0214, which also requires a student in the batch.)
-- ─────────────────────────────────────────────────────────────────────────

-- One batch's sessions; with no batch id, the individual (program-less) sessions from the Coach Scheduler.
create or replace function list_coaching_batch_sessions(
  p_facility_id uuid,
  p_batch_id uuid default null,
  p_status text default null,
  p_limit integer default 200,
  p_offset integer default 0,
  p_facility_sport_ids uuid[] default null
)
returns table (
  id uuid,
  program_id uuid,
  program_name text,
  coach_id uuid,
  coach_name text,
  court_id uuid,
  court_name text,
  start_at timestamptz,
  end_at timestamptz,
  capacity integer,
  enrolled_count bigint,
  status text,
  session_type text,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform require_page_access_any(p_facility_id, array['COACHING_SESSIONS_VIEW', 'COACHING_SCHEDULE_VIEW']);
  return query
  select
    cs.id, cs.program_id, coalesce(cp.name, cs.title, 'Coaching Session'), cs.coach_id, pr.full_name, cs.court_id, c.name,
    cs.start_at, cs.end_at, cs.capacity,
    (select count(*) from coaching_session_students css where css.session_id = cs.id and css.status = 'ENROLLED')::bigint,
    cs.status, cs.session_type,
    count(*) over ()::bigint
  from coaching_sessions cs
  left join coaching_programs cp on cp.id = cs.program_id
  join coaches co on co.id = cs.coach_id
  join profiles pr on pr.id = co.user_id
  join courts c on c.id = cs.court_id
  where cs.facility_id = p_facility_id
    and (not coaching_scope_own(p_facility_id) or cs.coach_id = my_coach_id(p_facility_id))
    and coaching_sport_ok_court(cs.court_id, p_facility_sport_ids)
    and ((p_batch_id is not null and cs.batch_id = p_batch_id) or (p_batch_id is null and cs.program_id is null))
    and (p_status is null or cs.status = p_status)
  order by cs.start_at
  limit greatest(p_limit, 1) offset greatest(p_offset, 0);
end;
$$;
grant execute on function list_coaching_batch_sessions(uuid, uuid, text, integer, integer, uuid[]) to authenticated;

notify pgrst, 'reload schema';
