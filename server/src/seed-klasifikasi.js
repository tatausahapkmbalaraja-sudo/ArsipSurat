const fs = require('node:fs/promises');
const path = require('node:path');
const mysql = require('mysql2/promise');

for (const name of ['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD']) {
  if (!process.env[name]) throw new Error(`Missing required environment variable: ${name}`);
}

async function main() {
  const file = path.resolve(__dirname, '../../assets/klasifikasi.json');
  const data = JSON.parse(await fs.readFile(file, 'utf8'));
  if (!Array.isArray(data)) throw new Error('Classification asset must be a JSON array.');
  const pool = mysql.createPool({
    host: process.env.DB_HOST,
    port: Number(process.env.DB_PORT || 3306),
    database: process.env.DB_NAME,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
  });
  try {
    let inserted = 0;
    for (let start = 0; start < data.length; start += 500) {
      const batch = data.slice(start, start + 500);
      const values = batch.map(([kode, nama]) => [String(kode).trim(), String(nama).trim()]);
      const [result] = await pool.query(
        'INSERT IGNORE INTO klasifikasi (kode, nama) VALUES ?',
        [values],
      );
      inserted += result.affectedRows;
    }
    console.log(`Loaded ${inserted} classification rows (${data.length} in source file).`);
  } finally {
    await pool.end();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
