-- What the Home page "get started" popup needs to decide what to say: how far the club has got with Memberships and Coaching.
-- One call, five counts. A count is null when the caller may not see that module (so the popup never nags about something
-- they cannot open).
create or replace function get_setup_progress(p_facility_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_members boolean := has_permission(p_facility_id, 'MEMBERSHIPS_VIEW');
  v_coaching boolean := has_permission(p_facility_id, 'COACHING_VIEW');
begin
  return jsonb_build_object(
    'plans', case when v_members then (select count(*) from membership_plans where facility_id = p_facility_id) end,
    'members', case when v_members then (select count(*) from memberships where facility_id = p_facility_id) end,
    'programs', case when v_coaching then (select count(*) from coaching_programs where facility_id = p_facility_id) end,
    'coaches', case when v_coaching then (select count(*) from coaches where facility_id = p_facility_id and status <> 'INACTIVE') end,
    'students', case when v_coaching then (select count(*) from coaching_enrollments where facility_id = p_facility_id) end
  );
end;
$$;

revoke all on function get_setup_progress(uuid) from public;
grant execute on function get_setup_progress(uuid) to authenticated;
