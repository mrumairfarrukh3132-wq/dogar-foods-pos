import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'management.dart';
import 'offline_services.dart';
import 'bluetooth_kot.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Create the local data and backup folders before the first screen opens.
  await PosOfflineStore.dataDirectory();
  runApp(const DogarApp());
}

const red = Color(0xFFC62828);
List<String> get halls => posHalls;
Map<String, List<String>> get floorOrderTakers => posOrderTakers;
final Map<String, double> menu = posMenu;

// Cash and order data are persisted locally in the SQLite database.


class Order {
  Order(this.no, this.type, this.branch, this.hall, this.table, this.served, this.items, this.subtotal, this.discount, this.discountGivenBy, this.discountFor, this.discountReason, this.total, this.currency, {DateTime? createdAt, this.completed = false, this.kotSent = false, DateTime? kotSentAt, this.cancelled = false, this.cancelReason = '', DateTime? cancelledAt, DateTime? completedAt, this.syncStatus = 'pending', this.expectedMinutes = 10, this.kitchenStatus = 'Sent'}) : createdAt = createdAt ?? DateTime.now(), kotSentAt = kotSentAt, completedAt = completedAt, cancelledAt = cancelledAt;
  factory Order.fromJson(Map<String, dynamic> json) => Order(
    (json['no'] as num).toInt(), json['type'] as String? ?? 'Dine-in',
    json['branch'] as String? ?? 'Main Branch', json['hall'] as String? ?? '—',
    json['table'] as String? ?? '—', json['served'] as String? ?? '',
    Map<String, int>.from((json['items'] as Map? ?? {}).map((k, v) => MapEntry(k.toString(), (v as num).toInt()))),
    (json['subtotal'] as num? ?? 0).toDouble(), (json['discount'] as num? ?? 0).toDouble(),
    json['discountGivenBy'] as String? ?? '', json['discountFor'] as String? ?? '',
    json['discountReason'] as String? ?? '', (json['total'] as num? ?? 0).toDouble(),
    json['currency'] as String? ?? 'PKR',
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
    completed: json['completed'] == true,
    kotSent: json['kotSent'] == true,
    kotSentAt: DateTime.tryParse(json['kotSentAt']?.toString() ?? ''),
    completedAt: DateTime.tryParse(json['completedAt']?.toString() ?? ''),
    cancelled: json['cancelled'] == true,
    cancelReason: json['cancelReason'] as String? ?? '',
    cancelledAt: DateTime.tryParse(json['cancelledAt']?.toString() ?? ''),
    syncStatus: json['syncStatus'] as String? ?? 'pending',
    expectedMinutes: (json['expectedMinutes'] as num? ?? 10).toInt(),
    kitchenStatus: json['kitchenStatus'] as String? ?? 'Sent',
  );
  Map<String, dynamic> toJson() => {
    'localId': base64Url.encode(utf8.encode('${branch}:${no}:${createdAt.microsecondsSinceEpoch}')).replaceAll('=', ''), 'no': no, 'type': type, 'branch': branch,
    'hall': hall, 'table': table, 'served': served, 'items': items,
    'subtotal': subtotal, 'discount': discount, 'discountGivenBy': discountGivenBy,
    'discountFor': discountFor, 'discountReason': discountReason, 'total': total,
    'currency': currency, 'createdAt': createdAt.toIso8601String(),
    'completed': completed, 'kotSent': kotSent, 'kotSentAt': kotSentAt?.toIso8601String(), 'completedAt': completedAt?.toIso8601String(), 'cancelled': cancelled, 'cancelReason': cancelReason, 'cancelledAt': cancelledAt?.toIso8601String(), 'syncStatus': syncStatus, 'expectedMinutes': expectedMinutes, 'kitchenStatus': kitchenStatus,
  };
  final int no;
  final String type, branch, hall, table, served, currency;
  final Map<String, int> items;
  double subtotal, discount;
  String discountGivenBy, discountFor, discountReason;
  double total;
  DateTime createdAt;
  bool completed, kotSent, cancelled;
  String cancelReason;
  DateTime? kotSentAt, completedAt, cancelledAt;
  String syncStatus;
  int expectedMinutes;
  String kitchenStatus;
  int get minutesLate => (DateTime.now().difference(kotSentAt ?? createdAt).inMinutes - expectedMinutes).clamp(0, 100000);
  void mergeItems(Order newer) {
    syncStatus = 'pending';
    if (newer.expectedMinutes > expectedMinutes) expectedMinutes = newer.expectedMinutes;
    for (final entry in newer.items.entries) { items.update(entry.key, (v) => v + entry.value, ifAbsent: () => entry.value); }
    subtotal += newer.subtotal;
    discount += newer.discount;
    if (newer.discount > 0) {
      discountGivenBy = [discountGivenBy, newer.discountGivenBy].where((v) => v.trim().isNotEmpty).join(', ');
      discountFor = [discountFor, newer.discountFor].where((v) => v.trim().isNotEmpty).join(', ');
      discountReason = [discountReason, newer.discountReason].where((v) => v.trim().isNotEmpty).join('; ');
    }
    total = (subtotal - discount).clamp(0, subtotal).toDouble();
  }
}


class DogarPageTransitionsBuilder extends PageTransitionsBuilder {
  const DogarPageTransitionsBuilder();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondaryAnimation,
      Widget child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final slide = Tween<Offset>(begin: const Offset(0.12, 0), end: Offset.zero).animate(curved);
    final fade = Tween<double>(begin: 0.72, end: 1).animate(curved);
    final scale = Tween<double>(begin: 0.985, end: 1).animate(curved);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: slide,
        child: ScaleTransition(scale: scale, alignment: Alignment.center, child: child),
      ),
    );
  }
}

