alter table public.tasks     add column if not exists is_deleted boolean not null default false;
alter table public.followups add column if not exists is_deleted boolean not null default false;

-- employees can never delete or restore anything
create or replace function public.guard_task() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.title := old.title; new.description := old.description; new.assigned_to := old.assigned_to;
    new.priority := old.priority; new.due_at := old.due_at; new.lead_id := old.lead_id;
    new.created_by := old.created_by; new.reopen_reason := old.reopen_reason;
    new.is_deleted := old.is_deleted;
    if new.status = 'reopened' then new.status := old.status; end if;
  end if;
  return new;
end $$;

create or replace function public.guard_followup() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.is_deleted := old.is_deleted;
  end if;
  return new;
end $$;
drop trigger if exists trg_guard_followup on public.followups;
create trigger trg_guard_followup before update on public.followups
  for each row execute function public.guard_followup();