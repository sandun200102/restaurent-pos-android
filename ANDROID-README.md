# Aurevix Restaurant POS 2.1.8 — Android port

This is an Android **source project**, not a prebuilt APK. It reuses the uploaded V2.1.8 HTML/JavaScript/Vite frontend, CSS theme, catalog, and business modules. It is not Flutter or React Native; the original frontend is vanilla JavaScript and is hosted inside a native Android WebView. No website, server, or internet connection is required to use the bundled POS. Android 8+ is the target minimum, with an up-to-date Android System WebView recommended. Phone/tablet layouts reuse the original responsive CSS.

## Build the APK using GitHub Actions (recommended)

1. Extract the ZIP. Open the extracted project root (the folder containing `package.json`, `android`, and `.github`). Upload/push its contents to a new **private** GitHub repository. Make sure `.github/workflows/android.yml` is included.
2. In GitHub open Settings > Secrets and variables > Actions > New repository secret. Name it `POS_DEVELOPER_PASSWORD` and enter your own password (12–1024 characters). Never commit the password. Then open Actions > Build Android APK > Run workflow > Run workflow. The workflow runs manually only. It installs Node 22, JDK 17, Android SDK 35 and Gradle 8.9, executes unit tests, bundles the original frontend, and assembles a debug-signed APK.
3. Open the completed successful job and download `Aurevix-Restaurant-POS-Android` under Artifacts. Extract the downloaded artifact and install `app-debug.apk` on the Android device. Permit installation from that source only if you trust your build.
4. For distribution, configure a persistent private Android release signing key. Debug keys can change between CI runs and prevent upgrading without uninstalling. Export a backup before changing signing keys or uninstalling. Never publish your signing keys or live POS backups in the repository.

## Local build (Windows)

Install Node.js 22, Java JDK 17, Android Studio with Android SDK Platform 35 / Build Tools 35.0.0, and Gradle 8.9 available on PATH. Set JAVA_HOME and ANDROID_HOME to the installed paths. From the project root in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\Set-DeveloperPassword.ps1
npm install
npm test
npm run build
npm run android:prepare
gradle -p android :app:assembleDebug
```

APK output: `android/app/build/outputs/apk/debug/app-debug.apk`. Alternatively open the `android` folder in Android Studio after the `android:prepare` step, sync Gradle, and build the APK. There is no Gradle wrapper bundled; the workflow supplies Gradle explicitly. Every frontend change requires building and copying the web assets again.

## First launch

On a clean installation enter the developer password chosen by the developer before building. Only successful verification enables creation of the separate Super Admin username/password. Incorrect passwords do not enable signup. Five failures trigger a one-minute cooldown. The APK contains a salted PBKDF2 verifier, not the plaintext password; it is not a tamper-proof licensing system. Developer Settings use the same build-time password. Existing installations with users retain their accounts; the new developer password protects Developer Settings. Backup restore cannot replace the packaged verifier. Login and business data live in the app's private SQLite database. Developer settings preserve the original shop branding and color palettes. Local backup snapshots are kept privately; use Developer Settings > Backup database to export a JSON backup to a location you control. Restore replaces the entire Android data store and reloads the app; it accepts the Android JSON format only. These backups contain sensitive business information and password hashes: keep them private. Windows SQLite backup files are not directly importable.

## Android-specific printing

Connect device and ESC/POS LAN printer to the same network. Configure the billing and kitchen printers separately in Printer Settings: IP, port (normally 9100), 58/80 mm, auto cut and automatic print options. Test the printer before enabling auto printing. Android LAN printing currently uses the original English ESC/POS **text** format including the receipt QR command and cash drawer command. The Windows raster (logo / Sinhala), Windows driver, USB and Bluetooth printing are not ported. A print job marked sent only indicates socket handoff, not confirmed paper output. Check physical output before retrying uncertain jobs. Android system print dialog supports report/PDF output and manual receipt preview printing. To share salary PDF in WhatsApp, choose Save as PDF and attach the named file manually; automatic WhatsApp PDF attachment is not provided. Direct cloud PostgreSQL/Aiven backup and multi-terminal live sync are not included; this is the local offline edition. Existing Windows source is retained as reference under `electron/`, not bundled into the APK.

## Verification

The original business tests and Android ESC/POS parity tests were run in Node. No APK was compiled or installed in the authoring environment: Android SDK/Gradle and npm registry network access were unavailable. The GitHub Actions build and real-device test are required before production use. Verify first-run setup, data persistence after reboot, offline billing, KOT, stock/recipes, payroll and report totals, JSON backup/restore, product/logo upload, PDF output, printer delivery and cash drawer behavior on your exact hardware. The debug build is a testing build, not a certified release.

## Android 2.2.0: Bluetooth and phone layout
Printer Settings > Billing or Kitchen > Mode: bluetooth > Scan Bluetooth devices. Allow Nearby devices (Android 12+) or location permission for discovery on older Android, enable Bluetooth, then select the printer and Connect / Save. If pairing is required, pair in Android Bluetooth Settings and scan again. Test printer sends an ESC/POS ticket. Classic RFCOMM SPP only; BLE-only printers are not supported. Discovery lists nearby Bluetooth Classic devices, not exclusively printers. Connection is verified at save and reopened for every print job. LAN printing remains available. Phone layout uses two product columns and Products/Cart shortcuts. Existing 148 Node tests pass; native compilation and real-device testing are pending. GitHub Actions uses preinstalled Android command-line tools to avoid obsolete tools package. Keep POS_DEVELOPER_PASSWORD repository secret.