class DogarApp extends StatelessWidget {
  const DogarApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Restaurant POS',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFFC62828),
        onPrimary: Colors.white,
        secondary: Color(0xFF8E1717),
        onSecondary: Colors.white,
        surface: Colors.white,
        onSurface: Color(0xFF292929),
        error: Color(0xFFC62828),
      ),
      scaffoldBackgroundColor: const Color(0xFFF7F7F7),
      appBarTheme: const AppBarTheme(
        centerTitle: false, backgroundColor: Colors.white, foregroundColor: Color(0xFF292929),
        elevation: 0, surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(color: Color(0xFF292929), fontSize: 19, fontWeight: FontWeight.w900),
      ),
      cardTheme: CardThemeData(
        color: Colors.white, surfaceTintColor: Colors.transparent, elevation: 1.5,
        shadowColor: Color(0x1AC62828),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        width: 304, shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white, indicatorColor: Color(0x1AC62828),
        elevation: 8, height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          color: states.contains(WidgetState.selected) ? red : const Color(0xFF777777),
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
          fontSize: 11,
        )),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white, surfaceTintColor: Colors.transparent, elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(color: Color(0xFF292929), fontWeight: FontWeight.w600),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titleTextStyle: const TextStyle(color: Color(0xFF292929), fontSize: 22, fontWeight: FontWeight.w900),
        contentTextStyle: const TextStyle(color: Color(0xFF555555), fontSize: 15),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: const Color(0xFFFAFAFA),
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE7E7E7))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE7E7E7))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: red, width: 1.6)),
        labelStyle: const TextStyle(color: Color(0xFF777777)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: red, foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      )),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: DogarPageTransitionsBuilder(),
        TargetPlatform.iOS: DogarPageTransitionsBuilder(),
        TargetPlatform.linux: DogarPageTransitionsBuilder(),
        TargetPlatform.macOS: DogarPageTransitionsBuilder(),
        TargetPlatform.windows: DogarPageTransitionsBuilder(),
      }),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final orders = <Order>[];
  Timer? syncTimer;
  Timer? automaticBackupTimer;
  Timer? dashboardTimer;
  Timer? alertBeepTimer;
  StreamSubscription<Map<String, dynamic>>? _kitchenStatusSubscription;
  bool _dataLoaded = false, _savingData = false, _backupFailureShown = false;
  int next = 1001, tab = 0;
  String currency = posCurrency, restaurant = posRestaurantName;
  List<Order> get activeBranchOrders => orders.where((o) => o.branch == posActiveBranch).toList();
  double get sales => activeBranchOrders.fold(0, (s, o) => s + o.total);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _kitchenStatusSubscription = DogarBluetoothKot.statusUpdates.listen(_handleKitchenStatus, onError: (error) => debugPrint('Kitchen status stream error: $error'));
    _restoreLocalOrders();
    syncTimer = Timer.periodic(const Duration(seconds: 5), (_) { if (_dataLoaded) _saveEverything(); });
    automaticBackupTimer = Timer.periodic(const Duration(seconds: 10), (_) { if (_dataLoaded) _createAutomaticBackup(); });
    dashboardTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
        final hasCritical = activeBranchOrders.any((o) => o.kotSent && !o.completed && !o.cancelled && o.minutesLate >= 5);
        if (hasCritical && (alertBeepTimer == null || !alertBeepTimer!.isActive)) {
          alertBeepTimer = Timer.periodic(const Duration(seconds: 4), (_) {
            if (mounted && activeBranchOrders.any((o) => o.kotSent && !o.completed && !o.cancelled && o.minutesLate >= 5)) {
              SystemSound.play(SystemSoundType.alert);
            } else { alertBeepTimer?.cancel(); alertBeepTimer = null; }
          });
          SystemSound.play(SystemSoundType.alert);
        } else if (!hasCritical) { alertBeepTimer?.cancel(); alertBeepTimer = null; }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_dataLoaded && (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached)) {
      _saveEverything(createBackup: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    syncTimer?.cancel();
    automaticBackupTimer?.cancel();
    dashboardTimer?.cancel();
    alertBeepTimer?.cancel();
    _kitchenStatusSubscription?.cancel();
    super.dispose();
  }

  Future<void> _restoreLocalOrders() async {
    final config = await PosOfflineStore.loadConfiguration();
    if (config.isNotEmpty) {
      posRestaurantName = config['restaurantName'] as String? ?? posRestaurantName;
      posRestaurantAddress = config['restaurantAddress'] as String? ?? posRestaurantAddress;
      posRestaurantPhone = config['restaurantPhone'] as String? ?? posRestaurantPhone;
      posRestaurantLogoBase64 = config['restaurantLogoBase64'] as String? ?? posRestaurantLogoBase64;
      posRestaurantDisplayText = config['restaurantDisplayText'] as String? ?? posRestaurantDisplayText;
      posCurrency = config['currency'] as String? ?? posCurrency;
      posBranches
        ..clear()
        ..addAll(List<String>.from(config['branches'] as List? ?? posBranches));
      if (posBranches.isEmpty) posBranches.add('Main Branch');
      posActiveBranch = posBranches.contains(config['activeBranch']) ? config['activeBranch'] as String : posBranches.first;
      final hallsData = config['hallsByBranch'] as Map? ?? {};
      posHallsByBranch
        ..clear()
        ..addAll(hallsData.map((k,v) => MapEntry(k.toString(), List<String>.from(v as List))));
      final tablesData = config['tablesByBranch'] as Map? ?? {};
      posTablesByBranch
        ..clear()
        ..addAll(tablesData.map((k,v) => MapEntry(k.toString(), (v as Map).map((h,ts) => MapEntry(h.toString(), List<String>.from(ts as List))))));
      final takersData = config['orderTakersByBranch'] as Map? ?? {};
      posOrderTakersByBranch
        ..clear()
        ..addAll(takersData.map((k,v) => MapEntry(k.toString(), (v as Map).map((h,ts) => MapEntry(h.toString(), List<String>.from(ts as List))))));
      final assignmentsData = config['orderTakerTablesByBranch'] as Map? ?? {};
      posOrderTakerTablesByBranch
        ..clear()
        ..addAll(assignmentsData.map((branch, hallsData) => MapEntry(
          branch.toString(),
          (hallsData as Map).map((hall, takers) => MapEntry(
            hall.toString(),
            (takers as Map).map((taker, tables) => MapEntry(taker.toString(), List<String>.from(tables as List))),
          )),
        )));
      final defaults = config['defaultHallByBranch'] as Map? ?? {};
      posDefaultHallByBranch
        ..clear()
        ..addAll(defaults.map((k,v) => MapEntry(k.toString(), v.toString())));
      final menuData = config['menu'] as Map? ?? {};
      if (menuData.isNotEmpty) {
        menu
          ..clear()
          ..addAll(menuData.map((k,v) => MapEntry(k.toString(), (v as num).toDouble())));
      }
      posMenuCategories
        ..clear()
        ..addAll(List<String>.from(config['menuCategories'] as List? ?? posMenuCategories));
      final categoryIcons = config['menuCategoryIcons'] as Map? ?? {};
      posMenuCategoryIcons..clear()..addAll(categoryIcons.map((k,v)=>MapEntry(k.toString(),v.toString())));
      for(final cat in posMenuCategories){posMenuCategoryIcons.putIfAbsent(cat,()=>posDefaultCategoryIcon(cat));}
      final prepData = config['menuPrepMinutes'] as Map? ?? {};
      posMenuPrepMinutes..clear()..addAll(prepData.map((k,v) => MapEntry(k.toString(), (v as num).toInt())));
      final staffData = config['staffProfiles'] as Map? ?? {};
      if (staffData.isNotEmpty) { posStaffProfiles..clear()..addAll(staffData.map((k,v) => MapEntry(k.toString(), Map<String,dynamic>.from(v as Map)))); }
      posOpeningCash = (config['openingCash'] as num? ?? posOpeningCash).toDouble();
      posCashExpenses
        ..clear()
        ..addAll((config['cashExpenses'] as List? ?? []).whereType<Map>().map((e) {
          final item = Map<String, dynamic>.from(e);
          final rawDate = item['date'];
          item['date'] = rawDate is DateTime
              ? rawDate
              : DateTime.tryParse(rawDate?.toString() ?? '') ?? DateTime.now();
          item['amount'] = (item['amount'] as num? ?? 0).toDouble();
          return item;
        }));
      final catData = config['menuCategoryByItem'] as Map? ?? {};
      posMenuCategoryByItem
        ..clear()
        ..addAll(catData.map((k,v) => MapEntry(k.toString(), v.toString())));
      posPrinterMode = config['printerMode'] as String? ?? posPrinterMode;
      posBillPrinter = config['billPrinter'] as String? ?? posBillPrinter;
      posKotPrinter = config['kotPrinter'] as String? ?? posKotPrinter;
      posPrinterConnection = config['printerConnection'] as String? ?? posPrinterConnection;
    }
    if (!mounted) return;
    final saved = await PosOfflineStore.loadOrders();
    if (saved.isEmpty) { setState(() { restaurant = posRestaurantName; currency = posCurrency; }); _dataLoaded = true; _showFirstRunGuide(); return; }
    final restored = saved.map(Order.fromJson).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    setState(() {
      orders
        ..clear()
        ..addAll(restored);
      next = (orders.map((o) => o.no).fold<int>(1000, (a, b) => a > b ? a : b)) + 1;
      restaurant = posRestaurantName;
      currency = posCurrency;
    });
    await PosOfflineStore.syncPending();
    _dataLoaded = true;
    _showFirstRunGuide();
  }

  Future<void> _showFirstRunGuide() async {
    final prefs = await SharedPreferences.getInstance();
    const seenKey = 'dogar_pos_setup_wizard_v1_complete';
    if (prefs.getBool(seenKey) == true || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      open(OwnerSetupWizardPage(
        onOpenStep: _openSetupStep,
        onComplete: () async {
          await prefs.setBool(seenKey, true);
        },
      ));
    });
  }

  Future<void> _openSetupStep(int step) async {
    switch (step) {
      case 0:
        final v = await Navigator.push<PosSettings>(context, MaterialPageRoute(
          builder: (_) => PosSettingsPage(name: restaurant, currency: currency,
            address: posRestaurantAddress, phone: posRestaurantPhone,
            logoBase64: posRestaurantLogoBase64, displayText: posRestaurantDisplayText)));
        if (v != null && mounted) {
          setState(() {
            restaurant = v.name; currency = v.currency;
            posRestaurantName = v.name; posCurrency = v.currency;
            posRestaurantAddress = v.address; posRestaurantPhone = v.phone;
            posRestaurantLogoBase64 = v.logoBase64; posRestaurantDisplayText = v.displayText;
          });
          await posSaveConfiguration();
        }
        break;
      case 1:
        open(BranchManagementPage(usedBranches: orders.map((o) => o.branch).toSet()));
        break;
      case 2:
      case 3:
        open(const HallsPage());
        break;
      case 4:
      case 5:
        open(const MenuManagementPage());
        break;
      case 6:
      case 7:
        open(const FloorStaffPage());
        break;
      case 8:
        open(SalesCashControlPage(orders: activeBranchOrders, currency: currency));
        break;
      case 9:
        newOrder();
        break;
      case 10:
        open(KitchenPage(
          orders: activeBranchOrders.where((o) => !o.completed && !o.cancelled).toList(),
          defaultFloor: posDefaultHallByBranch[posActiveBranch] ?? posCashierDefaultHall,
          onKotSent: (o) { _sendKotBluetooth(o); },
          onCancel: _cancelOrder,
          onComplete: (group) { final completedAt = DateTime.now(); setState(() { for (final o in group) { o.completed = true; o.completedAt = completedAt; } }); _persistLocalOrders(); },
        ));
        break;
      case 11:
        open(BackupRestorePage(orders: orders, onRestored: (items) {
          setState(() { orders..clear()..addAll(items); next = (orders.map((o) => o.no).fold<int>(1000, (a,b) => a>b?a:b))+1; });
          _persistLocalOrders();
        }));
        break;
    }
  }

  void _handleKitchenStatus(Map<String, dynamic> update) {
    final id = update['orderId']?.toString() ?? '';
    final status = update['status']?.toString() ?? '';
    if (id.isEmpty || status.isEmpty) return;
    final order = orders.where((o) => o.toJson()['localId'] == id).firstOrNull;
    if (order == null || order.kitchenStatus == status) return;
    setState(() { order.kitchenStatus = status; });
    _persistLocalOrders();
    if (mounted) {
      SystemSound.play(SystemSoundType.alert);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kitchen update: Order #${order.no} — $status')));
    }
  }

  Future<void> _sendKotBluetooth(Order order) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final devices = await DogarBluetoothKot.pairedDevices();
      if (devices.isEmpty) {
        throw Exception('POS phone ko Kitchen/Relay phone ke sath Android Bluetooth Settings mein pair karein, phir KOT dobara send karein.');
      }
      var mac = prefs.getString('dogar_kot_bluetooth_mac');
      if (mac == null || !devices.any((device) => device['address'] == mac)) {
        if (!mounted) return;
        mac = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Kitchen Bluetooth Device'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(mainAxisSize: MainAxisSize.min, children: devices.map((device) =>
                ListTile(
                  leading: const Icon(Icons.bluetooth, color: red),
                  title: Text(device['name'] ?? 'Bluetooth device'),
                  subtitle: Text(device['address'] ?? ''),
                  onTap: () => Navigator.pop(dialogContext, device['address']),
                )).toList()),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel'))],
          ),
        );
        if (mac == null) return;
        await prefs.setString('dogar_kot_bluetooth_mac', mac);
      }
      await DogarBluetoothKot.sendKot(mac: mac, order: order.toJson());
      if (!mounted) return;
      setState(() { order.kotSent = true; order.kotSentAt = DateTime.now(); order.kitchenStatus = 'Sent'; });
      await _persistLocalOrders();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('KOT #${order.no} Bluetooth se Kitchen ko bhej diya gaya.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('KOT Bluetooth send nahi hua: $error'), duration: const Duration(seconds: 6)),
      );
    }
  }

  Future<void> _cancelOrder(Order order) async {
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancel Order #${order.no}?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cancellation reason is required.'),
          const SizedBox(height: 10),
          TextField(controller: reason, autofocus: true, maxLines: 3, maxLength: 200,
            decoration: const InputDecoration(labelText: 'Cancellation reason', hintText: 'Enter why this order is being cancelled')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Keep Order')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white),
            onPressed: () {
              if (reason.text.trim().isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(const SnackBar(content: Text('Please enter a cancellation reason.')));
                return;
              }
              Navigator.pop(dialogContext, true);
            },
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() {
        order.cancelled = true;
        order.cancelReason = reason.text.trim();
        order.cancelledAt = DateTime.now();
      });
      await _persistLocalOrders();
    }
    reason.dispose();
  }

  Future<void> _persistLocalOrders({bool backup = true}) async {
    await PosOfflineStore.saveOrders(orders.map((o) => o.toJson()).toList());
    if (backup && _dataLoaded) await _createAutomaticBackup();
  }

  Future<void> _createAutomaticBackup() async {
    if (!_dataLoaded) return;
    try {
      final config = await PosOfflineStore.loadConfiguration();
      await PosOfflineStore.createAutomaticBackup({
        ...config,
        'orders': orders.map((o) => o.toJson()).toList(),
      });
      _backupFailureShown = false;
    } catch (error) {
      debugPrint('POS automatic backup failed: $error');
      if (mounted && !_backupFailureShown) {
        _backupFailureShown = true;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Automatic backup fail hua. Phone storage check karein.')));
      }
    }
  }

  Future<void> _saveEverything({bool createBackup = false}) async {
    if (!_dataLoaded || _savingData) return;
    _savingData = true;
    try {
      await _persistLocalOrders(backup: false);
      await posSaveConfiguration();
      if (createBackup) await _createAutomaticBackup();
    } catch (error) {
      debugPrint('POS auto-save failed: $error');
    } finally {
      _savingData = false;
    }
  }

  void open(Widget page) async { await Navigator.push(context, MaterialPageRoute(builder: (_) => page)); if (mounted) setState(() {}); }
  void newOrder() => open(NewOrder(no: next, currency: currency, activeOrders: activeBranchOrders, onSave: (o) async {
    // Every visit/order gets its own number and its own KOT, even when the table is already occupied.
    setState(() { orders.insert(0, o); next++; });
    await _persistLocalOrders();
    return o;
  }));

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _dashboard(),
      OrdersPage(orders: activeBranchOrders, onCancel: _cancelOrder),
      KitchenPage(
        orders: activeBranchOrders.where((o) => !o.completed && !o.cancelled).toList(),
        defaultFloor: posDefaultHallByBranch[posActiveBranch] ?? posCashierDefaultHall,
        onKotSent: (o) { _sendKotBluetooth(o); },
        onCancel: _cancelOrder,
        onComplete: (group) { final completedAt = DateTime.now(); setState(() { for (final o in group) { o.completed = true; o.completedAt = completedAt; } }); _persistLocalOrders(); },
      ),
      CompleteOrdersPage(orders: activeBranchOrders.where((o) => o.completed && !o.cancelled).toList()),
      ReportsPage(orders: activeBranchOrders, currency: currency),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(restaurant, style: const TextStyle(fontWeight: FontWeight.w900))),
      drawer: Drawer(child: ListView(children: [
        const DrawerHeader(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xff8e0000), red], begin: Alignment.topLeft, end: Alignment.bottomRight)), child: Align(
          alignment: Alignment.bottomLeft,
          child: Text('RESTAURANT\nCONTROL PANEL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22)),
        )),
        _drawerHeading('DAILY OPERATIONS'),
        _nav(Icons.home_outlined, 'Home', () => setState(() => tab = 0)),
        _nav(Icons.add_shopping_cart, 'New Order', newOrder),
        _nav(Icons.receipt_long_outlined, 'Orders', () => setState(() => tab = 1)),
        _nav(Icons.soup_kitchen, 'Kitchen', () => setState(() => tab = 2)),
        _nav(Icons.table_restaurant, 'Tables', () => open(const HallsPage())),
        if (posCurrentCashier.startsWith('Owner')) ...[
          _drawerHeading('RESTAURANT MANAGEMENT'),
          _nav(Icons.settings, 'Restaurant Settings', () async {
            final v = await Navigator.push<PosSettings>(context, MaterialPageRoute(
              builder: (_) => PosSettingsPage(name: restaurant, currency: currency, address: posRestaurantAddress, phone: posRestaurantPhone, logoBase64: posRestaurantLogoBase64, displayText: posRestaurantDisplayText)));
            if (v != null && mounted) {
              setState(() { restaurant = v.name; currency = v.currency; posRestaurantName = v.name; posCurrency = v.currency; posRestaurantAddress = v.address; posRestaurantPhone = v.phone; posRestaurantLogoBase64 = v.logoBase64; posRestaurantDisplayText = v.displayText; });
              await posSaveConfiguration();
            }
          }),
          _nav(Icons.store, 'Branches', () => open(BranchManagementPage(usedBranches: orders.map((o) => o.branch).toSet()))),
          _nav(Icons.layers_outlined, 'Floors and Halls', () => open(const HallsPage())),
          _nav(Icons.table_restaurant, 'Tables Management', () => open(const HallsPage())),
          _nav(Icons.restaurant_menu, 'Menu and Categories', () => open(const MenuManagementPage())),
          _nav(Icons.badge, 'Order Takers', () => open(const FloorStaffPage())),
          _nav(Icons.qr_code_2, 'QR Menu', () => open(const PosQrMenuPage())),
          _drawerHeading('ACCOUNTS AND REPORTS'),
          _nav(Icons.point_of_sale, 'Cash', () => open(SalesCashControlPage(orders: activeBranchOrders, currency: currency))),
          _nav(Icons.money_off, 'Expenses', () => open(SalesCashControlPage(orders: activeBranchOrders, currency: currency))),
          _nav(Icons.today, 'Daily Sales', () => setState(() => tab = 4)),
          _nav(Icons.inventory_2_outlined, 'Item Sales', () => setState(() => tab = 4)),
          _nav(Icons.analytics_outlined, 'Reports', () => setState(() => tab = 4)),
          _drawerHeading('HELP AND DATA SAFETY'),
          _nav(Icons.menu_book_outlined, 'How to Use This App', () => open(const PosHowToUsePage())),
          _nav(Icons.backup, 'Backup and Restore', () => open(BackupRestorePage(orders: orders, onRestored: (items) { setState(() { orders..clear()..addAll(items); next = (orders.map((o) => o.no).fold<int>(1000, (a,b) => a>b?a:b))+1; }); _persistLocalOrders(); }))),
          _nav(Icons.folder_copy_outlined, 'Data Management', () => open(BackupRestorePage(orders: orders, onRestored: (items) { setState(() { orders..clear()..addAll(items); next = (orders.map((o) => o.no).fold<int>(1000, (a,b) => a>b?a:b))+1; }); _persistLocalOrders(); }))),
          _nav(Icons.info_outline, 'About', () => showAboutDialog(context: context, applicationName: 'Dogar Foods POS', applicationVersion: '1.0.1', applicationLegalese: 'Offline restaurant POS')),
        ],
      ])),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation, child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(.025, 0), end: Offset.zero).animate(animation), child: child)),
        child: KeyedSubtree(key: ValueKey(tab), child: pages[tab]),
      ),
      floatingActionButton: tab == 0 ? FloatingActionButton.extended(
        backgroundColor: red, foregroundColor: Colors.white, onPressed: newOrder,
        icon: const Icon(Icons.add), label: const Text('New Order', style: TextStyle(fontWeight: FontWeight.bold)),
      ) : null,
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          indicatorColor: const Color(0xFFFFE1E1),
          labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) =>
            TextStyle(
              color: states.contains(WidgetState.selected) ? red : Colors.black54,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w900 : FontWeight.w600,
            )),
          iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((states) =>
            IconThemeData(
              color: states.contains(WidgetState.selected) ? red : Colors.black54,
              size: 23,
            )),
        ),
        child: NavigationBar(
          backgroundColor: Colors.white,
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() => tab = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: red), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long, color: red), label: 'Orders'),
            NavigationDestination(icon: Icon(Icons.soup_kitchen_outlined), selectedIcon: Icon(Icons.soup_kitchen, color: red), label: 'Kitchen'),
            NavigationDestination(icon: Icon(Icons.checklist_rtl), selectedIcon: Icon(Icons.checklist, color: red), label: 'Complete'),
            NavigationDestination(icon: Icon(Icons.analytics_outlined), selectedIcon: Icon(Icons.analytics, color: red), label: 'Reports'),
          ],
        ),
      ),
    );
  }

  Widget _drawerHeading(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 18, 12, 6),
    child: Text(title, style: const TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w900, color: red)),
  );

  Widget _nav(IconData icon, String title, VoidCallback action) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        splashColor: red.withValues(alpha: .10),
        highlightColor: red.withValues(alpha: .05),
        onTap: () { Navigator.pop(context); action(); },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: red.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: red, size: 21),
            ),
            const SizedBox(width: 13),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
            const Icon(Icons.chevron_right, color: Color(0xFFB7B7B7), size: 20),
          ]),
        ),
      ),
    ),
  );

  Widget _dashboard() => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
    Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xffb71c1c), Color(0xffe53935)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: red.withValues(alpha: .22), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 66, height: 66, padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: posRestaurantLogoBase64.isNotEmpty
              ? Image.memory(base64Decode(posRestaurantLogoBase64), fit: BoxFit.contain)
              : const Icon(Icons.restaurant, color: red, size: 38)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('WELCOME BACK', style: TextStyle(color: Colors.white70, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
            const SizedBox(height: 5), Text(posRestaurantDisplayText, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3), Text(posRestaurantName, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ])),
        ]),
      ]),
    ),
    const SizedBox(height: 12),
    _pendingOrdersDashboardSection(),
    const SizedBox(height: 14),
    Row(children: [
      Expanded(child: _stat('RUNNING ORDERS', '${activeBranchOrders.where((o) => !o.completed && !o.cancelled).length}', Icons.receipt_long)),
      const SizedBox(width: 10),
      Expanded(child: _stat('TOTAL SALES', '$currency ${sales.toStringAsFixed(0)}', Icons.payments)),
    ]),
    const SizedBox(height: 20),
    const Text('QUICK ACTIONS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
    const SizedBox(height: 10),
    GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, childAspectRatio: 1.42, mainAxisSpacing: 10, crossAxisSpacing: 10, children: [
      _tile('Create Order', Icons.add_shopping_cart, newOrder),
      _tile('All Orders', Icons.receipt_long, () => setState(() => tab = 1)),
      _tile('Kitchen KOT', Icons.soup_kitchen, () => setState(() => tab = 2)),
      _tile('Halls & Tables', Icons.table_restaurant, () => open(const HallsPage())),
      _tile('Sales & Cash', Icons.point_of_sale, () => open(SalesCashControlPage(orders: orders, currency: currency))),
    ]),
    const SizedBox(height: 12),
    const Text('MANAGEMENT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
    ListTile(leading: const Icon(Icons.restaurant_menu, color: red), title: const Text('Menu & Prices'), trailing: const Icon(Icons.chevron_right), onTap: () => open(const MenuManagementPage())),
    ListTile(leading: const Icon(Icons.groups, color: red), title: const Text('Staff & Roles'), trailing: const Icon(Icons.chevron_right), onTap: () => open(const StaffManagementPage())),
  ]);

  Widget _pendingOrdersDashboardSection() {
    final pendingOrders = activeBranchOrders.where((o) => !o.completed && !o.cancelled).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('PENDING ORDERS', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: red.withValues(alpha: .09), borderRadius: BorderRadius.circular(20)),
            child: Text('${pendingOrders.length}', style: const TextStyle(color: red, fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 5),
        const Text('Tap an order to open Running Orders. KOT details sirf Kitchen ke KOT section mein milengi.',
          style: TextStyle(fontSize: 11, color: Colors.black54)),
        const SizedBox(height: 8),
        if (pendingOrders.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: Text('Abhi koi pending/running order nahi hai')))
        else
          ...pendingOrders.map((o) {
            final elapsed = DateTime.now().difference(o.kotSentAt ?? o.createdAt).inMinutes;
            final late = o.kotSent && o.minutesLate >= 1;
            final critical = o.kotSent && o.minutesLate >= 5;
            final color = critical ? Colors.red : (late ? Colors.deepOrange : (o.kotSent ? Colors.green : Colors.blueGrey));
            return Padding(padding: const EdgeInsets.only(top: 7), child: Material(
              color: color.withValues(alpha: .06), borderRadius: BorderRadius.circular(14),
              child: InkWell(borderRadius: BorderRadius.circular(14), onTap: () => setState(() => tab = 1),
                child: Padding(padding: const EdgeInsets.all(11), child: Row(children: [
                  Icon(o.kotSent ? Icons.soup_kitchen : Icons.pending_actions, color: color),
                  const SizedBox(width: 9),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Order #${o.no} • ${o.type}', style: const TextStyle(fontWeight: FontWeight.w900)),
                    Text('${o.hall} • Table ${o.table} • ${o.served}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    Text(o.kotSent ? 'Kitchen mein gaya: ${elapsed} min pehle' : 'Kitchen ko abhi send nahi hua',
                      style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w800)),
                  ])),
                  const Icon(Icons.chevron_right, color: Colors.black45),
                ])),
              ),
            ));
          }),
      ]),
    ));
  }

  static const int lateWarningMinutes = 1;
  static const int criticalWarningMinutes = 5;

  Widget _liveTablesSection() {
    final activeOrders = activeBranchOrders.where((o) => !o.completed).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final bookedTables = <String, List<Order>>{};
    final otherKitchenOrders = <Order>[];
    for (final order in activeOrders) {
      if (order.type == 'Dine-in' && order.table.trim().isNotEmpty && order.table != '—') {
        final key = '${order.hall}::${order.table}';
        bookedTables.putIfAbsent(key, () => <Order>[]).add(order);
      } else {
        otherKitchenOrders.add(order);
      }
    }
    final lateCount = activeOrders.where((o) => o.minutesLate >= lateWarningMinutes).length;
    Color statusColor(Order o) => o.minutesLate >= criticalWarningMinutes
        ? Colors.red : (o.minutesLate >= lateWarningMinutes ? Colors.deepOrange : const Color(0xff218653));
    Widget orderCard(Order o, {bool tableCard = false}) {
      final color = statusColor(o);
      final mins = o.minutesLate;
      return Material(
        color: color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => setState(() => tab = 2),
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: color.withValues(alpha: .45), width: 1.2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(tableCard ? Icons.table_restaurant : Icons.receipt_long, color: color, size: 22),
                const SizedBox(width: 7),
                Expanded(child: Text(tableCard ? o.table : o.type.toUpperCase(),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14))),
                if (mins >= lateWarningMinutes) Icon(Icons.warning_amber_rounded, color: color, size: 20),
              ]),
              const SizedBox(height: 5),
              Text(tableCard ? o.hall : 'KOT #${o.no}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('KOT #${o.no}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              if (o.kotSentAt != null) Text('KOT sent: ${o.kotSentAt!.toLocal()}', style: const TextStyle(fontSize: 10, color: Colors.black54)),
              const SizedBox(height: 3),
              Text('${o.items.entries.map((e) => '${e.value}× ${e.key}').join(', ')}',
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Colors.black87)),
              const Spacer(),
              Text(mins >= criticalWarningMinutes ? 'URGENT • ${mins}m LATE'
                : (mins >= lateWarningMinutes ? '${mins}m LATE' : 'PREPARING • ${DateTime.now().difference(o.createdAt).inMinutes}m'),
                style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w900)),
            ]),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: const Color(0xFFE8E8E8)),
        boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 14, offset: Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 38, height: 38,
            decoration: BoxDecoration(color: red.withValues(alpha: .09), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.restaurant, color: red)),
          const SizedBox(width: 10),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LIVE FLOOR & KITCHEN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
            Text('Booked tables • Active kitchen KOTs', style: TextStyle(fontSize: 10, color: Colors.black54)),
          ])),
          if (lateCount > 0) Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xffffebee), borderRadius: BorderRadius.circular(20)),
            child: Text('$lateCount LATE', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w900, fontSize: 10)),
          ),
        ]),
        const SizedBox(height: 13),
        if (activeOrders.isEmpty)
          Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 25, horizontal: 12),
            decoration: BoxDecoration(color: const Color(0xfff8f8f8), borderRadius: BorderRadius.circular(16)),
            child: const Column(children: [
              Icon(Icons.event_seat_outlined, color: Colors.black38, size: 32),
              SizedBox(height: 7),
              Text('No booked tables or active KOTs', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.black54)),
              Text('New kitchen orders will appear here automatically', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.black45)),
            ]),
          )
        else ...[
          if (bookedTables.isNotEmpty) ...[
            const Text('BOOKED TABLES', style: TextStyle(fontSize: 11, letterSpacing: .7, fontWeight: FontWeight.w900, color: Colors.black54)),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2, childAspectRatio: 1.28, mainAxisSpacing: 9, crossAxisSpacing: 9,
              children: bookedTables.values.expand((group) => group.map((o) => orderCard(o, tableCard: true))).toList(),
            ),
          ],
          if (otherKitchenOrders.isNotEmpty) ...[
            if (bookedTables.isNotEmpty) const SizedBox(height: 14),
            const Text('OTHER ACTIVE KOT ORDERS', style: TextStyle(fontSize: 11, letterSpacing: .7, fontWeight: FontWeight.w900, color: Colors.black54)),
            const SizedBox(height: 8),
            GridView.count(
              shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2, childAspectRatio: 1.28, mainAxisSpacing: 9, crossAxisSpacing: 9,
              children: otherKitchenOrders.map((o) => orderCard(o)).toList(),
            ),
          ],
        ],
        const SizedBox(height: 9),
        const Text('Tap any order card to open its kitchen KOT. Green: preparing • Orange: late • Red: urgent.',
          style: TextStyle(fontSize: 10, color: Colors.black54)),
      ]),
    );
  }

  Widget _stat(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: red), const SizedBox(height: 9),
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.bold)),
    ]),
  );

  Widget _tile(String label, IconData icon, VoidCallback action) => Material(
    color: Colors.white, borderRadius: BorderRadius.circular(20),
    child: InkWell(
      borderRadius: BorderRadius.circular(20), onTap: action,
      child: Padding(padding: const EdgeInsets.all(15), child: Column(
        mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: red.withValues(alpha: .09), shape: BoxShape.circle), child: Icon(icon, color: red, size: 27)),
          const SizedBox(height: 9), Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      )),
    ),
  );
}

