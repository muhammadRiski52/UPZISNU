-- E-ZAKATNU • skema awal (Supabase / PostgreSQL 15+)
-- Jalankan di Supabase Dashboard > SQL Editor, atau: supabase db push

create extension if not exists pgcrypto;

create type app_role as enum ('super_admin', 'amil');
create type jenis_zakat as enum ('fitrah', 'mal', 'penghasilan');

-- ============ TABEL ============
create table poskos (
  id              bigint generated always as identity primary key,
  nomor           smallint not null unique,
  nama            text not null,
  wilayah         text not null,
  persen_hak_amil numeric(5,2) not null default 0 check (persen_hak_amil between 0 and 100), -- isi sesuai kebijakan lembaga
  created_at      timestamptz not null default now()
);

create table profiles (
  id        uuid primary key references auth.users(id) on delete cascade,
  nama      text not null,
  username  text not null unique,
  role      app_role not null,
  posko_id  bigint references poskos(id) on delete restrict,
  aktif     boolean not null default true,
  created_at timestamptz not null default now(),
  check ((role = 'amil' and posko_id is not null) or role = 'super_admin')
);

create table muzakki (
  id             uuid primary key default gen_random_uuid(),
  posko_id       bigint not null references poskos(id) on delete cascade,
  kode_transaksi text not null unique,
  nama           text not null,
  jenis          jenis_zakat not null,
  zakat_uang     numeric(14,0) not null default 0 check (zakat_uang >= 0),
  zakat_beras    numeric(8,2)  not null default 0 check (zakat_beras >= 0),
  infaq          numeric(14,0) not null default 0 check (infaq >= 0),
  sedekah        numeric(14,0) not null default 0 check (sedekah >= 0),
  dicatat_oleh   uuid references profiles(id) on delete set null,
  created_at     timestamptz not null default now(),
  check (zakat_uang + zakat_beras + infaq + sedekah > 0)
);
create index on muzakki (posko_id, created_at desc);

create table mustahiq (
  id                 uuid primary key default gen_random_uuid(),
  posko_id           bigint not null references poskos(id) on delete cascade,
  nama               text not null,
  alamat             text not null,
  status_penyaluran  boolean not null default false,
  tanggal_penyaluran date,
  foto_path          text,                       -- path di bucket bukti-penyaluran
  nominal_uang       numeric(14,0) not null default 0 check (nominal_uang >= 0),
  nominal_beras      numeric(8,2)  not null default 0 check (nominal_beras >= 0),
  disalurkan_oleh    uuid references profiles(id) on delete set null,
  created_at         timestamptz not null default now(),
  check (not status_penyaluran or (foto_path is not null and tanggal_penyaluran is not null)) -- bukti foto wajib
);
create index on mustahiq (posko_id, status_penyaluran);

-- notifikasi publik (tanpa data pribadi) untuk Warga
create table notifikasi (
  id         bigint generated always as identity primary key,
  posko_id   bigint references poskos(id) on delete cascade,
  pesan      text not null,
  created_at timestamptz not null default now()
);

-- ============ FUNGSI BANTU ============
create function current_app_role() returns app_role
language sql stable security definer set search_path = public as
$$ select role from profiles where id = auth.uid() and aktif $$;

create function current_posko() returns bigint
language sql stable security definer set search_path = public as
$$ select posko_id from profiles where id = auth.uid() and aktif $$;

-- Kode transaksi otomatis: NN/DD/HH.MI/MM/YY (WIB); suffix -2, -3 jika bentrok pada menit yang sama
create function set_kode_transaksi() returns trigger
language plpgsql security definer set search_path = public as $$
declare base text; kode text; n int := 1; nomor_p smallint; t timestamp;
begin
  select nomor into nomor_p from poskos where id = new.posko_id;
  t := now() at time zone 'Asia/Pontianak';
  base := lpad(nomor_p::text, 2, '0') || to_char(t, '/DD/HH24.MI/MM/YY');
  kode := base;
  while exists (select 1 from muzakki where kode_transaksi = kode) loop
    n := n + 1; kode := base || '-' || n;
  end loop;
  new.kode_transaksi := kode;
  return new;
end $$;
create trigger trg_kode before insert on muzakki
  for each row execute function set_kode_transaksi();

-- Notifikasi otomatis
create function notif_muzakki() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into notifikasi (posko_id, pesan)
  select new.posko_id, 'Zakat baru masuk di Posko ' || lpad(nomor::text, 2, '0') from poskos where id = new.posko_id;
  return new;
end $$;
create trigger trg_notif_muzakki after insert on muzakki
  for each row execute function notif_muzakki();

create function notif_mustahiq() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status_penyaluran and not old.status_penyaluran then
    insert into notifikasi (posko_id, pesan)
    select new.posko_id, 'Zakat telah disalurkan kepada mustahiq di Posko ' || lpad(nomor::text, 2, '0') from poskos where id = new.posko_id;
  end if;
  return new;
end $$;
create trigger trg_notif_mustahiq after update on mustahiq
  for each row execute function notif_mustahiq();

