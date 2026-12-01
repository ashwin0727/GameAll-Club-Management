-- ═══════════════════════════════════════════════════════════════════════════
-- Coaching: the END DATE belongs to the student, sessions are marked Completed / Skipped, and a missed session extends the student.
--
--  1. A program no longer has an end date that matters. A program can take its first ten students, and ten more later, so each
--     STUDENT gets their own end date when they join: the date their Nth session falls on, counting the batch's days from the day
--     they start (N = the sessions every student gets: 12 sessions = 4 weeks x 3 days). Join on 1 Dec and the end date is 24 Dec; join
--     on 3 Dec and it is later. Sessions are generated for a batch until its LAST student's end date (not a program end date).
--  2. Every session must end up Completed or Skipped (mark_coaching_session). The coach it is assigned to can do it, and so can
--     anyone who may edit coaching sessions (the owner). list_coach_pending_sessions is what the "mark today's session" prompt reads.
--  3. A student who did not come is marked Not Joined on their own page (mark_student_not_joined). The program's dates are never
--     touched: that student's end date moves out by one more session, on the batch's next day, mandatory and automatic. A Skipped
--     session extends every student on it by one session in the same way. The owner can still set any student's end date by hand.
--  4. The coach is notified when a session starts and when it ends, with the batch and "Session 4 of 10" (sessions completed so far + 1),
--     and how many students are on it (run_coach_session_notifications, every minute).
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════