class NewOrder extends StatefulWidget {
  const NewOrder({super.key, required this.no, required this.currency, required this.activeOrders, required this.onSave});
  final int no;
  final String currency;
  final List<Order> activeOrders;
  final Future<Order?> Function(Order) onSave;
  @override State<NewOrder> createState() => _NewOrderState();
}

class _NewOrderState extends State<NewOrder> {
  String type = 'Dine-in', hall = posCashierDefaultHall, table = '', served = '';
  List<String> get _hallOrderTakers => floorOrderTakers[hall] ?? <String>[];
  List<String> get _assignedTables => posOrderTakerTablesByBranch[posActiveBranch]?[hall]?[served] ?? <String>[];
  List<String> get _availableTables => _assignedTables;
  bool _isTableOccupied(String t) => widget.activeOrders.any((o) => o.type == 'Dine-in' && !o.completed && !o.cancelled && o.hall.trim().toLowerCase() == hall.trim().toLowerCase() && o.table.trim().toLowerCase() == t.trim().toLowerCase());
  final discount = TextEditingController(text: '0');
  final discountGivenBy = TextEditingController(text: 'Owner');
  final discountFor = TextEditingController();
  final discountReason = TextEditingController();
  final itemSearch = TextEditingController();
  final cart = <String, int>{};
  String selectedCategory = 'All';
  double get subtotal => cart.entries.fold(0, (s, e) => s + (menu[e.key] ?? 0) * e.value);
  double get total => (subtotal - (double.tryParse(discount.text) ?? 0)).clamp(0, subtotal);
  @override void dispose() { discount.dispose(); discountGivenBy.dispose(); discountFor.dispose(); discountReason.dispose(); itemSearch.dispose(); super.dispose(); }

