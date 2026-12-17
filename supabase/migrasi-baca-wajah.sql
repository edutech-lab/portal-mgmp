-- Saklar baca ID wajah saat presensi (aman dijalankan berulang).
alter table public.pengaturan add column if not exists baca_wajah boolean not null default true;
notify pgrst, 'reload schema';
