-- ŞAG (oyun içi çağırma uygulaması, 11.12): başvuru, onay, paketler, müsaitlik ve puan.
-- Tekrar çalıştırılabilir.

create table if not exists public.sag_hesaplari (
  oyuncu_id uuid primary key references public.oyuncular (id) on delete cascade,
  durum text not null default 'inceleniyor',
  kiralama_id uuid references public.kiralamalar (id) on delete set null,
  plaka text,
  ad_soyad text not null,
  belgeler jsonb not null,           -- ehliyet, ruhsat, sabıka kaydı (gerçeğine yakın alanlar)
  basvuru_an timestamptz not null default now(),
  onay_an timestamptz not null,      -- inceleme bu anda biter
  paket_turu text,
  paket_bitis timestamptz,
  musait boolean not null default false,
  puan_toplam integer not null default 0,
  puan_sayisi integer not null default 0
);
alter table public.sag_hesaplari drop constraint if exists sag_hesaplari_durum_check;
alter table public.sag_hesaplari add constraint sag_hesaplari_durum_check
  check (durum in ('inceleniyor', 'onayli', 'reddedildi'));
alter table public.sag_hesaplari enable row level security;

-- Yolculuk nereden geldi (korsan | sag) ve ŞAG yolcusunun verdiği puan.
alter table public.yolculuklar add column if not exists kaynak text not null default 'korsan';
alter table public.yolculuklar add column if not exists puan smallint;