  Widget _selector(String label, String value, List<String> options, ValueChanged<String?> change, IconData icon) =>
    AnimatedContainer(
      duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
        border: Border.all(color: red.withValues(alpha: .16))),
      child: DropdownButtonFormField<String>(
        initialValue: options.contains(value) ? value : null, isExpanded: true, borderRadius: BorderRadius.circular(14), menuMaxHeight: 240,
        icon: const Icon(Icons.keyboard_arrow_down_rounded, color: red, size: 28),
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon, color: red, size: 20), contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9), border: InputBorder.none),
        items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600)))).toList(),
        onChanged: change,
      ),
    );

  Future<void> _addOrderTaker() async {
    final name = TextEditingController();
    final selected = <String>{};
    final hallTables = posTables[hall] ?? <String>[];
    final created = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text('Add Order Taker — $hall'),
        content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Order taker name')),
            const SizedBox(height: 12),
            const Align(alignment: Alignment.centerLeft, child: Text('Assign tables', style: TextStyle(fontWeight: FontWeight.w800))),
            ...hallTables.map((t) => CheckboxListTile(
              dense: true, contentPadding: EdgeInsets.zero, title: Text(t),
              value: selected.contains(t),
              onChanged: (v) => setDialogState(() { if (v == true) selected.add(t); else selected.remove(t); }),
            )),
          ],
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (name.text.trim().isEmpty || selected.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name aur kam az kam aik table select karein.')));
              return;
            }
            Navigator.pop(dialogContext, true);
          }, child: const Text('Add')),
        ],
      )));
    if (created == true && mounted) {
      final n = name.text.trim();
      final branchAssignments = posOrderTakerTablesByBranch.putIfAbsent(posActiveBranch, () => {});
      final hallAssignments = branchAssignments.putIfAbsent(hall, () => {});
      if (!floorOrderTakers[hall]!.contains(n)) floorOrderTakers[hall]!.add(n);
      hallAssignments[n] = selected.toList();
      setState(() { served = n; table = _availableTables.isNotEmpty ? _availableTables.first : ''; });
      await posSaveConfiguration();
    }
    name.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('New Order #${widget.no}', style: const TextStyle(fontWeight: FontWeight.w900))),
    body: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 120), children: [
      _selector('Order Type', type, ['Dine-in', 'Takeaway', 'Delivery', 'Online'], (v) => setState(() => type = v ?? type), Icons.storefront),
      AnimatedSwitcher(duration: const Duration(milliseconds: 240), child: type == 'Dine-in'
        ? Column(key: const ValueKey('dine'), children: [
            if (posStaffProfiles[posCurrentCashier]?['canChangeHall'] == true) _selector('Hall / Floor', hall, halls, (v) => setState(() { hall = v ?? hall; final staff = floorOrderTakers[hall] ?? <String>[]; served = staff.isNotEmpty ? staff.first : ''; table = ''; }), Icons.apartment) else ListTile(leading: const Icon(Icons.apartment, color: red), title: const Text('Assigned Hall / Floor'), subtitle: Text(hall)),
            Row(children: [
              Expanded(child: _selector('Order Taker', served, _hallOrderTakers, (v) => setState(() { served = v ?? ''; table = ''; }), Icons.badge_outlined)),
              const SizedBox(width: 8),
              Padding(padding: const EdgeInsets.only(bottom: 12), child: IconButton.filledTonal(
                tooltip: 'Add Order Taker and assign tables', onPressed: _addOrderTaker,
                icon: const Icon(Icons.person_add_alt_1, color: red))),
            ]),
            _selector('Assigned Table', table, _availableTables, (v) => setState(() => table = v ?? ''), Icons.table_restaurant),
            if (table.isNotEmpty && _isTableOccupied(table)) const Align(alignment: Alignment.centerLeft, child: Text('This table already has running order(s). New order will get a separate KOT and will join the same final bill.', style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w700))),
            if (served.isNotEmpty && _assignedTables.isEmpty) const Align(alignment: Alignment.centerLeft, child: Text('Is Order Taker ko tables assign nahi huay. Floor Order Takers page se tables assign karein.', style: TextStyle(color: red))),
            if (served.isNotEmpty && _assignedTables.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('${_assignedTables.where(_isTableOccupied).length} occupied • ${_assignedTables.length} assigned tables', style: const TextStyle(color: Colors.black54))),
          ])
        : const SizedBox.shrink(key: ValueKey('other'))),
      if (type != 'Dine-in') Row(children: [
        Expanded(child: _selector('Order Taker — All Floors', served, floorOrderTakers.values.expand((x) => x).toSet().toList(), (v) => setState(() => served = v ?? ''), Icons.badge_outlined)),
        const SizedBox(width: 8),
        Padding(padding: const EdgeInsets.only(bottom: 12), child: IconButton.filledTonal(onPressed: _addOrderTaker, icon: const Icon(Icons.person_add_alt_1, color: red))),
      ]),
      if (type == 'Dine-in' && _hallOrderTakers.isEmpty) const Text('Order Taker add karne ke liye + button dabayein aur tables assign karein.', style: TextStyle(color: red)),
      const SizedBox(height: 20),
      const Text('SELECT MENU ITEMS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 10),
      SizedBox(height: 94, child: ListView(scrollDirection: Axis.horizontal, children: [
        ...['All', ...posMenuCategories].map((cat) => Padding(padding: const EdgeInsets.only(right: 9), child: AnimatedScale(
          scale: selectedCategory == cat ? 1.04 : 1.0, duration: const Duration(milliseconds: 180), curve: Curves.easeOutBack,
          child: InkWell(borderRadius: BorderRadius.circular(17), onTap: () => setState(() => selectedCategory = cat), child: AnimatedContainer(
            duration: const Duration(milliseconds: 200), width: 112, padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: selectedCategory == cat ? red : Colors.white, borderRadius: BorderRadius.circular(17), border: Border.all(color: selectedCategory == cat ? red : red.withValues(alpha: .15)), boxShadow: selectedCategory == cat ? [BoxShadow(color: red.withValues(alpha: .18), blurRadius: 10, offset: const Offset(0,4))] : []),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(cat == 'All' ? Icons.grid_view_rounded : posCategoryIcon(posMenuCategoryIcons[cat]??posDefaultCategoryIcon(cat)), color: selectedCategory == cat ? Colors.white : red), const SizedBox(height: 6), Text(cat, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selectedCategory == cat ? Colors.white : Colors.black87))]),
          )),
        ))),
      ])),
      const SizedBox(height: 10),
      TextField(
        controller: itemSearch,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: selectedCategory == 'All' ? 'Search all menu items...' : 'Search in $selectedCategory...',
          prefixIcon: const Icon(Icons.search, color: red),
          suffixIcon: itemSearch.text.isEmpty ? null : IconButton(onPressed: () { itemSearch.clear(); setState(() {}); }, icon: const Icon(Icons.close)),
          filled: true, fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 8),
      ...menu.entries.where((e) =>
        (selectedCategory == 'All' || (posMenuCategoryByItem[e.key] ?? 'Other') == selectedCategory) &&
        e.key.toLowerCase().contains(itemSearch.text.trim().toLowerCase())
      ).map((e) => AnimatedContainer(
        duration: const Duration(milliseconds: 200), margin: const EdgeInsets.only(bottom: 7),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: (cart[e.key] ?? 0) > 0 ? red.withValues(alpha: .35) : Colors.transparent)),
        child: ListTile(
          title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('${widget.currency} ${e.value.toStringAsFixed(0)}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: () => setState(() { final n = (cart[e.key] ?? 0) - 1; if (n <= 0) { cart.remove(e.key); } else { cart[e.key] = n; } }), icon: const Icon(Icons.remove_circle_outline, color: red)),
            AnimatedSwitcher(duration: const Duration(milliseconds: 170), transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child), child: Text('${cart[e.key] ?? 0}', key: ValueKey(cart[e.key] ?? 0), style: const TextStyle(fontWeight: FontWeight.w900))),
            IconButton(onPressed: () => setState(() => cart[e.key] = (cart[e.key] ?? 0) + 1), icon: const Icon(Icons.add_circle, color: red)),
          ]),
        ),
      )),
      TextField(controller: discount, keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: 'Discount amount', prefixIcon: const Icon(Icons.discount_outlined, color: red),
          filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      if ((double.tryParse(discount.text) ?? 0) > 0) ...[
        TextField(controller: discountGivenBy, decoration: const InputDecoration(labelText: 'Discount kis ne diya?')),
        TextField(controller: discountFor, decoration: const InputDecoration(labelText: 'Kis customer ko discount diya?')),
        TextField(controller: discountReason, decoration: const InputDecoration(labelText: 'Discount ki wajah')),
      ],
      const SizedBox(height: 12),
      AnimatedContainer(duration: const Duration(milliseconds: 220), padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xffffeeee), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('ORDER SUMMARY', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          ...cart.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
            Expanded(child: Text('${e.key} × ${e.value}')), Text('${widget.currency} ${(menu[e.key]! * e.value).toStringAsFixed(0)}'),
          ]))),
          const Divider(),
          Text('Subtotal: ${widget.currency} ${subtotal.toStringAsFixed(0)}'),
          if ((double.tryParse(discount.text) ?? 0) > 0) Text('Discount: -${widget.currency} ${(double.tryParse(discount.text) ?? 0).toStringAsFixed(0)}'),
          Text('TOTAL: ${widget.currency} ${total.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w900, color: red, fontSize: 21)),
        ]),
      ),
    ]),
    bottomNavigationBar: SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 12),
      child: SizedBox(height: 56, child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))),
        onPressed: cart.isEmpty || served.trim().isEmpty || (type == 'Dine-in' && table.trim().isEmpty) || ((double.tryParse(discount.text) ?? 0) > 0 && (discountFor.text.trim().isEmpty || discountReason.text.trim().isEmpty || discountGivenBy.text.trim().isEmpty)) ? null : () async {
          final d = (double.tryParse(discount.text) ?? 0).clamp(0, subtotal).toDouble();
          final estimatedMinutes = cart.keys.map((item) => posMenuPrepMinutes[item] ?? 10).fold<int>(0, (a,b) => a > b ? a : b);
          final order = Order(widget.no, type, posActiveBranch, type == 'Dine-in' ? hall : '—', type == 'Dine-in' ? table : '—',
            served.trim(), Map.of(cart), subtotal, d, discountGivenBy.text.trim(), discountFor.text.trim(), discountReason.text.trim(), total, widget.currency, expectedMinutes: estimatedMinutes);
          final savedOrder = await widget.onSave(order);
          if (savedOrder == null) return;
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => KitchenTicketPage(order: savedOrder)));
        },
        icon: const Icon(Icons.soup_kitchen), label: const Text('SEND ORDER TO KITCHEN • KOT', style: TextStyle(fontWeight: FontWeight.w900)),
      )),
    )),
  );
}

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key, required this.orders, required this.onCancel});
  final List<Order> orders;
  final ValueChanged<Order> onCancel;
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Running Orders & History')),
    body: orders.isEmpty ? const Center(child: Text('No orders yet')) : ListView.builder(
      padding: const EdgeInsets.all(12), itemCount: orders.length,
      itemBuilder: (context, i) { final o = orders[i]; return Card(child: ListTile(
        leading: CircleAvatar(backgroundColor: red.withValues(alpha: .1), child: const Icon(Icons.receipt_long, color: red)),
        title: Text('#${o.no} • ${o.type}', style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text(o.cancelled
          ? '${o.hall} / ${o.table} • CANCELLED • Reason: ${o.cancelReason}'
          : '${o.hall} / ${o.table} • Served By: ${o.served} • ${o.kotSent ? 'Kitchen: ${DateTime.now().difference(o.kotSentAt ?? o.createdAt).inMinutes} min' : 'Pending kitchen'}'),
        trailing: o.cancelled
          ? const Chip(label: Text('CANCELLED'), backgroundColor: Color(0xFFFFE0E0))
          : PopupMenuButton<String>(onSelected: (v) { if (v == 'cancel') onCancel(o); }, itemBuilder: (_) => const [PopupMenuItem(value: 'cancel', child: Text('Cancel Order'))], child: const Icon(Icons.more_vert)),
        onTap: () => showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (sheetContext) => SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Running Order #${o.no}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)), const SizedBox(height: 8), Text('${o.hall} • Table ${o.table} • ${o.served}'), Text(o.kotSent ? 'Kitchen mein ${DateTime.now().difference(o.kotSentAt ?? o.createdAt).inMinutes} minutes se hai' : 'Abhi kitchen ko send nahi hua'), const SizedBox(height: 12), ...o.items.entries.map((e) => Text('${e.value} × ${e.key}')), const SizedBox(height: 12), Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Close')))])))),
      )); },
    ),
  );
}

class OrderCompletionPage extends StatelessWidget {
  const OrderCompletionPage({super.key, required this.order});
  final Order order;
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Complete Order #${order.no}')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      const Icon(Icons.check_circle_outline, color: red, size: 64),
      const Center(child: Text('ORDER READY TO COMPLETE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
      const SizedBox(height: 18),
      ...order.items.entries.map((e) => ListTile(title: Text(e.key), trailing: Text('× ${e.value}'))),
      const Divider(),
      Text('Total: ${order.currency} ${order.total.toStringAsFixed(0)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: red)),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(54)),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BillPage(order))),
        icon: const Icon(Icons.receipt), label: const Text('COMPLETE ORDER & CUSTOMER BILL'),
      ),
      const Text('Customer bill is generated only at order completion.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
    ]),
  );
}

class KitchenTicketPage extends StatelessWidget {
  const KitchenTicketPage({super.key, required this.order});
  final Order order;
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Kitchen KOT #${order.no}')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      if (posRestaurantLogoBase64.isNotEmpty) Center(child: Image.memory(base64Decode(posRestaurantLogoBase64), width: 80, height: 80, fit: BoxFit.contain)),
      Center(child: Text(posRestaurantName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
      if (posRestaurantAddress.isNotEmpty) Center(child: Text(posRestaurantAddress)),
      if (posRestaurantPhone.isNotEmpty) Center(child: Text(posRestaurantPhone)),
      const Center(child: Text('KITCHEN ORDER TICKET', style: TextStyle(fontWeight: FontWeight.bold, color: red))),
      Center(child: Text('Printed: ${DateTime.now().toLocal()}')),
      const Divider(thickness: 2),
      Text('KOT #${order.no}\nDate/Time: ${order.createdAt.toLocal()}\nBranch: ${order.branch}\nType: ${order.type}\nHall: ${order.hall}\nTable: ${order.table}\nServed By: ${order.served}', style: const TextStyle(fontSize: 14, height: 1.6)),
      const Divider(),
      ...order.items.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
        Text('${e.value} ×', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
        const SizedBox(width: 12), Expanded(child: Text(e.key, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
        Text('${order.currency} ${((menu[e.key] ?? 0) * e.value).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w800)),
      ]))),
      const Divider(thickness: 2),
      if (order.discount > 0) Text('Discount: ${order.currency} ${order.discount.toStringAsFixed(0)}'),
      const Text('Send this ticket to kitchen. Customer bill is not printed at this stage.', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
        onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
        icon: const Icon(Icons.check), label: const Text('KOT SENT • BACK TO POS'),
      ),
    ]),
  );
}

class BillPage extends StatelessWidget {
  const BillPage(this.o, {super.key, this.relatedOrders = const []});
  final Order o;
  final List<Order> relatedOrders;
  List<Order> get billOrders => [o, ...relatedOrders];
  Map<String, int> get mergedItems {
    final result = <String, int>{};
    for (final order in billOrders) {
      for (final item in order.items.entries) {
        result.update(item.key, (value) => value + item.value, ifAbsent: () => item.value);
      }
    }
    return result;
  }
  double get mergedSubtotal => billOrders.fold(0, (sum, order) => sum + order.subtotal);
  double get mergedDiscount => billOrders.fold(0, (sum, order) => sum + order.discount);
  double get mergedTotal => billOrders.fold(0, (sum, order) => sum + order.total);
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Combined Customer Bill • Table ${o.table}')),
    body: ListView(padding: const EdgeInsets.all(18), children: [
      if (posRestaurantLogoBase64.isNotEmpty) Center(child: Image.memory(base64Decode(posRestaurantLogoBase64), width: 90, height: 90, fit: BoxFit.contain)),
      Center(child: Text(posRestaurantName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22))),
      if (posRestaurantAddress.isNotEmpty) Center(child: Text(posRestaurantAddress)),
      if (posRestaurantPhone.isNotEmpty) Center(child: Text(posRestaurantPhone)),
      const Center(child: Text('CUSTOMER RECEIPT')),
      Center(child: Text('Printed: ${DateTime.now().toLocal()}')),
      const Divider(thickness: 2),
      Text('Order Nos: ${billOrders.map((order) => '#${order.no}').join(', ')}\nDate/Time: ${o.createdAt.toLocal()}\nBranch: ${o.branch}\nType: ${o.type}\nHall: ${o.hall}\nTable: ${o.table}\nOrder Takers: ${billOrders.map((order) => order.served).toSet().join(', ')}', style: const TextStyle(height: 1.6)),
      const Divider(),
      ...mergedItems.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
        Expanded(child: Text('${e.key} × ${e.value}')), Text('${o.currency} ${((menu[e.key] ?? 0) * e.value).toStringAsFixed(0)}'),
      ]))),
      const Divider(),
      Text('Subtotal: ${o.currency} ${mergedSubtotal.toStringAsFixed(0)}'),
      if (mergedDiscount > 0) Text('Discount: -${o.currency} ${mergedDiscount.toStringAsFixed(0)}'),
      Text('TOTAL: ${o.currency} ${mergedTotal.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: red)),
      const SizedBox(height: 20),
      const Text('Customer receipt preview. Physical printer connection will be added with printer setup.', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 14),
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('CONFIRM COMPLETE ORDER')),
    ]),
  );
}


