# Açılış ekranı görselleri / Launch screen assets

[Türkçe](#türkçe) | [English](#english)

## Türkçe

Bu klasördeki görsel dosyalarını değiştirerek iOS açılış ekranını özelleştirebilirsin. Gerekli dosya adlarını ve asset kataloğundaki eşleştirmeleri koru.

Alternatif olarak macOS’ta Flutter projesinin `mobile` klasöründen şu komutla Xcode çalışma alanını aç:

```bash
open ios/Runner.xcworkspace
```

Xcode Project Navigator içinde `Runner/Assets.xcassets` bölümünü seçip istediğin görselleri ilgili alanlara ekle. iOS derleme ve görsel doğrulaması macOS/Xcode üzerinde yapılmalıdır; Windows’taki Android testi bunu doğrulamaz.

## English

Replace the image files in this directory to customize the iOS launch screen. Preserve the required filenames and asset-catalog mappings.

Alternatively, on macOS, open the Xcode workspace from the Flutter project's `mobile` directory:

```bash
open ios/Runner.xcworkspace
```

In Xcode's Project Navigator, select `Runner/Assets.xcassets` and add the desired images to the relevant slots. Build and visually verify iOS on macOS/Xcode; Android testing on Windows does not verify the iOS launch screen.
