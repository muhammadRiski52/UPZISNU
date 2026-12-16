-- Emit a public, non-personal Realtime signal when financial rows are
-- updated or deleted. Dashboard clients reload their authorized public views;
-- no transaction fields are exposed through this notification.
create or replace function public.notif_dashboard_financial_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  affected_posko_id bigint;
  posko_number integer;
  action_label text;
begin
  if tg_op = 'DELETE' then
    affected_posko_id := old.posko_id;
    action_label := 'dihapus';
  else
    affected_posko_id := new.posko_id;
    action_label := 'diperbarui';
  end if;

  -- Do not create a second signal for the existing mustahiq distribution
  -- trigger, which already announces false -> true transitions.
  if tg_table_name = 'mustahiq'
     and tg_op = 'UPDATE'
     and not old.status_penyaluran
     and new.status_penyaluran then
    return new;
  end if;

  select p.nomor into posko_number
  from public.poskos p
  where p.id = affected_posko_id;

  insert into public.notifikasi(posko_id, pesan)
  values (
    affected_posko_id,
    case when tg_table_name = 'muzakki'
      then 'Data zakat di Posko ' || coalesce(lpad(posko_number::text, 2, '0'), '?') || ' ' || action_label
      else 'Data penyaluran di Posko ' || coalesce(lpad(posko_number::text, 2, '0'), '?') || ' ' || action_label
    end
  );

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

revoke all on function public.notif_dashboard_financial_change() from public, anon, authenticated;

drop trigger if exists trg_dashboard_signal_muzakki_update on public.muzakki;
create trigger trg_dashboard_signal_muzakki_update
after update on public.muzakki
for each row execute function public.notif_dashboard_financial_change();

drop trigger if exists trg_dashboard_signal_muzakki_delete on public.muzakki;
create trigger trg_dashboard_signal_muzakki_delete
after delete on public.muzakki
for each row execute function public.notif_dashboard_financial_change();

drop trigger if exists trg_dashboard_signal_mustahiq_update on public.mustahiq;
create trigger trg_dashboard_signal_mustahiq_update
after update on public.mustahiq
for each row execute function public.notif_dashboard_financial_change();

drop trigger if exists trg_dashboard_signal_mustahiq_delete on public.mustahiq;
create trigger trg_dashboard_signal_mustahiq_delete
after delete on public.mustahiq
for each row execute function public.notif_dashboard_financial_change();
