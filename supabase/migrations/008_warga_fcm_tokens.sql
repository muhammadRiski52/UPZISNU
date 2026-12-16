-- Anonymous device registrations for general public (Warga) notifications.
-- This table contains no staff account IDs and must never store Firebase secrets.
create table if not exists public.warga_fcm_device_tokens (
  id uuid primary key default gen_random_uuid(),
  token text not null unique,
  platform text not null default 'android' check (platform in ('android')),
  updated_at timestamptz not null default now()
);

alter table public.warga_fcm_device_tokens enable row level security;
-- No direct table access for clients. Registration is only through the narrowly
-- scoped RPC below; the trusted sender can read tokens using backend credentials.
revoke all on public.warga_fcm_device_tokens from anon, authenticated;

create or replace function public.register_warga_fcm_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'Invalid FCM token';
  end if;
  if p_platform is distinct from 'android' then
    raise exception 'Unsupported platform';
  end if;

  insert into public.warga_fcm_device_tokens(token, platform, updated_at)
  values (p_token, p_platform, now())
  on conflict (token) do update
    set platform = excluded.platform,
        updated_at = excluded.updated_at;
end;
$$;

revoke all on function public.register_warga_fcm_token(text, text) from public;
grant execute on function public.register_warga_fcm_token(text, text) to anon, authenticated;

-- Let a device remove only its own token when the user exits Warga mode.
create or replace function public.unregister_warga_fcm_token(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 then
    raise exception 'Invalid FCM token';
  end if;
  delete from public.warga_fcm_device_tokens where token = p_token;
end;
$$;

revoke all on function public.unregister_warga_fcm_token(text) from public;
grant execute on function public.unregister_warga_fcm_token(text) to anon, authenticated;
