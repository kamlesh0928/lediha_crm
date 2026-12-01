-- =====================================================================
-- LEDiHA CRM - part 3
--   * attendance is marked by the ADMIN only (employees can no longer write attendance)
--   * team status for the admin map (on duty, last position, last time the app was used)
--   * "Locate now" requests
--   * history of changes (activity) for leads, tasks and attendance
--   * admin-editable work settings
--   * password-reset requests from the login screen
-- Run once in: Supabase dashboard -> SQL Editor -> New query -> paste -> Run
-- (0001 and 0002 must have been run before.)
-- =====================================================================

-- ---------- 1. attendance: admin only ----------
alter table public.attendance
  add column if not exists status text not null default 'present'
    check (status in ('present', 'absent', 'half_day', 'leave'));
alter table public.attendance add column if not exists note text;
alter table public.attendance add column if not exists marked_by uuid references public.profiles(id);

drop policy if exists att_insert on public.attendance;
drop policy if exists att_update on public.attendance;
create policy att_insert on public.attendance for insert to authenticated
  with check (public.is_admin());
create policy att_update on public.attendance for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
-- att_select (admin sees all, employee sees own rows) stays as it was.

-- ---------- 2. who is using the app (not synced to phones) ----------
create table if not exists public.presence (
  user_id      uuid primary key references public.profiles(id) on delete cascade,
  last_seen_at timestamptz not null default now()
);
alter table public.presence enable row level security;
revoke all on public.presence from anon, authenticated;

create or replace function public.touch_presence() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  insert into public.presence (user_id, last_seen_at) values (auth.uid(), now())
  on conflict (user_id) do update set last_seen_at = now();
end $$;
revoke all on function public.touch_presence() from public, anon;
grant execute on function public.touch_presence() to authenticated;

-- ---------- 3. one call gives the admin the whole picture ----------
drop function if exists public.team_status();
create or replace function public.team_status()
returns table (
  user_id uuid, full_name text, role text, phone text,
  lat double precision, lng double precision, accuracy real, recorded_at timestamptz,
  last_seen_at timestamptz, on_duty boolean, checked_in_at timestamptz
)
language sql stable security definer set search_path = public as $$
  select p.id, p.full_name, p.role, p.phone,
         lp.lat, lp.lng, lp.accuracy, lp.recorded_at,
         pr.last_seen_at,
         exists (select 1 from public.attendance a
                 where a.user_id = p.id and a.check_in_at is not null and a.check_out_at is null
                   and a.check_in_at > now() - interval '16 hours') as on_duty,
         (select max(a.check_in_at) from public.attendance a
           where a.user_id = p.id and a.check_out_at is null
             and a.check_in_at > now() - interval '16 hours') as checked_in_at
  from public.profiles p
  left join lateral (
    select l.lat, l.lng, l.accuracy, l.recorded_at
    from public.location_pings l where l.user_id = p.id
    order by l.recorded_at desc limit 1
  ) lp on true
  left join public.presence pr on pr.user_id = p.id
  where p.is_active and public.is_admin()
$$;
revoke all on function public.team_status() from public, anon;
grant execute on function public.team_status() to authenticated;

-- ---------- 4. "Locate now" ----------
create table if not exists public.location_requests (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  requested_by uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);
alter table public.location_requests enable row level security;
drop policy if exists locreq_insert on public.location_requests;
drop policy if exists locreq_select on public.location_requests;
create policy locreq_insert on public.location_requests for insert to authenticated
  with check (public.is_admin() and requested_by = auth.uid());
create policy locreq_select on public.location_requests for select to authenticated
  using (public.is_admin() or user_id = auth.uid());
alter publication supabase_realtime add table public.location_requests;

-- ---------- 5. history of changes ----------
create table if not exists public.activity (
  id         uuid primary key default gen_random_uuid(),
  ref_table  text not null check (ref_table in ('leads', 'tasks', 'attendance')),
  ref_id     uuid not null,
  actor      uuid,
  actor_name text,
  action     text not null,
  detail     text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default clock_timestamp()
);
create index if not exists activity_ref_idx on public.activity (ref_table, ref_id);
create index if not exists activity_updated_idx on public.activity (updated_at);
alter table public.activity enable row level security;
drop policy if exists activity_select on public.activity;
create policy activity_select on public.activity for select to authenticated
  using (
    public.is_admin() or (public.is_staff() and (
      (ref_table = 'leads' and exists (select 1 from public.leads l where l.id = ref_id)) or
      (ref_table = 'tasks' and exists (select 1 from public.tasks t where t.id = ref_id)) or
      (ref_table = 'attendance' and exists (select 1 from public.attendance a where a.id = ref_id))
    ))
  );
drop trigger if exists trg_touch on public.activity;
create trigger trg_touch before insert or update on public.activity
  for each row execute function public.touch_updated_at();

create or replace function public.write_activity(p_table text, p_id uuid, p_action text, p_detail text)
returns void language plpgsql security definer set search_path = public as $$
declare who text;
begin
  select full_name into who from public.profiles where id = auth.uid();
  insert into public.activity (ref_table, ref_id, actor, actor_name, action, detail)
  values (p_table, p_id, auth.uid(), coalesce(who, 'System'), p_action, p_detail);
end $$;
revoke all on function public.write_activity(text, uuid, text, text) from public, anon, authenticated;

