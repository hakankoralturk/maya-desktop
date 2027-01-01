# Maya 🐈

**Mac masaüstünde yaşayan bir kedi.** Dolaşır, fareni takip eder, yumağıyla oynar, köşede
kıvrılıp uyur. Acıkınca mama ister.

![Maya masaüstünde: mama yerken, uyurken ve sevilirken](docs/maya.png)

### [⬇︎ Maya'yı indir](../../releases/latest)

macOS 14 (Sonoma) ve üstü · Apple Silicon ve Intel · Ücretsiz · İnternete bağlanmaz

## Kurulum

1. [İndirme sayfasından](../../releases/latest) adı **.dmg** ile biten Maya dosyasını indirip aç.
2. Maya'yı yanındaki **Applications** klasörüne sürükle.
3. Uygulamalar klasöründen ya da Spotlight'tan (⌘ Boşluk → "Maya") aç.

> **"Apple doğrulayamadı" uyarısı çıkarsa:** Maya, Apple'ın ücretli geliştirici programıyla
> onaylatılmadığı için macOS ilk açılışta bir kez izin ister.
> Uyarıda **Bitti**'yi seç → **Sistem Ayarları → Gizlilik ve Güvenlik**'i aç, aşağı in →
> Maya'nın yanındaki **Yine de Aç**'a tıkla.

## Nasıl kullanılır?

| Ne yapmak istiyorsun? | Nasıl? |
|---|---|
| Sevmek, uyuyorsa uyandırmak | Maya'ya tıkla |
| Taşımak | Tutup sürükle, bırak |
| Mama ya da su vermek | Kaba tıkla |
| Kapların yerini değiştirmek | Kabı sürükle |
| Oynamak | Sağ tık → **Oyna**. Yumağı tutup fırlatabilirsin |
| Göstergeler ve ayarlar | Menü çubuğundaki kedi başına tıkla |
| Menü | Maya'ya ya da kedi başına sağ tıkla |
| **Kapatmak** | Sağ tık → **Çık** |

Panelde boyutunu değiştirebilir, fareyi takip etmesini ya da kapları kapatabilir, Mac
açılınca kendiliğinden başlamasını sağlayabilirsin.

## Neler yapar?

- **Masaüstünde yaşar.** Simgelerin üstünde dolaşır, pencerelerin seni rahatsız etmeden altında kalır.
- **Fareni takip eder.** İmleç boş masaüstündeyse yanına gelir, uzaktaysa koşar. Hızlı hızlı
  sallarsan pusuya yatıp üstüne atlar.
- **Uyumayı sever.** Ekranın kenarında bir köşe beğenir, etrafında dönüp kıvrılır.
- **Oynar.** Yün yumağını kovalar, pati atar; bazen kuyruğunu kovalar ya da masaüstünde koşturur.
- **İhtiyaçları vardır.** Tokluk, su, enerji ve mutluluk zamanla değişir; sen yokken de acıkır.

## Sık sorulanlar

**Maya'yı göremiyorum.** Masaüstündedir, pencerelerin altında kalmış olabilir. Menü
çubuğundaki kedi başına sağ tıklayıp **Çağır** dersen yanına gelir.

**Menü çubuğunda simgesi yok.** Menü çubuğu doluysa macOS simgeyi çentiğin altına iter; Hidden
Bar gibi uygulamalar da gizleyebilir. Maya'ya sağ tıkla ya da uygulamayı yeniden aç. Simge
görünüyorsa ⌘ basılıyken sürükleyip yerini değiştirebilirsin.

**Mac'imi yorar mı?** Uyurken ve otururken çok az çizer. Gezinip koşarken daha çok işlemci
kullanır; ağır bir iş yaparken gizleyebilirsin.

**Nasıl kaldırırım?** Maya'yı kapat, Uygulamalar klasöründen Çöp Sepeti'ne taşı. Kedinin
durumunu ve ayarlarını da silmek istersen Terminal'de: `defaults delete app.maya.desktopcat`

## Gizlilik ve güvenlik

Maya internete bağlanmaz, veri toplamaz, dosyalarını okumaz ve özel bir izin istemez. Kaynak
kodunun tamamı burada, kurulum dosyası da GitHub'da doğrudan bu koddan üretiliyor. Ayrıntılar:
[SECURITY.md](SECURITY.md)

<details>
<summary><b>Geliştiriciler için</b></summary>

Swift, AppKit ve Core Graphics; dış bağımlılık yok. Xcode komut satırı araçları yeterli:

```bash
git clone https://github.com/hakankoralturk/maya-desktop.git
cd maya-desktop
./build.sh            # build/Maya.app
./build.sh install    # Uygulamalar klasörüne kurar ve açar
./build.sh package    # iki mimarili DMG: build/Maya-<sürüm>.dmg
```

Kedi hazır çizimlerden oluşmaz; her karede vektör olarak, tepeden bakışla çizilir.

| Dosya | İçinde ne var |
|---|---|
| `Rig.swift` | Bükülen omurga, duruşlar, yürüyüş, tırıs ve koşu adımları |
| `CatArt.swift` | Kedinin çizimi: tüy, lekeler, ışık ve gölge |
| `Cat.swift` | Davranış: ihtiyaçlar, takip, uyku, oyun |
| `Ball.swift`, `Bowl.swift` | Yumak fiziği, mama ve su kapları |
| `AppDelegate.swift` | Pencereler, menü, kare döngüsü |
| `Preview.swift` | Pencere açmadan PNG çıktısı |

- Çizimleri görmek: `build/Maya.app/Contents/MacOS/Maya --render-poses pozlar.png`
  (`--render-closeup`, `--render-walk`, `--render-run`, `--render-scene` de var)
- Kare ve çizim süreleri: `MAYA_PERF=1 build/Maya.app/Contents/MacOS/Maya`
- Yeni sürüm: `Resources/Info.plist` içindeki sürümü artır, `docs/surum-notu.md` dosyasına
  notları yaz, aynı adla etiket gönder (`v1.1`); GitHub Actions kurulum dosyasını üretip yayınlar.

</details>

## Lisans

[MIT](LICENSE): kullanabilir, değiştirebilir ve paylaşabilirsin; telif notunu koruman yeterli.

## In English

Maya is a calico cat that lives on your Mac desktop: she wanders, follows your mouse, plays with
a ball of yarn and naps in corners. The interface is in Turkish. Download the DMG from
[Releases](../../releases/latest) and drag Maya to Applications. The app is not notarized, so on
first launch go to *System Settings → Privacy & Security* and choose *Open Anyway*. It makes no
network connections and needs no permissions. MIT licensed.
