-- Free-text "Service Status" typed by staff (the fixed lead stage in `status` stays for reports/filters).
alter table public.leads add column if not exists service_status text;

-- Log changes of the typed status in the lead History.
create or replace function public.log_service_status() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.service_status is distinct from old.service_status then
    perform public.write_activity('leads', new.id, 'status',
      'Service status: ' || coalesce(nullif(old.service_status, ''), 'none') || ' to ' || coalesce(nullif(new.service_status, ''), 'none'));
  end if;
  return new;
end $$;

drop trigger if exists trg_service_status on public.leads;
create trigger trg_service_status after update on public.leads
  for each row execute function public.log_service_status();
