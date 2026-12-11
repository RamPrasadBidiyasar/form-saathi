# Form Saathi · फ़ॉर्म साथी

The everyday toolkit for e-Mitra / CSC operators and anyone who fills government forms.
Photo and signature at the exact KB the form asks for, PDFs under the upload limit,
ID-card and passport-photo printing, QR codes, Kruti Dev ↔ Unicode, and moving files
between phone and computer. It runs on **Android and Windows** (Linux works too). Everything works offline,
and no file ever leaves the device.

Hindi first, English one tap away.

![Home on Windows](docs/screenshots/home.png)

| Photo to exact KB | Merge, split and select pages |
|---|---|
| ![Photo tool](docs/screenshots/photo.png) | ![PDF pages](docs/screenshots/pages.png) |

| Phone: QR maker and phone ↔ computer | Dark mode |
|---|---|
| ![Phone screens](docs/screenshots/phone.png) | ![Dark](docs/screenshots/dark.png) |

## Tools

**For forms**
- **Photo & signature**: crop, then hit the exact pixel size and KB range (built-in presets for Rajasthan SSO recruitment and common 10–50 KB limits; add your own for any form, and export or import them to share across shop computers). Optional name-and-date strip and a white background. Signature cleaning turns paper white and ink dark.
- **Document scan**: drag the corners, straighten, and pick Clean, Grey or Photocopy.
- **Photos to PDF**: many photos become one A4 PDF.
- **Make smaller**: shrink a PDF or photo under a limit such as 200 KB.

**PDF**
- **Merge & split**: join PDFs; drag to reorder; rotate or remove pages; select by page numbers (`1-3, 5, 8`); save the selected pages only, each page on its own, or **parts under a size** (e.g. 1 MB for portal uploads); **find blank pages**; print **2 or 4 pages per sheet**. Pages are copied as they are, so text stays sharp and selectable.
- **PDF to JPG**, **remove a PDF password** (you must know it; Aadhaar password hint included), **PDF to Word** (text only).

**Print**
- **ID card print**: front and back at the real 85.6 × 54 mm size, up to 8 per A4.
- **Passport photo sheet** on A4 or 4×6.

**More**
- **QR maker**: link, UPI payment, text, Wi-Fi, phone. **QR reader** from a photo or screenshot.
- **Kruti Dev ↔ Unicode** converter for old Hindi typing.
- **Age calculator** on a cut-off date (years, months, days).
- **Phone ↔ computer** in both directions over the same Wi-Fi, or with the laptop on the phone's hotspot. The other device needs only a browser: scan the QR, then send files up or download the ones shared from here. No internet, cable or app is needed on the other side. Each session gets a random link token and ends when you press Stop.

Desktop extras: drag and drop files anywhere, Ctrl+O, and `form_saathi --tool=compress file.pdf` for "Open with" and "Send to".

## Design

- One design system in `lib/core/design/` covers colour tokens (light and dark), spacing, radii, motion and type (Mukta, which handles Devanagari well).
- Jaipur blue for actions. Marigold appears only when a file **fits the limit**.
- Motion: shared-axis page transitions, fade-through between tool steps, and a counting KB figure. All motion switches off when the system asks for reduced motion.
- Wide screens get a sidebar and tool pages side by side; phones get a bottom bar and one column.

## Architecture

```
lib/
  core/
    design/        tokens, theme
    ops/           pure Dart work: image_ops, pdf_ops, kruti, small_ops, qr_decode, background
    widgets/       tool scaffold, drop zone, crop and corner editors, result sheet, motion
    files.dart     job folders, picking, auto-clean after N days
    presets.dart   built-in and custom size presets
    router.dart    go_router with custom transitions
    transfer_server.dart  local HTTP server for phone ↔ computer
  features/        one folder per screen
test/              unit tests for the ops and the transfer server
```

- State: Riverpod 3. Navigation: go_router.
- PDF engine: [pdfrx](https://pub.dev/packages/pdfrx) (PDFium) to open, render and copy pages; [pdf](https://pub.dev/packages/pdf) to compose new pages.
- Image work: [image](https://pub.dev/packages/image) in background isolates. The KB targeting binary-searches JPEG quality, then scales down. Files that come out too small are padded with JPEG comment segments, which forms accept.
- QR: qr_flutter to draw, zxing2 to read.

## Build

```bash
flutter pub get
flutter test
flutter run -d windows     # or: -d android, -d linux
flutter build apk --release
flutter build windows --release
```

Needs Flutter 3.50 or newer. Release APKs are signed with the debug key until you add your own `key.properties`; keep keystores out of git (already in `.gitignore`).

CI (`.github/workflows/ci.yml`) runs analyze and tests on every push and builds the Android APK and the Windows app. Every green build on `main` is published automatically as a GitHub Release (`v0.1.<build number>`) with `form-saathi-android.apk` and `form-saathi-windows.zip`; the latest one is always at [Releases](../../releases/latest).

## Credits and licences

- Kruti Dev ↔ Unicode character table adapted from [@kovapdf/krutidev-unicode](https://www.npmjs.com/package/@kovapdf/krutidev-unicode) (MIT, © 2026 KovaPDF). The conversion algorithm is our own.
- The feature ideas for blank-page removal, split by size and multi-page layout came from the [Stirling-PDF](https://github.com/Stirling-Tools/Stirling-PDF) tool list (MIT). The code here is a separate Dart implementation.
- [Mukta](https://fonts.google.com/specimen/Mukta) font, SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
- PDFium through pdfrx (BSD-style licence).

## Android signing

Release APKs are signed with the app's own key when these repository secrets are set
(Settings → Secrets and variables → Actions): `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
Locally, put `android/key.properties` (storeFile, storePassword, keyAlias, keyPassword)
next to the keystore. Without either, release builds use the debug key.
Never commit the keystore or `key.properties`.
