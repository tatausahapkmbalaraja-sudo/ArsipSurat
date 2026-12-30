# Arsip Surat Keluar (Flutter Web + MySQL)

Aplikasi Flutter Web memakai API Node.js/Express sebagai perantara ke MySQL. Jangan hubungkan browser langsung ke MySQL atau menaruh kata sandi database di Flutter; koneksi database hanya dibuat oleh API.

## 1. Siapkan MySQL

Pasang MySQL 8.0+ pada server yang dapat dijangkau API. Buat database `arsip_surat`, lalu buat tabelnya:

```sh
mysql -u root -p -e "CREATE DATABASE arsip_surat CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
mysql -u root -p arsip_surat < server/schema.sql
```

Disarankan membuat pengguna database khusus untuk API, bukan memakai `root`:

```sql
CREATE USER 'arsip_surat_app'@'localhost' IDENTIFIED BY 'kata-sandi-kuat';
GRANT SELECT, INSERT, UPDATE, DELETE ON arsip_surat.* TO 'arsip_surat_app'@'localhost';
```

Jika MySQL berada di mesin berbeda, ganti `localhost` dengan alamat host API yang diizinkan. Jangan membuka port MySQL ke internet umum.

## Deploy ke cPanel

Langkah ini berlaku jika paket cPanel menyediakan **Setup Node.js App** (Passenger/Node.js Selector) dan Node.js 20.6+. Jika menu itu tidak tersedia, Express API ini tidak bisa dijalankan sebagai aplikasi Node biasa di shared hosting tersebut; minta provider mengaktifkannya atau host API di VPS/layanan Node.js.

1. Di **MySQL Database Wizard**, buat database dan user MySQL, lalu berikan user akses penuh ke database tersebut. cPanel biasanya menambahkan awalan akun, misalnya `akun_arsip` dan `akun_user`; gunakan nama lengkap yang ditampilkan cPanel.
2. Buka **phpMyAdmin**, pilih database yang baru dibuat, lalu **Import** file `server/schema.sql`. File skema ini hanya membuat tabel, jadi tidak membuat database bernama `arsip_surat` atau berpindah database.
3. Di **Setup Node.js App**, buat aplikasi Node 20, pilih production, arahkan application root ke folder API yang tidak menjadi target symlink web (misalnya `app_dashboard/arsip-api`), startup file `src/server.js`, lalu set app URL ke domain yang sama dengan path `/api`.
4. Unggah isi folder `server` ke application root (jangan unggah `node_modules`). Jalankan **NPM Install** dari halaman aplikasi cPanel. Tambahkan environment variables di panel: `DB_HOST` (biasanya `localhost`), `DB_PORT` (`3306`), `DB_NAME` dan `DB_USER` (nama lengkap berawalan akun), `DB_PASSWORD`, `JWT_SECRET` (acak, minimal 32 byte), serta `APP_ORIGIN` (origin web persis, misalnya `https://domainanda.com`, tanpa `/api`). Biarkan `PORT` mengikuti nilai yang disediakan cPanel/Passenger. Simpan, lalu restart aplikasi.
5. Untuk membuat admin dan mengisi kode klasifikasi, buat `.env` sementara di application root berisi kredensial database dan `JWT_SECRET`, lalu jalankan `npm run create-admin -- admin@domainanda.com "Admin Arsip"` dan `npm run seed-classifications` dari terminal pada folder aplikasi. Hapus `.env` setelah selesai; API tetap memakai environment variables yang disetel di panel cPanel.
6. Build Flutter dengan URL API:

   ```sh
   flutter build web --release --dart-define=API_BASE_URL=https://domainanda.com/api
   ```

Taruh isi `build/web` pada direktori aplikasi di `app_dashboard` (jangan arahkan symlink ke seluruh repo). Pastikan symlink domain `domainanda.com` menunjuk ke direktori hasil build tersebut; folder API tetap terpisah dan tidak ikut tersaji sebagai file web. Aktifkan SSL untuk domain. Tes `https://domainanda.com/api/health`; respons `{"ok":true,"database":"connected"}` menandakan API bisa menjangkau MySQL. Jika gagal, periksa log aplikasi di cPanel dan nilai `DB_HOST`, nama database/user, hak akses user, serta `APP_ORIGIN`. Jika paket cPanel tidak bisa mengarahkan path `/api` ke Node app, gunakan subdomain API terpisah.

## 2. Jalankan API

Perlu Node.js 20.6 atau lebih baru.

```sh
cd server
npm install
cp .env.example .env
```

Isi `server/.env` dengan host/port/nama database dan kredensial MySQL. Buat nilai acak untuk `JWT_SECRET` (minimal 32 byte; contoh: `openssl rand -base64 48`). `APP_ORIGIN` harus sama persis dengan origin Flutter yang dibuka di browser, misalnya `http://localhost:5000`. Untuk beberapa origin pisahkan dengan koma.

Jalankan skema di atas sebelum membuat akun admin. Kemudian:

```sh
npm run create-admin -- admin@contoh.id "Admin Arsip"
npm run seed-classifications
npm start
```

Perintah seed memuat daftar kode klasifikasi dari `assets/klasifikasi.json`; data lain seperti surat, pengelola, sifat naskah, dan pegawai dapat ditambahkan dari aplikasi.

Tes API di `http://localhost:3000/api/health`; hasilnya harus `{"ok":true,"database":"connected"}`.

## 3. Hubungkan Flutter ke API

Di root proyek:

```sh
flutter pub get
flutter run -d chrome --web-port=5000 --dart-define=API_BASE_URL=http://localhost:3000/api
```

Alamat default API juga `http://localhost:3000/api`. Untuk produksi, deploy API dan MySQL pada server yang aman, atur `APP_ORIGIN` ke alamat web Flutter, lalu build dengan alamat API HTTPS:

```sh
flutter build web --release --dart-define=API_BASE_URL=https://api.contoh.id/api
```

Unggah `build/web` ke hosting web. Hosting harus memakai HTTPS dan API perlu dapat diakses melalui HTTPS juga. Simpan `.env` hanya di server API dan jangan commit atau unggah file tersebut.

## Memindahkan data lama dari Supabase

Skema MySQL membuat database kosong. Ekspor tabel lama ke CSV lalu impor ke tabel MySQL yang sesuai; impor tabel referensi dan pegawai sebelum `surat_keluar`, pertahankan nilai `id` agar foreign key tetap cocok, dan jangan impor tabel penomoran lama. Setelah mengimpor surat, bangun ulang pencacah nomor:

```sql
INSERT INTO penomoran_golongan (tahun, golongan, nomor_terakhir)
SELECT tahun, golongan, MAX(nomor_urut)
FROM surat_keluar
GROUP BY tahun, golongan
ON DUPLICATE KEY UPDATE nomor_terakhir = VALUES(nomor_terakhir);
```

Buat akun admin baru lewat `npm run create-admin`; akun Authentication Supabase tidak dipindahkan. Simpan backup sebelum impor dan verifikasi jumlah serta relasi data setelah migrasi.

## Aturan nomor surat

- Nomor dibuat atomik oleh API, per tahun dan angka depan kode klasifikasi (misalnya `400.7.1` berbagi urutan `400`).
- Saat mengedit, tahun tanggal surat dan angka depan kode klasifikasi tidak dapat diubah.
- Login admin diperlukan untuk mengubah/menghapus surat serta mengelola referensi dan pegawai. Pengisian surat tetap bisa tanpa login, tetapi wajib memakai identitas pegawai aktif.
- Halaman pencarian surat dan daftar referensi tetap dapat digunakan tanpa login.
