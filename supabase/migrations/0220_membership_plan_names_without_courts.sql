-- Plans created for a short while had the court names appended to their name ("Test - Court 2, Court 3").
-- Only the plan name should show. Strip a trailing " - <court>[, <court>...]" when every part is a court of that club.
-- membership_plans has unique (facility_id, name): a plan whose plain name is already taken (by another plan, or by another plan being
-- renamed in this same run) keeps its old name; the app hides the court part on screen for those.
with candidates as (
  select p.id, p.facility_id,
         btrim(left(p.name, length(p.name) - length(s.suffix))) as new_name
  from public.membership_plans p
  cross join lateral (select substring(p.name from ' - [^-]*$') as suffix) s
  where s.suffix is not null
    and length(p.name) > length(s.suffix)
    and not exists (
      select 1
      from unnest(string_to_array(substr(s.suffix, 4), ', ')) as part(n)
      where not exists (
        select 1 from public.courts c
        where c.facility_id = p.facility_id and lower(btrim(c.name)) = lower(btrim(part.n))
      )
    )
), ranked as (
  select c.*, row_number() over (partition by c.facility_id, lower(c.new_name) order by c.id) as rn
  from candidates c
  where c.new_name <> ''
    and not exists (
      select 1 from public.membership_plans o
      where o.facility_id = c.facility_id and lower(o.name) = lower(c.new_name)
    )
)
update public.membership_plans p
set name = r.new_name
from ranked r
where r.id = p.id and r.rn = 1;
