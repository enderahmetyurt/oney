<p align="center">
  <img src="docs/logo.svg" width="128" height="128" alt="Oney logosu">
</p>

<h1 align="center">Oney</h1>

<p align="center">
  <b>Ünye'nin cebinizdeki hali.</b><br>
  Hava ve deniz, nöbetçi eczane, elektrik ve su kesintileri, namaz vakitleri, fındık fiyatı, pazarlar: hepsi tek ekranda.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-18%2B-0B4F5E" alt="iOS 18+">
  <img src="https://img.shields.io/badge/Swift-6-D9683A" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-native-2E8C99" alt="SwiftUI">
  <img src="https://img.shields.io/badge/lisans-MIT-4B4A47" alt="MIT lisansı">
</p>

<p align="center">
  <img src="docs/screenshots/bugun-ekrani.png" width="19%" alt="Bugün ekranı">
  <img src="docs/screenshots/kesintiler-ekrani.png" width="19%" alt="Kesintiler">
  <img src="docs/screenshots/harita.png" width="19%" alt="Harita">
  <img src="docs/screenshots/namaz.png" width="19%" alt="Namaz vakitleri">
  <img src="docs/screenshots/kesfet.png" width="19%" alt="Keşfet">
</p>

---

Oney, Karadeniz kıyısındaki Ünye (Ordu) için yazılmış açık kaynaklı, native bir iOS şehir uygulaması. Şehirle ilgili bilgiler belediye, elektrik dağıtım şirketi, borsa ve eczane odası gibi farklı sitelere dağılmış durumda; Oney bunları sabah bir bakışta görülecek tek ekranda topluyor.

Adı Ünye'den, renkleri Ünye'nin kıyısından geliyor: gün batımı turuncusu, Karadeniz mavisi ve sahilin **gri manyetik kumu**. Logo ("Kıyı") bu üçünü bir daire içinde gösteriyor.

## Özellikler

### ☀️ Bugün
- **Hava durumu:** anlık sıcaklık, hissedilen, en yüksek ve en düşük, rüzgâr, gün batımı.
- **Yağmur radarı:** önümüzdeki 2 saat için 15 dakikalık yağış tahmini.
- **Deniz:** dalga yüksekliği, su sıcaklığı ve "Deniz çarşaf gibi" gibi bir özet.
- **Nöbetçi eczane:** bugünün nöbetçileri, tek dokunuşla arama ve yol tarifi.
- **Elektrik ve su kesintileri:** planlı kesintiler; mahalleni seçersen yalnızca seni ilgilendirenler.
- **Namaz vakitleri:** sıradaki vakte kalan süre ve günün altı vakti.
- **Döviz ve altın:** dolar, euro, gram altın; Tümü'nde çeyrek, yarım, tam ve cumhuriyet altını.
- **Fındık fiyatı:** borsanın günlük bülteninden tombul kabuklu fındığın ağırlıklı ortalaması.
- **Pazar ve dolmuş:** bugün kurulan pazar ve girdiğin hatlarda sıradaki dolmuş.
- **Kendi düzenin:** bölümleri sürükleyip sırala, istemediğini çıkar, sonra geri ekle.

### 🔔 Bildirimler
- Seçtiğin vakitlerde **ezan bildirimi**.
- Her sabah seçtiğin saatte **deniz durumu** ("Deniz sakin · dalga en çok 0,4 m · su 13°").
- Mahallende **yeni bir kesinti duyurulunca** ve kesintiden **1 saat önce** hatırlatma.

### 🗺️ Harita
Plajlar, parklar, oyun alanları, tarihi yerler, tuvaletler, otoparklar ve benzin istasyonları; üstüne nöbetçi eczaneler ve kesinti bölgeleri. Her katman tek dokunuşla açılıp kapanıyor.

### 🏛️ Şehir
Ünye Belediyesi'nin haberleri, duyuruları, etkinlikleri, vefat ilanları ve meclis kararları.

### 🧭 Keşfet
Gezilecek yerler, tarihi mekânlar ve plajlar. Ayrıca "Günlük hayat" bölümü: namaz vakitleri, fındık fiyatı, pazarlar ve dolmuş saatleri.

### 📱 Widget'lar
Ana ekran ve kilit ekranı için hava durumu ve nöbetçi eczane widget'ları.

## Veriler nereden geliyor?

Oney'in kendi sunucusu yok. Her şey doğrudan telefondan kaynağına soruluyor ve telefonda önbelleğe alınıyor.

