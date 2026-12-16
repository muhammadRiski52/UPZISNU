-- E-ZAKATNU • fitur baru 003
-- Jalankan SEKALI di Supabase Dashboard > SQL Editor SETELAH 001 dan 002 (aman dijalankan ulang).
-- Isi: golongan mustahiq (8 asnaf), hak amil, grafik per periode + kumulatif,
--      pembuatan dan edit akun amil dari dalam aplikasi.

-- =====================================================================
-- 1) GOLONGAN PENERIMA ZAKAT (8 asnaf) pada tabel mustahiq
-- =====================================================================
alter table mustahiq add column if not exists golongan text;
alter table mustahiq drop constraint if exists mustahiq_golongan_check;
alter table mustahiq add constraint mustahiq_golongan_check
  check (golongan is null or golongan in
    ('fakir','miskin','amil','muallaf','riqab','gharim','fisabilillah','ibnu_sabil'));

-- =====================================================================
-- 2) HAK AMIL. Sebelumnya persen_hak_amil bernilai 0 sehingga
--    "pendapatan amil" selalu Rp 0. Default menjadi 12,5% (1/8 dari
--    delapan asnaf). Super admin dapat mengubahnya per posko di aplikasi.
-- =====================================================================
alter table poskos alter column persen_hak_amil set default 12.5;
update poskos set persen_hak_amil = 12.5 where persen_hak_amil = 0;

-- View ringkasan: kolom baru ditambahkan di akhir
create or replace view v_ringkasan_posko as
select p.id as posko_id, p.nomor, p.nama,
  coalesce((select sum(zakat_uang)  from muzakki m where m.posko_id = p.id), 0) as uang_masuk,
  coalesce((select sum(zakat_beras) from muzakki m where m.posko_id = p.id), 0) as beras_masuk,
  coalesce((select sum(nominal_uang)  from mustahiq s where s.posko_id = p.id and s.status_penyaluran), 0) as uang_tersalur,
  coalesce((select sum(nominal_beras) from mustahiq s where s.posko_id = p.id and s.status_penyaluran), 0) as beras_tersalur,
  coalesce((select sum(infaq + sedekah) from muzakki m where m.posko_id = p.id), 0) as kas_infaq_sedekah,
  coalesce((select sum(zakat_uang) from muzakki m where m.posko_id = p.id), 0) * p.persen_hak_amil / 100 as pendapatan_amil,
  (select count(*) from mustahiq s where s.posko_id = p.id) as mustahiq_total,
  (select count(*) from mustahiq s where s.posko_id = p.id and s.status_penyaluran) as mustahiq_tersalur,
  p.persen_hak_amil,
  coalesce((select sum(zakat_beras) from muzakki m where m.posko_id = p.id), 0) * p.persen_hak_amil / 100 as beras_amil
from poskos p;

-- View publik mustahiq (untuk Warga): tambah golongan di akhir
create or replace view v_mustahiq_publik as
select id, posko_id, nama, alamat, status_penyaluran, tanggal_penyaluran, foto_path, golongan
from mustahiq;

grant select on v_ringkasan_posko, v_mustahiq_publik to anon, authenticated;