class CompleteOrdersPage extends StatelessWidget {
  const CompleteOrdersPage({super.key, required this.orders});
  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    // One completed table visit is displayed as one combined bill, not one row per order.
    final batches = <String, List<Order>>{};
    for (final order in orders.where((o) => o.completed && !o.cancelled)) {
      final stamp = order.completedAt?.microsecondsSinceEpoch ?? order.createdAt.microsecondsSinceEpoch;
      final key = order.type == 'Dine-in' && order.table.trim().isNotEmpty && order.table != '—'
          ? '${order.branch}| ${order.hall}| ${order.table}|$stamp'
          : '${order.branch}|single|${order.no}';
      batches.putIfAbsent(key, () => <Order>[]).add(order);
    }
    final groups = batches.values.toList()
      ..sort((a, b) => (b.first.completedAt ?? b.first.createdAt)
          .compareTo(a.first.completedAt ?? a.first.createdAt));
    final visible = groups.take(50).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Recently Completed Orders')),
      body: visible.isEmpty
          ? const Center(child: Text('Abhi koi completed order nahi hai'))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final batch = visible[i]
                  ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
                final first = batch.first;
                final isCombined = batch.length > 1;
                final total = batch.fold<double>(0, (sum, order) => sum + order.total);
                final orderNos = batch.map((order) => '#${order.no}').join(', ');
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE8F5E9),
                      child: Icon(Icons.check, color: Colors.green),
                    ),
                    title: Text(
                      isCombined ? 'Combined Bill • Table ${first.table}' : 'Order #${first.no} • ${first.type}',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(
                      '${first.hall} / ${first.table} • ${isCombined ? 'Orders: $orderNos • ' : ''}${first.served} • Completed: ${(first.completedAt ?? first.createdAt).toLocal()}',
                    ),
                    trailing: Text(
                      '${first.currency} ${total.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BillPage(first, relatedOrders: batch.skip(1).toList()),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class KitchenPage extends StatefulWidget {
  const KitchenPage({super.key, required this.orders, required this.defaultFloor, required this.onKotSent, required this.onComplete, required this.onCancel});
  final List<Order> orders;
  final String defaultFloor;
  final ValueChanged<Order> onKotSent;
  final ValueChanged<List<Order>> onComplete;
  final ValueChanged<Order> onCancel;
  @override State<KitchenPage> createState() => _KitchenPageState();
}
class _KitchenPageState extends State<KitchenPage> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this);
  String query = '';
  @override void dispose() { tabs.dispose(); super.dispose(); }

  bool _matches(Order o) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return '${o.no} ${o.hall} ${o.table} ${o.served} ${o.type}'.toLowerCase().contains(q);
  }

  Widget _orderCard(Order o, {required bool pending}) => Card(
    child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Order #${o.no} • ${o.type}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
        if (o.minutesLate >= 5) const Icon(Icons.warning_rounded, color: Colors.red)
        else if (o.minutesLate >= 1) const Icon(Icons.warning_amber_rounded, color: Colors.deepOrange),
      ]),
      const SizedBox(height: 5),
      Text('Floor: ${o.hall} • Table: ${o.table} • Order Taker: ${o.served}'),
      if (!pending) Padding(padding: const EdgeInsets.only(top: 5), child: Text('Kitchen Status: ${o.kitchenStatus}', style: const TextStyle(color: red, fontWeight: FontWeight.w800))),
      Text(pending ? 'Pending for ${DateTime.now().difference(o.createdAt).inMinutes} min • Ready target ${o.expectedMinutes} min' : 'Kitchen time: ${DateTime.now().difference(o.kotSentAt ?? o.createdAt).inMinutes} min • Ready target ${o.expectedMinutes} min • ${o.minutesLate} min late'),
      const Divider(),
      ...o.items.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('${e.value} × ${e.key}'))),
      const SizedBox(height: 8),
      Row(children: [
        if (!pending) TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => KitchenTicketPage(order: o))), icon: const Icon(Icons.receipt_long), label: const Text('View KOT')),
        const Spacer(),
        if (pending)
          FilledButton.icon(onPressed: () {
            widget.onKotSent(o);
            tabs.animateTo(1);
          }, icon: const Icon(Icons.soup_kitchen), label: const Text('Send to Kitchen'))
        else
          Expanded(
            child: SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () async {
                  final group = widget.orders.where((candidate) =>
                    candidate.branch == o.branch && !candidate.completed && !candidate.cancelled &&
                    (o.type != 'Dine-in'
                      ? candidate.no == o.no
                      : candidate.type == 'Dine-in' && candidate.hall == o.hall && candidate.table == o.table)).toList()
                    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
                  final billOrders = group.isEmpty ? <Order>[o] : group;
                  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) =>
                    BillPage(billOrders.first, relatedOrders: billOrders.skip(1).toList())));
                  if (ok == true) widget.onComplete(billOrders);
                },
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Complete Table & Combined Bill', maxLines: 1, textAlign: TextAlign.center),
                ),
              ),
            ),
          ),
        PopupMenuButton<String>(
          onSelected: (v) { if (v == 'cancel') widget.onCancel(o); },
          itemBuilder: (_) => const [PopupMenuItem(value: 'cancel', child: Text('Cancel Order'))],
        ),
      ]),
    ])),
  );

  @override Widget build(BuildContext context) {
    final pending = widget.orders.where((o) => !o.kotSent && o.hall == widget.defaultFloor && _matches(o)).toList()
      ..sort((a,b) => b.createdAt.compareTo(a.createdAt));
    final kot = widget.orders.where((o) => o.kotSent && _matches(o)).toList()
      ..sort((a,b) => a.createdAt.compareTo(b.createdAt));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kitchen'),
        bottom: TabBar(controller: tabs, labelColor: red, unselectedLabelColor: Colors.black54, indicatorColor: red, tabs: [
          Tab(text: 'Pending Orders (${pending.length})'),
          Tab(text: 'Kitchen KOT (${kot.length})'),
        ]),
      ),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 6), child: TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search, color: red),
            hintText: 'Search bill no, order taker, table...',
            suffixIcon: query.isEmpty ? null : IconButton(onPressed: () => setState(() => query = ''), icon: const Icon(Icons.close)),
          ),
        )),
        Expanded(child: TabBarView(controller: tabs, children: [
          pending.isEmpty ? Center(child: Text(query.isEmpty ? 'Default floor (${widget.defaultFloor}) par koi pending order nahi' : 'Koi matching pending order nahi mila'))
            : ListView(padding: const EdgeInsets.all(12), children: pending.map((o) => _orderCard(o, pending: true)).toList()),
          kot.isEmpty ? const Center(child: Text('Abhi Kitchen KOT mein koi order nahi'))
            : ListView(padding: const EdgeInsets.all(12), children: kot.map((o) => _orderCard(o, pending: false)).toList()),
        ])),
      ]),
    );
  }
}

class OwnerSetupWizardPage extends StatefulWidget {
  const OwnerSetupWizardPage({super.key, required this.onOpenStep, required this.onComplete});
  final Future<void> Function(int step) onOpenStep;
  final Future<void> Function() onComplete;
  @override State<OwnerSetupWizardPage> createState() => _OwnerSetupWizardPageState();
}

class _OwnerSetupWizardPageState extends State<OwnerSetupWizardPage> {
  static const _steps = <Map<String, dynamic>>[
    {'title':'Restaurant Settings','detail':'Restaurant ka naam, logo, address, phone aur currency set karein.','action':'Settings kholein','optional':false},
    {'title':'Branches','detail':'Apni branches add karein. Agar sirf aik branch hai to existing Main Branch use kar sakte hain.','action':'Branches kholein','optional':true},
    {'title':'Floors aur Halls','detail':'Har branch ke Ground Floor, Basement ya doosre halls banayein.','action':'Floors / Halls kholein','optional':false},
    {'title':'Tables','detail':'Har hall ke andar tables add karein aur unke naam/number check karein.','action':'Tables kholein','optional':false},
    {'title':'Menu Categories','detail':'Food, Drinks, BBQ aur doosri menu categories banayein.','action':'Menu kholein','optional':false},
    {'title':'Menu Items, Prices aur Prep Time','detail':'Har item ka naam, price, category aur kitchen preparation time enter karein.','action':'Menu Items kholein','optional':false},
    {'title':'Order Takers','detail':'Order Takers ke naam add karein. Kisi staff ko login ya password ki zaroorat nahi.','action':'Order Takers kholein','optional':false},
    {'title':'Table Assignments','detail':'Har Order Taker ko uski zimmedari wali tables assign karein.','action':'Assignments kholein','optional':false},
    {'title':'Opening Cash aur Basic Settings','detail':'Shift ka opening cash aur cash settings set karein.','action':'Cash Control kholein','optional':false},
    {'title':'Sample Test Order','detail':'Aik test order bana kar items, table aur Order Taker attribution check karein.','action':'Test Order banayein','optional':true},
    {'title':'KOT aur Final Bill Test','detail':'Test order kitchen bhejein, KOT status check karein aur table ka final bill verify karein.','action':'Kitchen kholein','optional':true},
    {'title':'Backup aur Data Safety','detail':'Automatic backup list dekhein aur aik portable backup export karein.','action':'Backup & Restore kholein','optional':false},
  ];
  int index = 0;
  bool busy = false;
  static const _progressKey = 'dogar_pos_setup_wizard_step';
  @override void initState() {
    super.initState();
    _loadProgress();
  }
  Future<void> _loadProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(_progressKey) ?? 0;
    if (mounted) setState(() => index = saved.clamp(0, _steps.length - 1));
  }
  Future<void> _saveProgress(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_progressKey, value);
  }
  Future<void> _next() async {
    if (index == _steps.length - 1) {
      setState(() => busy = true);
      await widget.onComplete();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_progressKey);
      if (mounted) Navigator.pop(context);
      return;
    }
    final nextIndex = index + 1;
    await _saveProgress(nextIndex);
    if (mounted) setState(() => index = nextIndex);
  }
  Future<void> _openCurrent() async {
    setState(() => busy = true);
    await widget.onOpenStep(index);
    if (mounted) setState(() => busy = false);
  }
  @override Widget build(BuildContext context) {
    final step = _steps[index];
    final progress = (index + 1) / _steps.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Dogar POS — Pehli Dafa Setup'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Row(children: [
          Expanded(child: Text('Step ${index + 1} / ${_steps.length}', style: const TextStyle(fontWeight: FontWeight.w800))),
          Text('${(progress * 100).round()}%', style: const TextStyle(color: posRed, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 9, backgroundColor: const Color(0xFFEDEDED), color: posRed)),
        const SizedBox(height: 28),
        Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 16, offset: Offset(0, 5))]), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('STEP ${index + 1}', style: const TextStyle(color: posRed, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
          const SizedBox(height: 12),
          Text(step['title'] as String, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Text(step['detail'] as String, style: const TextStyle(fontSize: 16, height: 1.55)),
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _openCurrent, icon: const Icon(Icons.open_in_new), label: Text(step['action'] as String))),
          if (step['optional'] == true) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Ye step optional hai; agar abhi zaroorat nahi to Skip kar sakte hain.', style: TextStyle(color: Colors.black54, fontSize: 12))),
        ])),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: index == 0 || busy ? null : () async { final previous = index - 1; await _saveProgress(previous); if (mounted) setState(() => index = previous); }, icon: const Icon(Icons.arrow_back), label: const Text('Back'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(onPressed: busy ? null : _next, icon: Icon(index == _steps.length - 1 ? Icons.check : Icons.arrow_forward), label: Text(index == _steps.length - 1 ? 'Complete Setup' : 'Save & Continue'))),
        ]),
        if (step['optional'] == true && index < _steps.length - 1)
          Center(child: TextButton(onPressed: busy ? null : _next, child: const Text('Skip optional step'))),
        Center(child: TextButton(onPressed: () async { await _saveProgress(index); if (mounted) Navigator.pop(context); }, child: const Text('Baad mein — progress save karein'))),
      ]),
    );
  }
}

class _FirstRunStep extends StatelessWidget {
  const _FirstRunStep({required this.number, required this.title, required this.detail});
  final String number, title, detail;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CircleAvatar(radius: 13, backgroundColor: red.withValues(alpha: .10), child: Text(number, style: const TextStyle(color: red, fontWeight: FontWeight.w900, fontSize: 12))),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(detail, style: const TextStyle(fontSize: 12, height: 1.35, color: Colors.black54)),
      ])),
    ]),
  );
}

class PosHowToUsePage extends StatelessWidget {
  const PosHowToUsePage({super.key});

