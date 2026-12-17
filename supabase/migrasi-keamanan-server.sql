-- =====================================================================
-- MIGRASI KEAMANAN SERVER - Portal MGMP Informatika (v3.3)
-- Jalankan di Supabase > SQL Editor > New query > Run.
-- Aman dijalankan berulang kali. Jalankan SETELAH setup awal dan migrasi lain,
-- dan SEBELUM men-deploy index.html v3.3.
--
-- Yang berubah:
--  * Pengunjung (role anon) TIDAK lagi bisa membaca/mengubah tabel apa pun
--    (sebelumnya semua tabel, termasuk password anggota, terbuka penuh).
--  * Anggota masuk lewat fungsi server (login_anggota) dan mendapat token sesi acak.
--  * Waktu, jarak lokasi, kecocokan wajah, dan status Hadir/Terlambat dihitung SERVER
--    (jam server, zona Asia/Jakarta), bukan lagi oleh HP.
--  * Hanya akun yang terdaftar di tabel admin_users yang punya akses admin.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- Kolom yang dipakai fungsi di bawah (aman jika sudah ada dari migrasi lain)
alter table public.anggota     add column if not exists status text not null default 'Aktif';
alter table public.pengaturan  add column if not exists baca_wajah boolean not null default true;

-- ---------------------------------------------------------------------
-- 1. DAFTAR ADMIN
--    PERIKSA hasil query di paling bawah file ini: semua akun yang sudah ada
--    di Authentication > Users otomatis menjadi admin. Hapus akun asing (jika ada).
-- ---------------------------------------------------------------------
create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade
);
insert into public.admin_users (user_id) select id from auth.users on conflict do nothing;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid())
$$;

create or replace function public.saya_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin()
$$;

-- ---------------------------------------------------------------------
-- 2. TABEL SESI DAN PEMBATAS PERCOBAAN (tidak bisa diakses langsung dari aplikasi)
-- ---------------------------------------------------------------------
create table if not exists public.sesi_anggota (
  token_hash  text primary key,
  anggota_id  uuid not null references public.anggota(id) on delete cascade,
  dibuat      timestamptz not null default now(),
  kedaluwarsa timestamptz not null default now() + interval '30 days'
);
create index if not exists idx_sesi_anggota on public.sesi_anggota (anggota_id);

create table if not exists public.percobaan_gagal (
  kunci text not null,
  waktu timestamptz not null default now()
);
create index if not exists idx_percobaan_gagal on public.percobaan_gagal (kunci, waktu);

alter table public.admin_users     enable row level security;
alter table public.sesi_anggota    enable row level security;
alter table public.percobaan_gagal enable row level security;

-- ---------------------------------------------------------------------
-- 3. FUNGSI BANTU (internal)
-- ---------------------------------------------------------------------
create or replace function public._anggota_dari_token(p_token text)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid;
begin
  if p_token is null or length(p_token) < 20 then
    raise exception 'Sesi Anda berakhir. Silakan masuk lagi. [SESI_BERAKHIR]';
  end if;
  select s.anggota_id into v_id
    from public.sesi_anggota s join public.anggota a on a.id = s.anggota_id
   where s.token_hash = encode(digest(p_token, 'sha256'), 'hex')
     and s.kedaluwarsa > now() and a.status = 'Aktif';
  if v_id is null then
    raise exception 'Sesi Anda berakhir. Silakan masuk lagi. [SESI_BERAKHIR]';
  end if;
  return v_id;
end $$;

create or replace function public._jumlah_gagal(p_kunci text, p_menit int)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.percobaan_gagal
   where kunci = p_kunci and waktu > now() - make_interval(mins => p_menit)
$$;

create or replace function public._jarak_meter(a_lat double precision, a_lng double precision,
                                               b_lat double precision, b_lng double precision)
returns double precision language sql immutable as $$
  select 2 * 6371000 * asin(least(1, sqrt(
    power(sin(radians(b_lat - a_lat) / 2), 2) +
    cos(radians(a_lat)) * cos(radians(b_lat)) * power(sin(radians(b_lng - a_lng) / 2), 2)
  )))
$$;

-- Jam pertemuan disimpan tanpa zona waktu; diartikan sebagai WIB (Bandar Lampung).
create or replace function public._waktu_wib(p_tgl date, p_jam time)
returns timestamptz language sql immutable as $$
  select (p_tgl + p_jam) at time zone 'Asia/Jakarta'
