<p align="center">
  <img src="assets/logo.png" alt="SystemPulse — macOS için ücretsiz sistem monitörü" width="620">
</p>

<h1 align="center">SystemPulse — macOS için sistem monitörü</h1>

<p align="center">
  <b>Mac'inizin işlemci, bellek, GPU, sıcaklık, ağ hızı, pil ve disk durumunu tek bakışta görün.</b><br>
  Ücretsiz, hafif, yerel bir menü çubuğu uygulaması. Her şey tek pencerede; menü çubuğunda neyin görüneceğini siz seçersiniz.
</p>

<p align="center">
  <a href="https://github.com/mcozcan/SystemPulse/releases/latest/download/SystemPulse.dmg"><img src="https://img.shields.io/badge/Download-SystemPulse.dmg-4F7BFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download SystemPulse for macOS"></a>
</p>

<p align="center">
  <a href="https://github.com/mcozcan/SystemPulse/releases"><img src="https://img.shields.io/github/downloads/mcozcan/SystemPulse/total?label=downloads&color=22E3FF" alt="Total downloads"></a>
  <a href="https://github.com/mcozcan/SystemPulse/releases/latest"><img src="https://img.shields.io/github/v/release/mcozcan/SystemPulse?label=version&color=4F7BFF" alt="Latest version"></a>
  <a href="https://github.com/mcozcan/SystemPulse/stargazers"><img src="https://img.shields.io/github/stars/mcozcan/SystemPulse?color=C06BFF" alt="GitHub stars"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-0b1020?logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-4F7BFF" alt="Universal: Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/languages-EN%20%7C%20TR%20%7C%20DE%20%7C%20ES%20%7C%20FR-22E3FF" alt="İngilizce, Türkçe, Almanca, İspanyolca, Fransızca">
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="#kurulum">Kurulum</a> · <a href="#nasıl-kullanılır">Nasıl kullanılır</a>
</p>

<p align="center">
  <img src="assets/screenshots/dashboard.png" alt="SystemPulse ana pencere: işlemci, bellek, GPU, disk, ağ ve en çok kaynak kullanan uygulamalar" width="860">
</p>

## Neden SystemPulse

- **Her şey tek yerde.** Çekirdek başına işlemci yükü, bellek basıncı, GPU, sıcaklıklar, ağ ve disk hızı, pil sağlığı, en çok kaynak kullanan uygulamalar.
- **Menü çubuğu sizin seçiminiz.** Yalnızca istediğiniz değerleri gösterin; tek renk ya da renkli. Değerler yerinden oynamaz.
- **Gerektiğinde uyarır.** İşlemci, sıcaklık, bellek ya da disk belirlediğiniz sınırı geçince bildirim gelir.
- **Hafif ve gizli.** Küçük, yerel bir uygulama. Her şeyi bilgisayarınızdan okur. Tek bağlantısı GitHub'daki güncelleme kontrolüdür.
- **Ücretsiz.** Hesap, abonelik, reklam yok.

## Neleri gösterir

| | |
| --- | --- |
| **İşlemci** | Toplam ve çekirdek başına yük, performans ve verimlilik çekirdekleri, en yüksek saat hızı, yük ortalaması |
| **Bellek** | Uygulama, kablolu, sıkıştırılmış ve önbellek kullanımı, bellek basıncı |
| **GPU** | Anlık kullanım |
| **Disk** | Dolu ve boş alan |
| **Ağ** | İndirme ve yükleme hızı, açılıştan beri toplam |
| **Açık uygulamalar** | Çalışan her uygulama, simgesi ve kullandığı bellekle; tek tıkla kapatılır |
| **Disk temizliği** | Uygulama önbellekleri, günlükler, eski kurulum dosyaları, Xcode verileri ve 500 MB üstü dosyalar; inceleyip Çöp Kutusu'na atarsınız |
| **Açılışta başlayanlar** | Oturum açınca açılan uygulamalar ve arka plan yardımcıları; her birinin aç/kapa anahtarı var |
| **En çok kullananlar** | İşlemciyi veya belleği en çok kullanan sekiz uygulama |
| **Sıcaklıklar** | İşlemci, GPU, SSD ve pil, derece olarak (Apple Silicon) |
| **Pil** | Şarj, kalan süre, güç tüketimi, sıcaklık, döngü sayısı |
| **Disk etkinliği** | Anlık okuma ve yazma hızı |
| **Bağlantı** | Wi-Fi veya Ethernet, yerel IP, sinyal gücü, bağlantı hızı |
| **Fanlar** | Fanı olan Mac'lerde devir sayısı |
| **Donanım** | Model, çip, ekranlar, depolama, pil sağlığı |

