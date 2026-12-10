-- Şoförler, iş ilanları, şoför yolculukları, gün defteri ve yüz havuzu (10.12 kararları).
-- Telefonlar kendi satırlarını OKUR; bütün yazmalar "oyun" fonksiyonundan. Tekrar çalıştırılabilir.

-- Gün sonu raporu: son kapanan günün şoför kırılımı (telefon bir kere gösterir).
alter table public.oyuncular add column if not exists gun_raporu jsonb;

-- Yüz havuzu: her gün otomasyonla eklenir (Backend/araclar/yuz_otomasyonu). Dosyalar "yuzler" kovasında.
create table if not exists public.yuzler (
  id        serial primary key,
  cinsiyet  text not null check (cinsiyet in ('erkek', 'kadin')),
  yas_bandi text not null check (yas_bandi in ('genc', 'orta', 'yasli')),
  dosya     text not null unique,
  eklenme   timestamptz not null default now()
);
alter table public.yuzler enable row level security;
drop policy if exists "herkes yüzleri okur" on public.yuzler;
create policy "herkes yüzleri okur" on public.yuzler for select to authenticated using (true);

insert into storage.buckets (id, name, public) values ('yuzler', 'yuzler', true) on conflict (id) do nothing;

-- Oyuncunun işe aldığı şoförler. CV'si adayın tohumundan bir kere üretilip buraya yazılır.
create table if not exists public.soforler (
  id              uuid primary key default gen_random_uuid(),
  oyuncu_id       uuid not null references public.oyuncular (id) on delete cascade,
  kaynak          text not null,  -- aday anahtarı: "g|<oyun günü>|<no>" (liste) ya da "i|<ilan id>|<no>" (başvuru)
  ad              text not null,
  yas             smallint not null,
  cinsiyet        text not null,
  yuz_id          integer references public.yuzler (id),
  deneyim         smallint not null,  -- CV'de yazan
  deneyim_gercek  smallint not null,
  is_turu         text not null check (is_turu in ('maas', 'ortak')),
  maas_kurus      integer not null default 0,  -- maaşlıda günlük
  ozellikler      text[] not null,  -- hepsi
  acik_ozellikler text[] not null,  -- oyuncunun gördükleri (gizliler ortaya çıktıkça eklenir)
  cebe_orani      real not null default 0,
  durum           text not null default 'bekliyor' check (durum in ('calisiyor', 'bekliyor', 'ayrildi')),
  kiralama_id     uuid references public.kiralamalar (id),
  ise_baslama     timestamptz not null default now(),
  ise_baslama_gunu integer not null,
  son_kapanan_gun integer not null,  -- defteri kapanan son oyun günü
  son_zam_gunu    integer not null,
  zam_istegi_kurus integer,          -- bekleyen zam isteği: istenen yeni günlük maaş
  zam_istegi_gunu integer,
  ayrilma_gunu    integer,
  ayrilma_nedeni  text,              -- cikarildi | maas_odenmedi | zam_reddedildi
  unique (oyuncu_id, kaynak)
);
create index if not exists soforler_oyuncu on public.soforler (oyuncu_id) where durum <> 'ayrildi';
alter table public.soforler enable row level security;
drop policy if exists "oyuncu kendi şoförlerini okur" on public.soforler;
create policy "oyuncu kendi şoförlerini okur" on public.soforler
  for select to authenticated using (oyuncu_id = auth.uid());

do $$ begin
  alter table public.kiralamalar add constraint kiralamalar_sofor_fk
    foreign key (sofor_id) references public.soforler (id) on delete set null;
exception when duplicate_object then null; end $$;

-- İş ilanları: 1 oyun günü yayında; başvurular ilan tohumundan üretilir.
create table if not exists public.is_ilanlari (
  id         uuid primary key default gen_random_uuid(),
  oyuncu_id  uuid not null references public.oyuncular (id) on delete cascade,
  is_turu    text not null check (is_turu in ('maas', 'ortak')),
  maas_kurus integer not null default 0,
  baslangic  timestamptz not null default now(),
  bitis      timestamptz not null
);
create index if not exists is_ilanlari_oyuncu on public.is_ilanlari (oyuncu_id, baslangic desc);
alter table public.is_ilanlari enable row level security;
drop policy if exists "oyuncu kendi ilanlarını okur" on public.is_ilanlari;
create policy "oyuncu kendi ilanlarını okur" on public.is_ilanlari
  for select to authenticated using (oyuncu_id = auth.uid());

