-- =====================================================================
-- Migrasi: fitur "Buat Akun" (pendaftaran mandiri anggota) - Portal MGMP
-- Jalankan SEKALI di Supabase -> SQL Editor, SEBELUM men-deploy index.html baru.
-- Aman dijalankan ulang. Tidak mengubah data yang sudah ada.
-- =====================================================================

-- 1. Kolom status akun. Semua anggota lama otomatis 'Aktif'.
alter table public.anggota
  add column if not exists status text not null default 'Aktif';

alter table public.anggota drop constraint if exists anggota_status_check;
alter table public.anggota
  add constraint anggota_status_check check (status in ('Aktif', 'Menunggu', 'Nonaktif'));

create index if not exists anggota_status_idx on public.anggota (status);

-- 2. Pendaftaran mandiri kini dilakukan lewat fungsi server daftar_anggota()
--    (dibuat oleh migrasi-keamanan-server.sql). Pengunjung TIDAK diberi akses INSERT langsung
--    ke tabel anggota, supaya tidak bisa memilih status 'Aktif' sendiri.
alter table public.anggota enable row level security;
drop policy if exists "Pendaftaran mandiri anggota" on public.anggota;

-- 2b. Tolak pendaftaran mandiri jika tanggal lahir sudah terdaftar (pelindung di database).
--     Hanya berlaku untuk INSERT berstatus 'Menunggu' (pendaftaran mandiri). Penambahan oleh admin,
--     impor Excel, dan data lama yang kebetulan sama tidak terpengaruh.
create index if not exists anggota_tanggal_lahir_idx on public.anggota (tanggal_lahir);

create or replace function public.tolak_pendaftaran_ganda()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'Menunggu' and new.tanggal_lahir is not null
     and exists (select 1 from public.anggota a where a.tanggal_lahir = new.tanggal_lahir) then
    raise exception 'AKUN_SUDAH_ADA' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_tolak_pendaftaran_ganda on public.anggota;
create trigger trg_tolak_pendaftaran_ganda
  before insert on public.anggota
  for each row execute function public.tolak_pendaftaran_ganda();

-- 3. Lanjutkan dengan menjalankan migrasi-keamanan-server.sql (mengunci semua tabel dari pengunjung).