$$;

create or replace function public._jarak_vektor(p_a jsonb, p_b jsonb)
returns double precision language sql immutable as $$
  select sqrt(sum(power(x.v::double precision - y.v::double precision, 2)))
    from jsonb_array_elements_text(p_a) with ordinality as x(v, i)
    join jsonb_array_elements_text(p_b) with ordinality as y(v, i) using (i)
$$;

create or replace function public._vektor_valid(p jsonb)
returns boolean language sql immutable as $$
  select p is not null and jsonb_typeof(p) = 'array' and jsonb_array_length(p) = 128
     and not exists (select 1 from jsonb_array_elements(p) e where jsonb_typeof(e) <> 'number')
$$;

-- ---------------------------------------------------------------------
-- 4. LOGIN, SESI, DATA ANGGOTA
-- ---------------------------------------------------------------------
create or replace function public.login_anggota(p_username text, p_password text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  u text := lower(trim(coalesce(p_username, '')));
  v_kunci text; a public.anggota; tok text;
begin
  if u = '' or length(u) > 100 or p_password is null or length(p_password) > 200 then
    return jsonb_build_object('ok', false, 'error', 'SALAH');
  end if;
  v_kunci := 'login:' || u;
  delete from public.percobaan_gagal where waktu < now() - interval '1 day';
  if public._jumlah_gagal(v_kunci, 10) >= 8 then
    return jsonb_build_object('ok', false, 'error', 'TERLALU_BANYAK');
  end if;

  select * into a from public.anggota where username = u and password = p_password;
  if not found then
    insert into public.percobaan_gagal (kunci) values (v_kunci);
    return jsonb_build_object('ok', false, 'error', 'SALAH');
  end if;
  if a.status = 'Menunggu' then return jsonb_build_object('ok', false, 'error', 'MENUNGGU'); end if;
  if a.status <> 'Aktif'   then return jsonb_build_object('ok', false, 'error', 'NONAKTIF'); end if;

  delete from public.percobaan_gagal where kunci = v_kunci;
  delete from public.sesi_anggota where kedaluwarsa < now();
  tok := encode(gen_random_bytes(32), 'hex');
  insert into public.sesi_anggota (token_hash, anggota_id)
  values (encode(digest(tok, 'sha256'), 'hex'), a.id);
  return jsonb_build_object('ok', true, 'token', tok);
end $$;

create or replace function public.logout_anggota(p_token text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  delete from public.sesi_anggota where token_hash = encode(digest(coalesce(p_token, ''), 'sha256'), 'hex');
end $$;

-- Semua data yang boleh dilihat anggota. Password dan vektor wajah TIDAK pernah dikirim.
create or replace function public.muat_anggota(p_token text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token);
begin
  return jsonb_build_object(
    'pengaturan', (select to_jsonb(p) from public.pengaturan p where p.id = 1),
    'pertemuan',  coalesce((select jsonb_agg(to_jsonb(x)) from public.pertemuan x), '[]'::jsonb),
    'presensi',   coalesce((select jsonb_agg(to_jsonb(x)) from public.presensi x where x.anggota_id = v_id), '[]'::jsonb),
    'izin',       coalesce((select jsonb_agg(to_jsonb(x)) from public.ketidakhadiran x where x.anggota_id = v_id), '[]'::jsonb),
    'konten',     coalesce((select jsonb_agg(to_jsonb(x)) from public.konten x), '[]'::jsonb),
    'me',         (select (to_jsonb(a) - 'password' - 'face_descriptor')
                          || jsonb_build_object('face_descriptor', case when a.face_descriptor is not null then to_jsonb(true) end)
                     from public.anggota a where a.id = v_id)
  );
end $$;

-- ---------------------------------------------------------------------
-- 5. PRESENSI (semua pemeriksaan dilakukan di server)
-- ---------------------------------------------------------------------
create or replace function public.presensi_hadir(
  p_token text, p_pertemuan uuid, p_lat double precision, p_lng double precision,
  p_desc jsonb, p_selfie text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare
  v_id uuid := public._anggota_dari_token(p_token);
  pt public.pertemuan; a public.anggota;
  v_mulai timestamptz; v_selesai timestamptz; v_jarak double precision; v_dc double precision;
  v_wajah boolean; v_status text; v_skor numeric := null; v_row public.presensi;
begin
  select * into pt from public.pertemuan where id = p_pertemuan;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  v_mulai   := public._waktu_wib(pt.tanggal, pt.jam_mulai);
  v_selesai := public._waktu_wib(pt.tanggal, pt.jam_selesai);
  if now() < v_mulai - interval '30 minutes' or now() > v_selesai then
    raise exception 'Presensi belum dibuka atau sudah ditutup (dihitung dengan jam server).';
  end if;

  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Lokasi tidak valid.';
  end if;
  v_jarak := public._jarak_meter(p_lat, p_lng, pt.latitude, pt.longitude);
  if v_jarak > pt.radius_meter then
    raise exception 'Anda berada di luar radius lokasi presensi.';
  end if;

  select coalesce(baca_wajah, true) into v_wajah from public.pengaturan where id = 1;
  v_wajah := coalesce(v_wajah, true);
  if v_wajah then
    select * into a from public.anggota where id = v_id;
    if a.face_descriptor is null then raise exception 'Wajah Anda belum didaftarkan. Rekam wajah terlebih dahulu.'; end if;
    if not public._vektor_valid(p_desc) then raise exception 'Data wajah tidak valid. Ulangi pemindaian.'; end if;
    v_dc := public._jarak_vektor(a.face_descriptor, p_desc);
    if v_dc is null or v_dc > 0.55 then raise exception 'Wajah tidak cocok dengan data anggota.'; end if;
    v_skor := round((1 - v_dc)::numeric, 3);
  end if;

  if exists (select 1 from public.presensi where pertemuan_id = pt.id and anggota_id = v_id) then
    raise exception 'Anda sudah presensi pada pertemuan ini.';
  end if;

  v_status := case when now() > v_mulai + make_interval(mins => pt.toleransi_menit) then 'Terlambat' else 'Hadir' end;
  if p_selfie is not null and p_selfie !~ '^https://[^/]+/storage/v1/object/public/foto-anggota/selfie/[A-Za-z0-9._-]+(\?v=[0-9]+)?$' then
    p_selfie := null;
  end if;

  insert into public.presensi (pertemuan_id, anggota_id, waktu_presensi, latitude, longitude, jarak_meter, foto_selfie, skor_wajah, status)
  values (pt.id, v_id, now(), p_lat, p_lng, round(v_jarak::numeric, 1), p_selfie, v_skor, v_status)
  returning * into v_row;
  return to_jsonb(v_row);
end $$;

create or replace function public.simpan_wajah(p_token text, p_desc jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token);
begin
  if not public._vektor_valid(p_desc) then raise exception 'Data wajah tidak valid. Ulangi pemindaian.'; end if;
  update public.anggota set face_descriptor = p_desc where id = v_id;
end $$;

create or replace function public.ganti_foto(p_token text, p_url text, p_desc jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token);
begin
  if p_url is null or p_url !~ '^https://[^/]+/storage/v1/object/public/foto-anggota/foto/[A-Za-z0-9._-]+(\?v=[0-9]+)?$' then
    raise exception 'Alamat foto tidak valid.';
  end if;
  update public.anggota set foto_url = p_url where id = v_id;
  if p_desc is not null and public._vektor_valid(p_desc) then
    update public.anggota set face_descriptor = p_desc where id = v_id;
  end if;
end $$;

create or replace function public.ganti_password(p_token text, p_lama text, p_baru text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token); v_kunci text := 'pw:' || v_id::text;
begin
  if public._jumlah_gagal(v_kunci, 10) >= 8 then return jsonb_build_object('ok', false, 'error', 'TERLALU_BANYAK'); end if;
  if p_baru is null or length(p_baru) < 6 or length(p_baru) > 100 then return jsonb_build_object('ok', false, 'error', 'PENDEK'); end if;
  if not exists (select 1 from public.anggota where id = v_id and password = p_lama) then
    insert into public.percobaan_gagal (kunci) values (v_kunci);
    return jsonb_build_object('ok', false, 'error', 'SALAH');
  end if;
  update public.anggota set password = p_baru where id = v_id;
  return jsonb_build_object('ok', true);
end $$;

-- ---------------------------------------------------------------------
-- 6. KETIDAKHADIRAN DAN KONTEN OLEH ANGGOTA
-- ---------------------------------------------------------------------
create or replace function public.kirim_ketidakhadiran(p_token text, p_pertemuan uuid, p_jenis text, p_alasan text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token); pt public.pertemuan; v_row public.ketidakhadiran;
begin
  if p_jenis not in ('Sakit', 'Izin', 'Dinas', 'Lainnya') then raise exception 'Jenis ketidakhadiran tidak valid.'; end if;
  if p_alasan is null or length(trim(p_alasan)) = 0 or length(p_alasan) > 500 then raise exception 'Alasan wajib diisi (maksimal 500 karakter).'; end if;
  select * into pt from public.pertemuan where id = p_pertemuan;
  if not found then raise exception 'Pertemuan tidak ditemukan.'; end if;
  if now() > public._waktu_wib(pt.tanggal, pt.jam_selesai) then raise exception 'Pertemuan sudah selesai.'; end if;
  if exists (select 1 from public.presensi where pertemuan_id = pt.id and anggota_id = v_id) then
    raise exception 'Anda sudah presensi pada pertemuan tersebut.';
  end if;

  insert into public.ketidakhadiran (pertemuan_id, anggota_id, jenis, alasan, status)
  values (pt.id, v_id, p_jenis, trim(p_alasan), 'Menunggu')
  on conflict (pertemuan_id, anggota_id) do update
     set jenis = excluded.jenis, alasan = excluded.alasan
   where ketidakhadiran.status = 'Menunggu'
  returning * into v_row;
  if v_row.id is null then raise exception 'Ketidakhadiran ini sudah disetujui admin dan tidak dapat diubah.'; end if;
  return to_jsonb(v_row);
end $$;

create or replace function public.hapus_ketidakhadiran(p_token text, p_id uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token);
begin
  delete from public.ketidakhadiran where id = p_id and anggota_id = v_id and status = 'Menunggu';
  if not found then raise exception 'Data tidak dapat dihapus (bukan milik Anda atau sudah disetujui).'; end if;
end $$;

create or replace function public.simpan_konten(
  p_token text, p_id uuid, p_judul text, p_jenis text, p_mapel text, p_kelas int, p_deskripsi text, p_link text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token); a public.anggota; v_row public.konten;
begin
  if p_judul is null or length(trim(p_judul)) = 0 or length(p_judul) > 200 then raise exception 'Judul wajib diisi (maksimal 200 karakter).'; end if;
  if p_deskripsi is null or length(trim(p_deskripsi)) = 0 or length(p_deskripsi) > 2000 then raise exception 'Deskripsi wajib diisi (maksimal 2000 karakter).'; end if;
  if p_jenis not in ('Permainan Aktif','Media Belajar','Video Pembelajaran','Bahan Ajar','E-Book','Info Grafis','Augmented Reality (AR)','Artikel','Lainnya')
     or p_mapel not in ('Informatika','Koding dan Kecerdasan Artifisial (KKA)') or p_kelas not in (7, 8, 9) then
    raise exception 'Pilihan jenis media ajar, mata pelajaran, atau kelas tidak valid.';
  end if;
  if p_link is null or p_link !~* '^https?://[^ ]+\.[^ ]+$' or length(p_link) > 1000 then
    raise exception 'Link media ajar tidak valid. Gunakan alamat yang diawali http:// atau https://.';
  end if;

  if p_id is null then
    select * into a from public.anggota where id = v_id;
    insert into public.konten (judul, jenis_konten, mapel, kelas, deskripsi, link, anggota_id, nama_kontributor, asal_sekolah)
    values (trim(p_judul), p_jenis, p_mapel, p_kelas, trim(p_deskripsi), p_link, v_id, a.nama_lengkap, a.asal_sekolah)
    returning * into v_row;
  else
    update public.konten
       set judul = trim(p_judul), jenis_konten = p_jenis, mapel = p_mapel, kelas = p_kelas,
           deskripsi = trim(p_deskripsi), link = p_link
     where id = p_id and anggota_id = v_id
    returning * into v_row;
    if v_row.id is null then raise exception 'Anda tidak memiliki akses untuk mengubah media ajar ini.'; end if;
  end if;
  return to_jsonb(v_row);
end $$;

create or replace function public.hapus_konten(p_token text, p_id uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := public._anggota_dari_token(p_token);
begin
  delete from public.konten where id = p_id and anggota_id = v_id;
  if not found then raise exception 'Anda tidak memiliki akses untuk menghapus media ajar ini.'; end if;
end $$;

-- ---------------------------------------------------------------------
-- 7. PENDAFTARAN MANDIRI DAN LUPA PASSWORD (tanpa akses tabel langsung)
-- ---------------------------------------------------------------------
create or replace function public.daftar_anggota(
  p_nama text, p_jk text, p_nip text, p_nuptk text, p_tempat text, p_tgl date, p_asal text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare un text; v_kode text;
begin
  if p_nama is null or length(trim(p_nama)) < 3 or length(p_nama) > 150 then return jsonb_build_object('ok', false, 'error', 'NAMA'); end if;
  if p_jk not in ('Laki-laki', 'Perempuan') then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;
  if p_asal is null or length(trim(p_asal)) = 0 or length(p_asal) > 150 then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;
  if p_tempat is null or length(trim(p_tempat)) < 2 or length(p_tempat) > 100 then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;
  if nullif(trim(p_nip), '') is not null and p_nip !~ '^\d{8,25}$' then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;
  if nullif(trim(p_nuptk), '') is not null and p_nuptk !~ '^\d{16}$' then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;
  if p_tgl is null or p_tgl > current_date or p_tgl < date '1940-01-01' then return jsonb_build_object('ok', false, 'error', 'DATA'); end if;

  -- Batas pendaftaran: maksimal 30 per jam untuk seluruh aplikasi
  if public._jumlah_gagal('daftar', 60) >= 30 then return jsonb_build_object('ok', false, 'error', 'TERLALU_BANYAK'); end if;
  insert into public.percobaan_gagal (kunci) values ('daftar');

  un := to_char(p_tgl, 'DDMMYYYY');
  if exists (select 1 from public.anggota where tanggal_lahir = p_tgl or username = un) then
    return jsonb_build_object('ok', false, 'error', 'ADA');
  end if;
  v_kode := 'REG-' || upper(substr(encode(gen_random_bytes(4), 'hex'), 1, 6));
  insert into public.anggota (kode_anggota, nip_niy, nuptk, nama_lengkap, jenis_kelamin, tempat_lahir, tanggal_lahir,
                              asal_sekolah, jabatan_mgmp, username, password, status)
  values (v_kode, nullif(trim(p_nip), ''), nullif(trim(p_nuptk), ''), regexp_replace(trim(p_nama), '\s+', ' ', 'g'), p_jk,
          regexp_replace(trim(p_tempat), '\s+', ' ', 'g'), p_tgl, trim(p_asal), 'Anggota', un, un, 'Menunggu');
  return jsonb_build_object('ok', true, 'username', un);
exception when unique_violation then
  return jsonb_build_object('ok', false, 'error', 'ADA');
end $$;

-- Pemulihan akun: butuh tanggal lahir DAN tempat lahir yang sama dengan data terdaftar.
create or replace function public.lupa_password(p_tgl date, p_tempat text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare v_tp text; v_n int; r public.anggota; pw text;
begin
  v_tp := regexp_replace(lower(trim(coalesce(p_tempat, ''))), '\s+', ' ', 'g');
  if p_tgl is null or length(v_tp) < 2 or p_tgl > current_date or p_tgl < date '1940-01-01' then
    return jsonb_build_object('ok', false, 'error', 'DATA');
  end if;
  if public._jumlah_gagal('lupa', 10) >= 30 or public._jumlah_gagal('lupa:' || p_tgl::text, 10) >= 5 then
    return jsonb_build_object('ok', false, 'error', 'TERLALU_BANYAK');
  end if;

  select count(*) into v_n from public.anggota
   where tanggal_lahir = p_tgl and regexp_replace(lower(trim(coalesce(tempat_lahir, ''))), '\s+', ' ', 'g') = v_tp;
  if v_n = 0 then
    insert into public.percobaan_gagal (kunci) values ('lupa'), ('lupa:' || p_tgl::text);
    return jsonb_build_object('ok', false, 'error', 'TIDAK_DITEMUKAN');
  end if;
  if v_n > 1 then return jsonb_build_object('ok', false, 'error', 'GANDA'); end if;

  select * into r from public.anggota
   where tanggal_lahir = p_tgl and regexp_replace(lower(trim(coalesce(tempat_lahir, ''))), '\s+', ' ', 'g') = v_tp;
  if r.status = 'Menunggu' then return jsonb_build_object('ok', false, 'error', 'MENUNGGU'); end if;
  if r.status <> 'Aktif'   then return jsonb_build_object('ok', false, 'error', 'NONAKTIF'); end if;

  pw := to_char(p_tgl, 'DDMMYYYY');
  update public.anggota set password = pw where id = r.id;
  delete from public.sesi_anggota where anggota_id = r.id;   -- semua perangkat lama keluar
  return jsonb_build_object('ok', true, 'nama', r.nama_lengkap, 'username', r.username, 'password', pw);
end $$;

-- ---------------------------------------------------------------------
-- 8. ROW LEVEL SECURITY: hanya admin yang boleh langsung ke tabel
-- ---------------------------------------------------------------------
do $$
declare r record; t text;
begin
  -- hapus SEMUA kebijakan lama pada tabel aplikasi (termasuk "akses_penuh_*" dan pendaftaran anon)
  for r in select policyname, tablename from pg_policies
            where schemaname = 'public'
              and tablename in ('pengaturan','anggota','pertemuan','presensi','ketidakhadiran','konten')
  loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;

  foreach t in array array['pengaturan','anggota','pertemuan','presensi','ketidakhadiran','konten'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())',
                   'admin_' || t, t);
  end loop;
end $$;

-- Pengunjung hanya boleh membaca pengaturan (nama, logo, tahun ajaran untuk halaman login)
create policy "publik_baca_pengaturan" on public.pengaturan for select to anon using (true);

revoke all on all tables    in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
grant select on public.pengaturan to anon;
grant select, insert, update, delete on
  public.pengaturan, public.anggota, public.pertemuan, public.presensi, public.ketidakhadiran, public.konten
  to authenticated;
grant usage on schema public to anon, authenticated;

alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on functions from anon;

-- ---------------------------------------------------------------------
-- 9. HAK EKSEKUSI FUNGSI
-- ---------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon, authenticated;

grant execute on function public.login_anggota(text, text)                                   to anon, authenticated;
grant execute on function public.logout_anggota(text)                                        to anon, authenticated;
grant execute on function public.muat_anggota(text)                                          to anon, authenticated;
grant execute on function public.presensi_hadir(text, uuid, double precision, double precision, jsonb, text) to anon, authenticated;
grant execute on function public.simpan_wajah(text, jsonb)                                   to anon, authenticated;
grant execute on function public.ganti_foto(text, text, jsonb)                               to anon, authenticated;
grant execute on function public.ganti_password(text, text, text)                           to anon, authenticated;
grant execute on function public.kirim_ketidakhadiran(text, uuid, text, text)                to anon, authenticated;
grant execute on function public.hapus_ketidakhadiran(text, uuid)                            to anon, authenticated;
grant execute on function public.simpan_konten(text, uuid, text, text, text, int, text, text) to anon, authenticated;
grant execute on function public.hapus_konten(text, uuid)                                    to anon, authenticated;
grant execute on function public.daftar_anggota(text, text, text, text, text, date, text)    to anon, authenticated;
grant execute on function public.lupa_password(date, text)                                   to anon, authenticated;
grant execute on function public.is_admin()                                                  to authenticated;
grant execute on function public.saya_admin()                                                to authenticated;

-- ---------------------------------------------------------------------
-- 10. STORAGE: pengunjung hanya boleh MENAMBAH foto/selfie baru (tanpa timpa/hapus)
-- ---------------------------------------------------------------------
update storage.buckets set public = true where id in ('logo', 'foto-anggota');

do $$
declare r record;
begin
  for r in select policyname from pg_policies
            where schemaname = 'storage' and tablename = 'objects' and policyname like 'mgmp_storage_%'
  loop
    execute format('drop policy %I on storage.objects', r.policyname);
  end loop;
end $$;

create policy "mgmp_storage_admin" on storage.objects for all to authenticated
  using (bucket_id in ('logo', 'foto-anggota') and public.is_admin())
  with check (bucket_id in ('logo', 'foto-anggota') and public.is_admin());

create policy "mgmp_storage_anggota_tambah" on storage.objects for insert to anon
  with check (bucket_id = 'foto-anggota' and name ~ '^(selfie|foto)/[A-Za-z0-9._-]{8,120}$');

notify pgrst, 'reload schema';

-- ---------------------------------------------------------------------
-- PERIKSA: daftar admin saat ini. Pastikan hanya akun Anda yang tampil.
-- ---------------------------------------------------------------------
select u.email as akun_admin from public.admin_users a join auth.users u on u.id = a.user_id order by 1;
