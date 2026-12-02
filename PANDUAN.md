# Panduan: Portal MGMP Informatika (GitHub -> Vercel)

## 1. Unggah ke GitHub
1. Buat repositori baru di GitHub (mis. `portal-mgmp`), **Private** disarankan.
2. Ekstrak zip ini. Isi folder (`public/`, `vercel.json`, `package.json`, `.gitignore`, `README.md`, `PANDUAN.md`)
   harus berada di **root** repositori, bukan di dalam folder tambahan.
3. Unggah: lewat GitHub web (Add file -> Upload files, seret semua isi folder) atau lewat Git:
   ```bash
   git init
   git add .
   git commit -m "Portal MGMP v3: backup & restore, siap Vercel"
   git branch -M main
   git remote add origin https://github.com/USERNAME/portal-mgmp.git
   git push -u origin main
   ```

## 2. Impor ke Vercel
1. Vercel -> Add New -> Project -> pilih repositori GitHub tadi -> Import.
2. Pengaturan sudah dibaca otomatis dari `vercel.json`. Pastikan tampil:
   - Framework Preset: **Other**
   - Build Command: kosong
   - Install Command: kosong
   - Output Directory: **public**
3. Klik **Deploy**. Tidak ada environment variable yang diperlukan (konfigurasi Supabase ada di `public/index.html`;
   kunci yang dipakai adalah publishable/anon key, bukan secret key).
4. Setiap `git push` ke `main` otomatis men-deploy ulang.

## 3. Supabase (setelah punya alamat Vercel)
Supabase -> Authentication -> URL Configuration: isi **Site URL** dengan alamat Vercel
(mis. `https://portal-mgmp.vercel.app` atau domain sekolah) dan tambahkan di **Redirect URLs**.
Versi ini menambah 4 kolom tautan pada tabel `pengaturan`: jalankan `supabase/migrasi-tautan-media-sosial.sql` sekali di SQL Editor (lihat bagian 10).

## 4. Domain sekolah (opsional)
Vercel -> Project -> Settings -> Domains -> tambahkan `mgmp.smpn1-bandarlampung.sch.id`,
lalu buat record DNS (CNAME) sesuai instruksi Vercel.

## 5. Backup & Restore Database (menu Pengaturan, khusus Admin)
**Unduh backup:** Masuk sebagai Admin -> Pengaturan -> *Backup & Restore Database* -> **Unduh Backup Sekarang**.
Hasilnya satu file `backup-portal-mgmp-TANGGAL-JAM.json` berisi tabel: pengaturan, anggota, pertemuan, presensi,
ketidakhadiran, media pembelajaran (menu Berbagi Media Pembelajaran; tabel `konten` tidak berubah).

**Pulihkan:** pilih file backup -> aplikasi memeriksa file dan menampilkan jumlah data di file vs saat ini -> pilih mode:
- **Gabungkan (disarankan):** menambah data yang belum ada dan menimpa data dengan id yang sama. Tidak menghapus apa pun.
- **Ganti total:** database dibuat sama persis dengan file backup; data yang tidak ada di backup dihapus permanen.

Sebelum pemulihan dimulai, aplikasi otomatis mengunduh `pengaman-sebelum-restore-....json` berisi kondisi database saat ini.
Simpan file itu sampai Anda yakin hasilnya benar.

Catatan penting:
- File foto/logo di Supabase Storage tidak ikut di-backup; yang tersimpan hanya tautannya. Simpan salinan bucket
  `foto-anggota` dan `logo` secara terpisah bila perlu.
- File backup berisi data pribadi anggota (username, password, data wajah). Jangan di-commit ke GitHub
  (sudah dicegah `.gitignore`), jangan dibagikan, dan simpan di tempat aman.
- Restore menulis ke database memakai akun Admin, jadi mengikuti kebijakan RLS. Jika muncul pesan
  "Akses ditolak database", akun Admin belum punya izin tulis (insert/update/delete) pada tabel yang disebut;
  jalankan ulang `setup-supabase (END).sql` Anda.
- Backup bersifat manual. Biasakan mengunduh sebelum perubahan besar (awal semester, impor data, dll).

