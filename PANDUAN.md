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

**Urutan SQL (instalasi baru):** `setup-supabase awal.sql` -> `migrasi-pendaftaran-akun.sql` -> `migrasi-baca-wajah.sql` -> `migrasi-tautan-media-sosial.sql` -> **`migrasi-keamanan-server.sql` (terakhir, wajib)**. Lihat bagian 11.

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
- Karena username dan password awal sama dengan tanggal lahir, siapa pun yang tahu tanggal lahir seorang anggota dapat menebak akunnya. Menu Lupa password kini meminta tanggal lahir DAN tempat lahir yang terdaftar. Anjurkan anggota mengganti password di menu Pengaturan setelah masuk.
- Pendaftaran tidak memakai Supabase Authentication, sehingga tidak ada pendaftar yang bisa menjadi Admin.
- Password anggota masih disimpan apa adanya di tabel `anggota` (sesuai permintaan, agar admin bisa melihat dan mengatur ulang). Sejak v3.3 kolom itu tidak bisa dibaca pengunjung maupun anggota lain, hanya admin. Bila nanti ingin lebih aman, password dapat diubah menjadi hash.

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

## 11. Keamanan server (v3.3) - WAJIB dijalankan

Sebelum v3.3, pemeriksaan presensi (jam, lokasi, wajah, status Hadir/Terlambat) dan hak akses dilakukan di HP,
dan database membuka semua tabel untuk siapa pun yang memegang kunci publik di halaman (termasuk password anggota).
Sejak v3.3 keputusan diambil oleh server.

**Langkah:**
1. Supabase -> Authentication -> Users: hapus akun yang bukan milik Anda (jika ada).
2. Supabase -> Authentication -> Sign In / Providers: matikan **Allow new users to sign up** (admin dibuat manual).
3. Supabase -> SQL Editor -> jalankan `supabase/migrasi-keamanan-server.sql`. Hasil terakhirnya menampilkan daftar email admin; pastikan hanya akun Anda.
4. Deploy `index.html` v3.3 (urutannya: SQL dulu, lalu aplikasi). Anggota yang sedang masuk akan diminta masuk ulang sekali.
5. Admin baru: tambahkan di Authentication > Users, lalu jalankan `insert into public.admin_users (user_id) select id from auth.users where email = 'email-admin@contoh.com';`

**Yang kini dijaga server:**
- Presensi dibuka 30 menit sebelum jam mulai sampai jam selesai, memakai jam server (WIB), bukan jam HP.
- Jarak ke lokasi dihitung server dari koordinat yang dikirim; di luar radius ditolak.
- Kecocokan wajah dihitung server. Data wajah tersimpan tidak pernah dikirim ke HP.
- Status Hadir/Terlambat ditentukan server dari toleransi pertemuan. Satu presensi per anggota per pertemuan.
- Anggota hanya bisa membaca/mengubah data miliknya (presensi, ketidakhadiran, media ajar, foto, password). Ketidakhadiran yang sudah disetujui tidak bisa diubah anggota.
- Login anggota memakai token sesi acak (berlaku 30 hari, dicabut saat keluar atau lupa password). Percobaan salah dibatasi 8 kali per 10 menit per username.
- Hanya akun di tabel `admin_users` yang punya akses admin.
- Foto/selfie hanya bisa ditambah (tidak bisa menimpa atau menghapus file orang lain).

**Batas yang tidak bisa dihapus sepenuhnya:** koordinat GPS tetap berasal dari HP (aplikasi *fake GPS* masih bisa memalsukannya), dan
pengenalan wajah tanpa deteksi kehidupan bisa dikelabui foto/hasil rekaman. Server hanya memastikan manipulasi yang mudah (ubah jam, ubah
kode di browser, kirim data langsung ke database) tidak lagi berhasil. Untuk presensi yang lebih ketat, pasang pengawas atau tambahkan kode pertemuan yang diumumkan di lokasi.
