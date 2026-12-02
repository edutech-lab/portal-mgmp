-- =====================================================================
-- MIGRASI: TAUTAN MEDIA SOSIAL & GALERI DOKUMENTASI (Portal MGMP v28)
-- Jalankan di Supabase > SQL Editor > New query > Run.
-- Aman dijalankan berulang kali (idempotent). Data lama tidak berubah.
-- =====================================================================

alter table public.pengaturan
  add column if not exists link_youtube             text,
  add column if not exists link_tiktok              text,
  add column if not exists link_instagram           text,
  add column if not exists link_galeri_dokumentasi  text;

-- Hanya tautan http/https yang boleh disimpan (atau kosong).
alter table public.pengaturan drop constraint if exists pengaturan_link_http_chk;
alter table public.pengaturan add constraint pengaturan_link_http_chk check (
      (link_youtube            is null or link_youtube            ~* '^https?://')
  and (link_tiktok             is null or link_tiktok             ~* '^https?://')
  and (link_instagram          is null or link_instagram          ~* '^https?://')
  and (link_galeri_dokumentasi is null or link_galeri_dokumentasi ~* '^https?://')
);

-- Muat ulang skema API agar kolom baru langsung dikenali.
notify pgrst, 'reload schema';
