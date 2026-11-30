# Eudemonia — Final Logo Asset Pack (Mark "G6"): Files, Sizes, Colours & Intended Use of Each File

Prepared by the business workstream on 2026-11-30, after the founder finalised the logo (concept "G6" in `../logo_concepts/`). This file describes the assets; engineering decides how they are wired into the build. **Nothing here has been tested in a build.** If a file and this description disagree, say so and the file will be regenerated.

---

## 1. The Mark: Geometry, Colours & Source of Truth

- **Shape**: one centre dot ("hub") with an open ring around it, six outer dots on an even ring, four curved links on the left and two straight links on the right. One closed outline made of six separate shapes, no holes, so it renders the same under either fill rule.
- **Grid**: every vector file uses a 2048 × 2048 grid. The hub's centre is exactly at (1024, 1024), so the mark can be rotated about the centre of its box. The mark reaches 898 units from the centre at its farthest point.
- **Colours** (the app's Honey palette): mark `#E5C98A`, background `#151310`.
- **Source of truth**: `svg/logo_mark_gold.svg`. Every other file in this folder was generated from the same outline.

---

## 2. In-App Use: Icon Font and Single-Colour Vector (Thinking Indicator, Top-Row Spark, Any Place the Stock Hub Icon Is Used Today)

The app currently draws the stock Material icon `Icons.hub_outlined` (seen at `lib/features/theme/widgets/thinking_indicator.dart:105` when the founder asked where the icon lives). Two equivalent replacements are provided; use whichever fits the codebase.

| File | What it is | Facts needed to use it |
| :-- | :-- | :-- |
| `in_app/AppLogoIcon.ttf` | An icon font with one glyph: the mark. Takes colour and size like any icon and needs no new package. | Font family `AppLogoIcon`; code point `U+E900`; 2048 units per em; ascent 2048, descent 0; the glyph is centred in its box and fills about 92% of it. In Flutter terms: `IconData(0xe900, fontFamily: 'AppLogoIcon')` once the font is declared in `pubspec.yaml`. |
| `svg/logo_mark_tight_currentColor.svg` | The same mark, same 92% fill, as an SVG whose fill is `currentColor`. | For an SVG renderer or for copying the path data into a painter. View box `0 0 2048 2048`. |

Checked: the glyph was rendered from the font file and compared with the vector mark at 1024 px: 99.1% overlap, differences of about one pixel at the edges.

---

## 3. Android Launcher Icon: Adaptive Layers, Themed (Monochrome) Layer & Legacy Images

Android 8 and later build the launcher icon from a foreground layer over a background layer and crop it to the phone's own shape. The foreground layer is 108 dp square; only the centre 66 dp circle is guaranteed to be visible on every phone. The mark is therefore scaled to 68% in every "foreground" and "monochrome" file below. Checked on the 1024 px master: the farthest visible pixel is 306 px from the centre and the safe circle's radius is 313 px.

| File | What it is |
| :-- | :-- |
| **Background layer** | Plain colour `#151310`. No image is needed. |
| `android_vector/ic_launcher_foreground.xml` | Foreground layer as an Android vector drawable (108 dp, gold mark). Sharpest and smallest option. |
| `android_vector/ic_launcher_monochrome.xml` | The same shape in white, for Android 13+ themed icons (Android applies its own colour). |
| `android_res/mipmap-*/ic_launcher_foreground.png` | The foreground layer as images: 108, 162, 216, 324, 432 px (mdpi to xxxhdpi), transparent background. Use instead of the vector file if preferred. |
| `android_res/mipmap-*/ic_launcher_monochrome.png` | The monochrome layer as images, same sizes. |
| `android_res/mipmap-*/ic_launcher.png` | Legacy icon for Android 7.1 and earlier and as the fallback image: 48, 72, 96, 144, 192 px, dark rounded square (corner radius 22%) with the gold mark, transparent corners. |
| `master_png/adaptive_foreground_1024.png`, `master_png/adaptive_monochrome_1024.png` | 1024 px masters of the two layers, in case an icon-generating tool is used instead of the ready-made sizes. |
| `svg/launcher_adaptive_foreground.svg` | The foreground layer as SVG (same 68% scale). |

For reference, an adaptive icon definition that uses these layers has this shape (file names are examples, not a statement about this project's resources):

```xml
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>   <!-- #151310 -->
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
```

The launcher icon in the repository was still the default Flutter logo when last seen (2026-11-29).

---

## 4. Google Play Listing Graphics: Store Icon and Feature Graphic

| File | Format | Note |
| :-- | :-- | :-- |
| `google_play/play_store_icon_512.png` | 512 × 512, 32-bit PNG, fully opaque, 39 KB | Full square with no rounded corners: Google Play rounds the corners and adds the shadow itself. Play's limit is 1024 KB. |
| `google_play/play_feature_graphic_1024x500.png` | 1024 × 500, 24-bit PNG without transparency, 36 KB | The mark alone, centred on the dark background. **It carries no app name**, because the name is not final. |

The Play size rules above are from memory of Google's asset requirements, not re-checked on 2026-11-30; Play Console rejects a wrong size at upload, so an error there means this file needs correcting.

---

## 5. Master Files for Anything Else (iPhone Icon Later, Website, Documents)

| File | What it is |
| :-- | :-- |
| `svg/logo_icon_square.svg` | Full icon: gold mark on the dark square, vector. |
| `svg/logo_mark_gold.svg` | The mark alone, gold, transparent background, vector. |
| `master_png/icon_square_1024.png` | 1024 × 1024, no transparency. The form Apple's App Store asks for; an iPhone icon set can be made from it later. |
| `master_png/mark_gold_transparent_1024.png` | The mark alone on a transparent background, 1024 px. |

---

## 6. Not Included or Not Decided

- No notification (status-bar) icon and no widget artwork: those use their own drawings today and were not part of this request.
- No round legacy icon (`ic_launcher_round`).
- No iPhone icon set yet.
- No wordmark (the name set in type): the app's name is still open.