| Bilgi | Kaynak | Not |
|---|---|---|
| Hava, yağış, deniz | [Open-Meteo](https://open-meteo.com) | Ücretsiz, anahtarsız açık API |
| Haberler, duyurular, etkinlikler | [Ünye Belediyesi](https://www.unye.bel.tr) | Sitenin WordPress REST API'si |
| Nöbetçi eczane | [Ordu Eczacı Odası](https://ordu.eczanesistemi.net/list/718) | Sayfa okunuyor (HTML) |
| Elektrik kesintileri | [YEDAŞ](https://www.yesilirmakedas.com/planli-kesinti) | Sitenin kendi kullandığı adres |
| Su kesintileri | [OSKİ](https://oski.gov.tr/sukesintileri/) | Sayfa okunuyor (HTML) |
| Namaz vakitleri | [ezanvakti.emushaf.net](https://ezanvakti.emushaf.net/vakitler/9783) | Diyanet vakitlerini yayınlayan üçüncü taraf servis |
| Döviz ve altın | [Trunçgil Finans](https://finans.truncgil.com) | Ücretsiz, anahtarsız API; en sık saatte bir |
| Fındık fiyatı | [Ordu Ticaret Borsası](https://www.ordutb.org.tr/) | Günlük PDF bülten okunuyor |
| Haritadaki yerler, mahalleler | [OpenStreetMap](https://www.openstreetmap.org) | Uygulamayla birlikte geliyor, `scripts/update_places.sh` ile yenileniyor |
| Pazar yerleri | Belediye ve basın haberleri | Uygulamada düzenlenebilir |
| Dolmuş saatleri | Kullanıcı | Ünye'de yayınlanmış bir sefer listesi yok |

> [!WARNING]
> Eczane, kesinti, namaz ve fındık verileri **resmi API'lerden gelmiyor**; ilgili kurumların herkese açık sayfaları okunuyor. Bu sayfaların düzeni değişirse ilgili bölüm çalışmayı bırakabilir. Oney kişisel ve kâr amacı gütmeyen bir proje; kaynakları yormamak için her istek önbelleğe alınıyor ve sık tekrarlanmıyor. Bir kurum verisinin bu şekilde kullanılmasını istemezse ilgili bölüm kaldırılır: bir [issue](../../issues) açmanız yeterli.

## Kurulum

Gerekenler: Xcode 27 ve [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
```

```bash
git clone https://github.com/enderahmetyurt/oney.git
```

```bash
cd oney && xcodegen generate && open Oney.xcodeproj
```

Xcode proje dosyası repoda yok; `project.yml`'den XcodeGen ile üretiliyor. Yeni bir dosya eklediğinde `xcodegen generate` komutunu yeniden çalıştır.

Kendi telefonunda çalıştırmak için `project.yml` içinde geçen `com.enderyurt.oney` kimliklerini (uygulama, widget ve arka plan görevi) kendi alan adınla değiştir, sonra Xcode'da **Signing & Capabilities** bölümünden kendi takımını seç.

## Proje yapısı

```
Sources/
  App/        Uygulama girişi, tema, derin bağlantılar (oney://)
  Services/   Veri kaynakları: hava, eczane, kesinti, namaz, fındık, bildirimler
  Views/      SwiftUI ekranları
Widget/       Ana ekran ve kilit ekranı widget'ları
Resources/    OpenStreetMap verisi (yerler, mahalleler), ikonlar
Design/       Logo ve logo taslakları
scripts/      Harita verisini yenileyen betik
```

Uygulama hiçbir üçüncü taraf kütüphane kullanmıyor; yalnızca Apple'ın çerçeveleri (SwiftUI, MapKit, WidgetKit, PDFKit, UserNotifications, BackgroundTasks).

## Katkı

Ünye'de yaşıyorsan ya da Ünye'yi biliyorsan en çok şu konularda yardım işe yarar:

- **Dolmuş ve minibüs saatleri:** duraktaki tabelanın fotoğrafı bile yeter.
- **Pazar yerleri:** yeri ya da günü değişen pazarlar, yeni açılan semt pazarları.
- **Yanlış ya da eksik bilgiler:** haritada eksik yer, yanlış yazılmış mahalle adı.

Bir [issue](../../issues) aç ya da doğrudan pull request gönder.

## Lisans

Kod [MIT lisansı](LICENSE) ile yayınlanıyor.

Haritadaki yer ve mahalle verileri © [OpenStreetMap katkıcıları](https://www.openstreetmap.org/copyright), [ODbL](https://opendatacommons.org/licenses/odbl/) lisansıyla. Uygulamada gösterilen haberler, eczane listeleri, kesinti duyuruları ve borsa bültenleri ilgili kurumlara aittir.
