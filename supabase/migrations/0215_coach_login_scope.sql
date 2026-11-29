-- ═══════════════════════════════════════════════════════════════════════════
-- Coach login: a coach sees only the programs assigned to them and the students in those programs' batches.
--
-- A "coach login" is a signed-in non-owner who has a coach profile at the facility (or whose role carries COACHING_OWN_ONLY: coaching_scope_own, 0155), and who has a coach
-- record (my_coach_id). Until now their programs/students came from the coach on past sessions and enrollments, so a program
-- handed from coach A to coach B stayed visible to A. Assignment is now read live from the program's ACTIVE batches:
--
--   * a program belongs to a coach while one of its ACTIVE batches has them as the coach;
--   * a student belongs to a coach while the student's enrollment is in one of those batches (a student with no batch is in every
--     batch of the program, the same rule the session generator uses);
--   * change a batch's coach from A to B and the program and its students leave A's lists and appear in B's, immediately.
--
-- A coach never gets payment information: fees, amounts paid, payment status, payments and the program's pricing come back empty,
-- and the counts shown to them cover only their own batches (no program-wide figures that would mislead).
-- Everyone else (the owner, and staff without a coach profile) sees exactly what they saw before.
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════


-- ─────────────────────────────────────────────────────────────────────────
-- Who is a coach login. Anyone who is not the owner and HAS A COACH PROFILE at the facility (created by Add Coach, or an
-- existing staff member made a coach), or whose role carries COACHING_OWN_ONLY. Their account then gets the small coach app, whatever
-- role they were created with.
--   * coaching_scope_own (0155) is the database's yes/no, used by every coaching read function.
--   * my_facility_permissions (0074) is the list the web and Flutter apps load; for a coach login it now also lists
--     COACHING_OWN_ONLY, so both apps switch to the coach experience with no extra request.
-- (A manager who is ALSO made a coach becomes a coach login too: that is what having a coach profile means.)
-- ─────────────────────────────────────────────────────────────────────────
create or replace function coaching_scope_own(p_facility uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return exists (
    select 1 from facility_users fu
    where fu.facility_id = p_facility and fu.user_id = auth.uid() and fu.status = 'ACTIVE' and fu.role <> 'owner'
      and (
        exists (
          select 1 from role_permissions rp
          where rp.role_id = effective_role_id(p_facility, auth.uid()) and rp.permission_key = 'COACHING_OWN_ONLY'
        )
        or exists (select 1 from coaches c where c.facility_id = p_facility and c.user_id = auth.uid())
      )
  );
end;
$$;
grant execute on function coaching_scope_own(uuid) to authenticated;

create or replace function my_facility_permissions(p_facility uuid) returns setof text
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return query
  select p.key from permissions p where has_permission(p_facility, p.key)
  union
  select 'COACHING_OWN_ONLY'::text where coaching_scope_own(p_facility);
end;
$$;
grant execute on function my_facility_permissions(uuid) to authenticated;


-- A coach login always has the Programs page, the Students page and its own coach profile, read-only, whatever role it was created
-- with (the coaching read functions below only ever return the coach's own data). Everything else still needs the role's own pages.
create or replace function require_page_access_any(p_facility uuid, p_permissions text[])
returns void
language plpgsql stable security definer set search_path = public
as $$
begin
  if auth.uid() is null or p_facility is null then
    return; -- service role / internal call, or an id that doesn't exist (the function reports that itself)
  end if;
  if exists (select 1 from unnest(p_permissions) k where has_permission(p_facility, k)) then
    return;
  end if;
  if p_permissions && array['COACHING_PROGRAMS_VIEW', 'COACHING_STUDENTS_VIEW', 'COACHING_VIEW']::text[] and coaching_scope_own(p_facility) then
    return;
  end if;
  raise exception 'You don''t have access to this page.' using errcode = '42501';
end;
$$;
grant execute on function require_page_access_any(uuid, text[]) to authenticated;


-- ─────────────────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────────────────

-- (plpgsql, not sql: a sql function's body is checked at creation against the editor's search_path, which does not include "public".)

-- The ACTIVE batches the signed-in coach runs at this facility.
create or replace function _coach_batch_ids(p_facility uuid)
returns table (batch_id uuid, program_id uuid)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return query
  select b.id, b.program_id
  from coaching_program_batches b
  where b.facility_id = p_facility and b.status = 'ACTIVE' and b.coach_id = my_coach_id(p_facility);
end;
$$;

-- Whether the signed-in coach has a batch in this program.
create or replace function coach_has_program(p_facility uuid, p_program uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return exists (select 1 from _coach_batch_ids(p_facility) cb where cb.program_id = p_program);
end;
$$;

-- Whether this enrollment is in a batch the signed-in coach runs (or has no batch, in a program where they run one).
create or replace function coach_has_enrollment(p_facility uuid, p_program uuid, p_batch uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if p_batch is null then
    return coach_has_program(p_facility, p_program);
  end if;
  return exists (select 1 from _coach_batch_ids(p_facility) cb where cb.batch_id = p_batch);
end;
$$;

grant execute on function _coach_batch_ids(uuid) to authenticated;
grant execute on function coach_has_program(uuid, uuid) to authenticated;
grant execute on function coach_has_enrollment(uuid, uuid, uuid) to authenticated;


-- ─────────────────────────────────────────────────────────────────────────
-- Programs list. For a coach: only their programs, counts for their batches only, and no fee.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function list_coaching_programs(
  p_facility_id uuid,
  p_search text default null,
  p_status text default null,
  p_limit integer default 20,
  p_offset integer default 0,
  p_facility_sport_id uuid default null,
  p_program_type text default null,
  p_level text default null,
  p_facility_sport_ids uuid[] default null
)
returns table (
  id uuid,
  name text,
  level text,
  age_group text,
  category text,
  default_duration_minutes integer,
  default_capacity integer,
  session_count integer,
  default_price_minor integer,
  is_membership_included boolean,
  status text,
  image_url text,
  program_type text,
  sports_per_week integer,
  student_count bigint,
  scheduled_session_count bigint,
  batch_count bigint,
  facility_sport_id uuid,
  start_date date,
  end_date date,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_coach boolean;
begin
  perform require_page_access_any(p_facility_id, array['COACHING_PROGRAMS_VIEW']);
  v_coach := coaching_scope_own(p_facility_id);
  return query
  select
    cp.id, cp.name, cp.level, cp.age_group, cp.category,
    cp.default_duration_minutes, cp.default_capacity, cp.session_count,
    case when v_coach then null else cp.default_price_minor end,
    case when v_coach then false else cp.is_membership_included end,
    cp.status, cp.image_url, cp.program_type, cp.sessions_per_week,
    case when v_coach
      then (select count(*) from coaching_enrollments e
            where e.program_id = cp.id and e.status = 'ACTIVE' and coach_has_enrollment(p_facility_id, e.program_id, e.batch_id))
      else (select count(*) from coaching_enrollments e where e.program_id = cp.id and e.status = 'ACTIVE')
    end::bigint,
    case when v_coach
      then (select count(*) from coaching_sessions cs
            where cs.program_id = cp.id and cs.status <> 'CANCELLED' and cs.coach_id = my_coach_id(p_facility_id))
      else (select count(*) from coaching_sessions cs where cs.program_id = cp.id and cs.status <> 'CANCELLED')
    end::bigint,
    case when v_coach
      then (select count(*) from _coach_batch_ids(p_facility_id) cb where cb.program_id = cp.id)
      else (select count(*) from coaching_program_batches b where b.program_id = cp.id and b.status = 'ACTIVE')
    end::bigint,
    cp.facility_sport_id, cp.start_date, cp.end_date,
    count(*) over ()::bigint
  from coaching_programs cp
  where cp.facility_id = p_facility_id
    and (not v_coach or coach_has_program(p_facility_id, cp.id))
    and (p_facility_sport_ids is null or cp.facility_sport_id = any (p_facility_sport_ids))
    and (p_status is null or cp.status = p_status)
    and (p_facility_sport_id is null or cp.facility_sport_id = p_facility_sport_id)
    and (p_program_type is null or cp.program_type = p_program_type)
    and (p_level is null or cp.level = p_level)
    and (p_search is null or trim(p_search) = '' or cp.name ilike '%' || trim(p_search) || '%')
  order by cp.status, cp.name
  limit greatest(p_limit, 1) offset greatest(p_offset, 0);
end;
$$;


-- ─────────────────────────────────────────────────────────────────────────
-- One program. A coach can open only a program they run; they see only their own batches, counts for those batches, and no pricing.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function get_coaching_program(p_program_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  cp coaching_programs;
  v_coach boolean;
  v_me uuid;
begin
  perform require_page_access_any((select t.facility_id from coaching_programs t where t.id = p_program_id), array['COACHING_PROGRAMS_VIEW', 'COACHING_SESSIONS_VIEW', 'COACHING_STUDENTS_VIEW']);
  select * into cp from coaching_programs where id = p_program_id;
  if cp.id is null then
    raise exception 'Program not found.' using errcode = 'P0002';
  end if;
  v_coach := coaching_scope_own(cp.facility_id);
  v_me := my_coach_id(cp.facility_id);
  if v_coach and not coach_has_program(cp.facility_id, cp.id) then
    raise exception 'Program not found.' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'id', cp.id, 'facilityId', cp.facility_id, 'name', cp.name, 'level', cp.level,
    'ageGroup', cp.age_group, 'category', cp.category, 'description', cp.description,
    'facilitySportId', cp.facility_sport_id,
    'defaultDurationMinutes', cp.default_duration_minutes, 'defaultCapacity', cp.default_capacity,
    'sessionCount', cp.session_count,
    'defaultPriceMinor', case when v_coach then null else cp.default_price_minor end,
    'isMembershipIncluded', case when v_coach then false else cp.is_membership_included end,
    'status', cp.status,
    'imageUrl', cp.image_url, 'programType', cp.program_type, 'minCapacity', cp.min_capacity,
    'programStructure', to_jsonb(cp.program_structure), 'sessionFormat', cp.session_format,
    'sessionsPerWeek', cp.sessions_per_week, 'startDate', cp.start_date, 'endDate', cp.end_date,
    'paymentMode', case when v_coach then 'OFFLINE' else cp.payment_mode end,
    'earlyBirdDiscountMinor', case when v_coach then null else cp.early_bird_discount_minor end,
    'discountValidTill', case when v_coach then null else cp.discount_valid_till end,
    'taxPercent', case when v_coach then null else cp.tax_percent end,
    'paymentNotes', case when v_coach then null else cp.payment_notes end,
    'allowWaitlist', cp.allow_waitlist,
    'allowTrialSession', cp.allow_trial_session, 'autoEnrollNextBatch', cp.auto_enroll_next_batch,
    'sendNotifications', cp.send_notifications, 'visibleInBooking', cp.visible_in_booking,
    'enrollmentDeadline', cp.enrollment_deadline,
    'createdAt', cp.created_at,
    'batches', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', b.id, 'name', b.name, 'daysOfWeek', b.days_of_week, 'startTime', b.start_time,
        'endTime', b.end_time, 'capacity', b.capacity, 'status', b.status,
        'courtId', b.court_id, 'courtName', c.name,
        'coachId', b.coach_id, 'coachName', pr.full_name
      ) order by b.created_at)
      from coaching_program_batches b
      join courts c on c.id = b.court_id
      left join coaches co on co.id = b.coach_id
      left join profiles pr on pr.id = co.user_id
      where b.program_id = cp.id
        and (not v_coach or (b.status = 'ACTIVE' and b.coach_id = v_me))   -- a coach sees only their own batches
    ), '[]'::jsonb),
    'stats', jsonb_build_object(
      'activeStudents', case when v_coach
        then (select count(*) from coaching_enrollments e where e.program_id = cp.id and e.status = 'ACTIVE' and coach_has_enrollment(cp.facility_id, e.program_id, e.batch_id))
        else (select count(*) from coaching_enrollments e where e.program_id = cp.id and e.status = 'ACTIVE') end,
      'totalEnrollments', case when v_coach
        then (select count(*) from coaching_enrollments e where e.program_id = cp.id and coach_has_enrollment(cp.facility_id, e.program_id, e.batch_id))
        else (select count(*) from coaching_enrollments e where e.program_id = cp.id) end,
      'scheduledSessions', (select count(*) from coaching_sessions cs where cs.program_id = cp.id and cs.status in ('SCHEDULED','CONFIRMED') and (not v_coach or cs.coach_id = v_me)),
      'completedSessions', (select count(*) from coaching_sessions cs where cs.program_id = cp.id and cs.status = 'COMPLETED' and (not v_coach or cs.coach_id = v_me))
    )
  );
end;
$$;


-- ─────────────────────────────────────────────────────────────────────────
-- Students list. For a coach: students in their batches only, and no payment figures.
-- ─────────────────────────────────────────────────────────────────────────
create or replace function list_coaching_enrollments(
  p_facility_id uuid,
  p_search text default null,
  p_program_id uuid default null,
  p_status text default null,
  p_limit integer default 20,
  p_offset integer default 0,
  p_coach_id uuid default null,
  p_level text default null,
  p_facility_sport_ids uuid[] default null
)
returns table (
  id uuid,
  member_id uuid,
  student_name text,
  student_phone text,
  student_age integer,
  program_id uuid,
  program_name text,
  program_level text,
  coach_id uuid,
  coach_name text,
  coach_avatar_url text,
  start_date date,
  end_date date,
  sessions_total integer,
  price_minor integer,
  paid_minor bigint,
  status text,
  payment_status text,
  batch_id uuid,
  batch_name text,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_coach boolean;
begin
  perform require_page_access_any(p_facility_id, array['COACHING_STUDENTS_VIEW']);
  v_coach := coaching_scope_own(p_facility_id);
  return query
  with rows as (
    select
      e.id, e.member_id, m.full_name as student_name, m.phone as student_phone,
      case when m.date_of_birth is null then null else extract(year from age(current_date, m.date_of_birth))::int end as student_age,
      e.program_id, cp.name as program_name, cp.level as program_level,
      e.coach_id, pr.full_name as coach_name, pr.avatar_url as coach_avatar_url,
      e.start_date, e.end_date, e.sessions_total,
      case when v_coach then 0 else e.price_minor end as price_minor,
      case when v_coach then 0 else coalesce((select sum(p.amount_inr) * 100 from payments p where p.coaching_enrollment_id = e.id and p.status = 'paid'), 0) end::bigint as paid_minor,
      e.status, e.batch_id, b.name as batch_name,
      e.price_minor as real_price,
      coalesce((select sum(p.amount_inr) * 100 from payments p where p.coaching_enrollment_id = e.id and p.status = 'paid'), 0)::bigint as real_paid
    from coaching_enrollments e
    join members m on m.id = e.member_id
    join coaching_programs cp on cp.id = e.program_id
    left join coaches co on co.id = e.coach_id
    left join profiles pr on pr.id = co.user_id
    left join coaching_program_batches b on b.id = e.batch_id
    where e.facility_id = p_facility_id
      and (not v_coach or coach_has_enrollment(p_facility_id, e.program_id, e.batch_id))
      and coaching_sport_ok_program(e.program_id, p_facility_sport_ids)
      and (p_program_id is null or e.program_id = p_program_id)
      and (p_coach_id is null or e.coach_id = p_coach_id)
      and (p_level is null or cp.level = p_level)
      and (
        p_status is null
        or (p_status = 'NOT_ACTIVE' and e.status <> 'ACTIVE')
        or e.status = p_status
      )
      and (
        p_search is null or trim(p_search) = ''
        or m.full_name ilike '%' || trim(p_search) || '%'
        or m.phone ilike '%' || trim(p_search) || '%'
        or m.email ilike '%' || trim(p_search) || '%'
        or cp.name ilike '%' || trim(p_search) || '%'
      )
  )
  select
    r.id, r.member_id, r.student_name, r.student_phone, r.student_age,
    r.program_id, r.program_name, r.program_level, r.coach_id, r.coach_name, r.coach_avatar_url,
    r.start_date, r.end_date, r.sessions_total, r.price_minor, r.paid_minor, r.status,
    case
      when v_coach then 'INCLUDED'          -- payment status is not a coach's business
      when r.real_price = 0 then 'INCLUDED'
      when r.real_paid >= r.real_price then 'PAID'
      when r.real_paid > 0 then 'PARTIAL'
      else 'PENDING'
    end as payment_status,
    r.batch_id, r.batch_name,
    count(*) over ()::bigint as total_count
  from rows r
  order by r.start_date desc, r.student_name
  limit greatest(p_limit, 1) offset greatest(p_offset, 0);
end;
$$;


-- ─────────────────────────────────────────────────────────────────────────
-- One enrollment. A coach can open only a student in their batches, and gets no fee, no payments and no pricing type.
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
          'programName', cp2.name, 'courtName', c.name, 'status', cs.status
        ) order by cs.start_at desc)
        from coaching_session_students css
        join coaching_sessions cs on cs.id = css.session_id
        join coaching_programs cp2 on cp2.id = cs.program_id
        join courts c on c.id = cs.court_id
        where css.enrollment_id = e.id and css.status = 'ENROLLED'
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
-- The coach's Students-page numbers: students (all / active) and batches (active / completed), for their own batches only.
-- A batch is completed once its program has ended (COMPLETED, or past its end date).
-- ─────────────────────────────────────────────────────────────────────────
create or replace function get_coach_student_stats(p_facility_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid;
  v_today date;
begin
  perform require_page_access_any(p_facility_id, array['COACHING_STUDENTS_VIEW', 'COACHING_PROGRAMS_VIEW']);
  v_me := my_coach_id(p_facility_id);
  v_today := (now() at time zone _coaching_tz_for_facility(p_facility_id))::date;
  if v_me is null then
    return jsonb_build_object('totalStudents', 0, 'activeStudents', 0, 'activeBatches', 0, 'completedBatches', 0);
  end if;

  return jsonb_build_object(
    'totalStudents', (
      select count(distinct e.member_id) from coaching_enrollments e
      where e.facility_id = p_facility_id and coach_has_enrollment(p_facility_id, e.program_id, e.batch_id)
    ),
    'activeStudents', (
      select count(distinct e.member_id) from coaching_enrollments e
      where e.facility_id = p_facility_id and e.status = 'ACTIVE' and coach_has_enrollment(p_facility_id, e.program_id, e.batch_id)
    ),
    'activeBatches', (
      select count(*) from coaching_program_batches b join coaching_programs p on p.id = b.program_id
      where b.facility_id = p_facility_id and b.coach_id = v_me and b.status = 'ACTIVE'
        and p.status = 'ACTIVE' and (p.end_date is null or p.end_date >= v_today)
    ),
    'completedBatches', (
      select count(*) from coaching_program_batches b join coaching_programs p on p.id = b.program_id
      where b.facility_id = p_facility_id and b.coach_id = v_me and b.status = 'ACTIVE'
        and (p.status = 'COMPLETED' or (p.end_date is not null and p.end_date < v_today))
    )
  );
end;
$$;
grant execute on function get_coach_student_stats(uuid) to authenticated;

notify pgrst, 'reload schema';
