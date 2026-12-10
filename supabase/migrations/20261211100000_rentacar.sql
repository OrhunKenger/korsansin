-- Rent a car: firmalar, şubeler, araba kataloğu ve oyuncunun kiralamaları.
-- Firmalar/şubeler Backend/veri/rentacar.json'dan, katalog Backend/veri/arac_modelleri.csv'den yüklenir.
-- Telefonlar bu tablolara yazmaz; her şey "oyun" sunucu fonksiyonundan.

create table if not exists public.rentacar_firmalari (
  id                 integer primary key,
  ad                 text    not null,
  buyuk              boolean not null,
  renk               text    not null,              -- tabela rengi (#RRGGBB)
  fiyat_carpani      real    not null,              -- büyük ~1,1-1,3, küçük ~0,75-0,95
  korsana_goz_yumar  boolean not null,              -- arabanın korsan işinde kullanılacağını bilerek kiralar
  pay_orani          real    not null,              -- kazançtan pay türünde firmanın yolculuk başına payı
  turler             text[]  not null,              -- {sabit} | {pay} | {sabit,pay}
  yas_araligi        int[]   not null,              -- filodaki arabaların yaşı [en az, en çok]
  filo_araligi       int[]   not null               -- bir günde kaç ilan [en az, en çok]
);
alter table public.rentacar_firmalari enable row level security;

create table if not exists public.rentacar_subeleri (
  id        integer primary key,
  firma_id  integer not null references public.rentacar_firmalari (id),
  ilce      text    not null,
  enlem     double precision not null,
  boylam    double precision not null
);
create index if not exists rentacar_subeleri_firma on public.rentacar_subeleri (firma_id);
alter table public.rentacar_subeleri enable row level security;

-- Araba kataloğu. Değer sunucuda hesaplanır: genel/0-5 yaş/6-15 yaş piyasa fiyatlarından
-- (gecmisi.com.tr, 9 Aralık 2026) yaşa göre düşüş.
create table if not exists public.arac_modelleri (
  id            integer primary key,
  ad            text    not null,     -- oyundaki parodi ad ("Fiyat Egeo")
  kategori      text    not null,     -- ikinci_el | sifir | luks
  sinif         text    not null,     -- ekonomi | orta | luks
  yakit         text    not null,     -- motorin | benzin | lpg | elektrik
  hibrit        boolean not null,
  depo          real    not null,     -- litre; elektrikte batarya kWh
  karma         real    not null,     -- karma tüketim: L/100 km; elektrikte kWh/100 km
  konfor        smallint not null,    -- 1-5
  dayaniklilik  smallint not null,    -- 1-5
  ilk_yil       smallint not null,    -- üretim yılları (Türkiye'de satışta)
  son_yil       smallint not null,
  genel_kurus   bigint  not null,     -- bütün yılların piyasa ortalaması
  p05_kurus     bigint,               -- 0-5 yaş piyasa fiyatı (varsa)
  p615_kurus    bigint                -- 6-15 yaş piyasa fiyatı (varsa)
);
alter table public.arac_modelleri enable row level security;

-- Oyuncunun kiralamaları; aynı anda tek aktif.
create table if not exists public.kiralamalar (
  id            uuid primary key default gen_random_uuid(),
  oyuncu_id     uuid not null references public.oyuncular (id) on delete cascade,
  sube_id       integer not null references public.rentacar_subeleri (id),
  model_id      integer not null references public.arac_modelleri (id),
  model_yili    smallint not null,
  km            integer not null,
  tur           text not null check (tur in ('sabit', 'pay')),
  gunluk_kurus  integer not null,     -- sabit türde gün başı (indirimli); payda 0
  pay_orani     real    not null default 0,
  gun           integer not null,     -- toplam kiralanan oyun günü (uzatmalar dahil)
  yerinde       boolean not null,     -- şubede mi kiralandı, uygulamadan mı
  odenen_kurus  bigint  not null default 0,
  baslangic     timestamptz not null default now(),
  bitis         timestamptz not null, -- gerçek an (oyun günü gerçek dakikaya çevrilmiş)
  durum         text not null default 'aktif' check (durum in ('aktif', 'bitti')),
  bitis_nedeni  text                  -- sure_doldu | degistirildi
);
create unique index if not exists kiralamalar_tek_aktif on public.kiralamalar (oyuncu_id) where durum = 'aktif';
alter table public.kiralamalar enable row level security;
drop policy if exists "oyuncu kendi kiralamasını okur" on public.kiralamalar;
create policy "oyuncu kendi kiralamasını okur" on public.kiralamalar
  for select to authenticated using (oyuncu_id = auth.uid());

-- Hangi ilan kiralandı ("şube|oyun günü|ilan no"): aynı ilan oyuncuya bir daha çıkmaz.
-- gunluk_taban_kurus: indirimsiz gün başı; uzatma bundan hesaplanır.
alter table public.kiralamalar add column if not exists ilan text;
alter table public.kiralamalar add column if not exists gunluk_taban_kurus integer not null default 0;

-- Şubeye gidiş: {sube_id, rota, baslangic_an}. Sürerken yolcu gelmez.
alter table public.oyuncular add column if not exists gidis jsonb;
