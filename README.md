<div align="center">

# Apsara Wallet — Mobile

**A personal finance app for Cambodia: track spending across KHR and USD wallets, set budgets and savings goals, scan receipts, and get spending insights.**

![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Riverpod](https://img.shields.io/badge/Riverpod-0175C2?style=for-the-badge&logo=flutter&logoColor=white)

</div>

---

## Overview

Apsara Wallet is a cross-platform Flutter app for iOS and Android that helps people in Cambodia manage their money in both riel (KHR) and US dollars. It is backed by the [Apsara Wallet API](https://github.com/RithyBondeth/Apsara-Wallet-API) and is fully localized in English and Khmer.

## Features

- **KHR and USD wallets,** reordering, and transfers between wallets.
- **Transactions:** add and edit, categories, and CSV export.
- **Budgets, savings goals, and recurring transactions.**
- **Receipt scanning:** on-device OCR (Apple Vision on iOS, ML Kit on Android) that turns a receipt into a transaction.
- **Analytics and insights:** donut and line charts, daily trends, category breakdowns, and rule-based spending insights.
- **In-app notifications** inbox.
- **App lock:** PIN and biometric unlock.
- **Deep links** (`apsarawallet://` and Universal Links / App Links) for password reset.
- **Profile:** settings, security and privacy, legal documents, and help and feedback.
- **English and Khmer localization,** with offline caching and crash reporting through Sentry.

## Tech Stack

| Area | Technology |
| --- | --- |
| Framework | Flutter 3.44, Dart |
| State management | Riverpod |
| Navigation | auto_route |
| Networking | Dio, with auth, retry, and logging interceptors |
| Storage | Secure storage, shared preferences, JSON cache |
| OCR | Apple Vision (iOS), Google ML Kit (Android) |
| Monitoring | Sentry |
| Localization | Flutter gen-l10n (ARB) |
| CI | GitHub Actions (tests, golden tests, Android and iOS builds) |

Bundle ID on both platforms: `com.apsarawallet.app`.

## Requirements

- Flutter 3.44 (stable) — CI pins `3.44.8`
- Xcode for iOS, Android Studio / SDK for Android
- The API running locally on port 3010 (see its README), unless you point
  `API_BASE_URL` somewhere else

## Run it locally

```bash
git clone https://github.com/RithyBondeth/Apsara-Wallet-Mobile.git
cd Apsara-Wallet-Mobile
flutter pub get
flutter gen-l10n                                   # generates lib/l10n/generated/
dart run build_runner build --delete-conflicting-outputs   # auto_route → app_routes.gr.dart
flutter run
```

Without `--dart-define` you get the **dev** environment, which reads
`.env.dev` and talks to `http://localhost:3010/api/v1`. The Android emulator
reaches the host through `10.0.2.2`; `dio_client` rewrites `localhost` for you,
so the one URL works on the iOS Simulator, the Android emulator and web.

Switch environments at build time — it is a compile-time constant, so a
release build can never silently ship pointing at localhost:

```bash
flutter run --dart-define=ENV=staging     # .env.staging
flutter run --dart-define=ENV=prod        # .env.prod
```

## Configuration

`.env.dev`, `.env.staging` and `.env.prod` are bundled as assets and selected by
`ENV`. Keys:

| Key | Purpose |
|---|---|
| `APP_NAME` | Display name shown for that environment |
| `API_BASE_URL` | Backend origin including `/api/v1` |
| `DEBUG_MODE` | Verbose logging |
| `SENTRY_DSN` | Crash reporting. Empty disables Sentry entirely (dev is blank on purpose) |

The welcome screen offers **Use on this device** and **Cloud sign-in**. The
on-device wallet opens offline, and its data stays on the device. Cloud users
can register or sign in with email and password. Android and macOS also
show Google and Telegram when those providers are configured on the API.
The app uses the system browser, and provider secrets are stored on the API.
See the [API configuration](https://github.com/RithyBondeth/Apsara-Wallet-API/blob/main/README.md#google-and-telegram-sign-in).

## Project layout

```
lib/
├── main.dart
├── app/                 # MaterialApp, theme, router wiring
├── routes/              # auto_route table (app_routes.gr.dart is generated)
├── l10n/                # app_en.arb, app_km.arb → generated/ (English + Khmer)
├── core/
│   ├── configs/         # Environment + ConfigService (.env loading)
│   ├── constants/       # AppConstants, route paths, feature flags
│   ├── networks/        # Dio client, interceptors, ApiException
│   ├── security/        # PIN codec, biometric unlock, app-lock storage
│   ├── storage(s)/      # secure storage, shared prefs, JSON snapshot cache
│   ├── monitoring/      # Sentry setup (no PII, tracing off)
│   ├── themes/          # design tokens (AppSpacing, colours, typography)
│   └── providers/, utils/, extensions/, enums/
├── shared/widgets/      # cross-feature UI: bottom bar, side menu, cards
└── features/            # one folder per screen group
    ├── auth/            # login, register, forgot/reset password
    ├── dashboard/
    ├── wallets/         # KHR/USD wallets, reorder, transfers
    ├── transactions/    # ledger, add/edit, CSV export
    ├── categories/
    ├── budget/
    ├── recurring/
    ├── scan/            # receipt OCR → transaction
    ├── analytics/
    ├── insights/        # rule-based spending insights
    ├── notifications/   # in-app inbox
    ├── profile/         # settings, security & privacy, change password,
    │                    # savings goals, legal, help & feedback
    └── security/        # app lock: PIN / biometric gate and lock screen
```

Each feature has a `data/` layer (API clients, repositories, Riverpod
providers) and/or `application/` (controllers), plus `presentation/`
(`screens/`, `widgets/`). State is Riverpod; navigation is auto_route.

### Device-only accounts

Choose **Use on this device** on Welcome to start without registration, tokens,
network access or a backend. The same wallets, transaction CRUD, transfers,
category management, monthly budgets, savings goals, recurring entries and
in-app notification inbox use a separate local ledger. Cloud sign-in remains
available and uses a separate ledger; switching modes does not upload, merge
or synchronize data. The local FX display uses the explicit 4,100 KHR/USD
fallback, not a live rate. Recurring entries post when the app runs them while
open; this does not schedule Android push notifications or background jobs.

The canonical local store is an AES-256-GCM encrypted JSON document in the app
support directory (`device-ledger.v1.enc`), with a random key in platform secure
storage. It is permanent finance storage, independent of SharedPreferences API
snapshots. Writes serialize, validate the entire candidate, flush a sibling file,
and atomically rename it; no failed write is published. This single-process
implementation suits the app's current full-ledger loading model. A future
background writer must use the same owner/queue or migrate to a transactional
multi-process database. Files are bounded to 25 MiB. Transaction history reads a
single device-ledger snapshot, and cloud history follows API pages to the end.

Local PIN/biometric settings have a separate secure-store namespace, retained
on sign-out and checked when reopening local mode. **Security → Delete device
data** explicitly removes the local finances and PIN. Sign-out retains them.
The encrypted key is independent of the PIN: the PIN is an application access
lock, not a key derivation secret. Android OS backup and device transfer are
excluded; use **Profile → Device backup & restore** to save portable backups
outside the app. Uninstalling/clearing the app or losing its secure-store key
can lose local data without an exported backup.

Portable `.apsara` backups use a user-chosen passphrase (12+ characters), a fresh
16-byte salt, PBKDF2-HMAC-SHA256 with 600,000 iterations, and AES-256-GCM with a
separate authenticated format context. The passphrase and device key are never
exported or persisted in the backup. Derivation runs on a worker isolate.
Restore checks format, authentication, schema and foreign keys before showing
wallet/transaction counts and confirming replacement. It preserves this
device's profile and PIN, never imports cloud credentials, and can recover an
unreadable local ledger from **Restore backup** on Welcome. A forgotten backup
passphrase cannot be recovered. Welcome permits restore only; exporting an
existing ledger requires opening the local account and its configured lock.

### Account and financial boundaries

`accountSessionProvider` changes before a new authenticated user is published.
Account data providers immediately replace previous values with empty data at
that boundary, rather than retaining another user's values during reload.
Raw JSON snapshots are namespaced by account; budget snapshots also include
the reporting month. Legacy unscoped snapshots are never read. Logout/deletion
clears financial snapshots, tokens and the cloud account PIN configuration.
The permanent local ledger and its separately scoped PIN remain intact.

Token refresh is shared across simultaneous 401s. Session epochs and serialized
secure-store writes prevent a delayed refresh from restoring a signed-out
session or overwriting another account. Offline/5xx refresh failures preserve
the session. Wallet identity is its backend UUID; names are display labels and
can be duplicated safely.

All persisted ledger amounts are whole KHR. USD entry and receipt conversion
use the same best-known FX rate as display (live, cached, then 4,100 fallback).
Displayed USD is the current equivalent of stored KHR, not a historical
original-dollar amount. Dashboard, insights, analytics and budget grouping use
the Cambodia calendar (UTC+07), including when the device is in another zone.
Dashboard and insights use the supplied/current clock rather than the latest
transaction's month. Ledger mutations refresh the budget totals as well.

### Deep links

The app registers the `apsarawallet://` scheme (Android intent-filter, iOS
`CFBundleURLTypes`) and handles links in Dart via `app_links`, so Flutter's
own deep-link routing is switched off in both manifests. Incoming URIs are
parsed by `core/deep_links/app_deep_link.dart` — anything unrecognised is
dropped — and opened on top of the current screen, or, at cold start, on top
of the splash's landing screen. The only link today is the password-reset
email: `apsarawallet://reset-password?token=…`, and its https twin
`https://wallet.apsara.social/reset-password?token=…`. The https form opens in the
app directly once Universal Links / App Links verify against the association
files that `Apsara-Wallet-Web` serves from `/.well-known` — that needs the
Associated Domains capability on the App ID (`ios/Runner/Runner.entitlements`)
and the signing fingerprint published on the web side.

### Receipt OCR

Text recognition runs natively through the `apsara/ocr` method channel —
Apple Vision on iOS (`ios/Runner/OcrPlugin.swift`, works on the Simulator) and
ML Kit on Android (`MainActivity.kt`). The parsing heuristics stay in pure
Dart (`features/scan/data/receipt_parser.dart`) so they are unit-testable.

## Tests

```bash
dart format lib test    # CI fails on unformatted files
flutter analyze
flutter test
```

`test/` mixes unit tests (parsers, repositories, insight engine), widget and
navigation tests, and golden tests. Goldens are rendered on a developer Mac;
`test/flutter_test_config.dart` allows ≤1% pixel drift so other machines and
CI don't fail on font rasterisation. To regenerate after an intentional UI
change:

```bash
flutter test --update-goldens
```

CI (`.github/workflows/ci.yml`) runs two jobs on every PR: `test`
(`gen-l10n`, a `dart format` check, `analyze`, the full suite) and `build`
(a debug Android APK and an unsigned iOS Simulator build), so manifest,
plist, Gradle and plugin-linking breakage is caught before merge.

## Localisation

Strings live in `lib/l10n/app_en.arb` and `lib/l10n/app_km.arb`. Add the key
to both, then run `flutter gen-l10n`. The generated files are committed, so
the app builds without a code-gen step in most editors.

## Release

See [RELEASE.md](RELEASE.md): pointing a build at the deployed API, crash
reporting, the upload keystore, and building the App Bundle / IPA.

## Related

- [Apsara-Wallet-API](https://github.com/RithyBondeth/Apsara-Wallet-API) — NestJS backend
- [Apsara-Wallet-Web](https://github.com/RithyBondeth/Apsara-Wallet-Web) — marketing site and the store
  compliance pages (`/privacy`, `/terms`, `/delete-account`, `/support`)

## Author

**Rithy Bondeth** — Full Stack Developer & AI Engineer

[![Portfolio](https://img.shields.io/badge/Portfolio-0A0A0A?style=for-the-badge&logo=vercel&logoColor=white)](https://bondeth.dev)
[![GitHub](https://img.shields.io/badge/GitHub-181717?style=for-the-badge&logo=github&logoColor=white)](https://github.com/RithyBondeth)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/rithy-bondeth-484073282/)

## License

Distributed under the MIT License. See [`LICENSE`](LICENSE) for details.
