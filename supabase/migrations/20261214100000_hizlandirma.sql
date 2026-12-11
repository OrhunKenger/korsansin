-- 2x hızlandırma (10.12 kararı): jeton ve oyuncunun sanal saati.
-- Sanal şimdi = gerçek şimdi + hiz_birikim_ms + son hızlandırmanın (hiz_baslangic..hiz_bitis) eklediği süre.
alter table public.oyuncular
  add column if not exists jeton          integer not null default 10 check (jeton >= 0),
  add column if not exists hiz_baslangic  timestamptz,
  add column if not exists hiz_bitis      timestamptz,
  add column if not exists hiz_carpan     real not null default 1,
  add column if not exists hiz_birikim_ms bigint not null default 0;