## 6. Memperbarui aplikasi
1. Ubah file di `public/`. Naikkan `VERSION` di `public/sw.js` (sekarang `mgmp-v23`, berikutnya `mgmp-v24`, dst.).
2. `git commit` lalu `git push`. Vercel otomatis deploy.
3. Pengguna membuka aplikasi dengan internet aktif; tutup lalu buka lagi bila tampilan belum berubah.

## 7. Tombol Back di HP
- Jika ada jendela (dialog, konfirmasi, menu Lainnya) terbuka, Back menutupnya.
- Jika tidak, Back kembali ke halaman/menu sebelumnya.
- Di Beranda, Back pertama menampilkan "Tekan sekali lagi untuk keluar"; Back kedua (dalam sekitar 2 detik) keluar.
- Di layar login, Back langsung keluar. Setelah Keluar (logout), riwayat dibersihkan.

## 8. Catatan lain
- Izin kamera dan lokasi wajib diizinkan untuk presensi; GPS HP harus aktif.
- Di iPhone, aplikasi terpasang menyimpan data terpisah dari Safari: login sekali lagi setelah memasang.
- Ikon masih sementara; ganti 4 file di `public/icons/` dengan logo (192, 512, maskable 512, apple-touch 180).
- Pemecahan masalah: jika Vercel menampilkan 404, pastikan Output Directory = `public` dan `index.html` ada di dalamnya.
  Jika tampilan lama masih muncul, naikkan `VERSION` di `sw.js` lalu deploy ulang.

## 9. Buat Akun (pendaftaran mandiri anggota)
Halaman login punya tautan **Lupa password?** di sebelah kolom password dan tautan **Buat Akun** tepat di bawah tombol Masuk.
Calon anggota mengisi nama, jenis kelamin, asal sekolah, NIP/NIY (jika ada), NUPTK (jika ada, 16 digit), tempat lahir, dan tanggal lahir.
Jabatan di MGMP otomatis **Anggota**. Username dan password **otomatis sama dengan tanggal lahir** format HHBBTTTT
(contoh: lahir 1992-04-25 -> username `25041992`, password `25041992`). Akun baru berstatus **Menunggu** dan belum bisa masuk sampai admin menyetujui.

**Lupa Password (pemulihan mandiri):** anggota membuka *Lupa password?*, memasukkan tanggal lahir yang pernah didaftarkan, lalu username dan password
ditampilkan. Pada saat itu password diatur ulang menjadi tanggal lahir (HHBBTTTT). Pemulihan ditolak jika tanggal lahir tidak ditemukan, akun masih
*Menunggu* / *Nonaktif*, atau ada lebih dari satu akun dengan tanggal lahir yang sama (anggota diarahkan ke admin). Setelah 5 kali gagal, form dikunci 60 detik
(pembatasan di sisi aplikasi). Tidak ada SQL baru untuk fitur ini: kolom `tempat_lahir` dan `nuptk` sudah ada pada tabel `anggota`.

**Langkah pemasangan (urutan penting):**
1. Supabase -> SQL Editor -> jalankan `supabase/migrasi-pendaftaran-akun.sql`. Ini menambah kolom `status` pada tabel
   `anggota` (anggota lama otomatis `Aktif`) dan satu kebijakan RLS yang hanya mengizinkan pendaftaran dengan status `Menunggu`.
2. Lihat hasil query terakhir pada SQL itu (daftar kebijakan tabel `anggota`). Jika ada kebijakan untuk `anon` dengan
   `cmd = ALL` atau `INSERT` dan kondisi `true`, pendaftar dapat melewati persetujuan. Ubah kebijakan itu agar tidak mencakup INSERT.
3. Unggah `public/index.html` dan `public/sw.js` baru ke GitHub; Vercel akan men-deploy otomatis.

**Aturan tanggal lahir:** pendaftaran ditolak dengan pesan "Akun sudah ada" jika tanggal lahir yang diisi sudah dimiliki akun lain. Aturan ini dicek di aplikasi dan dijaga ulang oleh trigger di database (ada pada SQL migrasi; jalankan ulang file itu pada versi ini). Admin tetap bisa menambah anggota secara manual atau impor Excel walau tanggal lahirnya sama.

