-- ═══════════════════════════════════════════════════════════════════════════
-- A batch only shows once a student has joined it, and a session is named after its batch.
--
--   1. list_coaching_session_batches (the Sessions page) lists only batches with at least one ACTIVE student. A student with no
--      batch chosen belongs to every batch of the program (the same rule the session generator uses), so counts for all of them.
--   2. list_coaching_sessions (the Coaching Schedule) hides a batch's sessions while the batch has no student, and now returns the
--      batch's id and name, so the page can show "Evening Batch" instead of the program's name. Two batches of one program then
--      no longer look like the same program twice.
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════


-- 1. The Sessions page's batches (replaces the version from 0212).
create or replace function list_coaching_session_batches(
  p_facility_id uuid,
  p_facility_sport_ids uuid[] default null
)
returns table (
  batch_id uuid,
  batch_name text,
  program_id uuid,
  program_name text,
  days_of_week smallint[],
  start_time time,
  end_time time,
  court_id uuid,
  court_name text,
  coach_id uuid,
  coach_name text,
  program_start_date date,
  program_end_date date,
  program_status text,
  upcoming_count bigint,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date;
begin
  perform require_page_access_any(p_facility_id, array['COACHING_SESSIONS_VIEW', 'COACHING_SCHEDULE_VIEW']);
  v_today := (now() at time zone _coaching_tz_for_facility(p_facility_id))::date;
  return query
  select
    b.id, b.name, p.id, p.name, b.days_of_week, b.start_time, b.end_time, b.court_id, c.name, b.coach_id, pr.full_name,
    p.start_date, p.end_date, p.status,
    (select count(*) from coaching_sessions cs where cs.batch_id = b.id and cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS') and cs.end_at >= now())::bigint,
    (select count(*) from coaching_sessions cs where cs.batch_id = b.id)::bigint
  from coaching_program_batches b
  join coaching_programs p on p.id = b.program_id
  join courts c on c.id = b.court_id
  left join coaches co on co.id = b.coach_id
  left join profiles pr on pr.id = co.user_id
  where b.facility_id = p_facility_id
    and p.start_date is not null
    and p.start_date <= v_today            -- a batch that starts in the future is not shown yet
    and p.status in ('ACTIVE', 'PAUSED', 'COMPLETED')
    -- at least one student has joined this batch
    and exists (
      select 1 from coaching_enrollments e
      where e.program_id = p.id and e.status = 'ACTIVE' and (e.batch_id = b.id or e.batch_id is null)
    )
    and (not coaching_scope_own(p_facility_id) or b.coach_id = my_coach_id(p_facility_id))
    and coaching_sport_ok_court(b.court_id, p_facility_sport_ids)
  order by (p.status = 'ACTIVE') desc, p.name, b.start_time, b.name;
end;
$$;
grant execute on function list_coaching_session_batches(uuid, uuid[]) to authenticated;


-- 2. The Coaching Schedule's sessions: a batch with no student is hidden, and the batch's name comes with each session.
drop function if exists list_coaching_sessions(uuid, timestamptz, timestamptz, uuid, uuid, uuid, text, integer, integer, uuid[]);

create or replace function list_coaching_sessions(
  p_facility_id uuid,
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_coach_id uuid default null,
  p_program_id uuid default null,
  p_court_id uuid default null,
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
  total_count bigint,
  batch_id uuid,
  batch_name text
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date;
begin
  perform require_page_access_any(p_facility_id, array['COACHING_SESSIONS_VIEW', 'COACHING_SCHEDULE_VIEW']);
  v_today := (now() at time zone _coaching_tz_for_facility(p_facility_id))::date;
  return query
  select
    cs.id, cs.program_id, coalesce(cp.name, cs.title, 'Coaching Session'), cs.coach_id, pr.full_name, cs.court_id, c.name,
    cs.start_at, cs.end_at, cs.capacity,
    (select count(*) from coaching_session_students css where css.session_id = cs.id and css.status = 'ENROLLED')::bigint,
    cs.status, cs.session_type,
    count(*) over ()::bigint,
    cs.batch_id, pb.name
  from coaching_sessions cs
  left join coaching_programs cp on cp.id = cs.program_id
  left join coaching_program_batches pb on pb.id = cs.batch_id
  join coaches co on co.id = cs.coach_id
  join profiles pr on pr.id = co.user_id
  join courts c on c.id = cs.court_id
  where cs.facility_id = p_facility_id and (not coaching_scope_own(p_facility_id) or cs.coach_id = my_coach_id(p_facility_id)) and coaching_sport_ok_court(cs.court_id, p_facility_sport_ids)
    and (
      cs.program_id is null
      or (
        cp.start_date is not null
        and cp.start_date <= v_today
        and exists (
          select 1 from coaching_enrollments e
          where e.program_id = cp.id and e.status = 'ACTIVE'
            -- a session of a batch needs a student in that batch (a student with no batch is in all of them)
            and (cs.batch_id is null or e.batch_id = cs.batch_id or e.batch_id is null)
        )
      )
    )
    and (p_from is null or cs.end_at >= p_from)
    and (p_to is null or cs.start_at < p_to)
    and (p_coach_id is null or cs.coach_id = p_coach_id)
    and (p_program_id is null or cs.program_id = p_program_id)
    and (p_court_id is null or cs.court_id = p_court_id)
    and (p_status is null or cs.status = p_status)
  order by cs.start_at
  limit greatest(p_limit, 1) offset greatest(p_offset, 0);
end;
$$;
grant execute on function list_coaching_sessions(uuid, timestamptz, timestamptz, uuid, uuid, uuid, text, integer, integer, uuid[]) to authenticated;

notify pgrst, 'reload schema';
