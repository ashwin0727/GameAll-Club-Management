-- ═══════════════════════════════════════════════════════════════════════════
-- A coach login only gets the notifications that concern them.
--
-- Notifications went to the owner and every staff member whose role could open the related page, so a coach with a broad role was
-- shown membership payment failures, guest-booking alerts and the like. For a coach login (a non-owner with a coach profile, or whose
-- role carries COACHING_OWN_ONLY: the same rule as coaching_scope_own) only these are relevant:
--
--   * "<student> has been added to <program>" when the student joined one of THEIR batches;
--   * any notification whose kind starts with "coach_" (messages meant for coaches).
--
-- Two changes, so it holds in the bell, the app list, the unread count and the phone push:
--   1. _notify (the one writer for staff messages) no longer creates the other kinds for a coach login, so nothing is stored or pushed.
--   2. The notifications table's read rule hides them too, so ones already stored for a coach (such as the failed membership payments
--      in the bell) disappear straight away, on web and Flutter alike.
-- Safe to re-run.
-- ═══════════════════════════════════════════════════════════════════════════


-- Whether this person is a coach login at the facility (per user, so it also works for the person a message is being written for).
create or replace function _is_coach_login(p_facility uuid, p_user uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  return exists (
    select 1 from facility_users fu
    where fu.facility_id = p_facility and fu.user_id = p_user and fu.status = 'ACTIVE' and fu.role <> 'owner'
      and (
        exists (
          select 1 from role_permissions rp
          where rp.role_id = effective_role_id(p_facility, p_user) and rp.permission_key = 'COACHING_OWN_ONLY'
        )
        or exists (select 1 from coaches c where c.facility_id = p_facility and c.user_id = p_user)
      )
  );
end;
$$;


-- Whether a notification is one a coach login should see.
create or replace function _coach_notification_relevant(p_facility uuid, p_user uuid, p_kind text, p_data jsonb)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_coach uuid;
  v_enrollment uuid;
begin
  if p_kind like 'coach\_%' escape '\' then
    return true;
  end if;
  if p_kind <> 'coaching_student_added' then
    return false;
  end if;
  select c.id into v_coach from coaches c where c.facility_id = p_facility and c.user_id = p_user limit 1;
  if v_coach is null then
    return false;
  end if;
  begin
    v_enrollment := nullif(p_data ->> 'enrollmentId', '')::uuid;
  exception when others then
    return false;
  end;
  -- the student joined a batch this coach runs (a student with no batch is in every batch of the program)
  return exists (
    select 1 from coaching_enrollments e
    where e.id = v_enrollment
      and (
        exists (select 1 from coaching_program_batches b where b.id = e.batch_id and b.coach_id = v_coach and b.status = 'ACTIVE')
        or (e.batch_id is null and exists (
          select 1 from coaching_program_batches b where b.program_id = e.program_id and b.coach_id = v_coach and b.status = 'ACTIVE'
        ))
      )
  );
end;
$$;


-- 1. Stop writing the rest for a coach login (replaces _notify from 0161).
create or replace function _notify(
  p_facility uuid, p_permission text, p_kind text, p_title text, p_body text, p_data jsonb, p_dedupe text
) returns void
language plpgsql security definer set search_path = public
as $$
declare
  u uuid;
begin
  for u in
    select f.owner_id from facilities f where f.id = p_facility
    union
    select fu.user_id from facility_users fu where fu.facility_id = p_facility and fu.status = 'ACTIVE'
  loop
    if u is not null
       and _user_can(p_facility, u, p_permission)
       and _notification_enabled(u, p_kind)
       and (not _is_coach_login(p_facility, u) or _coach_notification_relevant(p_facility, u, p_kind, p_data))
    then
      insert into notifications (user_id, facility_id, kind, title, body, data, dedupe_key)
      values (u, p_facility, p_kind, p_title, p_body, coalesce(p_data, '{}'::jsonb), case when p_dedupe is null then null else p_dedupe end)
      on conflict (user_id, dedupe_key) where dedupe_key is not null do nothing;
    end if;
  end loop;
end;
$$;


-- 2. Hide the rest in every list and count (web bell, Flutter list, unread badge), including ones already stored.
drop policy if exists notifications_select_own on notifications;
create policy notifications_select_own on notifications for select
  using (
    user_id = auth.uid()
    and (
      facility_id is null
      or not _is_coach_login(facility_id, user_id)
      or _coach_notification_relevant(facility_id, user_id, kind, data)
    )
  );

notify pgrst, 'reload schema';
