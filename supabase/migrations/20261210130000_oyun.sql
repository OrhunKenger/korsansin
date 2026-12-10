-- İlk oynanabilir döngü: ayarlar, yerler, oyuncular, yolculuklar.
-- Telefonlar sadece kendi satırlarını OKUR; bütün yazmalar "oyun" sunucu fonksiyonundan (service role).

-- Bütün ayarlanabilir değerler (tek satır). Boş anahtar = koddaki varsayılan.
create table if not exists public.ayarlar (
  id    smallint primary key default 1 check (id = 1),
  deger jsonb    not null default '{}'::jsonb
);
insert into public.ayarlar (id) values (1) on conflict do nothing;
alter table public.ayarlar enable row level security;

-- Haritadaki yerler (yerler.geojson'dan yüklenir). Yolculuklar bunlar arasında.
create table if not exists public.yerler (
  id     serial primary key,
  ad     text   not null,
  tur    text   not null,
  enlem  double precision not null,
  boylam double precision not null
);
create index if not exists yerler_tur on public.yerler (tur);
alter table public.yerler enable row level security;

create table if not exists public.oyuncular (
  id                 uuid primary key references auth.users (id) on delete cascade,
  baslangic          timestamptz not null default now(),  -- oyun saati buna göre akar
  para_kurus         bigint      not null,
  arac_enlem         double precision not null,
  arac_boylam        double precision not null,
  sonraki_teklif_an  timestamptz not null default now()   -- bu andan önce yeni yolcu gelmez
);
alter table public.oyuncular enable row level security;
create policy "oyuncu kendini okur" on public.oyuncular
  for select to authenticated using (id = auth.uid());

create table if not exists public.yolculuklar (
  id             uuid primary key default gen_random_uuid(),
  oyuncu_id      uuid not null references public.oyuncular (id) on delete cascade,
  durum          text not null,
  yolcu_adi      text not null,
  alis           jsonb not null,  -- {ad, tur, enlem, boylam}
  varis          jsonb not null,
  alisa_rota     jsonb not null,  -- {noktalar: [[enlem, boylam]...], sureler: [oyun dk...], mesafe_m, sure_dk}
  yolculuk_rota  jsonb not null,
  ucret_kurus    integer not null,
  teklif_an      timestamptz not null default now(),
  teklif_bitis   timestamptz not null,   -- cevap verilmezse düşer
  kabul_an       timestamptz,            -- araba yolcuya doğru yola çıktı
  alis_an        timestamptz,            -- yolcu alındı, varışa yola çıkıldı
  odeme_an       timestamptz,
  gecmis         jsonb not null default '[]'::jsonb  -- [{durum, an}]
);
-- Bir oyuncunun aynı anda tek aktif yolculuğu olur.
create unique index if not exists yolculuklar_tek_aktif on public.yolculuklar (oyuncu_id)
  where durum in ('teklif', 'yolcuya_gidiliyor', 'yolcu_arabada', 'goturuluyor', 'varildi');
create index if not exists yolculuklar_oyuncu on public.yolculuklar (oyuncu_id, teklif_an desc);
alter table public.yolculuklar enable row level security;
create policy "oyuncu kendi yolculuğunu okur" on public.yolculuklar
  for select to authenticated using (oyuncu_id = auth.uid());