-- ─────────────────────────────────────────────────────────────────────────
-- Schema
-- ─────────────────────────────────────────────────────────────────────────
alter table coaching_sessions drop constraint if exists coaching_sessions_status_check;
alter table coaching_sessions add constraint coaching_sessions_status_check
  check (status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED', 'SKIPPED'));

alter table coaching_session_students drop constraint if exists coaching_session_students_status_check;
alter table coaching_session_students add constraint coaching_session_students_status_check
  check (status in ('ENROLLED', 'REMOVED', 'NOT_JOINED'));

-- Sessions added to a student because they missed (or the coach skipped) one.
alter table coaching_enrollments add column if not exists extra_sessions integer not null default 0 check (extra_sessions >= 0);


-- ─────────────────────────────────────────────────────────────────────────
-- A student's end date
-- ─────────────────────────────────────────────────────────────────────────

-- The sessions every student of a program gets (the program's "sessions per student"). Older programs without it: sessions a week x weeks.
create or replace function _coaching_sessions_per_student(p_program uuid)
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  prog coaching_programs;
begin
  select * into prog from coaching_programs where id = p_program;
  if prog.id is null then
    return null;
  end if;
  if prog.session_count is not null and prog.session_count > 0 then
    return prog.session_count;
  end if;
  if prog.sessions_per_week is not null and prog.start_date is not null and prog.end_date is not null and prog.end_date >= prog.start_date then
    return prog.sessions_per_week * greatest(1, round((prog.end_date - prog.start_date) / 7.0)::integer);
  end if;
  return null;
end;
$$;

-- The date the n-th session falls on, counting the batch's days (or, with no batch, every active batch's days) from p_from inclusive.
create or replace function _coaching_student_end_date(p_program uuid, p_batch uuid, p_from date, p_n integer)
returns date
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_days smallint[];
  v_day date := p_from;
  v_count integer := 0;
begin
  if p_n is null or p_n <= 0 or p_from is null then
    return null;
  end if;
  if p_batch is not null then
    select b.days_of_week into v_days from coaching_program_batches b where b.id = p_batch;
  else
    select array_agg(distinct d order by d) into v_days
    from coaching_program_batches b, unnest(b.days_of_week) d
    where b.program_id = p_program and b.status = 'ACTIVE';
  end if;
  if v_days is null or array_length(v_days, 1) is null then
    return null;
  end if;
  for i in 0..1500 loop
    if extract(dow from v_day)::smallint = any (v_days) then
      v_count := v_count + 1;
      if v_count >= p_n then
        return v_day;
      end if;
    end if;
    v_day := v_day + 1;
  end loop;
  return null;
end;
$$;

-- Add n more sessions to a student: their end date moves to the n-th batch day after the current end date. The program is untouched.
create or replace function _coaching_extend_enrollment(p_enrollment uuid, p_n integer default 1)
returns date
language plpgsql
security definer
set search_path = public
as $$
declare
  e coaching_enrollments;
  v_new date;
begin
  select * into e from coaching_enrollments where id = p_enrollment for update;
  if e.id is null or e.end_date is null then
    return null;
  end if;
  v_new := _coaching_student_end_date(e.program_id, e.batch_id, e.end_date + 1, p_n);
  if v_new is null then
    return e.end_date;
  end if;
  update coaching_enrollments set end_date = v_new, extra_sessions = extra_sessions + p_n where id = e.id;
  return v_new;
end;
$$;

-- Joining sets the student's own dates: coach from the batch (as before), sessions per student, and an end date from the start date.
create or replace function coaching_enrollment_apply_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_batch_coach uuid;
  v_n integer;
begin
  if new.coach_id is null and new.batch_id is not null then
    select coach_id into v_batch_coach from coaching_program_batches where id = new.batch_id;
    new.coach_id := v_batch_coach;
  end if;

  if new.sessions_total is null then
    new.sessions_total := _coaching_sessions_per_student(new.program_id);
  end if;
  if new.end_date is null and new.sessions_total is not null then
    new.end_date := _coaching_student_end_date(new.program_id, new.batch_id, new.start_date, new.sessions_total);
  end if;
  return new;
end;
$$;

drop trigger if exists coaching_enrollments_apply_defaults on coaching_enrollments;
create trigger coaching_enrollments_apply_defaults
  before insert on coaching_enrollments
  for each row execute function coaching_enrollment_apply_defaults();

-- A moved end date (a missed session, or the owner editing it) must create or remove the sessions it covers.
drop trigger if exists coaching_enrollments_sync_sessions on coaching_enrollments;
create trigger coaching_enrollments_sync_sessions
  after insert or update of status, batch_id, end_date, start_date on coaching_enrollments
  for each row execute function _coaching_sync_after_enrollment();


-- ─────────────────────────────────────────────────────────────────────────
-- Session generation: a batch runs until its LAST student's end date (no program end date any more).
-- ─────────────────────────────────────────────────────────────────────────
create or replace function sync_coaching_program_sessions(p_program_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  prog coaching_programs;
  v_tz text;
  v_today date;
  v_created integer := 0;
  v_batch coaching_program_batches;
  v_horizon date;
  v_day date;
  v_start timestamptz;
  v_end timestamptz;
begin
  select * into prog from coaching_programs where id = p_program_id;
  if prog.id is null then
    return 0;
  end if;

  v_tz := _coaching_tz_for_facility(prog.facility_id);
  v_today := (now() at time zone v_tz)::date;

  -- The program has no session limit of its own any more.
  update coaching_programs set planned_sessions = null where id = prog.id and planned_sessions is not null;

  -- Only a started, ACTIVE program gets sessions.
  if prog.status <> 'ACTIVE' or prog.start_date is null or prog.start_date > v_today then
    return 0;
  end if;

  for v_batch in
    select pb.* from coaching_program_batches pb
    where pb.program_id = prog.id and pb.status = 'ACTIVE' and pb.coach_id is not null
  loop
    -- The last day any active student of this batch (or a student with no batch, who is in all of them) is still on it.
    select max(e.end_date) into v_horizon
    from coaching_enrollments e
    where e.program_id = prog.id and e.status = 'ACTIVE' and e.end_date is not null
      and (e.batch_id = v_batch.id or e.batch_id is null);
    continue when v_horizon is null;

    perform pg_advisory_xact_lock(_coaching_court_lock_key(v_batch.court_id));

    -- Upcoming unrun sessions past that day are not needed (a student left, or an end date moved in).
    delete from coaching_sessions cs
    where cs.batch_id = v_batch.id and cs.status in ('SCHEDULED', 'CONFIRMED')
      and cs.start_at >= ((v_horizon + 1)::timestamp at time zone v_tz);

    for v_day in
      select gs.d::date
      from generate_series(greatest(prog.start_date, v_today)::timestamp, v_horizon::timestamp, interval '1 day') as gs(d)
      where extract(dow from gs.d)::smallint = any (v_batch.days_of_week)
    loop
      v_start := (v_day + v_batch.start_time) at time zone v_tz;
      v_end := (v_day + v_batch.end_time) at time zone v_tz;

      continue when v_end <= now();
      continue when court_has_overlapping_booking(v_batch.court_id, v_start, v_end);

      -- DO NOTHING without a target also swallows the court / coach exclusion constraints, so a clash just leaves that day out.
      insert into coaching_sessions (
        facility_id, program_id, coach_id, court_id, start_at, end_at, capacity, status, batch_id
      ) values (
        prog.facility_id, prog.id, v_batch.coach_id, v_batch.court_id, v_start, v_end,
        least(greatest(v_batch.capacity, 1), 100), 'SCHEDULED', v_batch.id
      )
      on conflict do nothing;
      if found then
        v_created := v_created + 1;
      end if;
    end loop;
  end loop;

  -- Put every active student on the upcoming sessions of their batch that fall inside THEIR dates. A student marked Not Joined or
  -- removed from a session stays that way: the unique key keeps that row.
  insert into coaching_session_students (session_id, enrollment_id, facility_id, status)
  select cs.id, e.id, prog.facility_id, 'ENROLLED'
  from coaching_sessions cs
  join coaching_enrollments e
    on e.program_id = cs.program_id
   and e.status = 'ACTIVE'
   and (e.batch_id = cs.batch_id or e.batch_id is null)
   and (cs.start_at at time zone v_tz)::date >= e.start_date
   and (e.end_date is null or (cs.start_at at time zone v_tz)::date <= e.end_date)
  where cs.program_id = prog.id
    and cs.batch_id is not null
    and cs.status in ('SCHEDULED', 'CONFIRMED')
    and cs.start_at >= now()
  on conflict (session_id, enrollment_id) do nothing;

  return v_created;
end;
$$;
revoke all on function sync_coaching_program_sessions(uuid) from public, anon, authenticated;

-- The hourly catch-up (0213) no longer needs an end date on the program.
create or replace function sync_due_coaching_programs()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  p record;
  v_n integer := 0;
begin
  for p in
    select cp.id, cp.name
    from coaching_programs cp
    where cp.status = 'ACTIVE'
      and cp.start_date is not null
      and cp.start_date <= (now() at time zone _coaching_tz_for_facility(cp.facility_id))::date
  loop
    begin
      v_n := v_n + coalesce(sync_coaching_program_sessions(p.id), 0);
    exception when others then
      raise warning 'daily coaching session sync failed for program % (%): %', p.name, p.id, sqlerrm;
    end;
  end loop;
  return v_n;
end;
$$;
revoke all on function sync_due_coaching_programs() from public, anon, authenticated;
grant execute on function sync_due_coaching_programs() to service_role;


-- Start: with "Start today" the program simply starts today. The students already on it start today too, and their end dates follow.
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

  for b in select * from coaching_program_batches where program_id = prog.id and status = 'ACTIVE' loop
    v_msg := _coaching_batch_conflict(b.id, prog.id, b.court_id, b.coach_id, b.days_of_week, b.start_time, b.end_time);
    if v_msg is not null then
      raise exception '%: %', b.name, v_msg using errcode = '23514';
    end if;
  end loop;

  v_today := (now() at time zone _coaching_tz_for_facility(prog.facility_id))::date;
  v_start := coalesce(prog.start_date, v_today);

  if prog.start_date is not null and prog.start_date <> v_today and p_use_today then
    v_start := v_today;
    -- The sessions generated for the old start are replaced (only unrun ones).
    delete from coaching_sessions cs
    where cs.program_id = prog.id and cs.batch_id is not null and cs.status in ('SCHEDULED', 'CONFIRMED')
      and cs.start_at >= (v_today::timestamp at time zone _coaching_tz_for_facility(prog.facility_id));
    -- Students who joined before the program really began begin today: each keeps the same number of sessions.
    update coaching_enrollments e
       set start_date = v_today,
           end_date = _coaching_student_end_date(e.program_id, e.batch_id, v_today, coalesce(e.sessions_total, 0) + e.extra_sessions)
     where e.program_id = prog.id and e.status = 'ACTIVE' and e.start_date < v_today
       and e.sessions_total is not null
       and _coaching_student_end_date(e.program_id, e.batch_id, v_today, e.sessions_total + e.extra_sessions) is not null;
  end if;

  update coaching_programs
  set status = 'ACTIVE', start_date = v_start
  where id = prog.id
  returning * into prog;

  perform log_coaching_event(prog.facility_id, 'PROGRAM_UPDATED', 'Program started: ' || prog.name, null, prog.id);
  return prog;
end;
$$;
grant execute on function start_coaching_program(uuid, boolean) to authenticated;


-- ─────────────────────────────────────────────────────────────────────────
-- Marking sessions
-- ─────────────────────────────────────────────────────────────────────────

-- Whether the signed-in person may mark this session: the coach it is assigned to, or anyone who may edit coaching sessions (the owner).
create or replace function _can_mark_coaching_session(p_session coaching_sessions)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return has_permission(p_session.facility_id, 'COACHING_EDIT_SESSION')
      or (p_session.coach_id is not null and p_session.coach_id = my_coach_id(p_session.facility_id));
end;
$$;

-- Mark a session that has started as COMPLETED or SKIPPED. Skipped = it was not held, so every student on it gets one more session.
create or replace function mark_coaching_session(p_session_id uuid, p_outcome text, p_note text default null)
returns coaching_sessions
language plpgsql
security definer
set search_path = public
as $$
declare
  s coaching_sessions;
  result coaching_sessions;
  r record;
begin
  if p_outcome not in ('COMPLETED', 'SKIPPED') then
    raise exception 'Choose Completed or Skipped.' using errcode = '22023';
  end if;
  select * into s from coaching_sessions where id = p_session_id for update;
  if s.id is null then
    raise exception 'Session not found.' using errcode = 'P0002';
  end if;
  if not _can_mark_coaching_session(s) then
    raise exception 'You don''t have permission to update this session.' using errcode = '42501';
  end if;
  if s.status = p_outcome then
    return s;
  end if;
  if s.status not in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS') then
    raise exception 'This session is already %.', lower(s.status) using errcode = '23514';
  end if;
  if s.start_at > now() then
    raise exception 'This session has not started yet.' using errcode = '23514';
  end if;

  if p_outcome = 'COMPLETED' then
    update coaching_sessions set status = 'COMPLETED', completed_at = now(), completed_by = auth.uid(),
      notes = coalesce(nullif(trim(coalesce(p_note, '')), ''), notes)
    where id = s.id returning * into result;
    perform log_coaching_event(s.facility_id, 'SESSION_COMPLETED', 'Session completed', s.coach_id, s.program_id, s.id);
  else
    update coaching_sessions set status = 'SKIPPED', cancelled_at = now(),
      cancel_reason = coalesce(nullif(trim(coalesce(p_note, '')), ''), 'Skipped'), completed_by = auth.uid()
    where id = s.id returning * into result;
    -- Nobody had this session: each student on it gets one more, on the batch's next day.
    for r in select css.enrollment_id from coaching_session_students css where css.session_id = s.id and css.status = 'ENROLLED' loop
      perform _coaching_extend_enrollment(r.enrollment_id, 1);
    end loop;
    perform log_coaching_event(s.facility_id, 'SESSION_UPDATED', 'Session skipped', s.coach_id, s.program_id, s.id);
  end if;
  return result;
end;
$$;
grant execute on function mark_coaching_session(uuid, text, text) to authenticated;


-- A student did not come to a session that has started. They are marked Not Joined and given one more session: their end date moves out
-- to the next batch day (mandatory). The owner can still change that end date by hand afterwards.
create or replace function mark_student_not_joined(p_enrollment_id uuid, p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  s coaching_sessions;
  e coaching_enrollments;
  v_status text;
  v_new date;
begin
  select * into s from coaching_sessions where id = p_session_id;
  select * into e from coaching_enrollments where id = p_enrollment_id;
  if s.id is null or e.id is null then
    raise exception 'Session or student not found.' using errcode = 'P0002';
  end if;
  if not (_can_mark_coaching_session(s) or has_permission(e.facility_id, 'COACHING_MANAGE_ENROLLMENTS')) then
    raise exception 'You don''t have permission to update this session.' using errcode = '42501';
  end if;
  if s.start_at > now() then
    raise exception 'This session has not started yet.' using errcode = '23514';
  end if;
  if s.status in ('CANCELLED', 'SKIPPED') then
    raise exception 'This session was not held.' using errcode = '23514';
  end if;

  select css.status into v_status from coaching_session_students css where css.session_id = s.id and css.enrollment_id = e.id;
  if v_status is null or v_status = 'REMOVED' then
    raise exception 'This student is not on that session.' using errcode = '23514';
  end if;
  if v_status = 'NOT_JOINED' then
    return jsonb_build_object('status', 'NOT_JOINED', 'endDate', e.end_date);   -- already done; never extend twice
  end if;

  update coaching_session_students set status = 'NOT_JOINED' where session_id = s.id and enrollment_id = e.id;
  v_new := _coaching_extend_enrollment(e.id, 1);
  perform log_coaching_event(e.facility_id, 'ENROLLMENT_UPDATED', 'Student marked not joined; one more session added',
    s.coach_id, s.program_id, s.id, e.id);
  return jsonb_build_object('status', 'NOT_JOINED', 'endDate', v_new);
end;
$$;
grant execute on function mark_student_not_joined(uuid, uuid) to authenticated;


-- The sessions the signed-in coach still has to mark: started, and neither Completed nor Skipped. Read by the "mark today's session" prompt.
create or replace function list_coach_pending_sessions(p_facility_id uuid)
returns table (
  id uuid,
  program_id uuid,
  program_name text,
  batch_id uuid,
  batch_name text,
  start_at timestamptz,
  end_at timestamptz,
  enrolled_count bigint,
  status text
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid;
begin
  v_me := my_coach_id(p_facility_id);
  if v_me is null then
    return;
  end if;
  return query
  select cs.id, cs.program_id, cp.name, cs.batch_id, pb.name, cs.start_at, cs.end_at,
         (select count(*) from coaching_session_students css where css.session_id = cs.id and css.status = 'ENROLLED')::bigint,
         cs.status
  from coaching_sessions cs
  left join coaching_programs cp on cp.id = cs.program_id
  left join coaching_program_batches pb on pb.id = cs.batch_id
  where cs.facility_id = p_facility_id and cs.coach_id = v_me
    and cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS')
    and cs.start_at <= now()
    and cs.start_at >= now() - interval '14 days'
  order by cs.start_at;
end;
$$;
grant execute on function list_coach_pending_sessions(uuid) to authenticated;


-- ─────────────────────────────────────────────────────────────────────────
-- The student's own page: their sessions now say whether they came (get_coaching_enrollment, from 0215).
-- ─────────────────────────────────────────────────────────────────────────
create or replace function get_coaching_enrollment(p_enrollment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  e coaching_enrollments;
  v_can_progress boolean;
  v_paid bigint;
  v_coach boolean;
  v_me uuid;
begin
  perform require_page_access_any((select t.facility_id from coaching_enrollments t where t.id = p_enrollment_id), array['COACHING_STUDENTS_VIEW']);
  select * into e from coaching_enrollments where id = p_enrollment_id;
  if e.id is null then
    raise exception 'Enrollment not found.' using errcode = 'P0002';
  end if;
  v_coach := coaching_scope_own(e.facility_id);
  v_me := my_coach_id(e.facility_id);
  if v_coach and not coach_has_enrollment(e.facility_id, e.program_id, e.batch_id) then
    raise exception 'Enrollment not found.' using errcode = 'P0002';
  end if;
  v_can_progress := has_permission(e.facility_id, 'COACHING_VIEW_PROGRESS');
  select coalesce(sum(p.amount_inr) * 100, 0)::bigint into v_paid
    from payments p where p.coaching_enrollment_id = e.id and p.status = 'paid';

  return (
      jsonb_build_object(
      'id', e.id,
      'facilityId', e.facility_id,
      'memberId', e.member_id,
      'studentName', (select full_name from members where id = e.member_id),
      'studentPhone', (select phone from members where id = e.member_id),
      'studentEmail', (select email from members where id = e.member_id),
      'programId', e.program_id,
      'programName', (select name from coaching_programs where id = e.program_id),
      'programLevel', (select level from coaching_programs where id = e.program_id),
      'coachId', e.coach_id,
      'coachName', (select pr.full_name from coaches co join profiles pr on pr.id = co.user_id where co.id = e.coach_id),
      'batchId', e.batch_id,
      'batchName', (select name from coaching_program_batches where id = e.batch_id),
      'startDate', e.start_date,
      'endDate', e.end_date,
      'sessionsTotal', e.sessions_total,
      'extraSessions', e.extra_sessions,
      'priceMinor', case when v_coach then 0 else e.price_minor end,
      'paidMinor', case when v_coach then 0 else v_paid end,
      'outstandingMinor', case when v_coach then 0 else greatest(e.price_minor - v_paid, 0) end,
      'pricingType', case when v_coach then 'MEMBERSHIP_INCLUDED' else e.pricing_type end,
      'status', e.status,
      'notes', e.notes,
      'cancelReason', e.cancel_reason,
      'createdAt', e.created_at,
      'sessions', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', cs.id, 'startAt', cs.start_at, 'endAt', cs.end_at,
          'programName', cp2.name, 'courtName', c.name, 'status', cs.status,
          'attendance', css.status
        ) order by cs.start_at desc)
        from coaching_session_students css
        join coaching_sessions cs on cs.id = css.session_id
        join coaching_programs cp2 on cp2.id = cs.program_id
        join courts c on c.id = cs.court_id
        where css.enrollment_id = e.id and css.status in ('ENROLLED', 'NOT_JOINED')
          and (not v_coach or cs.coach_id = v_me)
      ), '[]'::jsonb),
      'payments', case when v_coach then '[]'::jsonb else coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', p.id, 'amountMinor', (p.amount_inr * 100), 'paidAt', coalesce(p.paid_at, p.created_at),
          'method', p.payment_method, 'reference', p.reference
        ) order by coalesce(p.paid_at, p.created_at) desc)
        from payments p where p.coaching_enrollment_id = e.id and p.status = 'paid'
      ), '[]'::jsonb) end,
      'progressNotes', case when v_can_progress then coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', spn.id, 'skillOrGoal', spn.skill_or_goal, 'note', spn.note,
          'progressStatus', spn.progress_status, 'coachName', cpr.full_name,
          'sessionId', spn.session_id, 'createdAt', spn.created_at
        ) order by spn.created_at desc)
        from student_progress_notes spn
        left join coaches sco on sco.id = spn.coach_id
        left join profiles cpr on cpr.id = sco.user_id
        where spn.enrollment_id = e.id
      ), '[]'::jsonb) else null end
    )
  );
