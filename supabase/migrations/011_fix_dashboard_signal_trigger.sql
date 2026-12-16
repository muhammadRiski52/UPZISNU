-- Fix trigger evaluation: OLD/NEW are generic records, so only access
-- mustahiq-specific fields after confirming this trigger is for mustahiq.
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

  -- Existing distribution trigger already announces false -> true changes.
  -- Keep this access within this table-specific branch: OLD is polymorphic.
  if tg_table_name = 'mustahiq' and tg_op = 'UPDATE' then
    if not old.status_penyaluran and new.status_penyaluran then
      return new;
    end if;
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
