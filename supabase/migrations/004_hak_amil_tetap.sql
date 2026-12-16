-- E-ZAKATNU • 004
-- Jalankan SEKALI di Supabase SQL Editor (query baru) SETELAH 001, 002, 003. Aman dijalankan ulang.
-- Isi: hak amil ditetapkan tetap 12,5% dari zakat; nominal penyaluran per mustahiq
--      ikut tampil untuk Warga.

-- 1) Hak amil tetap 12,5% (aturan lembaga) untuk semua posko, lama dan baru
update poskos set persen_hak_amil = 12.5 where persen_hak_amil <> 12.5;
alter table poskos alter column persen_hak_amil set default 12.5;
alter table poskos drop constraint if exists poskos_hak_amil_tetap;
alter table poskos add constraint poskos_hak_amil_tetap check (persen_hak_amil = 12.5);

-- 2) View mustahiq untuk Warga: tambah nominal uang dan beras yang diterima (kolom baru di akhir)
create or replace view v_mustahiq_publik as
select id, posko_id, nama, alamat, status_penyaluran, tanggal_penyaluran, foto_path,
       golongan, nominal_uang, nominal_beras
from mustahiq;

grant select on v_mustahiq_publik to anon, authenticated;
