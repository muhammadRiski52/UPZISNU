-- Baseline PostgreSQL schema for the Node.js backend.
-- Apply only to a NEW database. Do not run against the live Supabase database.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS app_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  username text NOT NULL,
  password_hash text NOT NULL,
  nama text NOT NULL,
  role text NOT NULL CHECK (role IN ('super_admin', 'amil')),
  posko_id bigint,
  aktif boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((role = 'amil' AND posko_id IS NOT NULL) OR role = 'super_admin')
);
CREATE UNIQUE INDEX IF NOT EXISTS app_users_username_lower_uq ON app_users (lower(username));

CREATE TABLE IF NOT EXISTS poskos (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nomor smallint NOT NULL UNIQUE,
  nama text NOT NULL,
  wilayah text NOT NULL,
  persen_hak_amil numeric(5,2) NOT NULL DEFAULT 12.5 CHECK (persen_hak_amil = 12.5),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE app_users
  ADD CONSTRAINT app_users_posko_fk FOREIGN KEY (posko_id) REFERENCES poskos(id) ON DELETE RESTRICT;

CREATE TABLE IF NOT EXISTS muzakki (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  posko_id bigint NOT NULL REFERENCES poskos(id) ON DELETE CASCADE,
  kode_transaksi text NOT NULL UNIQUE,
  nama text NOT NULL,
  jenis text NOT NULL CHECK (jenis IN ('fitrah', 'mal', 'penghasilan')),
  zakat_uang numeric(14,0) NOT NULL DEFAULT 0 CHECK (zakat_uang >= 0),
  zakat_beras numeric(8,2) NOT NULL DEFAULT 0 CHECK (zakat_beras >= 0),
  infaq numeric(14,0) NOT NULL DEFAULT 0 CHECK (infaq >= 0),
  sedekah numeric(14,0) NOT NULL DEFAULT 0 CHECK (sedekah >= 0),
  dicatat_oleh uuid REFERENCES app_users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (zakat_uang + zakat_beras + infaq + sedekah > 0)
);
CREATE INDEX IF NOT EXISTS muzakki_posko_created_idx ON muzakki(posko_id, created_at DESC);

CREATE TABLE IF NOT EXISTS mustahiq (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  posko_id bigint NOT NULL REFERENCES poskos(id) ON DELETE CASCADE,
  nama text NOT NULL,
  alamat text NOT NULL,
  golongan text CHECK (golongan IS NULL OR golongan IN ('fakir','miskin','amil','muallaf','riqab','gharim','fisabilillah','ibnu_sabil')),
  status_penyaluran boolean NOT NULL DEFAULT false,
  tanggal_penyaluran date,
  foto_path text,
  nominal_uang numeric(14,0) NOT NULL DEFAULT 0 CHECK (nominal_uang >= 0),
  nominal_beras numeric(8,2) NOT NULL DEFAULT 0 CHECK (nominal_beras >= 0),
  disalurkan_oleh uuid REFERENCES app_users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (NOT status_penyaluran OR (foto_path IS NOT NULL AND tanggal_penyaluran IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS mustahiq_posko_status_idx ON mustahiq(posko_id, status_penyaluran);

CREATE TABLE IF NOT EXISTS notifikasi (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  posko_id bigint REFERENCES poskos(id) ON DELETE CASCADE,
  pesan text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS harga_zakat (
  tahun smallint NOT NULL CHECK (tahun BETWEEN 2000 AND 2200),
  kelas smallint NOT NULL CHECK (kelas BETWEEN 1 AND 6),
  harga numeric NOT NULL DEFAULT 0 CHECK (harga >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(tahun, kelas)
);
CREATE TABLE IF NOT EXISTS fcm_device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
  token text NOT NULL UNIQUE,
  platform text NOT NULL DEFAULT 'android' CHECK (platform = 'android'),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS warga_fcm_device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  token text NOT NULL UNIQUE,
  platform text NOT NULL DEFAULT 'android' CHECK (platform = 'android'),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS api_migrations (
  name text PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now()
);
