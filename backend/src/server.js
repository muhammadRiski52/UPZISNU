import 'dotenv/config';
import Fastify from 'fastify';
import cors from '@fastify/cors';
import helmet from '@fastify/helmet';
import jwt from '@fastify/jwt';
import multipart from '@fastify/multipart';
import { Pool } from 'pg';
import { z } from 'zod';
import { mkdir, stat, createReadStream } from 'node:fs';
import { mkdir as mkdirAsync, stat as statAsync } from 'node:fs/promises';
import { resolve, sep } from 'node:path';

export async function buildApp({
  pool: injectedPool,
  databaseUrl = process.env.DATABASE_URL,
  jwtSecret = process.env.JWT_SECRET,
  uploadDir = process.env.UPLOAD_DIR,
  corsOrigins = process.env.CORS_ORIGINS,
  maxUploadMb = process.env.MAX_UPLOAD_MB,
  logger = true,
} = {}) {
  if (!databaseUrl && !injectedPool) throw new Error('DATABASE_URL wajib diatur');
  if (!jwtSecret || Buffer.byteLength(jwtSecret) < 32) throw new Error('JWT_SECRET minimal 32 byte');
  if (!uploadDir) throw new Error('UPLOAD_DIR wajib diatur');
  const app = Fastify({ logger, bodyLimit: 3 * 1024 * 1024, trustProxy: '127.0.0.1' });
  const pool = injectedPool ?? new Pool({ connectionString: databaseUrl, max: 10, idleTimeoutMillis: 30_000, connectionTimeoutMillis: 5_000 });
  const origins = (corsOrigins ?? '').split(',').map(x => x.trim()).filter(Boolean);
  const uploadRoot = resolve(uploadDir);

  await app.register(helmet);
  await app.register(cors, { origin: origins.length ? origins : false });
  await app.register(jwt, { secret: jwtSecret, sign: { expiresIn: '8h' } });
  await app.register(multipart, { limits: { files: 1, fileSize: Math.min(Number(maxUploadMb ?? 2), 2) * 1024 * 1024 } });
  await mkdirAsync(uploadRoot, { recursive: true });
app.register(async function staticUploads(instance) {
  instance.get('/uploads/:posko/:file', async (request, reply) => {
      const { rows } = await pool.query('SELECT 1 FROM poskos WHERE id=$1', [request.params.posko]);
      if (!rows.length || !/^[0-9a-f-]{36}_[0-9]+\\.(jpg|png|webp)$/i.test(request.params.file)) return reply.code(404).send({ error: 'Foto tidak ditemukan' });
      const file = resolve(uploadRoot, request.params.posko, request.params.file);
      if (!file.startsWith(uploadRoot + sep)) return reply.code(404).send({ error: 'Foto tidak ditemukan' });
      try { await statAsync(file); } catch { return reply.code(404).send({ error: 'Foto tidak ditemukan' }); }
      const mime = request.params.file.toLowerCase().endsWith('.png') ? 'image/png' : request.params.file.toLowerCase().endsWith('.webp') ? 'image/webp' : 'image/jpeg';
      reply.type(mime).header('Cache-Control', 'public, max-age=3600'); return reply.send(createReadStream(file));
  });
});

app.decorate('authenticate', async function (request, reply) {
  try { await request.jwtVerify(); }
  catch { return reply.code(401).send({ error: 'Sesi tidak valid atau sudah berakhir' }); }
});
app.decorate('staff', async function (request, reply) {
  await app.authenticate(request, reply);
  if (reply.sent) return;
  const { rows } = await pool.query('SELECT id, nama, username, role, posko_id, aktif FROM app_users WHERE id=$1', [request.user.sub]);
  const user = rows[0];
  if (!user || !user.aktif) return reply.code(401).send({ error: 'Akun tidak aktif' });
  request.staffUser = user;
});
app.decorate('admin', async function (request, reply) {
  await app.staff(request, reply);
  if (reply.sent) return;
  if (request.staffUser.role !== 'super_admin') return reply.code(403).send({ error: 'Hanya super admin' });
});

const num = z.coerce.number().int().positive();
const uuid = z.string().uuid();
const requirePosko = (user, requested) => {
  if (user.role === 'amil' && Number(user.posko_id) !== Number(requested)) {
    const error = new Error('Amil hanya dapat mengakses posko sendiri'); error.statusCode = 403; throw error;
  }
};
const scopePosko = (user, requested) => user.role === 'super_admin' ? requested : user.posko_id;
const publicPhoto = (path) => path ? `/uploads/${path.split('/').map(encodeURIComponent).join('/')}` : null;

app.get('/health', async () => ({ status: 'ok' }));
app.post('/api/auth/login', async (request, reply) => {
  const parsed = z.object({ username: z.string().trim().min(1).max(120), password: z.string().min(1).max(200) }).safeParse(request.body);
  if (!parsed.success) return reply.code(400).send({ error: 'Nama pengguna atau sandi tidak valid' });
  const { rows } = await pool.query('SELECT * FROM app_users WHERE lower(username)=lower($1)', [parsed.data.username]);
  const user = rows[0];
  const bcrypt = await import('bcryptjs');
  if (!user || !user.aktif || !(await bcrypt.compare(parsed.data.password, user.password_hash))) {
    return reply.code(401).send({ error: 'Nama pengguna atau sandi salah' });
  }
  const token = app.jwt.sign({ sub: user.id });
  return { token, profile: { id: user.id, nama: user.nama, username: user.username, role: user.role, posko_id: user.posko_id, aktif: user.aktif } };
});
app.post('/api/auth/logout', { preHandler: app.staff }, async () => ({ ok: true }));
app.get('/api/auth/me', { preHandler: app.staff }, async request => ({ profile: request.staffUser }));

app.get('/api/poskos', async () => ({ data: (await pool.query('SELECT id, nomor, nama, wilayah, persen_hak_amil FROM poskos ORDER BY nomor')).rows }));
app.get('/api/dashboard/poskos', async () => ({ data: (await pool.query(`SELECT p.id AS posko_id,p.nomor,p.nama,
  COALESCE((SELECT sum(zakat_uang) FROM muzakki m WHERE m.posko_id=p.id),0) AS uang_masuk,
  COALESCE((SELECT sum(zakat_beras) FROM muzakki m WHERE m.posko_id=p.id),0) AS beras_masuk,
  COALESCE((SELECT sum(nominal_uang) FROM mustahiq s WHERE s.posko_id=p.id AND s.status_penyaluran),0) AS uang_tersalur,
  COALESCE((SELECT sum(nominal_beras) FROM mustahiq s WHERE s.posko_id=p.id AND s.status_penyaluran),0) AS beras_tersalur,
  COALESCE((SELECT sum(infaq+sedekah) FROM muzakki m WHERE m.posko_id=p.id),0) AS kas_infaq_sedekah,
  COALESCE((SELECT sum(zakat_uang) FROM muzakki m WHERE m.posko_id=p.id),0)*p.persen_hak_amil/100 AS pendapatan_amil,
  (SELECT count(*) FROM mustahiq s WHERE s.posko_id=p.id) AS mustahiq_total,
  (SELECT count(*) FROM mustahiq s WHERE s.posko_id=p.id AND s.status_penyaluran) AS mustahiq_tersalur,
  p.persen_hak_amil, COALESCE((SELECT sum(zakat_beras) FROM muzakki m WHERE m.posko_id=p.id),0)*p.persen_hak_amil/100 AS beras_amil FROM poskos p ORDER BY p.nomor`)).rows }));
app.get('/api/public/mustahiq', async (request, reply) => {
  const parsed = num.safeParse(request.query.posko_id);
  if (!parsed.success) return reply.code(400).send({ error: 'posko_id tidak valid' });
  const { rows } = await pool.query(`SELECT id,posko_id,nama,alamat,status_penyaluran,tanggal_penyaluran,foto_path,golongan,nominal_uang,nominal_beras FROM mustahiq WHERE posko_id=$1 ORDER BY nama`, [parsed.data]);
  return { data: rows.map(r => ({...r,foto_url:publicPhoto(r.foto_path)})) };
});
app.get('/api/public/transactions/:code', async (request, reply) => {
  const { rows } = await pool.query(`SELECT m.kode_transaksi,m.nama,m.jenis,m.zakat_uang,m.zakat_beras,m.infaq,m.sedekah,'Posko '||lpad(p.nomor::text,2,'0')||' • '||p.wilayah AS posko,m.created_at AS tanggal FROM muzakki m JOIN poskos p ON p.id=m.posko_id WHERE m.kode_transaksi=$1`, [request.params.code.trim()]);
  if (!rows.length) return reply.code(404).send({ error: 'Transaksi tidak ditemukan' });
  return { data: rows[0] };
});
app.get('/api/public/notifications', async request => {
  const limit = Math.min(Number(request.query.limit) || 20, 50);
  return { data: (await pool.query('SELECT id,posko_id,pesan,created_at FROM notifikasi ORDER BY created_at DESC LIMIT $1', [limit])).rows };
});
app.get('/api/public/prices', async () => ({ data: (await pool.query('SELECT tahun,kelas,harga,updated_at FROM harga_zakat ORDER BY tahun DESC,kelas')).rows }));
app.get('/api/public/charts', async (request, reply) => {
  const parsed = z.object({ posko_id: num.nullable().optional(), mode: z.enum(['jam','hari','bulan']).default('hari') }).safeParse({ ...request.query, posko_id: request.query.posko_id ? Number(request.query.posko_id) : null });
  if (!parsed.success) return reply.code(400).send({ error: 'Parameter grafik tidak valid' });
  const { posko_id, mode } = parsed.data;
  const { rows } = await pool.query(`WITH settings AS (
    SELECT CASE $2 WHEN 'jam' THEN 'hour' WHEN 'bulan' THEN 'month' ELSE 'day' END AS unit,
      CASE $2 WHEN 'jam' THEN interval '1 hour' WHEN 'bulan' THEN interval '1 month' ELSE interval '1 day' END AS step,
      CASE $2 WHEN 'jam' THEN 8 WHEN 'bulan' THEN 8 ELSE 7 END AS n
  ), bounds AS (SELECT date_trunc(unit, now() AT TIME ZONE 'Asia/Pontianak')-step*(n-1) AS first,step,n,unit FROM settings), ticks AS (
    SELECT g.i, b.first+b.step*g.i AS point,b.step,b.unit FROM bounds b CROSS JOIN LATERAL generate_series(0,b.n-1) g(i)
  ) SELECT i::int AS urut,CASE unit WHEN 'hour' THEN to_char(point,'HH24')||'.00' WHEN 'day' THEN to_char(point,'DD/MM') ELSE (ARRAY['Jan','Feb','Mar','Apr','Mei','Jun','Jul','Agu','Sep','Okt','Nov','Des'])[extract(month FROM point)::int] END AS label,
    COALESCE(sum(m.zakat_uang) FILTER(WHERE (m.created_at AT TIME ZONE 'Asia/Pontianak')>=point),0) AS uang,
    COALESCE(sum(m.zakat_beras) FILTER(WHERE (m.created_at AT TIME ZONE 'Asia/Pontianak')>=point),0) AS beras,
    COALESCE(sum(m.infaq+m.sedekah) FILTER(WHERE (m.created_at AT TIME ZONE 'Asia/Pontianak')>=point),0) AS infaq_sedekah,
    COALESCE(sum(m.zakat_uang),0) AS uang_kum,COALESCE(sum(m.zakat_beras),0) AS beras_kum,COALESCE(sum(m.infaq+m.sedekah),0) AS infaq_sedekah_kum
    FROM ticks t LEFT JOIN muzakki m ON ($1::bigint IS NULL OR m.posko_id=$1) AND (m.created_at AT TIME ZONE 'Asia/Pontianak')<point+step GROUP BY i,point,unit ORDER BY i`, [posko_id, mode]);
  return { data: rows };
});

app.get('/api/admin/profiles', { preHandler: app.admin }, async () => ({ data: (await pool.query("SELECT id,nama,username,role,posko_id,aktif,created_at FROM app_users WHERE role='amil' ORDER BY nama")).rows }));
app.get('/api/staff/muzakki', { preHandler: app.staff }, async request => {
  const query = z.object({ posko_id: num.optional(), limit: z.coerce.number().int().min(1).max(500).default(200), offset: z.coerce.number().int().min(0).default(0) }).parse(request.query);
  const posko = scopePosko(request.staffUser, query.posko_id);
  const { rows } = await pool.query(`SELECT id,posko_id,kode_transaksi,nama,jenis,zakat_uang,zakat_beras,infaq,sedekah,dicatat_oleh,created_at FROM muzakki WHERE ($1::bigint IS NULL OR posko_id=$1) ORDER BY created_at DESC LIMIT $2 OFFSET $3`, [posko ?? null,query.limit,query.offset]);
  return { data: rows };
});
app.post('/api/staff/muzakki', { preHandler: app.staff }, async (request, reply) => {
  const body = z.object({ posko_id:num, nama:z.string().trim().min(1).max(200), jenis:z.enum(['fitrah','mal','penghasilan']), zakat_uang:z.coerce.number().nonnegative().default(0), zakat_beras:z.coerce.number().nonnegative().default(0), infaq:z.coerce.number().nonnegative().default(0), sedekah:z.coerce.number().nonnegative().default(0) }).safeParse(request.body);
  if(!body.success)return reply.code(400).send({error:'Data muzakki tidak valid'}); requirePosko(request.staffUser,body.data.posko_id);
  if(body.data.zakat_uang+body.data.zakat_beras+body.data.infaq+body.data.sedekah<=0)return reply.code(400).send({error:'Nominal harus lebih dari nol'});
  const cx=await pool.connect();try{await cx.query('BEGIN'); const {rows:[posko]}=await cx.query('SELECT nomor FROM poskos WHERE id=$1',[body.data.posko_id]); if(!posko){await cx.query('ROLLBACK');return reply.code(404).send({error:'Posko tidak ditemukan'});}
    const t=new Date();const local=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Pontianak',day:'2-digit',month:'2-digit',year:'2-digit',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).formatToParts(t).reduce((o,p)=>(o[p.type]=p.value,o),{});
    const base=`${String(posko.nomor).padStart(2,'0')}/${local.day}/${local.hour}.${local.minute}/${local.month}/${local.year}`;const codeLock=await cx.query("SELECT pg_advisory_xact_lock(hashtext($1))",[base]);const prior=await cx.query('SELECT kode_transaksi FROM muzakki WHERE kode_transaksi=$1 OR kode_transaksi LIKE $2',[base,base+'-%']);const used=new Set(prior.rows.map(r=>r.kode_transaksi));let code=base,n=2;while(used.has(code)){code=`${base}-${n++}`;}
    const {rows}=await cx.query('INSERT INTO muzakki(posko_id,kode_transaksi,nama,jenis,zakat_uang,zakat_beras,infaq,sedekah,dicatat_oleh) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING *',[body.data.posko_id,code,body.data.nama,body.data.jenis,body.data.zakat_uang,body.data.zakat_beras,body.data.infaq,body.data.sedekah,request.staffUser.id]);await cx.query('INSERT INTO notifikasi(posko_id,pesan) VALUES($1,$2)',[body.data.posko_id,`Zakat baru masuk di Posko ${String(posko.nomor).padStart(2,'0')}`]);await cx.query('COMMIT');return reply.code(201).send({data:rows[0]});
  }catch(e){await cx.query('ROLLBACK');throw e;}finally{cx.release();}
});
app.get('/api/staff/mustahiq', { preHandler: app.staff }, async request => {
  const query=z.object({posko_id:num.optional(),limit:z.coerce.number().int().min(1).max(500).default(200),offset:z.coerce.number().int().min(0).default(0)}).parse(request.query);const posko=scopePosko(request.staffUser,query.posko_id);
  const rows=(await pool.query(`SELECT id,posko_id,nama,alamat,golongan,status_penyaluran,tanggal_penyaluran,foto_path,nominal_uang,nominal_beras,disalurkan_oleh,created_at FROM mustahiq WHERE ($1::bigint IS NULL OR posko_id=$1) ORDER BY nama LIMIT $2 OFFSET $3`,[posko??null,query.limit,query.offset])).rows;
  return {data:rows.map(r=>({...r,foto_url:publicPhoto(r.foto_path)}))};
});
app.post('/api/staff/mustahiq', { preHandler: app.staff }, async (request,reply)=>{
  const body=z.object({posko_id:num,nama:z.string().trim().min(1).max(200),alamat:z.string().trim().min(1).max(500),golongan:z.enum(['fakir','miskin','amil','muallaf','riqab','gharim','fisabilillah','ibnu_sabil']).nullable().optional()}).safeParse(request.body);if(!body.success)return reply.code(400).send({error:'Data mustahiq tidak valid'});requirePosko(request.staffUser,body.data.posko_id);
  return reply.code(201).send({data:(await pool.query('INSERT INTO mustahiq(posko_id,nama,alamat,golongan) VALUES($1,$2,$3,$4) RETURNING *',[body.data.posko_id,body.data.nama,body.data.alamat,body.data.golongan??null])).rows[0]});
});
app.patch('/api/staff/mustahiq/:id', { preHandler: app.staff }, async (request,reply)=>{
  const id=uuid.safeParse(request.params.id);const body=z.object({nama:z.string().trim().min(1).max(200).optional(),alamat:z.string().trim().min(1).max(500).optional(),golongan:z.enum(['fakir','miskin','amil','muallaf','riqab','gharim','fisabilillah','ibnu_sabil']).nullable().optional()}).safeParse(request.body);if(!id.success||!body.success)return reply.code(400).send({error:'Data mustahiq tidak valid'});
  const {rows}=await pool.query(`UPDATE mustahiq SET nama=COALESCE($2,nama),alamat=COALESCE($3,alamat),golongan=CASE WHEN $4 THEN $5 ELSE golongan END WHERE id=$1 AND ($6::text='super_admin' OR posko_id=$7) RETURNING *`,[id.data,body.data.nama??null,body.data.alamat??null,body.data.golongan!==undefined,body.data.golongan??null,request.staffUser.role,request.staffUser.posko_id]);if(!rows.length)return reply.code(404).send({error:'Mustahiq tidak ditemukan atau akses ditolak'});return {data:{...rows[0],foto_url:publicPhoto(rows[0].foto_path)}};
});
app.delete('/api/staff/mustahiq/:id', { preHandler: app.staff }, async(request,reply)=>{
  const id=uuid.safeParse(request.params.id);if(!id.success)return reply.code(400).send({error:'ID tidak valid'});
  const { rows:[s] } = await pool.query('SELECT posko_id,status_penyaluran,foto_path FROM mustahiq WHERE id=$1',[id.data]); if(!s)return reply.code(404).send({error:'Mustahiq tidak ditemukan'}); requirePosko(request.staffUser,s.posko_id);
  const cx=await pool.connect(); let removedPath;
  try { await cx.query('BEGIN'); const {rows}=await cx.query('DELETE FROM mustahiq WHERE id=$1 AND (($2=\'super_admin\') OR (posko_id=$3 AND NOT status_penyaluran)) RETURNING id,foto_path',[id.data,request.staffUser.role,s.posko_id]); if(!rows.length){await cx.query('ROLLBACK');return reply.code(404).send({error:'Mustahiq tidak ditemukan atau tidak dapat dihapus'});} removedPath=rows[0].foto_path; await cx.query('COMMIT'); }
  catch(e){await cx.query('ROLLBACK');throw e;} finally{cx.release();}
  if(removedPath){const {unlink}=await import('node:fs/promises');try{await unlink(resolve(uploadRoot,removedPath));}catch{}}
  return {ok:true};
});
app.post('/api/staff/mustahiq/:id/distribution', { preHandler: app.staff }, async(request,reply)=>{
  const id=uuid.safeParse(request.params.id);const body=z.object({nominal_uang:z.coerce.number().nonnegative().default(0),nominal_beras:z.coerce.number().nonnegative().default(0)}).safeParse(request.body);if(!id.success||!body.success)return reply.code(400).send({error:'Data penyaluran tidak valid'});
  const {rows:[s]}=await pool.query('SELECT posko_id,status_penyaluran FROM mustahiq WHERE id=$1',[id.data]);if(!s)return reply.code(404).send({error:'Mustahiq tidak ditemukan'});requirePosko(request.staffUser,s.posko_id);if(s.status_penyaluran)return reply.code(409).send({error:'Penyaluran sudah dikonfirmasi'});
  const filePart=await request.file();if(!filePart)return reply.code(400).send({error:'Foto bukti wajib diunggah'});const allowed={'image/jpeg':'.jpg','image/png':'.png','image/webp':'.webp'};const ext=allowed[filePart.mimetype];if(!ext)return reply.code(415).send({error:'Foto harus JPEG, PNG, atau WebP'});
  const data=await filePart.toBuffer();if(!data.length)return reply.code(400).send({error:'Foto kosong'});const fileName=`${id.data}_${Date.now()}${ext}`;const dir=resolve(uploadRoot,String(s.posko_id));await mkdirAsync(dir,{recursive:true});const {writeFile,unlink}=await import('node:fs/promises');const file=resolve(dir,fileName);await writeFile(file,data,{flag:'wx',mode:0o640});const rel=`${s.posko_id}/${fileName}`;
  try{const cx=await pool.connect();try{await cx.query('BEGIN');const {rows}=await cx.query(`UPDATE mustahiq SET status_penyaluran=true,tanggal_penyaluran=(now() AT TIME ZONE 'Asia/Pontianak')::date,foto_path=$1,nominal_uang=$2,nominal_beras=$3,disalurkan_oleh=$4 WHERE id=$5 AND posko_id=$6 AND NOT status_penyaluran RETURNING *`,[rel,body.data.nominal_uang,body.data.nominal_beras,request.staffUser.id,id.data,s.posko_id]);if(!rows.length){await cx.query('ROLLBACK');await unlink(file);return reply.code(409).send({error:'Penyaluran sudah berubah atau akses ditolak'});}if(!s.status_penyaluran){const {rows:[p]}=await cx.query('SELECT nomor FROM poskos WHERE id=$1',[s.posko_id]);await cx.query('INSERT INTO notifikasi(posko_id,pesan) VALUES($1,$2)',[s.posko_id,`Zakat telah disalurkan kepada mustahiq di Posko ${String(p.nomor).padStart(2,'0')}`]);}await cx.query('COMMIT');return {data:rows[0]};}catch(e){await cx.query('ROLLBACK');throw e;}finally{cx.release();}}catch(e){await unlink(file).catch(()=>{});throw e;}
});
app.patch('/api/admin/poskos/:id', { preHandler: app.admin }, async (request, reply) => {
  const id = num.safeParse(request.params.id); const body = z.object({ nama: z.string().trim().min(1).max(160).optional(), wilayah: z.string().trim().min(1).max(200).optional() }).safeParse(request.body);
  if (!id.success || !body.success || Object.keys(body.data).length === 0) return reply.code(400).send({ error: 'Data posko tidak valid' });
  const { rows } = await pool.query('UPDATE poskos SET nama=COALESCE($2,nama),wilayah=COALESCE($3,wilayah) WHERE id=$1 RETURNING *', [id.data, body.data.nama ?? null, body.data.wilayah ?? null]);
  if (!rows.length) return reply.code(404).send({ error: 'Posko tidak ditemukan' }); return { data: rows[0] };
});
app.post('/api/admin/poskos', { preHandler: app.admin }, async (request, reply) => {
  const body = z.object({ nomor: z.number().int().min(1).max(32767), nama: z.string().trim().min(1).max(160), wilayah: z.string().trim().min(1).max(200) }).safeParse(request.body);
  if (!body.success) return reply.code(400).send({ error: 'Data posko tidak valid' });
  try { return reply.code(201).send({ data: (await pool.query('INSERT INTO poskos(nomor,nama,wilayah) VALUES($1,$2,$3) RETURNING *', [body.data.nomor,body.data.nama,body.data.wilayah])).rows[0] }); }
  catch (error) { if (error.code === '23505') return reply.code(409).send({ error: 'Nomor posko sudah digunakan' }); throw error; }
});
app.put('/api/admin/prices/:year', { preHandler: app.admin }, async (request, reply) => {
  const year = z.coerce.number().int().min(2000).max(2200).safeParse(request.params.year); const body = z.object({ harga: z.array(z.number().nonnegative()).length(6) }).safeParse(request.body);
  if (!year.success || !body.success) return reply.code(400).send({ error: 'Data harga tidak valid (wajib 6 kelas)' });
  const cx = await pool.connect(); try { await cx.query('BEGIN'); for (let i=0;i<6;i++) await cx.query('INSERT INTO harga_zakat(tahun,kelas,harga) VALUES($1,$2,$3) ON CONFLICT(tahun,kelas) DO UPDATE SET harga=excluded.harga,updated_at=now()', [year.data,i+1,body.data.harga[i]]); await cx.query('COMMIT'); } catch(e) { await cx.query('ROLLBACK'); throw e; } finally { cx.release(); }
  return { ok: true };
});
app.post('/api/admin/amil', { preHandler: app.admin }, async (request, reply) => {
  const body = z.object({ nama: z.string().trim().min(1).max(120), posko_id: num, password: z.string().min(8).max(200) }).safeParse(request.body);
  if (!body.success) return reply.code(400).send({ error: 'Nama, posko, atau sandi tidak valid' });
  const bcrypt = await import('bcryptjs'); const hash = await bcrypt.hash(body.data.password, 12);
  const cx = await pool.connect(); try { await cx.query('BEGIN'); const p = await cx.query('SELECT id FROM poskos WHERE id=$1 FOR SHARE', [body.data.posko_id]); if (!p.rowCount) { await cx.query('ROLLBACK'); return reply.code(404).send({ error: 'Posko tidak ditemukan' }); }
    const username = body.data.nama.replace(/\s+/g,' '); const { rows } = await cx.query("INSERT INTO app_users(username,password_hash,nama,role,posko_id) VALUES($1,$2,$1,'amil',$3) RETURNING id,nama,username,role,posko_id,aktif", [username,hash,body.data.posko_id]); await cx.query('COMMIT'); return reply.code(201).send({ data: rows[0] });
  } catch(e) { await cx.query('ROLLBACK'); if (e.code==='23505') return reply.code(409).send({ error: 'Nama pengguna sudah digunakan' }); throw e; } finally { cx.release(); }
});
app.patch('/api/admin/amil/:id', { preHandler: app.admin }, async (request, reply) => {
  const id = uuid.safeParse(request.params.id); const body = z.object({ nama: z.string().trim().min(1).max(120), posko_id: num, password: z.string().min(8).max(200).optional(), aktif: z.boolean().optional() }).safeParse(request.body);
  if (!id.success || !body.success) return reply.code(400).send({ error: 'Data akun tidak valid' });
  const bcrypt = await import('bcryptjs'); const hash = body.data.password ? await bcrypt.hash(body.data.password,12) : null; const username=body.data.nama.replace(/\s+/g,' ');
  try { const { rows }=await pool.query("UPDATE app_users SET nama=$2,username=$2,posko_id=$3,password_hash=COALESCE($4,password_hash),aktif=COALESCE($5,aktif) WHERE id=$1 AND role='amil' RETURNING id,nama,username,role,posko_id,aktif",[id.data,username,body.data.posko_id,hash,body.data.aktif??null]); if(!rows.length)return reply.code(404).send({error:'Akun amil tidak ditemukan'});return {data:rows[0]}; }
  catch(e){if(e.code==='23505')return reply.code(409).send({error:'Nama pengguna sudah digunakan'});throw e;}
});
app.delete('/api/admin/amil/:id', { preHandler: app.admin }, async (request, reply) => {
  if (!uuid.safeParse(request.params.id).success) return reply.code(400).send({ error: 'ID tidak valid' });
  const result = await pool.query("DELETE FROM app_users WHERE id=$1 AND role='amil'", [request.params.id]); if (!result.rowCount) return reply.code(404).send({ error: 'Akun amil tidak ditemukan' }); return { ok: true };
});

  app.addHook('onClose', async () => { if (!injectedPool) await pool.end(); });
  app.setErrorHandler((error, request, reply) => {
    request.log.error(error);
    const status = error.statusCode && error.statusCode < 500 ? error.statusCode : 500;
    reply.code(status).send({ error: status === 500 ? 'Terjadi kesalahan pada server' : error.message });
  });
  await app.ready();
  return { app, pool };
}

if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const { app } = await buildApp();
  await app.listen({ port: Number(process.env.PORT ?? 3000), host: process.env.HOST ?? '127.0.0.1' });
}
