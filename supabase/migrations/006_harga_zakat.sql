-- 006: Tabel harga zakat per kelas (1-6) per tahun Masehi.
-- Semua orang (termasuk Warga tanpa login) boleh MEMBACA; hanya super admin yang boleh MENGUBAH.
-- Jalankan di Supabase SQL Editor setelah 001-005. Aman dijalankan ulang.

create table if not exists harga_zakat (
  tahun      smallint    not null check (tahun between 2000 and 2200),
  kelas      smallint    not null check (kelas between 1 and 6),
  harga      numeric     not null default 0 check (harga >= 0),
  updated_at timestamptz not null default now(),
  primary key (tahun, kelas)
);

create or replace function set_harga_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists trg_harga_updated on harga_zakat;
create trigger trg_harga_updated before update on harga_zakat
  for each row execute function set_harga_updated_at();

alter table harga_zakat enable row level security;

drop policy if exists harga_read  on harga_zakat;
drop policy if exists harga_admin on harga_zakat;
create policy harga_read  on harga_zakat for select to anon, authenticated using (true);
create policy harga_admin on harga_zakat for all to authenticated
  using (current_app_role() = 'super_admin') with check (current_app_role() = 'super_admin');

grant select on harga_zakat to anon, authenticated;
grant insert, update, delete on harga_zakat to authenticated;

-- Baris awal tahun 2027: harga 0 = "Belum ditetapkan".
-- Super admin mengisi harga sesuai keputusan Kementerian Agama lewat aplikasi.
insert into harga_zakat (tahun, kelas, harga)
select 2027, k, 0 from generate_series(1, 6) as k
on conflict (tahun, kelas) do nothing;
