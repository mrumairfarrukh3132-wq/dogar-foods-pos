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
- Menu, staff, settings, reports, payment details, offline queue and multi-device sync.
- Reusable restaurant profile, tax, menu, tables, permissions and printer routing.
- Firebase Spark/free tier target; do not enable billing or Firebase Storage.

## Current honest status
The first mobile shell contains a red/white dashboard, order entry, itemized bill preview, KOT list, hall list, starter menu/staff/settings screens and PKR currency selector. It is NOT yet production complete. Authentication, secure roles, Firestore rules/data, persistence, offline sync, actual printer drivers, payment workflows, full reporting/export and hosting deployment remain to be implemented and tested. Starter order data currently disappears when the app closes.

GitHub Actions is configured to build a debug APK and web artifact on pushes to main.
