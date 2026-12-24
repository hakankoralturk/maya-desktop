# Güvenlik

## Maya neye erişir?

- **İnternet:** hiç bağlanmaz. Kodda ağ çağrısı yoktur, dışarıya veri göndermez.
- **Dosyaların:** okumaz, değiştirmez. Yalnızca kendi ayarlarını ve kedinin durumunu (tokluk,
  enerji, yeri) macOS'un ayar deposuna yazar.
- **Ekranın ve klavyen:** ekran görüntüsü almaz, tuşları dinlemez, izin istemez. İmlecin boş
  masaüstünde mi yoksa bir pencerenin üstünde mi olduğunu anlamak için açık pencerelerin
  yalnızca yerine, katmanına ve hangi uygulamaya ait olduğuna bakar; başlıklarını ve
  içeriklerini okumaz.
- **Üçüncü taraf kod:** yoktur. Yalnızca macOS'un kendi kütüphaneleri kullanılır.

Uygulama "hardened runtime" ile imzalanır, ancak Apple tarafından onaylanmış (notarized)
değildir. Kurulum dosyası GitHub Actions'ta doğrudan bu depodaki koddan üretilir.

## Açık bildirme

Bir güvenlik açığı bulursan lütfen herkese açık bir konu (issue) açmadan önce
[Security sekmesinden](../../security/advisories/new) özel olarak bildir. O sayfa
açılmıyorsa ayrıntı vermeden bir konu aç, sana ulaşalım.