**Notifikasi untuk Admin:** saat Admin masuk dan ada pendaftar menunggu, muncul pemberitahuan, banner di Dashboard, dan lencana merah pada menu *Data Anggota* (titik merah pada *Lainnya* di HP). Selama aplikasi terbuka, aplikasi memeriksa pendaftar baru tiap 45 detik dan saat tab kembali dibuka; bila ada, muncul pemberitahuan bersuara. Notifikasi hanya tampil di aplikasi yang sedang dibuka (bukan push ke HP yang tertutup). Pendaftar yang belum disetujui tampil di urutan teratas Data Anggota (terbaru dulu, berlatar kuning); anggota lain tetap urut nama, dan pendaftar belum disetujui tidak ikut dihitung di statistik, rekap, dan kartu.

**Menyetujui pendaftar (Admin):** menu *Data Anggota* -> tampil pemberitahuan jumlah pendaftar baru dan lencana
**Menunggu** pada barisnya -> klik tombol centang -> konfirmasi. Admin juga bisa mengubah *Status Akun*
(Aktif / Menunggu / Nonaktif) lewat tombol ubah. Anggota yang dinonaktifkan tidak bisa masuk.

**Catatan keamanan:**
- Username anggota otomatis berupa angka tanggal lahir, jadi tidak pernah berisi `@` dan tidak bisa menjadi `admin`.
- Karena username dan password awal sama dengan tanggal lahir, siapa pun yang tahu tanggal lahir seorang anggota dapat menebak akunnya, dan menu Lupa password juga hanya meminta tanggal lahir. Anjurkan anggota mengganti password di menu Pengaturan setelah masuk.
- Pendaftaran tidak memakai Supabase Authentication, sehingga tidak ada pendaftar yang bisa menjadi Admin.
- Aplikasi ini (sejak versi sebelumnya) menyimpan password anggota apa adanya di tabel `anggota`. Itu bukan praktik aman;
  pertimbangkan migrasi login anggota ke Supabase Auth atau Edge Function pada pembaruan berikutnya.

## 10. Media Sosial & Galeri Dokumentasi di Dashboard
Dashboard menampilkan kartu **Media Sosial MGMP** (YouTube, TikTok, Instagram) dan **Galeri Dokumentasi**.
Isi tautannya dari menu **Pengaturan** (khusus Admin). Kolom yang dikosongkan tidak ditampilkan; jika semuanya kosong,
anggota tidak melihat kartu itu dan Admin melihat tombol **Atur Tautan**.

**Langkah pemasangan (urutan penting):**
1. Supabase -> SQL Editor -> jalankan `supabase/migrasi-tautan-media-sosial.sql`. Ini menambah kolom `link_youtube`, `link_tiktok`,
   `link_instagram`, dan `link_galeri_dokumentasi` pada tabel `pengaturan`. Data lama tidak berubah.
2. Unggah `public/index.html` terbaru ke GitHub (commit), tunggu Vercel selesai deploy.
3. Masuk sebagai Admin -> **Pengaturan** -> bagian *Media Sosial dan Dokumentasi* -> tempel tautan -> **Simpan Pengaturan**.

**Catatan:**
- Tautan YouTube harus dari `youtube.com`/`youtu.be`, TikTok dari `tiktok.com`, Instagram dari `instagram.com`. Galeri boleh dari situs mana pun (Google Foto, Google Drive, dan lain-lain).
- Agar galeri bisa dibuka anggota, atur akses album/folder menjadi **Siapa saja yang memiliki link**.
- Tautan dibuka di tab baru. Aplikasi tidak menyematkan (embed) isi akun media sosial supaya tetap ringan dan tidak terblokir platform.
- Jika menyimpan Pengaturan memunculkan pesan "Kolom tautan belum ada di database", berarti langkah 1 belum dijalankan.
- Backup JSON di menu Pengaturan otomatis ikut menyimpan keempat tautan ini.
