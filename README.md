# macXplorer

[English](#english) · [Türkçe](#türkçe)

![macXplorer](docs/screenshot.png)

<a id="english"></a>

## English

A Total Commander-style, dual-pane file manager for macOS (Swift + AppKit, no dependencies).

### Build

```bash
./build.sh              # creates build/macXplorer.app for this Mac's architecture (detected automatically)
./build.sh --universal  # one app for both Apple Silicon and Intel
./build.sh --install    # also copies it to /Applications (can be combined with --universal)
./deploy_pack.sh        # builds and zips it for a GitHub release: build/macXplorer-<version>-<arch>.zip (accepts --universal)
```

Xcode Command Line Tools are all you need.

### Download

A prebuilt app is available on the [Releases](https://github.com/KenanAcar/macXplorer/releases) page. It is not signed with an Apple Developer ID, so macOS will block it on first launch. Right-click → Open, or run:

```bash
xattr -dr com.apple.quarantine /Applications/macXplorer.app
```

> **Note:** By default `build.sh` detects the Mac's architecture and builds for it; `--universal` adds Intel as well. The app has been tested only on Apple Silicon; it has not been run on Intel Macs. If you can, download it, test it, fix what breaks and open a PR. Contributions are welcome!

### Shortcuts

| Key | Action |
|---|---|
| **⌘R** | Copy selected items from the left pane to the right pane |
| **⌘L** | Copy selected items from the right pane to the left pane |
| **⌘T** | Open Terminal in the active pane's folder |
| Tab | Switch between panes |
| Enter / double-click | Enter folder / open file |
| ⌫ | Parent folder |
| ⌘H | Go to home folder (like `cd ~`) |
| Space | Quick Look preview; use the arrow keys to browse while it is open |
| F5 / F6 | Copy / move from the active pane to the other one |
| F7 | New folder |
| F2 | Rename |
| F8 or ⌘⌫ | Move to Trash |
| ⌘C / ⌘V | Copy / paste files (Finder-compatible) |
| ⌘⇧. | Show/hide hidden files |
| **⌘D** | Disk usage dashboard for the active pane's folder (largest items, files over 5 GB, Application Support, Android images) |
| ⌘U | Swap panes |
| ⌘E | Point the other pane to the same folder |
| ⌘1 / ⌘2 | Focus left / right pane |
| ⌃R | Refresh |
| ⌘⇧R | Reveal in Finder |
| Typing a letter | Jump to the file starting with that letter |

Drag and drop works between panes and with Finder. Pane paths are remembered across launches.
You can type a path into the path bar and press Enter (`~` is supported).

> On a Mac keyboard, F keys are pressed together with `fn` (or enable standard function keys in System Settings → Keyboard).

### iTerm instead of Terminal

```bash
defaults write app.macxplorer terminalBundleID com.googlecode.iterm2
```

### Language

The interface is available in English (default) and Turkish. Switch it from **macXplorer → Language**; the change applies instantly.

### License

[MIT](LICENSE) — copy it, change it, sell it, do whatever you like. The only condition: keep the license and copyright notice with the code.

---

<a id="türkçe"></a>

## Türkçe

Total Commander tarzı, çift panelli macOS dosya yöneticisi (Swift + AppKit, bağımlılık yok).

### Derleme

```bash
./build.sh              # bu Mac'in mimarisi için build/macXplorer.app oluşturur (otomatik algılanır)
./build.sh --universal  # Apple Silicon ve Intel'de çalışan tek uygulama
./build.sh --install    # ayrıca /Applications'a kopyalar (--universal ile birlikte kullanılabilir)
./deploy_pack.sh        # derleyip GitHub release için zipler: build/macXplorer-<sürüm>-<mimari>.zip (--universal alır)
```

Sadece Xcode Command Line Tools yeterli.

### İndirme

Derlenmiş uygulama [Releases](https://github.com/KenanAcar/macXplorer/releases) sayfasında. Apple Developer ID ile imzalı olmadığı için macOS ilk açılışta engeller. Sağ tık → Aç deyin ya da şunu çalıştırın:

```bash
xattr -dr com.apple.quarantine /Applications/macXplorer.app
```

> **Not:** `build.sh` varsayılan olarak Mac'in mimarisini algılayıp ona göre derler; `--universal` Intel'i de ekler. Uygulama yalnızca Apple Silicon'da test edildi; Intel Mac'lerde çalıştırılmadı. İmkânınız varsa indirip test edin, bozulan yeri düzeltip PR açın, birlikte geliştirelim!

### Kısayollar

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
| **⌘D** | Aktif paneldeki klasör için boyut panosu (en büyük öğeler, 5 GB+ dosyalar, Application Support, Android imajları) |
| ⌘U | Panelleri değiştir |
| ⌘E | Karşı paneli aynı klasöre getir |
| ⌘1 / ⌘2 | Sol / sağ panele odaklan |
| ⌃R | Yenile |
| ⌘⇧R | Finder'da göster |
| Harf yazmak | O harfle başlayan dosyaya atla |

Sürükle-bırak paneller arasında ve Finder ile çalışır. Panel yolları kapatıp açınca hatırlanır.
Yol çubuğuna elle yol yazıp Enter'a basabilirsiniz (`~` desteklenir).

> F tuşları Mac klavyede `fn` ile birlikte basılır (ya da Sistem Ayarları → Klavye'den standart F tuşlarını açın).

### Terminal yerine iTerm

```bash
defaults write app.macxplorer terminalBundleID com.googlecode.iterm2
```

### Dil

Arayüz İngilizce (varsayılan) ve Türkçe olarak kullanılabilir. **macXplorer → Dil** menüsünden değiştirin; değişiklik anında uygulanır.

### Lisans

[MIT](LICENSE) — kopyalayın, değiştirin, satın, ne isterseniz yapın. Tek şart: lisans ve telif satırı kodla birlikte kalsın.