-- ============ VIEW & RPC PUBLIK (untuk Warga / anon) ============
create view v_ringkasan_posko as
select p.id as posko_id, p.nomor, p.nama,
  coalesce((select sum(zakat_uang)  from muzakki  where posko_id = p.id), 0) as uang_masuk,
  coalesce((select sum(zakat_beras) from muzakki  where posko_id = p.id), 0) as beras_masuk,
  coalesce((select sum(nominal_uang)  from mustahiq where posko_id = p.id and status_penyaluran), 0) as uang_tersalur,
  coalesce((select sum(nominal_beras) from mustahiq where posko_id = p.id and status_penyaluran), 0) as beras_tersalur,
  coalesce((select sum(infaq + sedekah) from muzakki where posko_id = p.id), 0) as kas_infaq_sedekah,
  coalesce((select sum(zakat_uang) from muzakki where posko_id = p.id), 0) * p.persen_hak_amil / 100 as pendapatan_amil,
  (select count(*) from mustahiq where posko_id = p.id) as mustahiq_total,
  (select count(*) from mustahiq where posko_id = p.id and status_penyaluran) as mustahiq_tersalur
from poskos p;

-- Catatan privasi: view ini menampilkan nama, alamat, dan foto penerima kepada publik, sesuai prototipe.
-- Hapus kolom alamat / foto_path di sini jika ingin lebih privat.
create view v_mustahiq_publik as
select id, posko_id, nama, alamat, status_penyaluran, tanggal_penyaluran, foto_path from mustahiq;

create function cari_transaksi(p_kode text)
returns table (kode_transaksi text, nama text, jenis jenis_zakat, zakat_uang numeric, zakat_beras numeric,
               infaq numeric, sedekah numeric, posko text, tanggal timestamptz)
language sql stable security definer set search_path = public as $$
  select m.kode_transaksi, m.nama, m.jenis, m.zakat_uang, m.zakat_beras, m.infaq, m.sedekah,
         'Posko ' || lpad(p.nomor::text, 2, '0') || ' • ' || p.wilayah, m.created_at
  from muzakki m join poskos p on p.id = m.posko_id
  where m.kode_transaksi = p_kode
$$;

-- ============ ROW LEVEL SECURITY ============
alter table poskos     enable row level security;
alter table profiles   enable row level security;
alter table muzakki    enable row level security;
alter table mustahiq   enable row level security;
alter table notifikasi enable row level security;

-- poskos: publik baca, super admin kelola
create policy poskos_read  on poskos for select to anon, authenticated using (true);
create policy poskos_admin on poskos for all to authenticated
  using (current_app_role() = 'super_admin') with check (current_app_role() = 'super_admin');

-- profiles: lihat milik sendiri atau semua (super admin); tulis hanya super admin
-- (pembuatan akun amil via Edge Function dengan service role)
create policy profiles_read  on profiles for select to authenticated
  using (id = auth.uid() or current_app_role() = 'super_admin');
create policy profiles_admin on profiles for all to authenticated
  using (current_app_role() = 'super_admin') with check (current_app_role() = 'super_admin');

-- muzakki: amil hanya posko sendiri (baca + input); ubah/hapus hanya super admin
create policy muzakki_read on muzakki for select to authenticated
  using (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()));
create policy muzakki_insert on muzakki for insert to authenticated
  with check (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()));
create policy muzakki_update on muzakki for update to authenticated
  using (current_app_role() = 'super_admin') with check (current_app_role() = 'super_admin');
create policy muzakki_delete on muzakki for delete to authenticated
  using (current_app_role() = 'super_admin');

-- mustahiq: amil kelola posko sendiri; hapus oleh amil hanya yang belum menerima
create policy mustahiq_read on mustahiq for select to authenticated
  using (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()));
create policy mustahiq_insert on mustahiq for insert to authenticated
  with check (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()));
create policy mustahiq_update on mustahiq for update to authenticated
  using (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()))
  with check (current_app_role() = 'super_admin' or (current_app_role() = 'amil' and posko_id = current_posko()));
create policy mustahiq_delete on mustahiq for delete to authenticated
  using (current_app_role() = 'super_admin'
         or (current_app_role() = 'amil' and posko_id = current_posko() and not status_penyaluran));

-- notifikasi: publik baca; hanya trigger yang menulis
create policy notif_read on notifikasi for select to anon, authenticated using (true);

-- hak akses objek publik
revoke all on v_ringkasan_posko, v_mustahiq_publik from public;
grant select on v_ringkasan_posko, v_mustahiq_publik to anon, authenticated;
grant execute on function cari_transaksi(text) to anon, authenticated;

-- ============ STORAGE: FOTO BUKTI PENYALURAN ============
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('bukti-penyaluran', 'bukti-penyaluran', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

-- Path unggahan: <posko_id>/<mustahiq_id>.jpg
create policy bukti_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'bukti-penyaluran' and (
    current_app_role() = 'super_admin'
    or (current_app_role() = 'amil' and (storage.foldername(name))[1] = current_posko()::text)));
create policy bukti_update on storage.objects for update to authenticated
  using (bucket_id = 'bukti-penyaluran' and (
    current_app_role() = 'super_admin'
    or (current_app_role() = 'amil' and (storage.foldername(name))[1] = current_posko()::text)));

-- ============ REALTIME (notifikasi Warga) ============
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table notifikasi;
  end if;
end $$;

-- ============ SUPER ADMIN PERTAMA (jalankan manual) ============
-- 1) Buat pengguna di Dashboard > Authentication > Users (email + sandi kuat, centang Auto Confirm).
-- 2) Ganti UUID dan nilai di bawah, lalu jalankan:
-- insert into profiles (id, nama, username, role) values ('<UUID_USER>', 'Nama Admin', 'admin', 'super_admin');
-- Data awal posko contoh:
-- insert into poskos (nomor, nama, wilayah) values (1,'Posko 01','Pontianak Kota'),(2,'Posko 02','Sungai Raya'),(3,'Posko 03','Siantan');
