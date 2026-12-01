-- =====================================================================
-- Keep video backgrounds on saved designs (user_designs).
-- Without this column a saved video design comes back as its poster image.
-- Run once in Supabase SQL Editor.
-- =====================================================================
begin;

alter table public.user_designs
  add column if not exists video_path text;

commit;