  static const List<Map<String, dynamic>> _chapters = [
    {'icon': Icons.play_circle_outline, 'title': '1. App ka pehla istemal', 'steps': [
      'App kholte hi Owner dashboard nazar aata hai. Kisi email, password ya internet login ki zaroorat nahi.',
      'Home screen par sales aur pending orders ka overview hota hai. Neeche navigation bar se Home, Orders, Kitchen aur Reports ke darmiyan ja sakte hain.',
      'Side menu kholne ke liye top-left menu icon par tap karein. Yahan management, settings aur How to Use This App milenge.',
      'Har kaam ke baad screen par Save/Done/Complete jaisa button aaye to usay zaroor press karein.'
    ]},
    {'icon': Icons.storefront, 'title': '2. Restaurant Settings aur branding', 'steps': [
      'Side menu → Restaurant Settings kholein.',
      'Restaurant ka naam, bill par dikhne wala display text, address, phone aur currency set karein.',
      'Logo upload ya remove kar sakte hain. Logo aur restaurant details bills aur KOT par istemal hoti hain.',
      'Tabdeeliyan save karein. Ghalat currency ya phone number se customer bill par ghalat maloomat aa sakti hain.'
    ]},
    {'icon': Icons.account_tree, 'title': '3. Branches, Floors aur Tables', 'steps': [
      'Owner: Side menu → Branches se branch add, select, rename ya remove karein. Purane orders wali branch ki tabdeeli data safety ke liye restricted ho sakti hai.',
      'Side menu → Halls & Tables kholein. Yahan floor/hall add ya manage karein.',
      'Har hall ke andar tables add, rename ya remove karein. Table names unique aur staff ke liye asaan rakhein.',
      'Order banate waqt pehle hall aur phir us hall ka table select hota hai. Branch aur hall sahi select karna zaroori hai.'
    ]},
    {'icon': Icons.restaurant_menu, 'title': '4. Menu, Categories aur Prices', 'steps': [
      'Side menu → Menu & Prices kholein.',
      'Category banayein, category ka naam likhein aur munasib icon select karein; misal: Drinks, Fast Food, BBQ/Sajji ya Desserts.',
      'Menu item add karein aur uska naam, price aur zaroori preparation time set karein.',
      'Item ko sahi category mein rakhein taa-ke New Order screen par staff asani se dhoond sake.',
      'Price ya category badalne ke baad save karein. Naye orders mein updated menu istemal hoga.'
    ]},
    {'icon': Icons.badge_outlined, 'title': '5. Order Takers aur Table Assignment', 'steps': [
      'Side menu → Floor Order Takers kholein aur floor/hall select karein.',
      'Order taker ka naam likhein, phir Add Order Taker + Assign Tables dabayein.',
      'Sirf woh tables select karein jo abhi kisi doosre order taker ko assign nahi. Pehle se assigned tables list mein disabled/Already assigned nazar aayenge.',
      'Agar kisi order taker ki assignment edit karni ho to uske saamne table icon dabayein. Uske apne current tables edit ke liye available rahenge.',
      'Rename ya delete karne ke baad assignment list bhi update hoti hai. Har order taker ko sirf uske assigned tables milte hain.'
    ]},
    {'icon': Icons.add_shopping_cart, 'title': '6. Naya Order kaise banayein', 'steps': [
      'Home par New Order button ya side menu → New Order dabayein.',
      'Order type select karein: Dine-in ya available doosra order type.',
      'Dine-in mein hall, order taker aur us order taker ka assigned table select karein.',
      'Category chips se food category chunein ya search box mein item ka naam likhein.',
      'Item par tap karke quantity add karein. Order mein tamam items aur quantities dobara check karein.',
      'Discount dena ho to amount aur discount ki wajah/note zaroor likhein. Phir order save/send karein.'
    ]},
    {'icon': Icons.receipt_long, 'title': '7. KOT aur Kitchen ka tareeqa', 'steps': [
      'Order kitchen bhejne par KOT generate hota hai. Kitchen staff Side menu → Kitchen & Orders ya neeche Kitchen tab khol sakta hai.',
      'Kitchen KOT section mein order number, table, items aur KOT bhejne ka waqt check karein.',
      'Preparation timer KOT send hone ke baad count hota hai; order banane ke waqt se nahi.',
      'Kitchen staff order tayyar hone par Complete Order dabaye. Button ke andar ka text poora parhein aur ghalti se doosra order complete na karein.',
      'Har order ka apna KOT/order number hota hai. Ek hi table ke alag running orders alag KOT ke sath reh sakte hain.'
    ]},
    {'icon': Icons.table_restaurant, 'title': '8. Same Table ke Multiple Orders aur Final Bill', 'steps': [
      'Ek table par pehle se running order ho to bhi naya order banaya ja sakta hai. Screen par warning dikh sakti hai.',
      'Naye order ka apna order number aur alag KOT hoga; kitchen usay alag tayyar karegi.',
      'Jab table ka bill complete kiya jata hai to us table ke active orders ek combined customer bill mein jama hote hain.',
      'Bill finalize karne se pehle items, quantities, discount aur total check karein.'
    ]},
    {'icon': Icons.cancel_outlined, 'title': '9. Order Cancel karna', 'steps': [
      'Orders list mein woh order kholein jise cancel karna hai.',
      'Cancel Order dabayein aur cancellation reason wazeh likhein.',
      'Confirm karne se pehle order number aur table dobara check karein. Cancel kiya hua order normal active order ki tarah process nahi hota.',
      'Ghalti se cancellation se bachne ke liye reason aur order details zaroor verify karein.'
    ]},
    {'icon': Icons.point_of_sale, 'title': '10. Sales, Cash aur Expenses', 'steps': [
      'Side menu → Sales & Cash Control kholein.',
      'Din ke start par opening cash enter karein.',
      'Cash expense add karte waqt amount aur expense ki detail likhein taa-ke cash record samajh aaye.',
      'Cash receive/payment entries aur available totals ko rozana check karein. Entry save karna na bhoolein.'
    ]},
    {'icon': Icons.analytics_outlined, 'title': '11. Reports ka istemal', 'steps': [
      'Neeche Reports tab kholein.',
      'Daily Sales report se din ki sales ka jaiza lein.',
      'Item Sales report se dekhein ke kaun se items kitni quantity mein sell huay.',
      'Sajji ki quantity report mein full = 1, half = 0.5 aur quarter = 0.25 ke hisaab se aggregate hoti hai.',
      'Report dekhte waqt selected date/branch aur completed/cancelled orders ka status check karein.'
    ]},
    {'icon': Icons.backup_outlined, 'title': '12. Backup aur Data Safety', 'steps': [
      'Owner: Side menu → Backup & Restore kholein.',
      'Available backup option se data ki copy banayein aur file ko safe jagah par rakhein.',
      'Restore sirf tab karein jab yaqeen ho ke sahi backup file select ki hai. Restore purane data ko replace kar sakta hai.',
      'App ko band karne se pehle save operation complete hone dein. Zaroori data ka regular backup rakhein.'
    ]},
    {'icon': Icons.qr_code_2, 'title': '13. QR Menu', 'steps': [
      'Owner: Side menu → QR Menu kholein.',
      'QR menu ka maqsad customer ko menu link tak pohanchana hai.',
      'Customer ko QR dene se pehle apne phone par scan karke link test karein. Public menu link/deployment available hona zaroori hai.'
    ]},
    {'icon': Icons.wifi_off, 'title': '14. Internet aur Printer ke hawale se zaroori baat', 'steps': [
      'Restaurant settings, menu, staff, orders aur reports ka data isi device par locally save hota hai. Normal POS operation ke liye internet login ki zaroorat nahi.',
      'App ko offline chalane ke liye Wi-Fi ya mobile data on karna zaroori nahi. Phone ki storage space aur app permissions ka khayal rakhein.',
      'Thermal printer ke liye print preview aur actual printer connection alag cheezein hain. Printer driver/connectivity verify kiye baghair print ko successful na samjhein.',
      'Agar data ka masla ho to app data clear/uninstall na karein. Pehle Backup & Restore mein latest verified backup check karein.'
    ]},
    {'icon': Icons.checklist, 'title': '15. Pehli dafa Owner Setup — Mukammal Tarteeb', 'steps': [
      'Sab se pehle Restaurant Settings mein restaurant ka naam, bill display text, address, phone aur currency verify karein.',
      'Branches banayein. Har branch ke andar halls/floors aur unke tables mukammal karein. Live orders hon to branch/floor rename ya delete karne se pehle backup lein.',
      'Menu categories banayein, phir har item ka sahi naam, price, category aur preparation time enter karein. Prices ko printed/menu price list se milayein.',
      'Staff & Roles mein staff ke naam aur roles add karein. Floor Order Takers mein har order taker ko uski tables assign karein; kisi staff login/password ki zaroorat nahi.',
      'Kitchen staff ko Kitchen tab aur KOT process samjhayein. Yaad rahe: is version mein kitchen ke liye alag login/role-based account abhi nahi hai.',
      'Go-live se pehle aik designated test table par sample order banayein, KOT bhejein, kitchen se complete karwayein aur final bill/report verify karein. Test order ko cancellation reason Training Test ke sath cancel karein.',
      'Setup ke baad backup export karein aur file ko phone se alag safe jagah par copy karein.'
    ]},
    {'icon': Icons.wb_sunny_outlined, 'title': '16. Rozana Shift Shuru Karne ka Tareeqa', 'steps': [
      'App data load na ho to phone storage check karein, app dobara kholein aur Backup & Restore mein latest backup verify karein.',
      'Restaurant Settings aur active branch ka naam verify karein. Cashier apna assigned floor confirm kare.',
      'Halls, tables aur order taker assignments check karein. Agar kisi table ka assignment ghalat ho to Owner se durust karwayein.',
      'Menu ke prices aur unavailable items staff ko bata dein. Kitchen preparation time ko realistic rakhein.',
      'Sales & Cash Control mein opening cash sirf tab enter karein jab aaj ke cash drawer ki actual counting ho chuki ho.',
      'Purane pending orders aur Kitchen KOT check karein. Naye customer ka order lene se pehle purana pending kaam clear karein.'
    ]},
    {'icon': Icons.groups_outlined, 'title': '17. Har Staff ka Kaam aur Zimmedari', 'steps': [
      'Owner: Restaurant settings, branches, halls/tables, menu, cashier accounts, order takers, backup aur reports manage karta hai.',
      'Owner: App seedha kholta hai aur restaurant, staff, tables, orders, reports aur backups manage karta hai. Staff ke liye alag login nahi.',
      'Order Taker: Customer ka order aur table details cashier ko deta hai. App mein order taker ka naam/table assignment record hota hai; order taker ka alag login is version mein nahi.',
      'Kitchen Staff: Kitchen tab mein KOT, item details aur preparation timer dekhta hai; tayyar order ko Complete karta hai. Kitchen ka separate login abhi available nahi.',
      'Har staff sirf apne role ka kaam kare. Discount, cancellation, settings ya backup ka faisla Owner/authorized manager ki ijazat se ho.'
    ]},
    {'icon': Icons.nightlight_outlined, 'title': '18. Shift Khatam Karne aur Closing ka Tareeqa', 'steps': [
      'Naye orders lena rokne se pehle Owner/Manager se closing time confirm karein.',
      'Orders tab mein har running order check karein. Kitchen tab mein pending KOT aur late orders clear karwayein.',
      'Har table ka final bill banane se pehle us table ke tamam active orders, items, quantities, discount aur total verify karein.',
      'Reports tab mein daily sales aur item sales dekhein. Cancelled orders aur discounts ki wajah bhi review karein.',
      'Cash drawer ko physically count karein aur Sales & Cash Control ki entries se milayein. Ye app abhi complete audited cash-closing/reconciliation system nahi hai.',
      'Owner backup export kare. Backup file ka naam/date check kare aur usay phone se alag safe jagah par rakhe. App uninstall ya app data clear karne se pehle backup lazmi hai.'
    ]},
    {'icon': Icons.build_circle_outlined, 'title': '19. Aam Masail aur Unka Hal', 'steps': [
      'App data load nahi hota: App ko dobara kholein, phone storage space check karein aur Backup & Restore mein latest backup ki date dekhein.',
      'Cashier ko access nahi milta: Owner se us floor ka cashier account aur isi device ki POS access list verify karwayein.',
      'Table ya order taker nazar nahi aata: Active branch, selected floor aur table assignment check karein.',
      'Menu item missing hai: Menu & Prices mein category aur item save status check karein; phir New Order screen dobara kholein.',
      'Printer se chit nahi nikalti: Is build mein printer settings sirf configuration/preview hain; physical Bluetooth/Wi-Fi/USB printing driver abhi connected nahi.',
      'Doosre phone par data nazar nahi aata: Cloud sync abhi disabled hai. Local data isi device par hai; backup export/import ke baghair multi-device data share nahi hota.',
      'Masla hal na ho to app data clear/uninstall na karein. Pehle backup banayein aur Owner se help lein.'
    ]},
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('How to Use This App')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xff8e0000), red]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.menu_book_rounded, color: Colors.white, size: 34),
            SizedBox(height: 10),
            Text('POS User Guide', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
            SizedBox(height: 6),
            Text('Har feature ka step-by-step tareeqa. Apna topic kholein, tamam steps parhein aur phir app mein wahi steps follow karein.', style: TextStyle(color: Colors.white, height: 1.45)),
          ]),
        ),
        const SizedBox(height: 12),
        ..._chapters.map((chapter) => Card(
          margin: const EdgeInsets.only(bottom: 9),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: BorderSide(color: red.withValues(alpha: .13)),
          ),
          child: ExpansionTile(
            leading: CircleAvatar(
              backgroundColor: red.withValues(alpha: .09),
              child: Icon(chapter['icon'] as IconData, color: red),
            ),
            title: Text(chapter['title'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            children: [
              ...(chapter['steps'] as List<String>).asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 25, height: 25,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: red.withValues(alpha: .09), borderRadius: BorderRadius.circular(8)),
                    child: Text('${entry.key + 1}', style: const TextStyle(color: red, fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(entry.value, style: const TextStyle(height: 1.45, fontSize: 13))),
                ]),
              )),
            ],
          ),
        )),
        const SizedBox(height: 8),
        const Text('Mashwara: Agar kisi screen par option nazar na aaye to ho sakta hai aapke staff role ko us feature ki permission na ho. Owner/Manager se rabta karein.', style: TextStyle(color: Colors.black54, height: 1.4, fontSize: 12)),
      ],
    ),
  );
}

class FloorStaffPage extends StatefulWidget {
  const FloorStaffPage({super.key});
  @override State<FloorStaffPage> createState() => _FloorStaffPageState();
}
class _FloorStaffPageState extends State<FloorStaffPage> {
  String hall = halls.isNotEmpty ? halls.first : '';
  final name = TextEditingController();
  @override void dispose() { name.dispose(); super.dispose(); }

  Future<List<String>?> _chooseTables(String floor, [List<String> initial = const []]) async {
    final selected = initial.toSet();
    final options = posTables[floor] ?? <String>[];
    // A table can belong to only one order taker in the same branch and hall.
    // When editing, keep this order taker's existing tables selectable.
    final assignments = posOrderTakerTablesByBranch[posActiveBranch]?[floor] ?? <String, List<String>>{};
    final unavailable = assignments.values.expand((tables) => tables).toSet().difference(initial.toSet());
    return showDialog<List<String>>(context: context, builder: (d) => StatefulBuilder(builder: (d, setD) => AlertDialog(
      title: Text('Assign tables — $floor'),
      content: SizedBox(width: 340, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: options.map((t) {
          final taken = unavailable.contains(t) && !initial.contains(t);
          return CheckboxListTile(
            dense: true, contentPadding: EdgeInsets.zero, title: Text(taken ? '$t (Already assigned)' : t),
            value: selected.contains(t), onChanged: taken ? null : (v) => setD(() { if (v == true) selected.add(t); else selected.remove(t); }),
          );
        }).toList(),
      ))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, selected.toList()), child: const Text('Save Tables')),
      ],
    )));
  }

  @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Floor Order Takers')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      DropdownButtonFormField<String>(initialValue: halls.contains(hall) ? hall : (halls.isNotEmpty ? halls.first : null), decoration: const InputDecoration(labelText: 'Select Floor / Hall'),
        items: halls.map((h) => DropdownMenuItem(value: h, child: Text(h))).toList(), onChanged: (v) => setState(() => hall = v ?? hall)),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Order taker name')),
      FilledButton.icon(onPressed: () async {
        final n = name.text.trim();
        if (n.isEmpty) return;
        final assigned = await _chooseTables(hall);
        if (assigned == null) return;
        if (assigned.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kam az kam aik table assign karein.'))); return; }
        setState(() {
          if (!floorOrderTakers[hall]!.contains(n)) floorOrderTakers[hall]!.add(n);
          posOrderTakerTablesByBranch.putIfAbsent(posActiveBranch, () => {}).putIfAbsent(hall, () => {})[n] = assigned;
          name.clear();
        });
        posSaveConfiguration();
      }, icon: const Icon(Icons.person_add), label: const Text('Add Order Taker + Assign Tables')),
      ...halls.map((h) => ExpansionTile(
        title: Text(h), subtitle: Text('${floorOrderTakers[h]!.length} staff'),
        children: floorOrderTakers[h]!.map((n) {
          final assigned = posOrderTakerTablesByBranch[posActiveBranch]?[h]?[n] ?? <String>[];
          return ListTile(
            title: Text(n), subtitle: Text('Assigned tables: ${assigned.isEmpty ? 'None' : assigned.join(', ')}'),
            trailing: Wrap(children: [
              IconButton(icon: const Icon(Icons.table_restaurant), tooltip: 'Assign tables', onPressed: () async {
                final updated = await _chooseTables(h, assigned);
                if (updated == null) return;
                setState(() => posOrderTakerTablesByBranch.putIfAbsent(posActiveBranch, () => {}).putIfAbsent(h, () => {})[n] = updated);
                posSaveConfiguration();
              }),
              IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () async {
                final c = TextEditingController(text: n);
                final v = await showDialog<String>(context: context, builder: (d) => AlertDialog(title: const Text('Rename Order Taker'), content: TextField(controller: c), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save'))]));
                c.dispose();
                if (v != null && v.isNotEmpty && !floorOrderTakers[h]!.contains(v)) {
                  setState(() {
                    final index = floorOrderTakers[h]!.indexOf(n);
                    floorOrderTakers[h]![index] = v;
                    final map = posOrderTakerTablesByBranch.putIfAbsent(posActiveBranch, () => {}).putIfAbsent(h, () => {});
                    map[v] = map.remove(n) ?? <String>[];
                  });
                  posSaveConfiguration();
                }
              }),
              IconButton(icon: const Icon(Icons.delete_outline), onPressed: () {
                setState(() {
                  floorOrderTakers[h]!.remove(n);
                  posOrderTakerTablesByBranch[posActiveBranch]?[h]?.remove(n);
                });
                posSaveConfiguration();
              }),
            ]),
          );
        }).toList(),
      )),
    ]),
  );
}

