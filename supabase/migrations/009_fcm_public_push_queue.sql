-- Durable queue for general Warga push notifications.
-- No personal data is copied here; payload comes only from public notifikasi.pesan.
create table if not exists public.fcm_warga_outbox (
  id bigint generated always as identity primary key,
  notifikasi_id bigint not null unique references public.notifikasi(id) on delete cascade,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  attempts integer not null default 0,
  last_error text
);

alter table public.fcm_warga_outbox enable row level security;
revoke all on public.fcm_warga_outbox from public, anon, authenticated;

create or replace function public.queue_warga_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.fcm_warga_outbox(notifikasi_id)
  values (new.id)
  on conflict (notifikasi_id) do nothing;
  return new;
end;
$$;

revoke all on function public.queue_warga_push() from public, anon, authenticated;
drop trigger if exists trg_queue_warga_push on public.notifikasi;
create trigger trg_queue_warga_push
after insert on public.notifikasi
for each row execute function public.queue_warga_push();
