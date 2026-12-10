-- Tek seferlik göç: rent a car'dan önce başlamış oyuncular arabasız kalmasın.
-- Aktif kiralaması olmayan her oyuncuya en yakın şubeden 30 oyun günlük (gerçekte 12 saat) bedava
-- Egeo kiralaması verilir. Uzatma fiyatı 1.500 TL/gün üstünden hesaplanır.
insert into public.kiralamalar
  (oyuncu_id, sube_id, model_id, model_yili, km, tur, gunluk_kurus, gunluk_taban_kurus, pay_orani, gun,
   yerinde, odenen_kurus, baslangic, bitis, ilan)
select o.id,
       (select s.id from public.rentacar_subeleri s
        order by (s.enlem - o.arac_enlem) ^ 2 + (s.boylam - o.arac_boylam) ^ 2 limit 1),
       1, 2023, 60000, 'sabit', 0, 150000, 0, 30, true, 0, now(), now() + interval '720 minutes', 'goc'
from public.oyuncular o
where not exists (select 1 from public.kiralamalar k where k.oyuncu_id = o.id and k.durum = 'aktif');
