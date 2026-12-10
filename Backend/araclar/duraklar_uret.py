"""Korsan durakları: her ilçede yolcu yoğunluğuna göre 1-4 durak, her birinin sahibi ayrı bir karakter.

Duraklar haritada yok; oyuncu telefondaki İnternet'ten (Bulsana) bulur, Mesajlar'dan sahibiyle konuşur.
Üretim tohumlu: aynı betik hep aynı durakları verir. Çıktı: veri/duraklar.json
(yükleme: araclar/korsan_yukle.py).

Parametreler (oyun etkisi supabase/functions/oyun/durak.ts):
  buyukluk 1-3      çevirmelerin ne kadarını bilir
  yogunluk 1-5      yolcu ne sıklıkla yönlendirilir
  guvenilirlik 1-5  bildiği çevirmeyi haber vermeyi ne kadar unutmaz
  komisyon          korsan yolculuk ücretinden durağın payı
  kira_gunluk_kurus günlük kira (haftalık, aylık ayardaki çarpanla)
  en_az_onur        sahibin kabul ettiği en düşük onur (yoksa herkesi alır)

Kullanım: python -I araclar/duraklar_uret.py
"""

import csv
import sys
import json
import random
from pathlib import Path

VERI = Path(__file__).parent.parent / "veri"

SEMTLER = {
    "Beyoğlu": ["Taksim", "Tarlabaşı", "Kasımpaşa", "Karaköy", "Cihangir"],
    "Beşiktaş": ["Barbaros", "Ortaköy", "Levent", "Etiler", "Balmumcu"],
    "Fatih": ["Aksaray", "Sirkeci", "Vatan", "Fındıkzade", "Eminönü"],
    "Kadıköy": ["Rıhtım", "Bostancı", "Kozyatağı", "Fikirtepe", "Acıbadem"],
    "Kartal": ["Yakacık", "Soğanlık", "Kartal Meydan", "Atalar"],
    "Küçükçekmece": ["Cennet", "Halkalı", "Sefaköy", "Atakent"],
    "Pendik": ["Kaynarca", "Kurtköy", "Pendik Sahil", "Güzelyalı"],
    "Ümraniye": ["Ümraniye Çarşı", "Dudullu", "Tepeüstü", "Şerifali"],
    "Üsküdar": ["Üsküdar Meydan", "Altunizade", "Ünalan", "Bağlarbaşı"],
    "Ataşehir": ["Kayışdağı", "İçerenköy", "Ferhatpaşa"],
    "Bahçelievler": ["Yenibosna", "Şirinevler", "Kocasinan"],
    "Bağcılar": ["Güneşli", "Mahmutbey", "Kirazlı"],
    "Başakşehir": ["Kayaşehir", "Bahçeşehir", "İkitelli"],
    "Esenyurt": ["Esenyurt Meydan", "Kıraç", "Saadetdere"],
    "Eyüpsultan": ["Alibeyköy", "Göktürk", "Eyüp Meydan"],
    "Maltepe": ["Zümrütevler", "Altayçeşme", "Maltepe Sahil"],
    "Sarıyer": ["Maslak", "İstinye", "Tarabya"],
    "Şişli": ["Mecidiyeköy", "Osmanbey", "Bomonti"],
    "Avcılar": ["Avcılar Meydan", "Ambarlı", "Denizköşkler"],
    "Bakırköy": ["İncirli", "Ataköy", "Osmaniye"],
    "Esenler": ["Esenler Otogar", "Menderes", "Oruç Reis"],
    "Gaziosmanpaşa": ["Gaziosmanpaşa Meydan", "Karayolları", "Yıldıztabya"],
    "Kâğıthane": ["Çağlayan", "Seyrantepe", "Gültepe"],
    "Sultangazi": ["Cebeci", "Habibler", "50. Yıl"],
    "Zeytinburnu": ["Merkezefendi", "Kazlıçeşme", "Topkapı"],
    "Arnavutköy": ["Hadımköy", "Bolluca"],
    "Bayrampaşa": ["Kocatepe", "Yıldırım"],
    "Beylikdüzü": ["Cumhuriyet", "Yakuplu"],
    "Büyükçekmece": ["Mimarsinan", "Kumburgaz"],
    "Güngören": ["Merter", "Tozkoparan"],
    "Sancaktepe": ["Samandıra", "Sarıgazi"],
    "Tuzla": ["İçmeler", "Aydınlı"],
    "Beykoz": ["Kavacık"],
    "Silivri": ["Silivri Çarşı"],
    "Sultanbeyli": ["Battalgazi"],
    "Çatalca": ["Çatalca Merkez"],
    "Çekmeköy": ["Taşdelen"],
    "Şile": ["Şile Merkez"],
    # Adalar'da araba yok: durak da yok.
}
SAYI = {5: 4, 4: 3, 3: 3, 2: 2, 1: 1}

