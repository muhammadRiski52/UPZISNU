-- E-ZAKATNU • perbaikan 002
-- Jalankan SEKALI di Supabase Dashboard > SQL Editor (aman dijalankan ulang).
-- Memperbaiki: (1) konfirmasi penyaluran, (2) hapus akun amil utuh,
--              (3) hapus posko utuh, (4) grafik dashboard dari data ZIS nyata.

-- =====================================================================
-- 1) STORAGE: konfirmasi penyaluran gagal karena upload memakai upsert,
--    sedangkan upsert butuh policy SELECT (+ INSERT + UPDATE). Sebelumnya
--    hanya ada INSERT dan UPDATE, sehingga RLS menolak unggahan foto.
-- =====================================================================
drop policy if exists bukti_select on storage.objects;
create policy bukti_select on storage.objects for select to authenticated
  using (bucket_id = 'bukti-penyaluran' and (
    current_app_role() = 'super_admin'
    or (current_app_role() = 'amil' and (storage.foldername(name))[1] = current_posko()::text)));

-- Dibutuhkan agar foto ikut terhapus saat mustahiq / posko dihapus.
drop policy if exists bukti_delete on storage.objects;
create policy bukti_delete on storage.objects for delete to authenticated
  using (bucket_id = 'bukti-penyaluran' and current_app_role() = 'super_admin');

-- =====================================================================
-- 2) HAPUS AKUN AMIL UTUH (auth.users + profiles).
--    Tombol "Hapus" sebelumnya hanya menampilkan toast. Anon key tidak
--    boleh menghapus pengguna Auth, jadi dibuat fungsi SECURITY DEFINER
--    yang hanya bisa dijalankan super admin. profiles ikut terhapus
--    lewat ON DELETE CASCADE.
-- =====================================================================
create or replace function admin_hapus_akun(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh menghapus akun';
  end if;
  if p_id = auth.uid() then
    raise exception 'Tidak dapat menghapus akun sendiri';
  end if;
  if not exists (select 1 from profiles where id = p_id and role = 'amil') then
    raise exception 'Akun amil tidak ditemukan';
  end if;
  delete from auth.users where id = p_id;
end $$;

-- =====================================================================
-- 3) HAPUS POSKO UTUH.
--    profiles.posko_id memakai ON DELETE RESTRICT, jadi posko yang masih
--    punya akun amil tidak pernah bisa dihapus. Fungsi ini menghapus akun
--    amil posko tersebut, lalu posko (muzakki, mustahiq, notifikasi ikut
--    terhapus lewat CASCADE). Foto bukti dihapus oleh aplikasi lewat
--    Storage API sebelum fungsi ini dipanggil.
-- =====================================================================
create or replace function admin_hapus_posko(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if current_app_role() is distinct from 'super_admin' then
    raise exception 'Hanya super admin yang boleh menghapus posko';
  end if;
  if not exists (select 1 from poskos where id = p_id) then
    raise exception 'Posko tidak ditemukan';
  end if;
  delete from auth.users
   where id in (select id from profiles where posko_id = p_id and role = 'amil');
  update profiles set posko_id = null where posko_id = p_id;  -- jaga-jaga (super admin)
  delete from poskos where id = p_id;
end $$;

-- =====================================================================
-- 4) GRAFIK DASHBOARD DARI DATA ZIS NYATA.
--    Sebelumnya grafik memakai deret angka tetap ("tren simulasi").
--    Fungsi ini mengembalikan total KUMULATIF per periode langsung dari
--    tabel muzakki, untuk semua posko (p_posko = null) atau satu posko.
--    Hanya agregat, tanpa data pribadi, sehingga aman untuk Warga (anon).
--    Nilai titik terakhir = total keseluruhan, sama dengan kartu ringkasan.
--    p_mode: 'jam' (8 jam terakhir), 'hari' (7 hari), 'bulan' (8 bulan).
-- =====================================================================
create or replace function grafik_zis(p_posko bigint default null, p_mode text default 'hari')
returns table (urut int, label text, uang numeric, beras numeric, infaq_sedekah numeric)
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

-- =====================================================================
-- HAK AKSES
-- =====================================================================
revoke all on function admin_hapus_akun(uuid)  from public, anon;
revoke all on function admin_hapus_posko(bigint) from public, anon;
grant execute on function admin_hapus_akun(uuid)    to authenticated;
grant execute on function admin_hapus_posko(bigint) to authenticated;

revoke all on function grafik_zis(bigint, text) from public;
grant execute on function grafik_zis(bigint, text) to anon, authenticated;
