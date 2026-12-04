# Dogar Foods & Sajji POS System

Standalone Flutter application repository.

## Required product scope
- Android POS and responsive web dashboard; red/white professional design.
- Roles: Owner, Manager, Cashier, Order Taker, Kitchen.
- Dine-in, Takeaway, Delivery, Online.
- Editable halls/floors/tables.
- Itemized customer bill and Kitchen KOT. Both show order number/type, hall/table, Served By order-taker name, every item and quantity.
- Separate kitchen and customer printer profiles: Bluetooth, Wi-Fi/LAN, USB/OTG subject to printer model/device compatibility.
- PKR default currency; allow international and custom currencies.
- Menu, staff, settings, reports, payment details and multi-device sync.
- Reusable restaurant profile, tax, menu, tables, permissions and printer routing.
- Firebase Spark/free tier target; do not enable billing or Firebase Storage.

## Newly confirmed features
1. **Offline billing and automatic sync**
   - Billing, order creation, KOT queue and order completion must continue without internet.
   - Save every offline change locally in a durable on-device database (not memory only).
   - When connectivity returns, sync queued changes automatically with Firestore.
   - Prevent duplicate orders during retries; show sync state (Pending / Synced / Needs attention).
   - Preserve order timestamps and audit details. Handle conflicts rather than silently overwriting data.

2. **Smart printer routing**
   - Configurable printer profiles by branch, hall/floor and purpose (customer bill vs kitchen KOT).
   - Route each print job to its assigned printer automatically.
   - Support compatible Bluetooth and Wi-Fi/LAN thermal printers; USB/OTG only where Android device and printer support it.
   - Include test print, connection status, retry/reprint queue and manual fallback printer selection.
   - Printer routing must be configurable by Owner and should not block billing if a printer is offline.

3. **Backup and restore**
   - Scheduled backups of business data, settings, menu, branches, staff configuration and reports.
   - Owner-only backup/restore controls, with backup date, size and restore confirmation.
   - Validate a backup before restore and keep a pre-restore safety copy.
   - Do not put secrets/passwords or Firebase credentials in backups.
   - Use an approved free storage destination or user-controlled local export; no Firebase Storage dependency.

4. **Multiple branch support**
   - One Owner account manages multiple branches.
   - Each branch has isolated orders, staff/floors, halls/tables, printers, menu availability and reports.
   - Owner can switch branch and view consolidated or branch-specific reports.
   - Every record must carry a branch identifier; enforce access permissions in backend rules.

5. **Barcode and QR menu**
   - Owner can generate/print a branch-specific customer QR code.
   - Scanning opens a mobile-friendly menu with categories, item details and prices.
   - QR menu must be viewable without requiring an account.
   - Keep online ordering as a later extension: cart, order submission, branch selection and POS/KOT integration.

## Current honest implementation status
The current mobile shell has a red/white dashboard, order entry, itemized bill preview, KOT list, hall list, starter menu/staff/settings screens and PKR currency selector. A basic Sales & Cash Control screen is a prototype and uses temporary in-memory data.

The five newly confirmed features are being implemented incrementally. Current source now saves orders and core branch/menu/printer settings locally using SharedPreferences JSON, reloads them after restart, retries queued Firestore uploads every 30 seconds, provides JSON backup export/restore, scopes dashboard/reports to the active branch, and generates a branch-specific QR URL with a menu preview. These are early implementations and are not yet production-validated.

Important remaining work: the Firebase options currently point to the unrelated `committee-plus` project, so cloud uploads are deliberately blocked until a dedicated Dogar Firebase project and secure Firestore rules are configured. SharedPreferences JSON is a lightweight local store, not a full transactional SQLite database. Firestore multi-device conflict handling and staff/branch security are not complete. Printer profiles are still configuration only; actual Bluetooth/Wi-Fi/LAN/USB ESC/POS drivers and automatic bill/KOT print routing are not connected. The QR generator points to the restaurant website `/menu` route, which must be deployed before customers can use it. Backup export/restore currently restores orders and core restaurant/branch/menu settings; automated scheduled cloud backup and full device testing remain. Do not treat a successful APK build as proof that every feature works.

GitHub Actions is configured to build a debug APK and web artifact on pushes to main.