<p align="center">
  <img src="assets/screenshots/details.png" alt="Pil, disk etkinliği ve bağlantı kartları" width="860">
</p>

<p align="center">
  <img src="assets/screenshots/hardware.png" alt="Donanım ayrıntıları" width="860">
</p>

## Menü çubuğu sizin seçiminiz

SystemPulse menü çubuğunda durur ve pencereyi kapatsanız da çalışmaya devam eder. Görmek istediğiniz değerleri seçersiniz; her değerin kendi simgesi vardır.

<p align="center">
  <img src="assets/screenshots/menubar.png" alt="Menü çubuğu göstergesi" width="640">
</p>

| Simge | Değer |
| --- | --- |
| Çip | İşlemci yükü |
| Bellek modülü | Kullanılan bellek, yüzde ya da miktar olarak (örneğin 5.7 GB) |
| Küp | GPU yükü |
| Sürücü | Boş disk alanı |
| Oklar | İndirme ve yükleme hızı |
| Pil | Şarj |
| Termometre | İşlemci sıcaklığı |
| Fan | Fan hızı |

Değerler sabit genişlikte durur, menü çubuğu kaymaz. **Tek renk** (menü çubuğuna uyar), **Renkli** (her değere ayrı renk) ya da **Yüke göre** (yoğunluk arttıkça yeşil, turuncu, kırmızı) seçebilirsiniz.

## Kurulum

### Homebrew ile

```sh
brew install --cask mcozcan/tap/systempulse
```

İlk açılışta aşağıdaki **Yine de Aç** adımı (4. adım) yine gerekir, çünkü SystemPulse henüz Apple tarafından onaylanmadı. Sonrasında kendi kendini günceller.

### Elle