class HallsPage extends StatefulWidget {
  const HallsPage({super.key});
  @override State<HallsPage> createState() => _HallsPageState();
}
class _HallsPageState extends State<HallsPage> {
  Future<String?> _nameDialog(String title, [String initial = '']) async {
    final c = TextEditingController(text: initial);
    final result = await showDialog<String>(context: context, builder: (d) => AlertDialog(
      title: Text(title), content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save'))],
    ));
    c.dispose(); return result;
  }
  Future<void> _addHall() async {
    final n = await _nameDialog('Add Hall / Floor');
    if (n != null && n.isNotEmpty && !posHalls.contains(n)) {
      setState(() { posHalls.add(n); posTables[n] = <String>[]; posOrderTakers[n] = <String>[]; });
      await posSaveConfiguration();
    }
  }
  Future<void> _renameHall(String old) async {
    final n = await _nameDialog('Rename Hall / Floor', old);
    if (n != null && n.isNotEmpty && n != old && !posHalls.contains(n)) {
      setState(() {
        final i = posHalls.indexOf(old); posHalls[i] = n;
        posTables[n] = posTables.remove(old) ?? <String>[];
        posOrderTakers[n] = posOrderTakers.remove(old) ?? <String>[];
        if (posDefaultHallByBranch[posActiveBranch] == old) posDefaultHallByBranch[posActiveBranch] = n;
      });
      await posSaveConfiguration();
    }
  }
  Future<void> _deleteHall(String hall) async {
    if (posHalls.length < 2) return;
    setState(() {
      posHalls.remove(hall);
      posTables.remove(hall);
      posOrderTakers.remove(hall);
      if (posDefaultHallByBranch[posActiveBranch] == hall) posDefaultHallByBranch[posActiveBranch] = posHalls.first;
    });
    await posSaveConfiguration();
  }
  Future<void> _addTable(String hall) async {
    final n = await _nameDialog('Add Table');
    if (n != null && n.isNotEmpty && !(posTables[hall] ?? []).contains(n)) { setState(() => posTables[hall]!.add(n)); await posSaveConfiguration(); }
  }
  Future<void> _adjustTableCount(String hall) async {
    final c = TextEditingController(text: '${posTables[hall]?.length ?? 0}');
    final count = await showDialog<int>(context: context, builder: (d) => AlertDialog(title: Text('Set table count — $hall'), content: TextField(controller: c, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total tables')), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, int.tryParse(c.text)), child: const Text('Apply'))]));
    c.dispose();
    if (count == null || count < 0 || count > 500) return;
    setState(() { final list = posTables[hall]!; while (list.length > count) { list.removeLast(); } while (list.length < count) { var n = list.length + 1; var label = 'Table $n'; while (list.contains(label)) { n++; label = 'Table $n'; } list.add(label); } });
    await posSaveConfiguration();
  }
  Future<void> _renameTable(String hall, String old) async {
    final n = await _nameDialog('Rename Table', old);
    if (n != null && n.isNotEmpty && !(posTables[hall] ?? []).contains(n)) { setState(() {
      final i = posTables[hall]!.indexOf(old); posTables[hall]![i] = n;
    }); await posSaveConfiguration(); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halls & Tables')),
    floatingActionButton: FloatingActionButton.extended(onPressed: _addHall, backgroundColor: red,
      icon: const Icon(Icons.add), label: const Text('Add Hall')),
    body: ListView(padding: const EdgeInsets.all(12), children: posHalls.map((h) => Card(
      child: ExpansionTile(
        key: ValueKey(h), leading: const Icon(Icons.apartment, color: red), title: Text(h, style: const TextStyle(fontWeight: FontWeight.w900)),
        subtitle: Text('${posTables[h]?.length ?? 0} tables • ${posOrderTakers[h]?.length ?? 0} order takers'),
        trailing: PopupMenuButton<String>(onSelected: (v) { if (v == 'rename') _renameHall(h); if (v == 'delete') _deleteHall(h); }, itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('Rename')), PopupMenuItem(value: 'delete', child: Text('Remove'))]),
        children: [
          ...((posTables[h] ?? <String>[]).map((t) => ListTile(
            dense: true, leading: const Icon(Icons.table_restaurant), title: Text(t),
            trailing: Wrap(children: [
              IconButton(onPressed: () => _renameTable(h, t), icon: const Icon(Icons.edit_outlined)),
              IconButton(onPressed: () { setState(() => posTables[h]!.remove(t)); posSaveConfiguration(); }, icon: const Icon(Icons.delete_outline)),
            ]),
          ))),
          Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: () => _addTable(h), icon: const Icon(Icons.add), label: const Text('Add Table')),
            OutlinedButton.icon(onPressed: () => _adjustTableCount(h), icon: const Icon(Icons.tune), label: const Text('Adjust Table Count')),
          ])),
        ],
      ),
    )).toList()),
  );
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.orders, required this.currency});
  final List<Order> orders;
  final String currency;
  @override State<ReportsPage> createState() => _ReportsPageState();
}
class _ReportsPageState extends State<ReportsPage> {
  late DateTime fromDate = DateTime.now();
  late DateTime toDate = DateTime.now();
  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  Future<void> _chooseRange() async {
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: fromDate, end: toDate), helpText: 'REPORT DATE RANGE', saveText: 'SHOW REPORT');
    if (picked != null) setState(() { fromDate = _day(picked.start); toDate = _day(picked.end); });
  }
  void _shiftRange(int days) => setState(() {
    final length = toDate.difference(fromDate).inDays;
    fromDate = _day(fromDate.add(Duration(days: days)));
    toDate = _day(fromDate.add(Duration(days: length)));
  });
  @override Widget build(BuildContext context) {
    final start = _day(fromDate), endExclusive = _day(toDate).add(const Duration(days: 1));
    final selectedOrders = widget.orders.where((o) => !o.createdAt.isBefore(start) && o.createdAt.isBefore(endExclusive)).toList();
    final gross = selectedOrders.fold<double>(0, (v, o) => v + o.subtotal);
    final discounts = selectedOrders.fold<double>(0, (v, o) => v + o.discount);
    final net = selectedOrders.fold<double>(0, (v, o) => v + o.total);
    final itemQuantities = <String, int>{}, itemAmounts = <String, double>{};
    var fullSajji = 0.0, halfSajji = 0.0, quarterSajji = 0.0;
    for (final order in selectedOrders) {
      for (final entry in order.items.entries) {
        final name = entry.key, qty = entry.value;
        itemQuantities.update(name, (v) => v + qty, ifAbsent: () => qty);
        itemAmounts.update(name, (v) => v + (menu[name] ?? 0) * qty, ifAbsent: () => (menu[name] ?? 0) * qty);
        if (name.toLowerCase().contains('sajji')) {
          final lower = name.toLowerCase();
          if (lower.contains('quarter') || lower.contains('1/4') || lower.contains('qtr')) { quarterSajji += qty; }
          else if (lower.contains('half') || lower.contains('1/2')) { halfSajji += qty; }
          else { fullSajji += qty; }
        }
      }
    }
    final sajjiEquivalent = fullSajji + halfSajji * 0.5 + quarterSajji * 0.25;
    final itemNames = itemQuantities.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final isSingleDay = _day(fromDate) == _day(toDate);
    return Scaffold(appBar: AppBar(title: const Text('Sales & Items Reports')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          Row(children: [
            IconButton(onPressed: () => _shiftRange(-1), icon: const Icon(Icons.chevron_left, color: red), tooltip: 'Previous date range'),
            Expanded(child: Column(children: [
              const Text('REPORT PERIOD', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
              Text(isSingleDay ? _date(fromDate) : '${_date(fromDate)} – ${_date(toDate)}',
                textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ])),
            IconButton(onPressed: () => _shiftRange(1), icon: const Icon(Icons.chevron_right, color: red), tooltip: 'Next date range'),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: _chooseRange, icon: const Icon(Icons.calendar_month), label: const Text('Select Date / Range'))),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: () => setState(() { fromDate = _day(DateTime.now()); toDate = _day(DateTime.now()); }), child: const Text('Today')),
          ]),
          const SizedBox(height: 6),
          const Text('Pichli aur agli tareekh/range ke liye arrows use karein.', style: TextStyle(color: Colors.black54, fontSize: 12)),
        ]))),
        Card(child: Column(children: [
          ListTile(title: const Text('Total Orders'), trailing: Text('${selectedOrders.length}')),
          ListTile(title: const Text('Gross Sales'), trailing: Text('${widget.currency} ${gross.toStringAsFixed(0)}')),
          ListTile(title: const Text('Total Discounts'), trailing: Text('-${widget.currency} ${discounts.toStringAsFixed(0)}')),
          ListTile(title: const Text('Net Sales'), trailing: Text('${widget.currency} ${net.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w900, color: red))),
          ListTile(title: const Text('Average Order'), trailing: Text('${widget.currency} ${(selectedOrders.isEmpty ? 0 : net / selectedOrders.length).toStringAsFixed(0)}')),
        ])),
        const SizedBox(height: 12),
        const Text('ITEM SALES REPORT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 6),
        if (itemQuantities.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Is date range mein koi item sale record nahi hui.')))
        else Card(child: Column(children: itemNames.map((name) => ListTile(dense: true,
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Qty: ${itemQuantities[name]}'),
          trailing: Text('${widget.currency} ${itemAmounts[name]!.toStringAsFixed(0)}'),
        )).toList())),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('TOTAL SAJJI SOLD', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          Text('Full Sajji: ${fullSajji.toStringAsFixed(0)}'),
          Text('Half Sajji: ${halfSajji.toStringAsFixed(0)} × 0.5 = ${(halfSajji * 0.5).toStringAsFixed(2)}'),
          Text('Quarter Sajji: ${quarterSajji.toStringAsFixed(0)} × 0.25 = ${(quarterSajji * 0.25).toStringAsFixed(2)}'),
          const Divider(),
          Text('Total Sajji: ${sajjiEquivalent.toStringAsFixed(2)} Full Sajji Equivalent',
            style: const TextStyle(fontWeight: FontWeight.w900, color: red, fontSize: 18)),
        ]))),
        const SizedBox(height: 12),
        const Text('DISCOUNT AUDIT', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ...selectedOrders.where((o) => o.discount > 0).map((o) => Card(child: ListTile(
          title: Text('Order #${o.no} • ${widget.currency} ${o.discount.toStringAsFixed(0)}'),
          subtitle: Text('Given by: ${o.discountGivenBy}\\nCustomer: ${o.discountFor}\\nReason: ${o.discountReason}\\nHall: ${o.hall} • Taker: ${o.served}'),
        ))),
        if (selectedOrders.every((o) => o.discount <= 0))
          const Padding(padding: EdgeInsets.all(8), child: Text('Is date range mein koi discount record nahi hua.')),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('THERMAL PRINTER', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text('Report destination: ${posBillPrinter}'),
          const Text('Physical thermal printing driver abhi app mein connected nahi hai. Driver integration ke baad report isi bill thermal printer par print hogi.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]))),
        const ListTile(leading: Icon(Icons.info_outline, color: red), title: Text('Report data note'),
          subtitle: Text('Orders aur settings local SQLite database mein save rehte hain. Reports saved order history se calculate hoti hain.')),
      ]));
  }
}


class SalesCashControlPage extends StatefulWidget {
  const SalesCashControlPage({super.key, required this.orders, required this.currency});
  final List<Order> orders;
  final String currency;
  @override State<SalesCashControlPage> createState() => _SalesCashControlPageState();
}
class _SalesCashControlPageState extends State<SalesCashControlPage> {
  final expenseTitle = TextEditingController();
  final expenseAmount = TextEditingController();
  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  String _money(double v) => '${widget.currency} ${v.toStringAsFixed(0)}';
  double get todaySales => widget.orders.where((o) => _day(o.createdAt) == _day(DateTime.now()) && o.completed).fold(0.0, (s, o) => s + o.total);
  double get todayExpenses => posCashExpenses.where((e) => _day(e['date'] as DateTime) == _day(DateTime.now())).fold(0.0, (s, e) => s + (e['amount'] as double));
  double get expectedCash => posOpeningCash + todaySales - todayExpenses;

  Future<void> _saveCashState() async {
    // Read every branch's saved orders; this screen only displays the active branch.
    await posSaveConfiguration();
    final allOrders = await PosOfflineStore.loadOrders();
    await PosOfflineStore.createAutomaticBackup({
      ...await PosOfflineStore.loadConfiguration(),
      'orders': allOrders,
    });
  }

  Future<void> _setOpening() async {
    final c = TextEditingController(text: posOpeningCash.toStringAsFixed(0));
    final value = await showDialog<double>(context: context, builder: (d) => AlertDialog(
      title: const Text('Set Opening Cash'),
      content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Opening cash (${widget.currency})')),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, double.tryParse(c.text)), child: const Text('Save'))],
    ));
    c.dispose();
    if (value != null && value >= 0) {
      setState(() => posOpeningCash = value);
      await _saveCashState();
    }
  }

  Future<void> _addExpense() async {
    expenseTitle.clear(); expenseAmount.clear();
    final result = await showDialog<Map<String, dynamic>>(context: context, builder: (d) => AlertDialog(
      title: const Text('Add Cash Expense'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: expenseTitle, decoration: const InputDecoration(labelText: 'Expense reason')),
        TextField(controller: expenseAmount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Amount (${widget.currency})')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(onPressed: () { final title = expenseTitle.text.trim(); final amount = double.tryParse(expenseAmount.text); if (title.isNotEmpty && amount != null && amount > 0) Navigator.pop(d, {'title': title, 'amount': amount}); }, child: const Text('Add Expense'))],
    ));
    if (result != null) {
      setState(() => posCashExpenses.insert(0, {...result, 'date': DateTime.now()}));
      await _saveCashState();
    }
  }

  @override void dispose() { expenseTitle.dispose(); expenseAmount.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final completedToday = widget.orders.where((o) => _day(o.createdAt) == _day(DateTime.now()) && o.completed).toList();
    final pendingToday = widget.orders.where((o) => _day(o.createdAt) == _day(DateTime.now()) && !o.completed).toList();
    final expensesToday = posCashExpenses.where((e) => _day(e['date'] as DateTime) == _day(DateTime.now())).toList();
    return Scaffold(appBar: AppBar(title: const Text('Sales & Cash Control')), body: ListView(padding: const EdgeInsets.all(14), children: [
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('TODAY SALES SUMMARY', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 12), _line('Completed orders', '${completedToday.length}'), _line('Pending orders', '${pendingToday.length}'),
        _line('Completed sales', _money(todaySales)), _line('Cash expenses', _money(todayExpenses)),
      ]))),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CASH RECONCILIATION', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8), _line('Opening cash', _money(posOpeningCash)), _line('Plus completed sales', _money(todaySales)),
        _line('Less expenses', '- ${_money(todayExpenses)}'), const Divider(),
        _line('Expected cash in drawer', _money(expectedCash), bold: true),
        const SizedBox(height: 10), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _setOpening, icon: const Icon(Icons.account_balance_wallet), label: const Text('Set / Update Opening Cash'))),
      ]))),
      Row(children: [const Expanded(child: Text('CASH EXPENSES', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))), FilledButton.icon(onPressed: _addExpense, icon: const Icon(Icons.add), label: const Text('Add'))]),
      if (expensesToday.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Aaj koi cash expense record nahi hua.'))),
      ...expensesToday.map((e) => Card(child: ListTile(leading: const Icon(Icons.money_off, color: red), title: Text(e['title'] as String), trailing: Text('- ${_money(e['amount'] as double)}', style: const TextStyle(fontWeight: FontWeight.w900))))),
      const Padding(padding: EdgeInsets.all(8), child: Text('Cash opening balance aur expenses isi device ke local database mein save hote hain. Completed orders ko cash received maana gaya hai; payment-method tracking is version mein available nahi.', style: TextStyle(color: Colors.black54, fontSize: 12))),
    ]));
  }
  Widget _line(String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w500))), Text(value, style: TextStyle(fontWeight: FontWeight.w900, color: bold ? red : null))]),
  );
}


