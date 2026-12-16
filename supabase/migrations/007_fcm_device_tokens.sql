-- FCM device registration for authenticated staff accounts only.
-- This stores device tokens; it does not send notifications or expose server secrets.
create table if not exists public.fcm_device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique,
  platform text not null default 'android' check (platform in ('android')),
  updated_at timestamptz not null default now()
);

create index if not exists fcm_device_tokens_user_id_idx
  on public.fcm_device_tokens(user_id);

alter table public.fcm_device_tokens enable row level security;

create policy fcm_tokens_select_own on public.fcm_device_tokens
  for select to authenticated using (user_id = (select auth.uid()));
create policy fcm_tokens_insert_own on public.fcm_device_tokens
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy fcm_tokens_update_own on public.fcm_device_tokens
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy fcm_tokens_delete_own on public.fcm_device_tokens
  for delete to authenticated using (user_id = (select auth.uid()));

grant select, insert, update, delete on public.fcm_device_tokens to authenticated;