-- =====================================================================
-- 3) GRAFIK: nilai PER PERIODE (bisa naik dan turun) + KUMULATIF.
--    Sebelumnya hanya kumulatif, sehingga grafik tidak pernah turun.
-- =====================================================================
drop function if exists grafik_zis(bigint, text);
create function grafik_zis(p_posko bigint default null, p_mode text default 'hari')
returns table (urut int, label text,
               uang numeric, beras numeric, infaq_sedekah numeric,
               uang_kum numeric, beras_kum numeric, infaq_sedekah_kum numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  tz     constant text := 'Asia/Pontianak';
  unit_  text;
  step_  interval;
  n_     int;
  now_l  timestamp := now() at time zone 'Asia/Pontianak';
  first_ timestamp;
begin
  if p_mode = 'jam' then unit_ := 'hour';  step_ := interval '1 hour';  n_ := 8;
  elsif p_mode = 'bulan' then unit_ := 'month'; step_ := interval '1 month'; n_ := 8;
  else unit_ := 'day'; step_ := interval '1 day'; n_ := 7;
  end if;
  first_ := date_trunc(unit_, now_l) - step_ * (n_ - 1);

  return query
  select g.i::int,
         case unit_
           when 'hour' then to_char(g.b, 'HH24') || '.00'
           when 'day'  then to_char(g.b, 'DD/MM')
           else (array['Jan','Feb','Mar','Apr','Mei','Jun','Jul','Agu','Sep','Okt','Nov','Des'])[extract(month from g.b)::int]
         end,
         coalesce(sum(m.zakat_uang)       filter (where (m.created_at at time zone tz) >= g.b), 0)::numeric,
         coalesce(sum(m.zakat_beras)      filter (where (m.created_at at time zone tz) >= g.b), 0)::numeric,
         coalesce(sum(m.infaq + m.sedekah) filter (where (m.created_at at time zone tz) >= g.b), 0)::numeric,
         coalesce(sum(m.zakat_uang), 0)::numeric,
         coalesce(sum(m.zakat_beras), 0)::numeric,
         coalesce(sum(m.infaq + m.sedekah), 0)::numeric
  from (select i, first_ + step_ * i as b from generate_series(0, n_ - 1) as i) g
  left join muzakki m
    on (p_posko is null or m.posko_id = p_posko)
   and (m.created_at at time zone tz) < g.b + step_
  group by g.i, g.b
  order by g.i;
end $$;

revoke all on function grafik_zis(bigint, text) from public;
grant execute on function grafik_zis(bigint, text) to anon, authenticated;

-- =====================================================================
-- 4) BUAT & EDIT AKUN AMIL DARI APLIKASI (tanpa dashboard Supabase)
--    Hanya super admin. Username dibuat otomatis: amil_posko01,
--    amil_posko01_2, dst. Login aplikasi memakai username@ezakatnu.id.
-- =====================================================================
create or replace function admin_buat_akun(p_nama text, p_posko bigint, p_sandi text)
returns text
language plpgsql security definer set search_path = public, extensions, auth as $$
declare
  v_nomor smallint;
  v_base  text;
  v_user  text;
  n       int := 1;
  v_id    uuid := gen_random_uuid();
  v_inst  uuid;
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh membuat akun';
  end if;
  if coalesce(trim(p_nama), '') = '' then raise exception 'Nama amil wajib diisi'; end if;
  if length(coalesce(p_sandi, '')) < 6 then raise exception 'Sandi minimal 6 karakter'; end if;
  select nomor into v_nomor from poskos where id = p_posko;
  if v_nomor is null then raise exception 'Posko tidak ditemukan'; end if;

  v_base := 'amil_posko' || lpad(v_nomor::text, 2, '0');
  v_user := v_base;
  while exists (select 1 from profiles where username = v_user)
     or exists (select 1 from auth.users where email = v_user || '@ezakatnu.id') loop
    n := n + 1;
    v_user := v_base || '_' || n;
  end loop;

  v_inst := coalesce((select id from auth.instances limit 1),
                     '00000000-0000-0000-0000-000000000000'::uuid);

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, email_change, email_change_token_new, recovery_token)
  values (v_inst, v_id, 'authenticated', 'authenticated', v_user || '@ezakatnu.id',
      crypt(p_sandi, gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '');

  insert into auth.identities (id, user_id, provider_id, identity_data, provider,
      last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, v_id::text,
      jsonb_build_object('sub', v_id::text, 'email', v_user || '@ezakatnu.id', 'email_verified', true),
      'email', now(), now(), now());

  insert into profiles (id, nama, username, role, posko_id, aktif)
  values (v_id, trim(p_nama), v_user, 'amil', p_posko, true);

  return v_user;
end $$;

create or replace function admin_edit_akun(p_id uuid, p_nama text, p_posko bigint, p_sandi text default null)
returns void
language plpgsql security definer set search_path = public, extensions, auth as $$
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh mengedit akun';
  end if;
  if not exists (select 1 from profiles where id = p_id and role = 'amil') then
    raise exception 'Akun amil tidak ditemukan';
  end if;
  if coalesce(trim(p_nama), '') = '' then raise exception 'Nama amil wajib diisi'; end if;
  if not exists (select 1 from poskos where id = p_posko) then
    raise exception 'Posko tidak ditemukan';
  end if;
  update profiles set nama = trim(p_nama), posko_id = p_posko where id = p_id;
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
