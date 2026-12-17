# Portal MGMP Informatika (PWA)

Aplikasi Portal MGMP Informatika Kota Bandar Lampung: presensi (wajah + lokasi), pertemuan,
ketidakhadiran, galeri media pembelajaran, berbagi media pembelajaran, kartu anggota, dan rekap. Database: Supabase. Hosting: Vercel (via GitHub).

## Struktur
```
.
├── public/                  <- seluruh file situs (di-deploy apa adanya)
│   ├── index.html
│   ├── pwa.js
│   ├── sw.js                <- naikkan VERSION setiap index.html berubah
│   ├── manifest.webmanifest
│   └── icons/
├── supabase/                <- SQL migrasi (jalankan di Supabase SQL Editor)
├── vercel.json              <- output directory + header keamanan/cache
├── package.json
├── .gitignore
└── PANDUAN.md
```
Tidak ada proses build. Vercel langsung menyajikan folder `public/`.

## Jalankan lokal
```bash
npm run dev      # membuka http://localhost:3000
```
Kamera dan lokasi hanya berfungsi di `localhost` atau HTTPS.

## Deploy
Lihat `PANDUAN.md`.

## Buat Akun
Halaman login mendukung pendaftaran mandiri (tombol *Buat Akun*) dengan persetujuan admin. Jalankan `supabase/migrasi-pendaftaran-akun.sql` lebih dulu; lihat `PANDUAN.md` bagian 9.

## Media Sosial & Galeri Dokumentasi
Dashboard menampilkan tautan YouTube, TikTok, Instagram, dan galeri dokumentasi yang diatur Admin di menu *Pengaturan*.
Jalankan `supabase/migrasi-tautan-media-sosial.sql` lebih dulu; lihat `PANDUAN.md` bagian 10.

## Keamanan (v3.3)
Pemeriksaan presensi dan hak akses kini dilakukan di server (fungsi Supabase), bukan di HP. Jalankan
`supabase/migrasi-keamanan-server.sql` TERAKHIR setelah migrasi lain, sebelum men-deploy index.html v3.3; lihat `PANDUAN.md` bagian 11.
