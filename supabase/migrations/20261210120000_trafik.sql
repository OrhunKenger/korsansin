-- İBB "Saatlik Trafik Yoğunluk" verisinden çıkarılan tipik trafik tablosu.
-- Her ~1 km'lik kare (geohash6) × mevsim × haftanın günü × saat için tipik hız.
-- Telefonlar okumaz/yazmaz (RLS açık, kural yok); sadece sunucu fonksiyonları kullanır.
create table if not exists public.trafik (
  geohash     text     not null,
  mevsim      text     not null check (mevsim in ('kis', 'yaz')),
  gun         smallint not null check (gun between 0 and 6),   -- 0 = pazartesi
  saat        smallint not null check (saat between 0 and 23),
  hiz         real     not null,  -- km/s, tipik (ortalama)
  serbest_hiz real     not null,  -- km/s, o karenin boş yol hızı (90. yüzdelik)
  primary key (geohash, mevsim, gun, saat)
);
alter table public.trafik enable row level security;
