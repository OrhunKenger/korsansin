-- Birden fazla kiralama (10.12 kararı): oyuncu aynı anda birden fazla araba kiralar.
-- Her aktif kiralamayı biri kullanır:
--   oyuncu: oyuncunun kendisi sürer (konum, yakıt ve gidiş oyuncular tablosunda, eskisi gibi);
--   sofor:  şoför sürer; konum, yakıt ve sıradaki iş zamanı bu satırda;
--   bos:    boşta bekler; konumu ve yakıtı bu satırda.
-- Tekrar çalıştırılabilir.

drop index if exists public.kiralamalar_tek_aktif;

alter table public.kiralamalar add column if not exists kullanan text not null default 'oyuncu';
alter table public.kiralamalar drop constraint if exists kiralamalar_kullanan_check;
alter table public.kiralamalar add constraint kiralamalar_kullanan_check
  check (kullanan in ('oyuncu', 'sofor', 'bos'));
alter table public.kiralamalar add column if not exists sofor_id uuid;
alter table public.kiralamalar add column if not exists enlem double precision;
alter table public.kiralamalar add column if not exists boylam double precision;
alter table public.kiralamalar add column if not exists yakit_l double precision;
alter table public.kiralamalar add column if not exists sonraki_is_an timestamptz;

-- Oyuncunun aynı anda sürdüğü tek araba olur.
create unique index if not exists kiralamalar_tek_surulen on public.kiralamalar (oyuncu_id)
  where durum = 'aktif' and kullanan = 'oyuncu';
create index if not exists kiralamalar_aktif on public.kiralamalar (oyuncu_id) where durum = 'aktif';

-- Göç: mevcut aktif kiralamaları oyuncunun kendisi sürüyor (varsayılan zaten 'oyuncu').
update public.kiralamalar set kullanan = 'oyuncu' where durum = 'aktif' and kullanan is null;