ERKEK = ["Hüseyin", "Mehmet", "Ahmet", "Ali", "Mustafa", "Hasan", "İsmail", "Osman", "Kemal", "Rıza",
         "Cemal", "Nuri", "Sabri", "Halil", "Ramazan", "Yaşar", "Recep", "Şükrü", "Bayram", "Ferhat",
         "Erol", "Cengiz", "Selahattin", "Nihat", "Turgut", "Zeki", "Haydar", "İrfan", "Metin", "Kenan",
         "Orhan", "Necati", "Remzi", "Sadık", "Tahsin", "Vedat"]
KADIN = ["Hatice", "Ayten", "Gülten", "Nermin", "Sevim", "Songül"]
SOYAD = ["Yılmaz", "Kaya", "Demir", "Şahin", "Çelik", "Yıldız", "Öztürk", "Aydın", "Özdemir", "Arslan",
         "Doğan", "Kılıç", "Aslan", "Çetin", "Kara", "Koç", "Kurt", "Özkan", "Şimşek", "Polat", "Korkmaz",
         "Erdem", "Güneş", "Aksoy", "Tekin", "Bulut", "Avcı", "Tunç", "Karakaya", "Yavuz", "Akgül", "Bozkurt"]
# (il, -lı eki almış hâli, ağırlık): İstanbul'a en çok göç veren iller öne çıkar.
MEMLEKET = [
    ("Sivas", "Sivaslı", 9), ("Kastamonu", "Kastamonulu", 7), ("Giresun", "Giresunlu", 6),
    ("Trabzon", "Trabzonlu", 6), ("Ordu", "Ordulu", 6), ("Tokat", "Tokatlı", 5), ("Samsun", "Samsunlu", 5),
    ("Malatya", "Malatyalı", 5), ("Erzurum", "Erzurumlu", 5), ("Kars", "Karslı", 4), ("Rize", "Rizeli", 4),
    ("Sinop", "Sinoplu", 3), ("Çorum", "Çorumlu", 4), ("Yozgat", "Yozgatlı", 3), ("Bingöl", "Bingöllü", 2),
    ("Diyarbakır", "Diyarbakırlı", 4), ("Mardin", "Mardinli", 3), ("Adıyaman", "Adıyamanlı", 3),
    ("Erzincan", "Erzincanlı", 3), ("Gümüşhane", "Gümüşhaneli", 3), ("Artvin", "Artvinli", 2),
    ("Bayburt", "Bayburtlu", 2), ("Kayseri", "Kayserili", 2), ("Konya", "Konyalı", 2), ("Muş", "Muşlu", 2),
    ("Ağrı", "Ağrılı", 2), ("Van", "Vanlı", 2), ("Çankırı", "Çankırılı", 2), ("Zonguldak", "Zonguldaklı", 2),
    ("Amasya", "Amasyalı", 2), ("Bartın", "Bartınlı", 1), ("İstanbul", "İstanbullu", 4),
]
KISILIK = {  # kişilik: güvenilirlik eğilimi
    "babacan": 1, "sert": 0, "kurnaz": -1, "şakacı": 0, "sakin": 1, "geveze": 0,
}
ISLER = ["minibüs şoförü", "otogar komisyoncusu", "kamyon şoförü", "servis şoförü", "inşaat işçisi",
         "seyyar satıcı", "fabrika işçisi", "otopark işletmecisi", "lokantacı", "taksi şoförü"]


def secim(r: random.Random, liste):
    toplam = sum(x[-1] for x in liste)
    x = r.random() * toplam
    for o in liste:
        x -= o[-1]
        if x <= 0:
            return o
    return liste[-1]


def ascii_ad(s: str) -> str:
    t = str.maketrans("çğıöşüÇĞİÖŞÜ", "cgiosuCGIOSU")
    return "".join(c for c in s.translate(t).lower() if c.isalnum())


def gecmis_uret(r: random.Random, memleket: str, semt: str, yas: int) -> str:
    gelis = max(1975, 2026 - yas + r.randint(17, 25))
    kurulus = r.randint(max(gelis + 4, 1995), 2023)
    is_ = r.choice(ISLER)
    kaliplar = [
        f"Memleketi {memleket}. {gelis} yılında İstanbul'a geldi, yıllarca {is_} olarak çalıştı. "
        f"{kurulus} yılında bu durağı kurdu.",
        f"{gelis} yılından beri {semt} civarında. Önce {is_} oldu, {kurulus} yılında kendi durağını açtı. "
        f"Bölgede herkes tanır.",
        f"Durağı {kurulus} yılında babasından devraldı. {semt} sokaklarını avucunun içi gibi bilir.",
        f"Eskiden {is_} idi. {kurulus} yılında taksi plakası için para biriktirirken bu işe girdi, "
        f"bir daha bırakmadı.",
        f"Memleketi {memleket}. {kurulus} yılından beri {semt} durağını işletiyor. "
        f"Sürücülerine sahip çıkar.",
    ]
    return r.choice(kaliplar)


