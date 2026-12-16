-- Keep deletion signals in public.notifikasi for dashboard Realtime refresh,
-- but do not enqueue them for Firebase push notifications to Warga.
-- Announcement inserts (including new zakat and distribution notices) remain queued.
create or replace function public.queue_warga_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.pesan ilike '% dihapus' then
    return new;
  end if;

  insert into public.fcm_warga_outbox(notifikasi_id)
  values (new.id)
  on conflict (notifikasi_id) do nothing;

  return new;
end;
$$;

revoke all on function public.queue_warga_push() from public, anon, authenticated;
