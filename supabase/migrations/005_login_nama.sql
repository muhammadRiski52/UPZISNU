-- 005: Amil login memakai NAMA yang didaftarkan super admin (bukan amil_posko01).
-- Jalankan di Supabase SQL Editor setelah 001-004. Aman dijalankan ulang.
--
-- Cara kerja:
--  * profiles.username = nama amil (unik tanpa membedakan huruf besar/kecil).
--  * Email internal Supabase Auth tidak lagi dipakai pengguna. Akun baru memakai <uuid>@ezakatnu.id.
--  * Aplikasi memanggil email_login(nama) untuk menemukan email internalnya, lalu login dengan sandi.

-- 1) Akun amil lama: username diganti menjadi nama, selama namanya unik.
--    Akun yang namanya kembar dibiarkan (tetap amil_poskoNN) agar tidak bentrok; ubah namanya lewat menu Edit.
update profiles p
   set username = regexp_replace(trim(p.nama), '\s+', ' ', 'g')
 where p.role = 'amil'
   and (select count(*) from profiles q
         where q.role = 'amil'
           and lower(regexp_replace(trim(q.nama), '\s+', ' ', 'g'))
             = lower(regexp_replace(trim(p.nama), '\s+', ' ', 'g'))) = 1
   and not exists (select 1 from profiles q
                    where q.id <> p.id
                      and lower(q.username) = lower(regexp_replace(trim(p.nama), '\s+', ' ', 'g')));

-- 2) Username unik tanpa membedakan huruf besar/kecil.
create unique index if not exists profiles_username_lower_uq on profiles (lower(username));

-- 3) Cari email internal dari nama (boleh dipanggil sebelum login).
create or replace function email_login(p_username text) returns text
language sql stable security definer set search_path = public, auth as $$
  select u.email
    from profiles p join auth.users u on u.id = p.id
   where lower(p.username) = lower(regexp_replace(trim(coalesce(p_username, '')), '\s+', ' ', 'g'))
   limit 1
$$;
revoke all on function email_login(text) from public;
grant execute on function email_login(text) to anon, authenticated;

-- 4) Buat akun amil: username = nama.
create or replace function admin_buat_akun(p_nama text, p_posko bigint, p_sandi text)
returns text
language plpgsql security definer set search_path = public, extensions, auth as $$
declare
  v_nomor smallint;
  v_user  text := regexp_replace(trim(coalesce(p_nama, '')), '\s+', ' ', 'g');
  v_id    uuid := gen_random_uuid();
  v_mail  text;
  v_inst  uuid;
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh membuat akun';
  end if;
  if v_user = '' then raise exception 'Nama amil wajib diisi'; end if;
  if length(coalesce(p_sandi, '')) < 6 then raise exception 'Sandi minimal 6 karakter'; end if;
  select nomor into v_nomor from poskos where id = p_posko;
  if v_nomor is null then raise exception 'Posko tidak ditemukan'; end if;
  if exists (select 1 from profiles where lower(username) = lower(v_user)) then
    raise exception 'Nama "%" sudah dipakai akun lain. Tambahkan pembeda, misalnya nama belakang.', v_user;
  end if;

  v_mail := v_id::text || '@ezakatnu.id';
  v_inst := coalesce((select id from auth.instances limit 1),
                     '00000000-0000-0000-0000-000000000000'::uuid);

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, email_change, email_change_token_new, recovery_token)
  values (v_inst, v_id, 'authenticated', 'authenticated', v_mail,
      crypt(p_sandi, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '');

  insert into auth.identities (id, user_id, provider_id, identity_data, provider,
      last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, v_id::text,
      jsonb_build_object('sub', v_id::text, 'email', v_mail, 'email_verified', true),
      'email', now(), now(), now());

  insert into profiles (id, nama, username, role, posko_id, aktif)
  values (v_id, v_user, v_user, 'amil', p_posko, true);

  return v_user;
end $$;

-- 5) Edit akun amil: nama baru = username login baru.
create or replace function admin_edit_akun(p_id uuid, p_nama text, p_posko bigint, p_sandi text default null)
returns void
language plpgsql security definer set search_path = public, extensions, auth as $$
declare
  v_user text := regexp_replace(trim(coalesce(p_nama, '')), '\s+', ' ', 'g');
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh mengedit akun';
  end if;
  if not exists (select 1 from profiles where id = p_id and role = 'amil') then
    raise exception 'Akun amil tidak ditemukan';
  end if;
  if v_user = '' then raise exception 'Nama amil wajib diisi'; end if;
  if not exists (select 1 from poskos where id = p_posko) then
    raise exception 'Posko tidak ditemukan';
  end if;
  if exists (select 1 from profiles where id <> p_id and lower(username) = lower(v_user)) then
    raise exception 'Nama "%" sudah dipakai akun lain. Tambahkan pembeda, misalnya nama belakang.', v_user;
  end if;
  update profiles set nama = v_user, username = v_user, posko_id = p_posko where id = p_id;
  if p_sandi is not null and p_sandi <> '' then
    if length(p_sandi) < 6 then raise exception 'Sandi minimal 6 karakter'; end if;
    update auth.users
       set encrypted_password = crypt(p_sandi, gen_salt('bf')), updated_at = now()
     where id = p_id;
  end if;
end $$;

revoke all on function admin_buat_akun(text, bigint, text) from public, anon;
revoke all on function admin_edit_akun(uuid, text, bigint, text) from public, anon;
grant execute on function admin_buat_akun(text, bigint, text) to authenticated;
grant execute on function admin_edit_akun(uuid, text, bigint, text) to authenticated;
