# Personal Budget Manager (مدير الميزانية)

Offline personal finance app for Android (Flutter). Iraqi dinar (IQD) only, Arabic + English, light + dark.
All data stays on the device: no backend, no accounts, no internet needed.

## Stack
Flutter · Dart · SQLite via **Drift** (with migrations) · **Riverpod** · **fl_chart** · Flutter `gen-l10n` (ARB, Arabic RTL / English LTR) · Material 3.

## Features
- Income / expense transactions: add, edit, details, search, filter, delete → **Trash**, restore, permanent delete (confirmed)
- Quick entry from the dashboard (**+ Expense / + Income**) with a calculator keypad (digits, `00`/`000`, decimal, + − × ÷, =, ⌫, C)
- Categories + optional subcategories (icons, colors, activate/deactivate, safe delete), Iraqi default set in Arabic and English
- Dashboard: all-time balance, current-month summary, 6-month income-vs-expense chart, recent transactions
- Statistics: day / week / month / year / custom range, filters (type, category, subcategory), distribution donuts, top spending, activity summary, tap-through to the underlying transactions
- Full audit trail per transaction (created, edited with old/new values, deleted, restored, generated, permanently deleted – history survives permanent deletion)
- Recurring income (daily/weekly/monthly/yearly, start/end date, pause/resume/edit/cancel), generated at app start and on resume, duplicate-proof (unique key + checks), catches up missed periods
- Backup / restore to a JSON file using Android's file picker, with SHA-256 integrity check, structural validation and an explicit "replace all data" confirmation (offers to back up current data first); restore is atomic
- Settings: language, theme, backup, restore, about, version; preferences are persisted

Money is stored as integer dinars (no floating point). Generated code (`*.g.dart`, `lib/l10n/app_localizations*.dart`) is **not** committed; CI and the commands below create it.

## Build locally
```bash
flutter pub get
python3 tool/gen_arb.py        # only if you edit translations in tool/gen_arb.py
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
# first time only, if there is no android/ folder:
flutter create --platforms=android --org com.budgetmanager --project-name personal_budget_manager /tmp/scaffold && cp -r /tmp/scaffold/android ./android
flutter analyze
flutter test        # needs libsqlite3 installed (Linux: sudo apt install libsqlite3-dev)
flutter build apk --release
```

## GitHub Actions
`.github/workflows/build-apk.yml` runs on every push: Java 17 → Flutter stable → gen android files → pub get → gen-l10n → build_runner → static checks → analyze → tests → release APK → uploads artifact **personal-budget-manager-apk**.

Download: GitHub repo → **Actions** → latest run → **Artifacts** → `personal-budget-manager-apk` → unzip → `app-release.apk` → copy to the phone and install (allow "install unknown apps").
The APK is signed with the debug key (fine for personal use; add your own keystore for Play Store publishing).

## Translations
Edit `tool/gen_arb.py` (one table → both ARB files) and run it, or edit the ARB files directly; `tool/check_project.py` verifies that both languages have identical keys and every key used in code exists.