1. [SystemPulse.dmg dosyasını indirin](https://github.com/mcozcan/SystemPulse/releases/latest/download/SystemPulse.dmg) (ya da [Releases](../../releases) sayfasından sürüm seçin).
2. Açın ve **SystemPulse**'ı **Applications** klasörüne sürükleyin.
3. SystemPulse'ı Applications klasöründen açın. İlk açılışta macOS uygulamayı doğrulayamadığını söyler, çünkü SystemPulse henüz Apple tarafından onaylanmadı. **Bitti**'ye tıklayın.
4. **Sistem Ayarları → Gizlilik ve Güvenlik**'i açın, aşağı kaydırın ve SystemPulse'ın yanındaki **Yine de Aç**'a tıklayın. Bunu yalnızca bir kez yaparsınız.

Terminal'i mi tercih edersiniz? Şu tek satır 3. ve 4. adımın yerini tutar:

```sh
xattr -dr com.apple.quarantine /Applications/SystemPulse.app
```

**“Apple doğrulayamadı…”** ya da **“hasarlı”** uyarısı mı çıktı? [Çözümü aşağıda](#apple-doğrulayamadı-uyarısı).

macOS 15 veya sonrası gerekir. Apple Silicon ve Intel Mac'lerde çalışır.

## “Apple doğrulayamadı…” uyarısı

SystemPulse'ı ilk açtığınızda macOS şuna benzer bir uyarı gösterebilir:

> **“SystemPulse” açılmadı.** Apple, “SystemPulse” uygulamasının Mac'inize zarar verebilecek veya gizliliğinizi tehlikeye atabilecek kötü amaçlı yazılım içermediğini doğrulayamadı.

ya da bazı Mac'lerde **“SystemPulse” hasarlı ve açılamıyor** der.

Bu, uygulamanın zararlı olduğu anlamına **gelmez**. macOS bu uyarıyı Apple tarafından onaylanmamış (notarize edilmemiş) her uygulamada gösterir; onay ücretli Apple Developer hesabı ister. SystemPulse açık kaynaklıdır: kodun her satırını burada okuyabilir ya da kendiniz derleyebilirsiniz.

**Homebrew** ile kurduğunuzda da aynısı olur: Homebrew indirdiği uygulamayı aynı şekilde işaretler ve bu denetimi atlama seçeneği artık yok. Çözüm aşağıdakiyle aynı.

**Bir kez çözmeniz yeterli:**

1. **Bitti**'ye tıklayın (*Çöp Kutusu'na Taşı*'ya değil).
2. **Sistem Ayarları → Gizlilik ve Güvenlik**'i açın, **Güvenlik** bölümüne kaydırın ve SystemPulse'ın yanındaki **Yine de Aç**'a tıklayın. Düğme, uygulamayı açmayı denedikten sonra yaklaşık bir saat görünür.
3. Parolanızı girin ve yeniden **Yine de Aç**'a tıklayın.

**Ya da Terminal'de** (*hasarlı* uyarısını da çözer):

```sh
xattr -dr com.apple.quarantine "/Applications/SystemPulse.app"
```

Bundan sonra uygulama normal açılır; güncellemeler de uyarı çıkmadan çalışır.

## Nasıl kullanılır

- **Ana pencereyi açmak:** SystemPulse'ı başlatın ya da menü çubuğundaki öğeye tıklayıp **Pencereyi Aç**'ı seçin.
- **Hızlı bakış:** Menü çubuğundaki öğeye tıklayın; işlemci, bellek, disk, ağ ve en yoğun uygulamalar küçük bir panelde görünür.
- **Ayarları açmak:** Penceredeki dişli simgesine ya da menü çubuğundaki öğeye, sonra **Özelleştir**'e tıklayın.
- **Menü çubuğunu özelleştirmek:** Ayarlar'da her değeri açıp kapatın. Seçiminiz hatırlanır.
- **Uyarı almak:** Ayarlar'da **Bildirim gönder**'i açın; işlemci yükü, sıcaklık ve boş disk alanı için sınırı kendiniz belirleyin. Bellek dolunca da uyarır.
- **Mac ile birlikte başlatmak:** Ayarlar'da **Oturum açılınca SystemPulse'ı başlat**'ı açın.
- **Güncel kalmak:** SystemPulse açılışta ve 6 saatte bir yeni sürüme bakar, varsa kendisi yükleyip yeniden açılır. Ayarlar'da **Güncellemeleri otomatik yükle**'yi kapatırsanız bunun yerine pencerenin sağ üstünde **Güncelle** düğmesi (menü çubuğunda da ↓ işareti) çıkar.
- **Yer açmak:** **Disk temizliği** kartında **Tara**'ya tıklayın, kaldırılacakları işaretleyip **Temizle**'ye basın. Çöp Kutusu'na taşımak ya da kalıcı silmek arasında siz seçersiniz.
- **Mac ile başlayanları yönetmek:** **Açılışta başlayanlar** kartında **Yönet…**'e tıklayın. Oturum açınca açılan her uygulamanın ve her arka plan yardımcısının aç/kapa anahtarı var. Kapatmak hiçbir şeyi kaldırmaz, istediğiniz zaman geri açabilirsiniz.
- **Uygulama kapatmak:** "Açık uygulamalar" ya da "En çok kullananlar"da yanındaki **×** düğmesine tıklayıp **Çık** ya da **Zorla Kapat**'ı seçin.
- **Uygulamaları sıralamak:** "En çok kullananlar" kartındaki **CPU / Bellek** düğmesini kullanın.
- **Çıkmak:** Menü çubuğundaki öğeye tıklayıp **Çık**'ı seçin. Yalnızca pencereyi kapatırsanız SystemPulse menü çubuğunda çalışmaya devam eder.

SystemPulse sistem dilinizi izler: Türkçe, İngilizce, Almanca, İspanyolca veya Fransızca. Dili Ayarlar'dan kendiniz de seçebilirsiniz.

## Kaynaktan derleme

Xcode Command Line Tools gerekir (`xcode-select --install`).

```sh
git clone https://github.com/mcozcan/SystemPulse.git
cd SystemPulse
./build.sh          # build/SystemPulse.app
./build.sh --dmg    # ayrıca build/SystemPulse-<sürüm>.dmg
```

## Gizlilik

SystemPulse bütün verileri macOS'tan yerel olarak okur. Hiçbir veri toplamaz. Tek ağ isteği, güncelleme kontrolü için açılışta ve 6 saatte bir GitHub'dan son sürümü sormaktır. Disk temizliği ve açılışta başlayanlar tamamen Mac'inizde çalışır.

## mcozcan.com'un diğer uygulamaları

<a href="https://github.com/mcozcan/ByteBroom"><img src="assets/bytebroom.png" alt="ByteBroom simgesi" width="72" align="left"></a>

**[ByteBroom](https://github.com/mcozcan/ByteBroom): Mac, Windows ve Linux için ücretsiz disk temizleyici.** En büyük dosya ve klasörleri, önbellekleri, kayıtları, geçici dosyaları ve kopya dosyaları bulur, birkaç tıkla yer açar. SystemPulse'ın disk temizliğinden daha kapsamlıdır: istediğiniz klasör ya da disk, dosya türü süzgeçleri ve gerçek bir kopya dosya bulucu.

<br clear="left">

---

<p align="center"><a href="https://mcozcan.com">mcozcan.com</a> tarafından yapılmıştır</p>
