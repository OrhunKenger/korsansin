-- Onur, korsan durakları ve çevirme (polis) sistemi (13.12).
-- Duraklar ve çevirme noktası havuzu Backend/araclar/korsan_yukle.py ile doldurulur.

-- Oyuncu: onur (-100..100), ehliyete el konduysa iade anı, günlük durdurulma sayacı,
-- o gün durağın haber verdiği çevirmeler (aynı haber iki kere gelmesin).
alter table public.oyuncular
  add column if not exists onur smallint not null default 0 check (onur between -100 and 100),
  add column if not exists ehliyet_iade_an timestamptz,
  add column if not exists cevirme_gunu integer,
  add column if not exists cevirme_sayisi smallint not null default 0,
  add column if not exists haber_verilenler jsonb not null default '[]'::jsonb;

-- Onurun her değişimi sebebiyle.
create table if not exists public.onur_kayitlari (
  id         bigserial primary key,
  oyuncu_id  uuid not null references public.oyuncular (id) on delete cascade,
  an         timestamptz not null default now(),
  degisim    smallint not null,
  onur       smallint not null,   -- değişimden sonraki onur
  sebep      text not null,       -- kod: acil | dogru | yalan | rusvet | kac ...
  metin      text not null
);
create index if not exists onur_kayitlari_oyuncu on public.onur_kayitlari (oyuncu_id, an desc);
alter table public.onur_kayitlari enable row level security;

-- Ekranın üstünden kayan bildirimler (bir kere gösterilir).
create table if not exists public.bildirimler (
  id         bigserial primary key,
  oyuncu_id  uuid not null references public.oyuncular (id) on delete cascade,
  an         timestamptz not null default now(),
  tur        text not null,       -- mesaj | polis | onur | rentacar | ehliyet | cevirme_sonuc
  gonderen   text not null,
  metin      text not null,
  veri       jsonb,
  goruldu    boolean not null default false
);
create index if not exists bildirimler_gorulmemis on public.bildirimler (oyuncu_id) where not goruldu;
alter table public.bildirimler enable row level security;

-- Korsan durakları: haritada yok, oyuncu İnternet'ten bulur.
create table if not exists public.duraklar (
  id                 integer primary key,
  ad                 text not null,
  ilce               text not null,
  semt               text not null,
  buyukluk           smallint not null check (buyukluk between 1 and 3),
  yogunluk           smallint not null check (yogunluk between 1 and 5),
  guvenilirlik       smallint not null check (guvenilirlik between 1 and 5),
  komisyon           numeric(4, 3) not null,
  kira_gunluk_kurus  integer not null,
  en_az_onur         smallint,
  site               text not null,
  ilan               text not null,
  sahip              jsonb not null   -- {ad, lakap, cinsiyet, yas, memleket, kisilik, gecmis, yuz_no}
);
alter table public.duraklar enable row level security;

-- Durak üyeliği: oyuncunun aynı anda tek aktif üyeliği olur.
create table if not exists public.durak_uyelikleri (
  id             uuid primary key default gen_random_uuid(),
  oyuncu_id      uuid not null references public.oyuncular (id) on delete cascade,
  durak_id       integer not null references public.duraklar (id),
  periyot        text not null,   -- gunluk | haftalik | aylik
  baslangic      timestamptz not null,
  bitis          timestamptz not null,
  odenen_kurus   integer not null default 0,
  durum          text not null default 'aktif' check (durum in ('aktif', 'bitti', 'ayrildi')),
  uyari_gitti    boolean not null default false
);
create unique index if not exists durak_uyelikleri_tek_aktif on public.durak_uyelikleri (oyuncu_id)
  where durum = 'aktif';
alter table public.durak_uyelikleri enable row level security;

-- Durak sahipleriyle mesajlaşma.
create table if not exists public.mesajlar (
  id         bigserial primary key,
  oyuncu_id  uuid not null references public.oyuncular (id) on delete cascade,
  durak_id   integer not null references public.duraklar (id),
  an         timestamptz not null default now(),
  kimden     text not null check (kimden in ('sahip', 'oyuncu')),
  metin      text not null,
  okundu     boolean not null default false
);
create index if not exists mesajlar_dizi on public.mesajlar (oyuncu_id, durak_id, id);
alter table public.mesajlar enable row level security;

-- Polisin yol kontrolü kurabileceği, yola oturtulmuş noktalar (her gün bunlardan seçilir).
create table if not exists public.cevirme_noktalari (
  id      integer primary key,
  tur     text not null,   -- kopru | gise | anayol | havalimani | sokak
  ad      text not null,
  ilce    text not null,
  enlem   double precision not null,
  boylam  double precision not null
);
alter table public.cevirme_noktalari enable row level security;

-- Sonradan gelen cezalar (kaçarken plakası not alınan oyuncuya rent a car üzerinden).
create table if not exists public.cezalar (
  id           bigserial primary key,
  oyuncu_id    uuid not null references public.oyuncular (id) on delete cascade,
  vade_an      timestamptz not null,
  tutar_kurus  integer not null,
  sebep        text not null,
  islendi      boolean not null default false
);
create index if not exists cezalar_bekleyen on public.cezalar (oyuncu_id) where not islendi;
alter table public.cezalar enable row level security;

-- Yolculuk: çevirme geçişleri ve durdurma, durak ve komisyon, acil hasta.
alter table public.yolculuklar
  add column if not exists cevirme jsonb,
  add column if not exists durak_id integer,
  add column if not exists durak_payi_kurus integer not null default 0,
  add column if not exists acil boolean not null default false;

-- Tek aktif yolculuk: polisin durdurduğu yolculuk da aktiftir.
drop index if exists public.yolculuklar_tek_aktif;
create unique index yolculuklar_tek_aktif on public.yolculuklar (oyuncu_id)
  where durum in ('teklif', 'yolcuya_gidiliyor', 'yolcu_arabada', 'goturuluyor', 'durduruldu', 'varildi');
