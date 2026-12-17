import 'dotenv/config';
import { readFile } from 'node:fs/promises';
import { Pool } from 'pg';

if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL wajib diatur');
const pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 2, connectionTimeoutMillis: 5000 });
try {
  await pool.query('SELECT pg_advisory_lock($1)', [2026121601]);
  const sql = await readFile(new URL('./migrations/001_initial.sql', import.meta.url), 'utf8');
  await pool.query('BEGIN');
  try {
    await pool.query(sql);
    await pool.query("INSERT INTO api_migrations(name) VALUES ('001_initial.sql') ON CONFLICT DO NOTHING");
    await pool.query('COMMIT');
  } catch (error) {
    await pool.query('ROLLBACK');
    throw error;
  }
  console.log('Backend schema migration applied successfully.');
} finally {
  try { await pool.query('SELECT pg_advisory_unlock($1)', [2026121601]); } catch {}
  await pool.end();
}
