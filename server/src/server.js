const crypto = require('node:crypto');
const express = require('express');
const mysql = require('mysql2/promise');

const required = ['JWT_SECRET', 'DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD'];
for (const name of required) {
  if (!process.env[name]) throw new Error(`Missing required environment variable: ${name}`);
}
if (Buffer.byteLength(process.env.JWT_SECRET) < 32
  || process.env.JWT_SECRET.includes('replace-this')) {
  throw new Error('JWT_SECRET must be a non-placeholder value of at least 32 bytes.');
}

const pool = mysql.createPool({
  host: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 3306),
  database: process.env.DB_NAME,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  waitForConnections: true,
  connectionLimit: 10,
  dateStrings: true,
  charset: 'utf8mb4',
});

const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '1mb' }));
app.use((req, res, next) => {
  const allowed = (process.env.APP_ORIGIN || '').split(',').map((s) => s.trim()).filter(Boolean);
  const origin = req.get('origin');
  if (origin && allowed.includes(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Vary', 'Origin');
    res.set('Access-Control-Allow-Headers', 'Authorization, Content-Type');
    res.set('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
  }
  if (req.method === 'OPTIONS') return res.sendStatus(origin && !allowed.includes(origin) ? 403 : 204);
  next();
});
app.use((req, _res, next) => {
  const path = req.url.split('?')[0];
  if (path !== '/api' && !path.startsWith('/api/')) req.url = `/api${req.url}`;
  next();
});

const refFields = {
  sifat_naskah: ['kode', 'nama'],
  pengelola: ['nama'],
  klasifikasi: ['kode', 'nama'],
};

const signToken = (user) => {
  const b64 = (value) => Buffer.from(value).toString('base64url');
  const header = b64(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payload = b64(JSON.stringify({
    sub: String(user.id),
    email: user.email,
    nama: user.nama,
    exp: Math.floor(Date.now() / 1000) + 60 * 60 * 8,
  }));
  const unsigned = `${header}.${payload}`;
  const signature = crypto.createHmac('sha256', process.env.JWT_SECRET).update(unsigned).digest('base64url');
  return `${unsigned}.${signature}`;
};

function tokenUser(req) {
  const token = (req.get('authorization') || '').replace(/^Bearer\s+/i, '');
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const unsigned = `${parts[0]}.${parts[1]}`;
  const expected = crypto.createHmac('sha256', process.env.JWT_SECRET).update(unsigned).digest();
  let actual;
  try {
    actual = Buffer.from(parts[2], 'base64url');
  } catch {
    return null;
  }
  if (actual.length !== expected.length || !crypto.timingSafeEqual(actual, expected)) {
    return null;
  }
  try {
    const user = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
    return user.sub && user.exp > Math.floor(Date.now() / 1000) ? user : null;
  } catch {
    return null;
  }
}

function requireAdmin(req, res, next) {
  req.user = tokenUser(req);
  if (!req.user) return res.status(401).json({ error: 'Silakan masuk sebagai admin.' });
  next();
}

function validDate(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value;
}

function requireFields(body, fields) {
  for (const field of fields) {
    if (body[field] === undefined || body[field] === null || body[field] === '') {
      const error = new Error(`Kolom ${field} wajib diisi.`);
      error.status = 400;
      throw error;
    }
  }
}

const suratSelect = `
  SELECT s.id, s.tahun, s.nomor_urut, s.sub_nomor, s.sifat_id,
         s.kode_klasifikasi, s.tanggal_surat, s.perihal, s.ditujukan,
         s.pengelola_id, s.tanggal_diteruskan, s.created_at,
         sn.kode AS sifat_kode, p.nama AS pengelola_nama,
         COALESCE(pg.nama, '') AS pengisi_nama
    FROM surat_keluar s
    JOIN sifat_naskah sn ON sn.id = s.sifat_id
    JOIN pengelola p ON p.id = s.pengelola_id
    LEFT JOIN pegawai pg ON pg.id = s.pengisi_id`;

app.get('/api/health', async (_req, res, next) => {
  try {
    await pool.query('SELECT 1');
    res.json({ ok: true, database: 'connected' });
  } catch (error) {
    next(error);
  }
});

app.post('/api/auth/login', async (req, res, next) => {
  try {
    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const email = String(body.email || '').trim().toLowerCase();
    const password = String(body.password || '');
    const [rows] = await pool.execute(
      'SELECT id, email, nama, password_hash FROM admin_accounts WHERE email = ? LIMIT 1',
      [email],
    );
    const admin = rows[0];
    let valid = false;
    if (admin) {
      const [salt, stored] = admin.password_hash.split(':');
      const actual = crypto.scryptSync(password, salt, 64);
      const expected = Buffer.from(stored, 'hex');
      valid = expected.length === actual.length && crypto.timingSafeEqual(actual, expected);
    }
    if (!valid) return res.status(401).json({ error: 'Email atau kata sandi salah.' });
    const user = { id: admin.id, email: admin.email, nama: admin.nama };
    res.json({ token: signToken(user), user });
  } catch (error) {
    next(error);
  }
});

app.get('/api/auth/me', requireAdmin, (req, res) => {
  res.json({ id: Number(req.user.sub), email: req.user.email, nama: req.user.nama });
});

app.get('/api/surat/terakhir', async (req, res, next) => {
  try {
    const limit = Math.max(1, Math.min(Number(req.query.jumlah) || 15, 30));
    const [rows] = await pool.query(`${suratSelect} ORDER BY s.created_at DESC, s.id DESC LIMIT ?`, [limit]);
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat/cari-publik', async (req, res, next) => {
  try {
    const clauses = [];
    const params = [];
    if (req.query.dari) {
      if (!validDate(req.query.dari)) return res.status(400).json({ error: 'Tanggal awal tidak valid.' });
      clauses.push('s.tanggal_surat >= ?');
      params.push(req.query.dari);
    }
    if (req.query.sampai) {
      if (!validDate(req.query.sampai)) return res.status(400).json({ error: 'Tanggal akhir tidak valid.' });
      clauses.push('s.tanggal_surat <= ?');
      params.push(req.query.sampai);
    }
    if (req.query.pengelola_id) {
      clauses.push('s.pengelola_id = ?');
      params.push(Number(req.query.pengelola_id));
    }
    const search = String(req.query.cari || '').trim();
    if (search) {
      const like = `%${search}%`;
      clauses.push('(s.perihal LIKE ? OR s.ditujukan LIKE ? OR s.kode_klasifikasi LIKE ? OR pg.nama LIKE ?)');
      params.push(like, like, like, like);
    }
    const where = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
    const [rows] = await pool.query(
      `${suratSelect} ${where} ORDER BY s.created_at DESC, s.id DESC LIMIT 500`,
      params,
    );
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat/nomor-berikutnya', async (req, res, next) => {
  try {
    const code = String(req.query.kode || '').trim();
    if (!validDate(req.query.tanggal) || !/^\d+(\.\d+)*$/.test(code)) {
      return res.status(400).json({ error: 'Tanggal atau kode klasifikasi tidak valid.' });
    }
    const year = Number(req.query.tanggal.slice(0, 4));
    const group = code.split('.')[0];
    const [rows] = await pool.execute(
      'SELECT nomor_terakhir + 1 AS nomor FROM penomoran_golongan WHERE tahun = ? AND golongan = ?',
      [year, group],
    );
    res.json({ nomor: rows[0]?.nomor || 1 });
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat/terakhir-diinput', async (_req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT nomor_urut, sub_nomor, kode_klasifikasi, tanggal_surat, perihal, created_at
         FROM surat_keluar ORDER BY created_at DESC, id DESC LIMIT 1`,
    );
    res.json(rows[0] || null);
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat/nomor-terakhir', async (req, res, next) => {
  try {
    const year = Number(req.query.tahun);
    const code = String(req.query.kode || '').trim();
    if (!Number.isInteger(year) || !/^\d+(\.\d+)*$/.test(code)) {
      return res.status(400).json({ error: 'Tahun atau kode klasifikasi tidak valid.' });
    }
    const [rows] = await pool.execute(
      `SELECT nomor_urut, sub_nomor FROM surat_keluar
        WHERE tahun = ? AND kode_klasifikasi = ?
        ORDER BY nomor_urut DESC, sub_nomor DESC LIMIT 1`,
      [year, code],
    );
    if (!rows.length) return res.json({ nomor: '-' });
    const row = rows[0];
    res.json({ nomor: row.sub_nomor ? `${row.nomor_urut}.${row.sub_nomor}` : String(row.nomor_urut) });
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat/tahun/:tahun', async (req, res, next) => {
  try {
    const year = Number(req.params.tahun);
    if (!Number.isInteger(year) || year < 1900 || year > 9999) {
      return res.status(400).json({ error: 'Tahun tidak valid.' });
    }
    const [rows] = await pool.execute(
      `${suratSelect} WHERE s.tahun = ? ORDER BY s.tanggal_surat, s.created_at, s.id`,
      [year],
    );
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.get('/api/surat', async (req, res, next) => {
  try {
    if (!validDate(req.query.dari) || !validDate(req.query.sampai)) {
      return res.status(400).json({ error: 'Rentang tanggal tidak valid.' });
    }
    const clauses = ['s.tanggal_surat >= ?', 's.tanggal_surat <= ?'];
    const params = [req.query.dari, req.query.sampai];
    if (req.query.pengelola_id) {
      clauses.push('s.pengelola_id = ?');
      params.push(Number(req.query.pengelola_id));
    }
    const search = String(req.query.cari || '').trim();
    if (search) {
      const like = `%${search}%`;
      clauses.push('(s.perihal LIKE ? OR s.ditujukan LIKE ? OR s.kode_klasifikasi LIKE ?)');
      params.push(like, like, like);
    }
    const [rows] = await pool.query(
      `${suratSelect} WHERE ${clauses.join(' AND ')}
       ORDER BY s.tanggal_surat DESC, s.created_at DESC LIMIT 1000`,
      params,
    );
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.post('/api/surat', async (req, res, next) => {
  const connection = await pool.getConnection();
  try {
    const data = req.body;
    const user = tokenUser(req);
    requireFields(data, [
      'tanggal_surat', 'kode_klasifikasi', 'perihal', 'ditujukan', 'sifat_id', 'pengelola_id',
      ...(!user ? ['pengisi_id'] : []),
    ]);
    if (!user) {
      const pengisiId = Number(data.pengisi_id);
      if (!Number.isSafeInteger(pengisiId)) {
        return res.status(400).json({ error: 'Identitas pegawai tidak valid.' });
      }
      const [employees] = await connection.execute(
        'SELECT id FROM pegawai WHERE id = ? AND aktif = TRUE',
        [pengisiId],
      );
      if (!employees.length) return res.status(400).json({ error: 'Pegawai tidak aktif atau tidak ditemukan.' });
    }
    if (!validDate(data.tanggal_surat) || !/^\d+(\.\d+)*$/.test(String(data.kode_klasifikasi).trim())) {
      return res.status(400).json({ error: 'Tanggal atau kode klasifikasi tidak valid.' });
    }
    const group = String(data.kode_klasifikasi).trim().split('.')[0];
    const year = Number(data.tanggal_surat.slice(0, 4));
    await connection.beginTransaction();
    await connection.execute(
      `INSERT INTO penomoran_golongan (tahun, golongan, nomor_terakhir) VALUES (?, ?, 0)
       ON DUPLICATE KEY UPDATE nomor_terakhir = nomor_terakhir`,
      [year, group],
    );
    await connection.execute(
      'SELECT nomor_terakhir FROM penomoran_golongan WHERE tahun = ? AND golongan = ? FOR UPDATE',
      [year, group],
    );
    await connection.execute(
      'UPDATE penomoran_golongan SET nomor_terakhir = nomor_terakhir + 1 WHERE tahun = ? AND golongan = ?',
      [year, group],
    );
    const [numberRows] = await connection.execute(
      'SELECT nomor_terakhir FROM penomoran_golongan WHERE tahun = ? AND golongan = ?',
      [year, group],
    );
    const nomor = numberRows[0].nomor_terakhir;
    const [result] = await connection.execute(
      `INSERT INTO surat_keluar
        (tahun, nomor_urut, sifat_id, kode_klasifikasi, tanggal_surat, perihal,
         ditujukan, pengelola_id, tanggal_diteruskan, pengisi_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [year, nomor, data.sifat_id, String(data.kode_klasifikasi).trim(), data.tanggal_surat,
        data.perihal, data.ditujukan, data.pengelola_id, data.tanggal_diteruskan || null,
        data.pengisi_id || null],
    );
    await connection.commit();
    res.status(201).json({ id: result.insertId });
  } catch (error) {
    await connection.rollback();
    next(error);
  } finally {
    connection.release();
  }
});

app.patch('/api/surat/:id', requireAdmin, async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const data = req.body;
    requireFields(data, ['tanggal_surat', 'kode_klasifikasi', 'perihal', 'ditujukan', 'sifat_id', 'pengelola_id']);
    if (!Number.isSafeInteger(id) || !validDate(data.tanggal_surat)
      || !/^\d+(\.\d+)*$/.test(String(data.kode_klasifikasi).trim())) {
      return res.status(400).json({ error: 'Data surat tidak valid.' });
    }
    const [existing] = await pool.execute(
      'SELECT tahun, golongan FROM surat_keluar WHERE id = ?',
      [id],
    );
    if (!existing.length) return res.status(404).json({ error: 'Surat tidak ditemukan.' });
    const group = String(data.kode_klasifikasi).trim().split('.')[0];
    if (Number(data.tanggal_surat.slice(0, 4)) !== Number(existing[0].tahun)
      || group !== existing[0].golongan) {
      return res.status(400).json({
        error: 'Tahun tanggal surat dan angka depan kode klasifikasi tidak boleh diubah.',
      });
    }
    await pool.execute(
      `UPDATE surat_keluar
          SET sifat_id = ?, kode_klasifikasi = ?, tanggal_surat = ?, perihal = ?,
              ditujukan = ?, pengelola_id = ?, tanggal_diteruskan = ?
        WHERE id = ?`,
      [data.sifat_id, String(data.kode_klasifikasi).trim(), data.tanggal_surat,
        data.perihal, data.ditujukan, data.pengelola_id, data.tanggal_diteruskan || null, id],
    );
    res.json({ id });
  } catch (error) {
    next(error);
  }
});

app.delete('/api/surat/:id', requireAdmin, async (req, res, next) => {
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    const [rows] = await connection.execute(
      'SELECT tahun, golongan FROM surat_keluar WHERE id = ? FOR UPDATE',
      [Number(req.params.id)],
    );
    if (!rows.length) {
      await connection.rollback();
      return res.status(404).json({ error: 'Surat tidak ditemukan.' });
    }
    const { tahun, golongan } = rows[0];
    await connection.execute('DELETE FROM surat_keluar WHERE id = ?', [Number(req.params.id)]);
    await connection.execute(
      `UPDATE penomoran_golongan SET nomor_terakhir =
         (SELECT COALESCE(MAX(nomor_urut), 0) FROM surat_keluar WHERE tahun = ? AND golongan = ?)
       WHERE tahun = ? AND golongan = ?`,
      [tahun, golongan, tahun, golongan],
    );
    await connection.commit();
    res.json({ ok: true });
  } catch (error) {
    await connection.rollback();
    next(error);
  } finally {
    connection.release();
  }
});

app.get('/api/referensi/:table', async (req, res, next) => {
  try {
    const table = req.params.table;
    if (!refFields[table]) return res.status(404).json({ error: 'Data referensi tidak dikenal.' });
    const [rows] = await pool.query(`SELECT * FROM \`${table}\` ORDER BY id LIMIT 20000`);
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.post('/api/referensi/:table', requireAdmin, async (req, res, next) => {
  try {
    const table = req.params.table;
    const fields = refFields[table];
    if (!fields) return res.status(404).json({ error: 'Data referensi tidak dikenal.' });
    const body = Object.fromEntries(fields.filter((key) => req.body[key] !== undefined)
      .map((key) => [key, req.body[key]]));
    requireFields(body, table === 'sifat_naskah' ? ['kode'] : fields);
    const columns = Object.keys(body);
    const [result] = await pool.execute(
      `INSERT INTO \`${table}\` (${columns.map((c) => `\`${c}\``).join(', ')})
       VALUES (${columns.map(() => '?').join(', ')})`,
      columns.map((column) => body[column]),
    );
    res.status(201).json({ id: result.insertId });
  } catch (error) {
    next(error);
  }
});

app.patch('/api/referensi/:table/:id', requireAdmin, async (req, res, next) => {
  try {
    const table = req.params.table;
    const fields = refFields[table];
    if (!fields) return res.status(404).json({ error: 'Data referensi tidak dikenal.' });
    const body = Object.fromEntries(fields.filter((key) => req.body[key] !== undefined)
      .map((key) => [key, req.body[key]]));
    const columns = Object.keys(body);
    if (!columns.length) return res.status(400).json({ error: 'Tidak ada perubahan yang dikirim.' });
    const [result] = await pool.execute(
      `UPDATE \`${table}\` SET ${columns.map((c) => `\`${c}\` = ?`).join(', ')} WHERE id = ?`,
      [...columns.map((column) => body[column]), Number(req.params.id)],
    );
    if (!result.affectedRows) {
      const [found] = await pool.execute(`SELECT id FROM \`${table}\` WHERE id = ?`, [Number(req.params.id)]);
      if (!found.length) return res.status(404).json({ error: 'Data referensi tidak ditemukan.' });
    }
    res.json({ id: Number(req.params.id) });
  } catch (error) {
    next(error);
  }
});

