# Dogar Foods & Sajji POS

Offline-first Flutter Android POS for Dogar Foods & Sajji.

## Current direction

- Single local Owner/Administrator mode; app opens directly without internet login.
- No Firebase Authentication, Firestore, cloud sync or staff passwords.
- Order Taker names and per-branch / per-floor table assignments remain.
- Each order records its Order Taker, branch, hall/floor and table.
- Orders and configuration are stored in a local SQLite database inside the app's private device storage.
- Local folder name: Dogar POS.
- Managed folders are created for Database, Backups, Daily Reports, Sales Reports, Item Reports, Bills, KOT Records, Restaurant Logo, Exported Data and Restore History.
- Automatic timestamped backup snapshots are created locally while the app is running; the app currently saves its working data every 5 seconds and creates a verified automatic backup after each save (with an additional 10-second backup timer), keeping the newest 30 automatic backup files.
- Owner can view and restore automatic backups, create a manual local snapshot, delete selected old backups after confirmation, and import/export portable JSON backups.
- Backup & Data Management can export order/sales and item-level CSV reports through Android's file picker.
- A first-run 12-step interactive setup wizard has Next/Back, optional-step skip, section shortcuts and saved progress.

## Existing POS functionality to preserve

- Dine-in, takeaway and delivery order flows already present in the app.
- Separate order numbers and KOTs for multiple orders on one table.
- Combined final bill for same-table orders.
- Order cancellation with mandatory reason.
- Discount reason capture.
- Kitchen status and preparation timers.
- Restaurant settings, branches, halls/floors, tables, menu and prices.
- Order Taker assignment and order attribution.
- Daily sales, item sales, cash and expense screens.
- Sajji quantity reporting: Full = 1, Half = 0.5, Quarter = 0.25.
- Branch-specific QR menu generator (the public website menu route still requires deployment).

## Important implementation notes

- The app now uses SQLite transactions for order records and local configuration. A one-time migration reads legacy JSON files and preserves the originals; verify the migrated record counts on the target phone before deleting any old app data.
- The app-private Dogar POS folder is managed by the app. Android may restrict direct browsing of app-private folders in file managers; use Backup & Restore and Android's file picker to view, restore or export portable backups.
- If SQLite opening detects a damaged database, the app preserves the damaged database file and attempts recovery from the newest readable local backup. This recovery path still requires real-device corruption/recovery testing.
- The 5-second save and 10-second backup timers run while the app process is active. Android does not guarantee periodic work after force-stop or while the app is not running. Critical changes are saved immediately, and the app creates a new backup after it is reopened.
- Phone factory reset, uninstall, storage failure or physical device damage can still destroy app-private data. Export occasional copies to another folder or device.
- Firebase/Firestore cloud records have not been downloaded or migrated by this repository conversion. Legacy local JSON files are migrated; if the old Firebase project contains records that are not present locally, export them separately from Firebase before relying on this offline build.
- Physical thermal printer drivers/routing and QR website deployment are not connected in this build.
- Full phone-level offline, force-stop, reboot, database-corruption, backup/restore and report tests must be completed on the actual restaurant device.
- Do not treat a successful APK build as proof that every operational feature has passed real-device testing.

## Build

GitHub Actions generates Android platform files, runs Flutter dependency resolution and analysis, then builds a release APK. See the Actions tab for the latest build and its artifact.