class BackupRestorePage extends StatefulWidget {
  const BackupRestorePage({super.key, required this.orders, required this.onRestored});
  final List<Order> orders;
  final ValueChanged<List<Order>> onRestored;
  @override State<BackupRestorePage> createState() => _BackupRestorePageState();
}
class _BackupRestorePageState extends State<BackupRestorePage> {
  bool busy = false;
  List<Map<String, dynamic>> backups = [];
  String folderPath = '';

  @override void initState() { super.initState(); _refreshBackups(); }

  Future<void> _refreshBackups() async {
    final summary = await PosOfflineStore.localStorageSummary();
    final items = await PosOfflineStore.listAutomaticBackups();
    if (!mounted) return;
    setState(() { folderPath = summary['folder'] as String? ?? ''; backups = items; });
  }
  String _csvCell(Object? value) => '"${(value ?? '').toString().replaceAll('"', '""')}"';

  Future<void> _createLocalBackup() async {
    setState(() => busy = true);
    try {
      await PosOfflineStore.createAutomaticBackup({
        ...await PosOfflineStore.loadConfiguration(),
        'orders': widget.orders.map((o) => o.toJson()).toList(),
      });
      await _refreshBackups();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Local backup create aur verify ho gaya.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Local backup fail: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _exportOrdersCsv() async {
    final rows = <String>[
      ['Date/Time','Order No','Branch','Hall/Floor','Table','Order Taker','Type','Subtotal','Discount','Discount Reason','Total','Status'].map(_csvCell).join(','),
      ...widget.orders.map((o) => [
        o.createdAt.toIso8601String(), o.no, o.branch, o.hall, o.table, o.served,
        o.type, o.subtotal, o.discount, o.discountReason, o.total,
        o.cancelled ? 'Cancelled' : (o.completed ? 'Completed' : 'Open'),
      ].map(_csvCell).join(',')),
    ];
    final saved = await PosOfflineStore.exportCsv('dogar-pos-orders-report.csv', rows.join('\n'));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved ? 'Orders report export ho gayi.' : 'Export cancel kar di gayi.')));
  }

  Future<void> _exportItemsCsv() async {
    final rows = <String>[
      ['Order No','Date/Time','Branch','Hall/Floor','Table','Order Taker','Item','Quantity','Unit Price','Line Total'].map(_csvCell).join(','),
    ];
    for (final order in widget.orders.where((o) => !o.cancelled)) {
      for (final item in order.items.entries) {
        final price = posMenu[item.key] ?? 0;
        rows.add([
          order.no, order.createdAt.toIso8601String(), order.branch, order.hall,
          order.table, order.served, item.key, item.value, price, price * item.value,
        ].map(_csvCell).join(','));
      }
    }
    final saved = await PosOfflineStore.exportCsv('dogar-pos-item-sales-report.csv', rows.join('\n'));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved ? 'Item sales report export ho gayi.' : 'Export cancel kar di gayi.')));
  }

  Future<void> _deleteBackup(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Backup delete karein?'),
      content: Text('${item['name']} delete ho jayegi. Ye action wapas nahi hoga.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
      ],
    ));
    if (yes != true) return;
    try {
      await PosOfflineStore.deleteAutomaticBackup(item['path'] as String);
      await _refreshBackups();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup delete ho gayi.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete fail: $e')));
    }
  }

  Future<void> _backup() async {
    setState(() => busy = true);
    try {
      final saved = await PosOfflineStore.exportBackup({
        'orders': widget.orders.map((o) => o.toJson()).toList(),
        'branches': posBranches,
        'activeBranch': posActiveBranch,
        'hallsByBranch': posHallsByBranch,
        'tablesByBranch': posTablesByBranch,
        'orderTakersByBranch': posOrderTakersByBranch,
        'defaultHallByBranch': posDefaultHallByBranch,
        'printerMode': posPrinterMode,
        'billPrinter': posBillPrinter,
        'kotPrinter': posKotPrinter,
        'printerConnection': posPrinterConnection,
        'menu': posMenu,
        'menuCategories': posMenuCategories,
        'menuCategoryByItem': posMenuCategoryByItem,
        'menuCategoryIcons': posMenuCategoryIcons,
        'restaurantName': posRestaurantName,
        'restaurantAddress': posRestaurantAddress,
        'restaurantPhone': posRestaurantPhone,
        'restaurantLogoBase64': posRestaurantLogoBase64, 'restaurantDisplayText': posRestaurantDisplayText,
        'orderTakerTablesByBranch': posOrderTakerTablesByBranch,
        'menuPrepMinutes': posMenuPrepMinutes,
        'staffProfiles': posStaffProfiles,
        'openingCash': posOpeningCash,
        'cashExpenses': posCashExpenses,
        'currency': posCurrency,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved ? 'Backup file save ho gayi.' : 'Backup save cancel kar di gayi.')));
      await _refreshBackups();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Backup nahi ban saka: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> _restore([String? localPath]) async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Restore backup?'),
      content: const Text('Restore karne se is device ke current orders replace ho jayenge. Pehle current backup export kar lein.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Restore'))],
    ));
    if (yes != true) return;
    setState(() => busy = true);
    try {
      // Preserve a verified copy of current data before replacing anything.
      await PosOfflineStore.createAutomaticBackup({
        ...await PosOfflineStore.loadConfiguration(),
        'orders': widget.orders.map((o) => o.toJson()).toList(),
      });
      final data = await PosOfflineStore.importBackup(localPath: localPath);
      if (data == null) return;
      final branches = List<String>.from(data['branches'] as List? ?? []);
      if (branches.isNotEmpty) { posBranches..clear()..addAll(branches); }
      posActiveBranch = posBranches.contains(data['activeBranch']) ? data['activeBranch'] as String : posBranches.first;
      final hallsData = data['hallsByBranch'] as Map? ?? {};
      if (hallsData.isNotEmpty) { posHallsByBranch..clear()..addAll(hallsData.map((k,v)=>MapEntry(k.toString(),List<String>.from(v as List)))); }
      final tablesData = data['tablesByBranch'] as Map? ?? {};
      if (tablesData.isNotEmpty) { posTablesByBranch..clear()..addAll(tablesData.map((k,v)=>MapEntry(k.toString(),(v as Map).map((h,ts)=>MapEntry(h.toString(),List<String>.from(ts as List)))))); }
      final takersData = data['orderTakersByBranch'] as Map? ?? {};
      if (takersData.isNotEmpty) { posOrderTakersByBranch..clear()..addAll(takersData.map((k,v)=>MapEntry(k.toString(),(v as Map).map((h,ts)=>MapEntry(h.toString(),List<String>.from(ts as List)))))); }
      final defaultsData = data['defaultHallByBranch'] as Map? ?? {};
      if (defaultsData.isNotEmpty) { posDefaultHallByBranch..clear()..addAll(defaultsData.map((k,v)=>MapEntry(k.toString(),v.toString()))); }
      posPrinterMode = data['printerMode'] as String? ?? posPrinterMode;
      posBillPrinter = data['billPrinter'] as String? ?? posBillPrinter;
      posKotPrinter = data['kotPrinter'] as String? ?? posKotPrinter;
      posPrinterConnection = data['printerConnection'] as String? ?? posPrinterConnection;
      final categoryData = data['menuCategoryByItem'] as Map? ?? {};
      if (categoryData.isNotEmpty) { posMenuCategoryByItem..clear()..addAll(categoryData.map((k,v)=>MapEntry(k.toString(),v.toString()))); }
      final menuData = data['menu'] as Map? ?? {};
      if (menuData.isNotEmpty) { menu..clear()..addAll(menuData.map((k,v)=>MapEntry(k.toString(),(v as num).toDouble()))); }
      posMenuCategories..clear()..addAll(List<String>.from(data['menuCategories'] as List? ?? posMenuCategories));
      final categoryIconsData = data['menuCategoryIcons'] as Map? ?? {};
      posMenuCategoryIcons..clear()..addAll(categoryIconsData.map((k,v)=>MapEntry(k.toString(),v.toString())));
      for(final cat in posMenuCategories){posMenuCategoryIcons.putIfAbsent(cat,()=>posDefaultCategoryIcon(cat));}
      posRestaurantName = data['restaurantName'] as String? ?? posRestaurantName;
      posRestaurantAddress = data['restaurantAddress'] as String? ?? posRestaurantAddress;
      posRestaurantPhone = data['restaurantPhone'] as String? ?? posRestaurantPhone;
      posRestaurantLogoBase64 = data['restaurantLogoBase64'] as String? ?? posRestaurantLogoBase64;
      posRestaurantDisplayText = data['restaurantDisplayText'] as String? ?? posRestaurantDisplayText;
      final assignedTablesData = data['orderTakerTablesByBranch'] as Map? ?? {};
      if (assignedTablesData.isNotEmpty) {
        posOrderTakerTablesByBranch..clear()..addAll(assignedTablesData.map((branch, hallsData) => MapEntry(branch.toString(), (hallsData as Map).map((hall, takers) => MapEntry(hall.toString(), (takers as Map).map((taker, tables) => MapEntry(taker.toString(), List<String>.from(tables as List))))))));
      }
      posCurrency = data['currency'] as String? ?? posCurrency;
      final prepData = data['menuPrepMinutes'] as Map? ?? {};
      if (prepData.isNotEmpty) { posMenuPrepMinutes..clear()..addAll(prepData.map((k,v) => MapEntry(k.toString(), (v as num).toInt()))); }
      final staffData = data['staffProfiles'] as Map? ?? {};
      if (staffData.isNotEmpty) { posStaffProfiles..clear()..addAll(staffData.map((k,v) => MapEntry(k.toString(), Map<String,dynamic>.from(v as Map)))); }
      posOpeningCash = (data['openingCash'] as num? ?? posOpeningCash).toDouble();
      posCashExpenses
        ..clear()
        ..addAll((data['cashExpenses'] as List? ?? []).whereType<Map>().map((e) {
          final item = Map<String, dynamic>.from(e);
          final rawDate = item['date'];
          item['date'] = rawDate is DateTime
              ? rawDate
              : DateTime.tryParse(rawDate?.toString() ?? '') ?? DateTime.now();
          item['amount'] = (item['amount'] as num? ?? 0).toDouble();
          return item;
        }));
      await posSaveConfiguration();
      final rows = (data['orders'] as List? ?? []).map((e) => Map<String,dynamic>.from(e as Map)).toList();
      final restored = rows.map(Order.fromJson).toList();
      await PosOfflineStore.restoreOrders(restored.map((o) => o.toJson()).toList());
      widget.onRestored(restored);
      await _refreshBackups();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${restored.length} orders restore ho gaye.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore fail: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Backup & Restore')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: ListTile(leading: const Icon(Icons.storage, color: red), title: const Text('Local offline storage'), subtitle: Text('${widget.orders.length} orders • ${backups.length} automatic backups'))),
      Card(child: ListTile(
        leading: const Icon(Icons.verified_outlined, color: Colors.green),
        title: const Text('Latest successful backup'),
        subtitle: Text(backups.isEmpty ? 'Abhi tak koi backup nahi bana' : backups.first['modified'] as String),
      )),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('DOGAR POS FOLDER', style: TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6), SelectableText(folderPath, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 6), Text('Automatic backups: ${backups.length} (latest 30 are retained)', style: const TextStyle(fontSize: 12)),
      ]))),
      const Padding(padding: EdgeInsets.only(top: 8, bottom: 4), child: Text('AUTOMATIC LOCAL BACKUPS', style: TextStyle(fontWeight: FontWeight.w900))),
      if (backups.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Abhi automatic backup nahi bana. Data save hone ke baad backup yahan nazar aayega.'))),
      ...backups.map((item) => Card(child: ListTile(
        leading: const Icon(Icons.backup_outlined, color: red),
        title: Text(item['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${item['modified']} • ${((item['size'] as int) / 1024).toStringAsFixed(1)} KB'),
        trailing: Wrap(children: [
          IconButton(tooltip: 'Restore this backup', icon: const Icon(Icons.restore), onPressed: busy ? null : () => _restore(item['path'] as String)),
          IconButton(tooltip: 'Delete this backup', icon: const Icon(Icons.delete_outline), onPressed: busy ? null : () => _deleteBackup(item)),
        ]),
      ))),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: busy ? null : _createLocalBackup, icon: const Icon(Icons.save), label: const Text('Create Local Backup Now')),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(onPressed: busy ? null : _backup, icon: const Icon(Icons.file_download_outlined), label: const Text('Export Backup JSON')),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: busy ? null : _exportOrdersCsv, icon: const Icon(Icons.table_view), label: const Text('Export Orders / Sales CSV')),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: busy ? null : _exportItemsCsv, icon: const Icon(Icons.inventory_2_outlined), label: const Text('Export Item Sales CSV')),
      const SizedBox(height: 10),
      OutlinedButton.icon(onPressed: busy ? null : () => _restore(), icon: const Icon(Icons.folder_open), label: const Text('Import Backup from Phone')),
      TextButton.icon(onPressed: busy ? null : _refreshBackups, icon: const Icon(Icons.refresh), label: const Text('Refresh Backup List')),
      if (busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      const Padding(padding: EdgeInsets.only(top: 16), child: Text('Automatic local backups device ke Dogar POS/Backups folder mein bante hain. App active ho to data save hone ke baad regular backup hota hai. Phone reset, uninstall ya device damage se bachne ke liye kabhi kabhi backup ko alag folder/device mein export bhi karein.', style: TextStyle(color: Colors.black54))),
    ]),
  );
}
