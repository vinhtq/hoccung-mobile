# Học cùng — tablet app

The learner side of Học cùng for iPad (and Android tablets), built with Flutter.
Parents keep using the web (hoccung.com) for reports and assignments.

What is in it:

- Sign in with email + password, or with an email link that opens the app (`hoccung://xac-thuc?token=…`).
- Create an account (7-day trial), add a learner profile, choose who is learning.
- **Hỏi bài**: chat with streaming replies, TeX, graphs, SymPy checks, and the live mascot.
- **Luyện tập Toán**: adaptive practice with the on-screen maths keyboard, results, and the first wrong step marked.
- **Tiến độ**: stats, the skill map by grade, reviews due, and what to practise next.
- **Handwriting**: Apple Pencil Scribble works straight in the answer boxes (iPadOS turns it into text).
  Or switch the player to "Viết tay": a writing pad (pen draws, fingers are ignored once a pen is seen,
  the pen's eraser end erases), then "Đọc chữ viết" sends the picture to the backend, which reads it with
  the AI and fills the box: "Mình đọc được: …, đúng chưa?". The learner fixes it before submitting.
- **Bài tập** (homework): make a worksheet, do it on the tablet, or "In phiếu" to print an A4 PDF
  (questions rendered like in the app, a work box and an "Đáp số" line per question, a QR code per page).
  "Chụp bài làm" scans the pages (VisionKit on iPad, ML Kit on Android, a file picker on the web). The
  backend reads the QR and the handwriting, then the learner checks what was read and "Chấm bài" grades it
  the normal way.

## Run

Needs Flutter 3.50+ (installed at `D:\tools\flutter`) and `hoccung-backend` running.

```bash
flutter pub get
flutter test
flutter analyze

# Chrome (quickest check; use a tablet-sized window)
flutter run -d chrome --dart-define=API_URL=http://localhost:8000

# Android emulator: the host machine is 10.0.2.2
flutter run -d emulator-5554 --dart-define=API_URL=http://10.0.2.2:8000
```

The backend must allow the web origin when you test in Chrome:
`HOCCUNG_CORS_ORIGINS='["http://localhost:<port>"]'`.
Use `HOCCUNG_LLM_PROVIDER=fake` to test without spending OpenAI credit.

Builds:

```bash
flutter build web --release --dart-define=API_URL=https://api.hoccung.com
flutter build apk --release --dart-define=API_URL=https://api.hoccung.com
flutter build ipa --release --dart-define=API_URL=https://api.hoccung.com   # needs a Mac (or Codemagic)
```

## Builds on GitHub

`.github/workflows/app-build.yml`, run by hand (Actions → App build → Run workflow):

- `preview`: an Android APK to install directly (attached to the run).
- `beta` / `production`: iOS → TestFlight; Android AAB → a Google Play track (internal by default).
- `api_url` sets the backend (default `https://hoccung-api.weduconnect.com`, the test address until hoccung.com is bought).

Repository secrets:

| Secret | For |
|---|---|
| `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` | iOS: signing and TestFlight upload (App Store Connect API key, Admin role) |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Android: the Play upload key |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | Android: upload to Google Play |

The app id is `com.hoccung` on both stores (`APP_ID` in the workflow). Locally, a release build
uses the upload key when `android/key.properties` exists (`storeFile`, `storePassword`, `keyAlias`,
`keyPassword`; git ignores it), otherwise the debug key.

## Notes

- `API_URL` defaults to `http://localhost:8000` (see `lib/config.dart`).
- The app sends `X-Hoccung-Client: app` and gets a bearer token, which it stores in the
  Keychain/Keystore (`flutter_secure_storage`).
- Email links: the web page `/xac-thuc?…&app=1` shows "Mở ứng dụng Học cùng" and opens
  `hoccung://xac-thuc?token=…`. To open `https://hoccung.com/...` links straight into the app later, add
  universal links: `apple-app-site-association` on hoccung.com, the Associated Domains entitlement
  (Apple developer account), and `assetlinks.json` for Android.
- The mascot plays the animated WebP clips in `assets/mascot/` (Flutter cannot play AVIF).
- Scanning needs camera and photo permissions (texts in `ios/Runner/Info.plist`). Before the first scan,
  a parent confirms that the page photos go to the backend and the AI (OpenAI) to be read; they are not
  stored. The OK is kept on the device for that account.
- Handwriting reads and page scans don't use AI turns; they have their own daily caps on the backend
  (`daily_ink_reads`, `daily_sheet_pages`, lower in the trial).
- Deep links on a cold start (e.g. `/#/bai-tap/<id>`) wait on the splash, then open where they pointed.
- Android SDK: if `flutter doctor` complains, install the Android cmdline-tools, then run
  `flutter doctor --android-licenses`.
- Copy follows the wording rules: "luyện học / tự luyện tập", "dùng thử"; never "gia sư", "dạy học",
  "học thêm", "buổi học", "học thử".
