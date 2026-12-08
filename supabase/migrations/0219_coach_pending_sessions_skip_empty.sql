-- A session with no enrolled student is not a session to mark: nobody was there to teach, so the coach is not prompted
-- for it (and the "Completed / Skipped" prompt no longer appears for programs that have no students yet).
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
  select q.id, q.program_id, q.program_name, q.batch_id, q.batch_name, q.start_at, q.end_at, q.enrolled_count, q.status
  from (
    select cs.id, cs.program_id, cp.name as program_name, cs.batch_id, pb.name as batch_name, cs.start_at, cs.end_at,
           (select count(*) from coaching_session_students css where css.session_id = cs.id and css.status = 'ENROLLED')::bigint as enrolled_count,
           cs.status
    from coaching_sessions cs
    left join coaching_programs cp on cp.id = cs.program_id
    left join coaching_program_batches pb on pb.id = cs.batch_id
    where cs.facility_id = p_facility_id and cs.coach_id = v_me
      and cs.status in ('SCHEDULED', 'CONFIRMED', 'IN_PROGRESS')
      and cs.start_at <= now()
      and cs.start_at >= now() - interval '14 days'
  ) q
  where q.enrolled_count > 0
  order by q.start_at;
end;
$$;
grant execute on function list_coach_pending_sessions(uuid) to authenticated;