app.delete('/api/referensi/:table/:id', requireAdmin, async (req, res, next) => {
  try {
    const table = req.params.table;
    if (!refFields[table]) return res.status(404).json({ error: 'Data referensi tidak dikenal.' });
    const [result] = await pool.execute(`DELETE FROM \`${table}\` WHERE id = ?`, [Number(req.params.id)]);
    if (!result.affectedRows) return res.status(404).json({ error: 'Data referensi tidak ditemukan.' });
    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

app.get('/api/pegawai/jumlah', requireAdmin, async (_req, res, next) => {
  try {
    const [rows] = await pool.query('SELECT COUNT(*) AS jumlah FROM pegawai');
    res.json({ jumlah: rows[0].jumlah });
  } catch (error) {
    next(error);
  }
});

app.get('/api/pegawai/cek-nip', async (req, res, next) => {
  try {
    const nip = String(req.query.nip || '');
    if (!/^\d{18}$/.test(nip)) return res.json(null);
    const [rows] = await pool.execute(
      'SELECT id, nama, jabatan FROM pegawai WHERE nip = ? AND aktif = TRUE LIMIT 1',
      [nip],
    );
    res.json(rows[0] || null);
  } catch (error) {
    next(error);
  }
});

app.get('/api/pegawai/cari-nonasn', async (req, res, next) => {
  try {
    const query = String(req.query.q || '').trim();
    if (query.length < 2) return res.json([]);
    const [rows] = await pool.execute(
      `SELECT id, nama, jabatan FROM pegawai
        WHERE jenis = 'NonASN' AND aktif = TRUE AND nama LIKE ?
        ORDER BY nama LIMIT 20`,
      [`%${query.replace(/[\\%_]/g, '\\$&')}%`],
    );
    res.json(rows);
  } catch (error) {
    next(error);
  }
});

app.get('/api/pegawai', requireAdmin, async (_req, res, next) => {
  try {
    const [rows] = await pool.query(
      'SELECT id, jenis, nip, nama, jabatan, aktif FROM pegawai ORDER BY nama LIMIT 1000',
    );
    res.json(rows.map((row) => ({ ...row, aktif: Boolean(row.aktif) })));
  } catch (error) {
    next(error);
  }
});

app.post('/api/pegawai', requireAdmin, async (req, res, next) => {
  try {
    const { jenis, nip, nama, jabatan } = req.body;
    requireFields(req.body, ['jenis', 'nama']);
    if (!['ASN', 'NonASN'].includes(jenis)
      || (jenis === 'ASN' && !/^\d{18}$/.test(String(nip || '')))
      || (jenis === 'NonASN' && nip)) {
      return res.status(400).json({ error: 'Jenis pegawai atau NIP tidak valid.' });
    }
    const [result] = await pool.execute(
      'INSERT INTO pegawai (jenis, nip, nama, jabatan) VALUES (?, ?, ?, ?)',
      [jenis, jenis === 'ASN' ? nip : null, nama, jabatan || null],
    );
    res.status(201).json({ id: result.insertId });
  } catch (error) {
    next(error);
  }
});

app.patch('/api/pegawai/:id', requireAdmin, async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const fields = ['jenis', 'nip', 'nama', 'jabatan', 'aktif'];
    const body = Object.fromEntries(fields.filter((key) => req.body[key] !== undefined)
      .map((key) => [key, req.body[key]]));
    if (!Number.isSafeInteger(id) || !Object.keys(body).length) {
      return res.status(400).json({ error: 'Data pegawai tidak valid.' });
    }
    if (body.jenis && !['ASN', 'NonASN'].includes(body.jenis)) {
      return res.status(400).json({ error: 'Jenis pegawai tidak valid.' });
    }
    if (body.jenis === 'ASN' && !/^\d{18}$/.test(String(body.nip || ''))
      || body.jenis === 'NonASN' && body.nip) {
      return res.status(400).json({ error: 'NIP tidak valid untuk jenis pegawai ini.' });
    }
    const columns = Object.keys(body);
    const values = columns.map((key) => key === 'nip' && body.jenis === 'NonASN' ? null : body[key]);
    const [result] = await pool.execute(
      `UPDATE pegawai SET ${columns.map((key) => `\`${key}\` = ?`).join(', ')} WHERE id = ?`,
      [...values, id],
    );
    if (!result.affectedRows) {
      const [found] = await pool.execute('SELECT id FROM pegawai WHERE id = ?', [id]);
      if (!found.length) return res.status(404).json({ error: 'Pegawai tidak ditemukan.' });
    }
    res.json({ id });
  } catch (error) {
    next(error);
  }
});

app.delete('/api/pegawai/:id', requireAdmin, async (req, res, next) => {
  try {
    const [result] = await pool.execute('DELETE FROM pegawai WHERE id = ?', [Number(req.params.id)]);
    if (!result.affectedRows) return res.status(404).json({ error: 'Pegawai tidak ditemukan.' });
    res.json({ ok: true });
  } catch (error) {
    next(error);
  }
});

app.use((error, _req, res, _next) => {
  console.error(error);
  if (error.code === 'ER_DUP_ENTRY') {
    return res.status(409).json({ error: 'Data tersebut sudah terdaftar.', code: 'DUPLICATE' });
  }
  if (error.code === 'ER_NO_REFERENCED_ROW_2' || error.code === 'ER_ROW_IS_REFERENCED_2') {
    return res.status(409).json({ error: 'Data masih digunakan oleh surat.', code: 'FOREIGN_KEY' });
  }
  res.status(error.status || 500).json({
    error: error.status ? error.message : 'Terjadi kesalahan pada server.',
    code: error.code,
  });
});

const port = Number(process.env.PORT || 3000);
const server = app.listen(port, () => console.log(`Arsip Surat API listening on ${port}`));

async function shutdown() {
  server.close();
  await pool.end();
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
