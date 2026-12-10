Gece yüz görevi (Korsansın oyunu): Gemini'de BİR şoför yüzü üret, indir, oyuna yükle. Kimseye soru sorma, onay bekleme; bitince tek satır sonuç yaz.

Klasör: C:\Users\sinak\Desktop\Korsansın\Backend\araclar\yuz_otomasyonu (komutları burada çalıştır).

1. `py -3.11 sira.py` çalıştır. Çıktı JSON. "dur": true ise "DURDU: <neden>" yaz ve bitir.
   Aksi halde slot, cinsiyet, yas_araligi, dosya_adi, ham_klasor ve kacinilacak listesini al.

2. Yüzü tarif et: yas_araligi içinde rastgele bir yaş seç. Saç, sakal/bıyık, gözlük, ten, yüz şekli, kıyafet
   ve ifadeyi "kacinilacak" listesindekilerden belirgin biçimde farklı seç. İstanbul'da taksicilik yapan
   sıradan, gerçekçi biri olsun (model gibi değil). Kadınlarda başörtülü ya da başörtüsüz olabilir.
   İngilizce prompt şu kalıpta olsun:
   "Create an image: photorealistic head-and-shoulders portrait of a <yaş>-year-old Turkish <man/woman> who works
   as a taxi driver in Istanbul, <saç>, <yüz kılı / makyaj>, <ifade>, wearing <kıyafet>, looking straight at the
   camera, soft natural window light, plain light grey studio background, square 1:1 format, sharp focus, no text,
   no watermark."

3. Ekranı winuse araçlarıyla kullan (önce ekran görüntüsü al):
   - Chrome açık değilse görev çubuğundan aç. Yeni sekmede gemini.google.com/app adresine git.
   - Sol üstteki "Yeni sohbet"e tıkla, alttaki yazı kutusuna tıkla, promptu yaz, Enter'a bas.
   - Görsel çıkana kadar 10'ar saniye bekle ve ekran görüntüsüyle bak (genelde 30-60 sn). 4 dakikayı geçerse
     sayfayı F5 ile yenile ve promptu bir kez daha gönder; yine olmazsa "HATA: görsel üretilmedi" yaz ve bitir.
   - Görselin sağ üstündeki indirme (aşağı ok) tuşuna tıkla, 6 saniye bekle.
   - Görselde yazı, filigran, birden fazla kişi ya da bozuk yüz varsa indirme; promptu bir kez yeniden gönder.

4. İnen dosyayı taşı: `py -3.11 tasi.py <dosya_adi>` (İndirilenler'e kendin dokunma).
   "HATA" derse 5 saniye bekleyip bir kez daha dene; yine olmazsa "HATA: indirilmedi" yaz ve bitir.

5. `py -3.11 yukle.py` çalıştır, sonra `py -3.11 sira.py kaydet <slot> "<Türkçe kısa tarif: yaş, saç, yüz kılı, kıyafet>"`.

6. Gemini sekmesini kapat (ctrl+w). Son satır: "TAMAM: <slot> <tarif>".

Kurallar: sadece bu işi yap; Gemini dışında hiçbir siteye, dosyaya ya da uygulamaya dokunma. Bir şey beklenmedik
görünürse (giriş istenirse, uyarı çıkarsa) hiçbir şeye tıklamadan "HATA: <ne gördün>" yaz ve bitir.
