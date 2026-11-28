# macXplorer

Total Commander tarzı, çift panelli macOS dosya yöneticisi (Swift + AppKit, bağımlılık yok).

## Derleme

```bash
./build.sh            # build/macXplorer.app oluşturur
./build.sh --install  # ayrıca /Applications'a kopyalar
```

Sadece Xcode Command Line Tools yeterli.

## Kısayollar

| Tuş | İşlem |
|---|---|
| **⌘R** | Sol paneldeki seçili öğeleri sağ panele kopyala |
| **⌘L** | Sağ paneldeki seçili öğeleri sol panele kopyala |
| **⌘T** | Aktif panelin klasöründe Terminal aç |
| Tab | Paneller arası geçiş |
| Enter / çift tık | Klasöre gir / dosyayı aç |
| ⌫ | Üst klasör |
| ⌘H | Ana klasöre git (`cd ~` gibi) |
| Boşluk | Hızlı Bakış (Quick Look) önizleme; açıkken oklarla gezinebilirsiniz |
| F5 / F6 | Aktif panelden karşıya kopyala / taşı |
| F7 | Yeni klasör |
| F2 | Yeniden adlandır |
| F8 veya ⌘⌫ | Çöp Sepeti'ne taşı |
| ⌘C / ⌘V | Dosya kopyala / yapıştır (Finder ile uyumlu) |
| ⌘⇧. | Gizli dosyaları göster/gizle |
| ⌘U | Panelleri değiştir |
| ⌘E | Karşı paneli aynı klasöre getir |
| ⌘1 / ⌘2 | Sol / sağ panele odaklan |
| ⌃R | Yenile |
| ⌘⇧R | Finder'da göster |
| Harf yazmak | O harfle başlayan dosyaya atla |

Sürükle-bırak paneller arasında ve Finder ile çalışır. Panel yolları kapatıp açınca hatırlanır.
Yol çubuğuna elle yol yazıp Enter'a basabilirsiniz (`~` desteklenir).

> F tuşları Mac klavyede `fn` ile birlikte basılır (ya da Sistem Ayarları → Klavye'den standart F tuşlarını açın).

## Terminal yerine iTerm

```bash
defaults write app.macxplorer terminalBundleID com.googlecode.iterm2
```

## Lisans

[MIT](LICENSE) — kopyalayın, değiştirin, satın, ne isterseniz yapın. Tek şart: lisans ve telif satırı kodla birlikte kalsın.
