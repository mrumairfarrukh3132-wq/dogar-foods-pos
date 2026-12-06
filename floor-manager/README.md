# Dogar Floor Manager

Standalone, fully offline Flutter application. It does not connect to Dogar POS, Firebase, a server, or cloud storage.

## Local architecture
- SQLite database on the device (sqflite)
- Persistent hall, table, reservation, waitlist and occupancy records
- Occupancy timer is calculated from the persisted UTC start timestamp, so it remains correct after app restart
- Role selection (Owner, Manager, GRO) is local device access control only; it is not cloud authentication
- No internet permission or network dependency

## Build
```bash
cd floor-manager
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

## Current implementation scope
This repository contains the offline app foundation and working local operations: hall/table CRUD, floor canvas drag-and-drop, table status, seating/checkout, occupancy history, reservations, waitlist and local dashboard. Advanced functions such as full cabin workflow, table merge/split, report export, encrypted multi-user accounts and backup restore require additional implementation and device validation before production deployment.

## Data safety
Use the in-app database backup/export before uninstalling or clearing app data. Android app uninstall normally deletes its private SQLite database.