def ilan_uret(r: random.Random, d: dict) -> str:
    kira = d["kira_gunluk_kurus"] // 100
    k = round(d["komisyon"] * 100)
    sart = (f"Kira yok, kazançtan yüzde {k}." if kira == 0
            else f"Günlük kira {f'{kira:,}'.replace(',', '.')} TL, kazançtan yüzde {k}.")
    giris = r.choice([
        f"{d['semt']} ve çevresinde çalışacak araçlı arkadaşlar arıyoruz.",
        f"{d['ad']} yeni sürücü alıyor.",
        f"Araçlı şoför aranıyor. {d['semt']} merkezli, bütün İstanbul'a iş.",
    ])
    yogun = ["Az ama düzenli iş.", "İşler orta, kimseyi aç bırakmayız.", "İşimiz bol, boş beklemezsin.",
             "Günün her saati yolcu var.", "Bölgenin en yoğun durağı, bekleme yok."][d["yogunluk"] - 1]
    kisilik = {
        "babacan": "Sürücümüz ailemizdendir, derdini anlatır.",
        "sert": "Kurallara uymayan durmasın, laf istemem.",
        "kurnaz": "Akıllı olan kazanır, gerisini telefonda konuşuruz.",
        "şakacı": "Çay bizden, muhabbet bizden.",
        "sakin": "Sorunsuz, sessiz çalışırız.",
        "geveze": "Gel bir çayımızı iç, her şeyi anlatırım, bu işin her yolunu bilirim.",
    }[d["sahip"]["kisilik"]]
    return f"{giris} {yogun} {sart} {kisilik}"


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    r = random.Random(20261213)
    yolcu: dict[str, int] = {}
    with open(VERI / "ilceler" / "ilce_profili.csv", encoding="utf-8") as f:
        for s in csv.DictReader(f):
            yolcu[s["ilce"]] = int(s["yolcu"])

    duraklar = []
    for ilce, semtler in SEMTLER.items():
        sayi = min(SAYI[yolcu[ilce]], len(semtler))
        for semt in r.sample(semtler, sayi):
            cinsiyet = "kadin" if r.random() < 0.08 else "erkek"
            ad = r.choice(KADIN if cinsiyet == "kadin" else ERKEK)
            il, illi, _ = secim(r, MEMLEKET)
            yas = r.randint(38, 67)
            kisilik = r.choice(list(KISILIK))
            if cinsiyet == "kadin":
                lakap = f"{ad} Abla"
            else:
                lakap = r.choice([f"{ad} Abi", f"{ad} Abi", f"{illi} {ad}", f"{ad} Reis", f"{ad} Usta"])
            buyukluk = min(3, max(1, round(r.gauss(1.4 + yolcu[ilce] * 0.15, 0.7))))
            tip = r.choices(["kirali", "kirasiz", "karma"], [0.45, 0.25, 0.30])[0]
            if tip == "kirali":
                kira, komisyon = r.randint(8, 18) * 50, r.randint(5, 10) / 100
            elif tip == "kirasiz":
                kira, komisyon = 0, r.randint(20, 30) / 100
            else:
                kira, komisyon = r.randint(3, 7) * 50, r.randint(12, 18) / 100
            if kira and buyukluk == 3:
                kira = round(kira * 1.3 / 50) * 50
            yogunluk = min(5, max(1, yolcu[ilce] + buyukluk - 2 + r.choice([-1, 0, 0, 1])))
            guven = min(5, max(1, 3 + KISILIK[kisilik] + r.choice([-1, 0, 0, 1])))
            en_az_onur = None
            if buyukluk == 3 and r.random() < 0.6:
                en_az_onur = 21 if r.random() < 0.35 else -20
            ad_durak = f"{semt} Durağı"
            d = {
                "id": len(duraklar) + 1,
                "ad": ad_durak,
                "ilce": ilce,
                "semt": semt,
                "buyukluk": buyukluk,
                "yogunluk": yogunluk,
                "guvenilirlik": guven,
                "komisyon": komisyon,
                "kira_gunluk_kurus": kira * 100,
                "en_az_onur": en_az_onur,
                "site": (f"{ascii_ad(semt)}durak.com" if buyukluk == 3 or r.random() < 0.3
                         else f"ilanbul.com/ilan/{r.randint(1_000_000, 9_999_999)}"),
                "sahip": {
                    "ad": f"{ad} {r.choice(SOYAD)}",
                    "lakap": lakap,
                    "cinsiyet": cinsiyet,
                    "yas": yas,
                    "memleket": il,
                    "kisilik": kisilik,
                    "gecmis": "",
                    "yuz_no": r.randint(0, 999_999_999),
                },
            }
            d["sahip"]["gecmis"] = gecmis_uret(r, il, semt, yas)
            d["ilan"] = ilan_uret(r, d)
            duraklar.append(d)

    (VERI / "duraklar.json").write_text(json.dumps(duraklar, ensure_ascii=False, indent=1), encoding="utf-8")
    from collections import Counter
    print(len(duraklar), "durak;", "büyüklük", Counter(d["buyukluk"] for d in duraklar),
          "kirasız", sum(1 for d in duraklar if d["kira_gunluk_kurus"] == 0),
          "onur şartı", Counter(d["en_az_onur"] for d in duraklar))
    for d in duraklar[:3]:
        print(json.dumps(d, ensure_ascii=False))


if __name__ == "__main__":
    main()