end;
$$;


-- ─────────────────────────────────────────────────────────────────────────
-- Coach notifications: a session starts, a session ends. Written every minute; the notification worker pushes them to the phone.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function run_coach_session_notifications()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  v_user uuid;
  v_n integer := 0;
  v_done integer;
  v_total integer;
  v_students integer;
  v_label text;
  v_body text;
begin
  for r in
    select cs.id, cs.facility_id, cs.coach_id, cs.program_id, cs.batch_id, cs.start_at, cs.end_at, cs.status,
           cp.name as program_name, pb.name as batch_name, co.user_id as coach_user,
           'start' as phase
    from coaching_sessions cs
    join coaches co on co.id = cs.coach_id
    left join coaching_programs cp on cp.id = cs.program_id
    left join coaching_program_batches pb on pb.id = cs.batch_id
    where cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS')
      and cs.start_at <= now() and cs.start_at > now() - interval '30 minutes'
    union all
    select cs.id, cs.facility_id, cs.coach_id, cs.program_id, cs.batch_id, cs.start_at, cs.end_at, cs.status,
           cp.name, pb.name, co.user_id,
           'end'
    from coaching_sessions cs
    join coaches co on co.id = cs.coach_id
    left join coaching_programs cp on cp.id = cs.program_id
    left join coaching_program_batches pb on pb.id = cs.batch_id
    where cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS', 'COMPLETED')
      and cs.end_at <= now() and cs.end_at > now() - interval '60 minutes'
  loop
    v_user := r.coach_user;
    continue when v_user is null;

    -- "Session 4 of 10": the sessions already completed in this batch + 1, out of the sessions every student gets.
    select count(*) into v_done from coaching_sessions x
     where x.batch_id is not distinct from r.batch_id and x.program_id is not distinct from r.program_id
       and x.status = 'COMPLETED' and x.start_at < r.start_at;
    v_total := _coaching_sessions_per_student(r.program_id);
    select count(*) into v_students from coaching_session_students css where css.session_id = r.id and css.status = 'ENROLLED';
    v_label := coalesce(r.batch_name, r.program_name, 'Session')
               || ' · Session ' || (v_done + 1)
               || coalesce(' of ' || v_total, '');

    if r.phase = 'start' then
      v_body := v_label || ' has started. ' || v_students || case when v_students = 1 then ' student is' else ' students are' end || ' enrolled on this session.';
    elsif r.status = 'COMPLETED' then
      v_body := v_label || ' has ended.';
    else
      v_body := v_label || ' has ended. Please mark it Completed or Skipped.';
    end if;

    insert into notifications (user_id, facility_id, kind, title, body, data, dedupe_key)
    values (v_user, r.facility_id, case when r.phase = 'start' then 'coach_session_started' else 'coach_session_ended' end,
            'Coaching', v_body,
            jsonb_build_object('sessionId', r.id, 'programId', r.program_id, 'batchId', r.batch_id, 'route', '/coaching/programs'),
            'coach_session_' || r.phase || ':' || r.id)
    on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
    if found then
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end;
$$;
revoke all on function run_coach_session_notifications() from public, anon, authenticated;
grant execute on function run_coach_session_notifications() to service_role;

do $cron$
begin
  create extension if not exists pg_cron;
  if exists (select 1 from cron.job where jobname = 'coach-session-notifications') then
    perform cron.unschedule('coach-session-notifications');
  end if;
  perform cron.schedule('coach-session-notifications', '* * * * *', 'select public.run_coach_session_notifications()');
exception when others then
  raise notice 'Could not schedule the every-minute job (%). Turn on pg_cron under Database > Extensions and run this block again.', sqlerrm;
end
$cron$;

-- Monthly billing runs to the STUDENT's end date (a program has none): the cycles are counted from their start to their own end.
create or replace function coaching_enrollment_snapshot_fee_type()
returns trigger
language plpgsql
as $fn$
declare
  v_fee_type text;
  v_end date;
begin
  select fee_type, end_date into v_fee_type, v_end
    from coaching_programs where id = new.program_id;
  if v_fee_type = 'MONTHLY' then
    new.fee_type := 'MONTHLY';
    new.billing_cycles := coaching_billing_cycles(new.start_date, coalesce(new.end_date, v_end));
  end if;
  return new;
end;
$fn$;


notify pgrst, 'reload schema';
