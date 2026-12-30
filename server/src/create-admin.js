const crypto = require('node:crypto');
const readline = require('node:readline/promises');
const mysql = require('mysql2/promise');

for (const name of ['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD']) {
  if (!process.env[name]) throw new Error(`Missing required environment variable: ${name}`);
}
const [email, nama] = process.argv.slice(2);
if (!email || !nama) {
  throw new Error('Usage: npm run create-admin -- <email> <name>');
}

async function main() {
  const prompt = readline.createInterface({ input: process.stdin, output: process.stdout });
  const password = await prompt.question('Admin password (minimum 12 characters): ');
  prompt.close();
  if (password.length < 12) throw new Error('Password must contain at least 12 characters.');
  const pool = mysql.createPool({
    host: process.env.DB_HOST,
    port: Number(process.env.DB_PORT || 3306),
    database: process.env.DB_NAME,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
  });
  try {
    const salt = crypto.randomBytes(16).toString('hex');
    const hash = crypto.scryptSync(password, salt, 64).toString('hex');
    await pool.execute(
      'INSERT INTO admin_accounts (email, nama, password_hash) VALUES (?, ?, ?)',
      [email.trim().toLowerCase(), nama.trim(), `${salt}:${hash}`],
    );
    console.log(`Admin account created for ${email.trim().toLowerCase()}.`);
  } finally {
    await pool.end();
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