-- Şoförlü arabanın yolculukları: zaman çizelgesi önceden hesaplanır, bitince işlenir.
create table if not exists public.sofor_yolculuklari (
  id            uuid primary key default gen_random_uuid(),
  oyuncu_id     uuid not null references public.oyuncular (id) on delete cascade,
  sofor_id      uuid not null references public.soforler (id) on delete cascade,
  kiralama_id   uuid not null references public.kiralamalar (id) on delete cascade,
  yolcu_adi     text not null,
  alis          jsonb not null,
  varis         jsonb not null,
  alisa_rota    jsonb not null,
  yolculuk_rota jsonb not null,
  ucret_kurus   integer not null,
  baslangic_an  timestamptz not null,  -- yolcuya doğru yola çıkış
  alis_an       timestamptz not null,
  bitis_an      timestamptz not null,
  islendi       boolean not null default false,
  sonuc         jsonb                  -- {teslim, bahsis, cebe, ceza, hasar, kavga, kandirildi, firma_payi, yakit_tl}
);
-- Bir arabanın aynı anda tek işlenmemiş yolculuğu olur.
create unique index if not exists sofor_yolculuklari_tek on public.sofor_yolculuklari (kiralama_id)
  where not islendi;
create index if not exists sofor_yolculuklari_sofor on public.sofor_yolculuklari (sofor_id, bitis_an desc);
alter table public.sofor_yolculuklari enable row level security;
drop policy if exists "oyuncu kendi şoför yolculuklarını okur" on public.sofor_yolculuklari;
create policy "oyuncu kendi şoför yolculuklarını okur" on public.sofor_yolculuklari
  for select to authenticated using (oyuncu_id = auth.uid());

-- Gün defteri: şoför başına oyun günü. Kapanınca paylar yazılır.
create table if not exists public.sofor_gunleri (
  sofor_id    uuid not null references public.soforler (id) on delete cascade,
  gun         integer not null,
  oyuncu_id   uuid not null references public.oyuncular (id) on delete cascade,
  kiralama_id uuid,
  yolculuk    integer not null default 0,
  gelir       bigint  not null default 0,  -- teslim edilen (ücret + bahşiş − cebe atılan)
  bahsis      bigint  not null default 0,
  cebe        bigint  not null default 0,
  yakit       bigint  not null default 0,
  hasar       bigint  not null default 0,
  ceza        bigint  not null default 0,
  firma_payi  bigint  not null default 0,
  kira        bigint  not null default 0,
  kavga       integer not null default 0,
  kaza        integer not null default 0,
  maas        bigint  not null default 0,
  oyuncu_payi bigint,
  sofor_payi  bigint,
  kapandi     boolean not null default false,
  primary key (sofor_id, gun)
);
alter table public.sofor_gunleri enable row level security;
drop policy if exists "oyuncu kendi defterini okur" on public.sofor_gunleri;
create policy "oyuncu kendi defterini okur" on public.sofor_gunleri
  for select to authenticated using (oyuncu_id = auth.uid());

-- Deftere ekleme (aynı anda gelen iki istek birbirini ezmesin): satirlar = [{gun, yolculuk, gelir, ...}],
-- her gün en fazla bir kere. Kapanmış güne eklenmez.
drop function if exists public.defter_ekle(uuid, integer, uuid, uuid, jsonb);
create or replace function public.defter_ekle(sofor_ uuid, oyuncu_ uuid, kiralama_ uuid, satirlar jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.sofor_gunleri as g (sofor_id, gun, oyuncu_id, kiralama_id, yolculuk, gelir, bahsis, cebe,
    yakit, hasar, ceza, firma_payi, kavga, kaza)
  select sofor_, d.gun, oyuncu_, kiralama_, coalesce(d.yolculuk, 0), coalesce(d.gelir, 0), coalesce(d.bahsis, 0),
    coalesce(d.cebe, 0), coalesce(d.yakit, 0), coalesce(d.hasar, 0), coalesce(d.ceza, 0),
    coalesce(d.firma_payi, 0), coalesce(d.kavga, 0), coalesce(d.kaza, 0)
  from jsonb_to_recordset(satirlar) as d(gun integer, yolculuk integer, gelir bigint, bahsis bigint, cebe bigint,
    yakit bigint, hasar bigint, ceza bigint, firma_payi bigint, kavga integer, kaza integer)
  on conflict (sofor_id, gun) do update set
    kiralama_id = coalesce(excluded.kiralama_id, g.kiralama_id),
    yolculuk = g.yolculuk + excluded.yolculuk, gelir = g.gelir + excluded.gelir,
    bahsis = g.bahsis + excluded.bahsis, cebe = g.cebe + excluded.cebe, yakit = g.yakit + excluded.yakit,
    hasar = g.hasar + excluded.hasar, ceza = g.ceza + excluded.ceza,
    firma_payi = g.firma_payi + excluded.firma_payi, kavga = g.kavga + excluded.kavga,
    kaza = g.kaza + excluded.kaza
  where not g.kapandi;
$$;
revoke all on function public.defter_ekle(uuid, uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.defter_ekle(uuid, uuid, uuid, jsonb) to service_role;

-- Paraya ekleme/çıkarma (yarışsız); yeni parayı döner.
create or replace function public.para_ekle(oyuncu_ uuid, tutar bigint) returns bigint
  language sql security definer set search_path = public as $$
  update public.oyuncular set para_kurus = para_kurus + tutar where id = oyuncu_ returning para_kurus;
$$;
revoke all on function public.para_ekle(uuid, bigint) from public, anon, authenticated;
grant execute on function public.para_ekle(uuid, bigint) to service_role;