create or replace function public.log_activity() returns trigger
language plpgsql security definer set search_path = public as $$
declare a text; b text;
begin
  if tg_table_name = 'leads' then
    if tg_op = 'INSERT' then
      perform public.write_activity('leads', new.id, 'created', 'Lead created (' || new.source || ')');
    else
      if new.status is distinct from old.status then
        perform public.write_activity('leads', new.id, 'status', 'Status: ' || old.status || ' to ' || new.status
          || coalesce(' (' || nullif(new.lost_reason, '') || ')', ''));
      end if;
      if new.assigned_to is distinct from old.assigned_to then
        select full_name into a from public.profiles where id = old.assigned_to;
        select full_name into b from public.profiles where id = new.assigned_to;
        perform public.write_activity('leads', new.id, 'owner',
          'Owner: ' || coalesce(a, 'nobody') || ' to ' || coalesce(b, 'nobody'));
      end if;
      if new.priority is distinct from old.priority then
        perform public.write_activity('leads', new.id, 'priority', 'Priority: ' || old.priority || ' to ' || new.priority);
      end if;
      if new.next_followup_at is distinct from old.next_followup_at and new.next_followup_at is not null then
        perform public.write_activity('leads', new.id, 'followup',
          'Next follow-up: ' || to_char(new.next_followup_at at time zone 'Asia/Kolkata', 'DD Mon, HH12:MI AM'));
      end if;
    end if;
  elsif tg_table_name = 'tasks' then
    if tg_op = 'INSERT' then
      perform public.write_activity('tasks', new.id, 'created', 'Task created');
    else
      if new.status is distinct from old.status then
        perform public.write_activity('tasks', new.id, 'status', 'Status: ' || old.status || ' to ' || new.status
          || coalesce(' - ' || nullif(case when new.status = 'reopened' then new.reopen_reason else new.completion_note end, ''), ''));
      end if;
      if new.assigned_to is distinct from old.assigned_to then
        select full_name into a from public.profiles where id = old.assigned_to;
        select full_name into b from public.profiles where id = new.assigned_to;
        perform public.write_activity('tasks', new.id, 'owner',
          'Assigned: ' || coalesce(a, 'nobody') || ' to ' || coalesce(b, 'nobody'));
      end if;
    end if;
  elsif tg_table_name = 'attendance' then
    if tg_op = 'INSERT' then
      perform public.write_activity('attendance', new.id, 'marked',
        'Marked ' || new.status
        || coalesce(', in ' || to_char(new.check_in_at at time zone 'Asia/Kolkata', 'HH12:MI AM'), '')
        || coalesce(', out ' || to_char(new.check_out_at at time zone 'Asia/Kolkata', 'HH12:MI AM'), ''));
    elsif new.status is distinct from old.status
       or new.check_in_at is distinct from old.check_in_at
       or new.check_out_at is distinct from old.check_out_at then
      perform public.write_activity('attendance', new.id, 'updated',
        'Now ' || new.status
        || coalesce(', in ' || to_char(new.check_in_at at time zone 'Asia/Kolkata', 'HH12:MI AM'), '')
        || coalesce(', out ' || to_char(new.check_out_at at time zone 'Asia/Kolkata', 'HH12:MI AM'), '')
        || coalesce(' - ' || nullif(new.correction_reason, ''), ''));
    end if;
  end if;
  return null;
end $$;

drop trigger if exists trg_activity on public.leads;
create trigger trg_activity after insert or update on public.leads
  for each row execute function public.log_activity();
drop trigger if exists trg_activity on public.tasks;
create trigger trg_activity after insert or update on public.tasks
  for each row execute function public.log_activity();
drop trigger if exists trg_activity on public.attendance;
create trigger trg_activity after insert or update on public.attendance
  for each row execute function public.log_activity();

-- ---------- 6. admin-editable work settings ----------
create table if not exists public.app_settings (
  id         text primary key,                 -- one row, id = 'work'
  value      jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default clock_timestamp()
);
alter table public.app_settings enable row level security;
drop policy if exists settings_select on public.app_settings;
drop policy if exists settings_insert on public.app_settings;
drop policy if exists settings_update on public.app_settings;
create policy settings_select on public.app_settings for select to authenticated
  using (public.is_staff());
create policy settings_insert on public.app_settings for insert to authenticated
  with check (public.is_admin());
create policy settings_update on public.app_settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop trigger if exists trg_touch on public.app_settings;
create trigger trg_touch before insert or update on public.app_settings
  for each row execute function public.touch_updated_at();
insert into public.app_settings (id, value)
values ('work', '{"shift_start_hour":10,"shift_start_minute":0,"late_grace_minutes":15,"location_interval_minutes":5}')
on conflict (id) do nothing;

-- ---------- 7. forgot password: ask the admins to reset it ----------
create or replace function public.request_password_reset(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid; nm text;
begin
  select id, full_name into uid, nm from public.profiles
   where lower(email) = lower(trim(p_email)) and is_active limit 1;
  if uid is null then return; end if;               -- same answer whether or not the account exists
  if exists (select 1 from public.notifications n
              where n.kind = 'password_reset' and n.ref_id = uid
                and n.created_at > now() - interval '1 hour') then
    return;                                          -- at most one request per hour
  end if;
  insert into public.notifications (user_id, title, body, kind, ref_table, ref_id)
  select p.id, 'Password reset requested',
         coalesce(nm, 'An employee') || ' asked for a new password. Open Employees > Reset password.',
         'password_reset', 'profiles', uid
  from public.profiles p where p.role = 'admin' and p.is_active;
end $$;
revoke all on function public.request_password_reset(text) from public;
grant execute on function public.request_password_reset(text) to anon, authenticated;

-- ---------- 8. keep the location table small ----------
create or replace function public.prune_old_location_pings(p_days int default 90)
returns bigint language plpgsql security definer set search_path = public as $$
declare n bigint;
begin
  delete from public.location_pings where recorded_at < now() - make_interval(days => p_days);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.prune_old_location_pings(int) from public, anon, authenticated;
-- Optional nightly run (enable the pg_cron extension first):
--   select cron.schedule('prune-location-pings', '0 3 * * *', $$select public.prune_old_location_pings(90)$$);
