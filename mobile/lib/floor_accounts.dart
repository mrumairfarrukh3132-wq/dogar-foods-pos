import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'management.dart';

const String posOwnerEmail = 'umairfarrukh3132@gmail.com';
const String _accountsKey = 'dogar_pos_floor_cashier_accounts_v1';

class FloorCashierAccounts {
  static Future<Map<String, Map<String, String>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_accountsKey);
    final decoded = raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
    final result = <String, Map<String, String>>{};
    for (final entry in decoded.entries) {
      final value = Map<String, dynamic>.from(entry.value as Map);
      result[entry.key] = value.map((k, v) => MapEntry(k, v.toString()));
      final profileName = 'Cashier — ${entry.key}';
      posStaffProfiles[profileName] = {
        'role': 'Cashier',
        'email': result[entry.key]!['authEmail'],
        'username': result[entry.key]!['username'],
        'defaultHall': entry.key,
        'canChangeHall': false,
      };
    }
    return result;
  }

  static Future<String?> resolveLoginEmail(String usernameOrEmail) async {
    final value = usernameOrEmail.trim();
    if (value.contains('@')) return value.toLowerCase();
    final accounts = await load();
    for (final account in accounts.values) {
      if ((account['username'] ?? '').toLowerCase() == value.toLowerCase()) {
        return account['authEmail'];
      }
    }
    return null;
  }

  static Future<void> create({
    required String floor,
    required String username,
    required String password,
  }) async {
    final accounts = await load();
    if (accounts.containsKey(floor)) {
      throw Exception('Is floor ka cashier account pehle se mojood hai.');
    }
    if (accounts.values.any((a) => (a['username'] ?? '').toLowerCase() == username.toLowerCase())) {
      throw Exception('Ye username pehle se use ho raha hai.');
    }
    final safe = username.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
    if (safe.length < 3) throw Exception('Username kam az kam 3 English letters/numbers ka ho.');
    final authEmail = '$safe@dogarpos-login.com';
    final primary = FirebaseAuth.instance;
    final appName = 'dogar-cashier-provisioner';
    FirebaseApp secondary;
    try {
      secondary = Firebase.app(appName);
    } catch (_) {
      secondary = await Firebase.initializeApp(name: appName, options: Firebase.app().options);
    }
    final secondaryAuth = FirebaseAuth.instanceFor(app: secondary);
    try {
      await secondaryAuth.createUserWithEmailAndPassword(email: authEmail, password: password);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw Exception('Ye username Firebase mein pehle se registered hai. Naya username rakhein.');
      }
      rethrow;
    } finally {
      await secondaryAuth.signOut();
    }
    final prefs = await SharedPreferences.getInstance();
    accounts[floor] = {'username': username, 'authEmail': authEmail};
    await prefs.setString(_accountsKey, jsonEncode(accounts));
    final profileName = 'Cashier — $floor';
    posStaffProfiles[profileName] = {
      'role': 'Cashier',
      'email': authEmail,
      'username': username,
      'defaultHall': floor,
      'canChangeHall': false,
    };
  }

  static Future<void> renameFloor(String oldFloor, String newFloor) async {
    final accounts = await load();
    final account = accounts.remove(oldFloor);
    if (account != null) accounts[newFloor] = account;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accountsKey, jsonEncode(accounts));
    final oldProfile = posStaffProfiles.remove('Cashier — $oldFloor');
    if (oldProfile != null) {
      oldProfile['defaultHall'] = newFloor;
      posStaffProfiles['Cashier — $newFloor'] = oldProfile;
    }
  }

  static Future<void> remove(String floor) async {
    final accounts = await load();
    accounts.remove(floor);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accountsKey, jsonEncode(accounts));
    posStaffProfiles.remove('Cashier — $floor');
  }
}

class FloorCashierAccountsPage extends StatefulWidget {
  const FloorCashierAccountsPage({super.key});
  @override
  State<FloorCashierAccountsPage> createState() => _FloorCashierAccountsPageState();
}

class _FloorCashierAccountsPageState extends State<FloorCashierAccountsPage> {
  final floor = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  bool busy = false, hide = true;
  Map<String, Map<String, String>> accounts = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final value = await FloorCashierAccounts.load();
    if (mounted) setState(() => accounts = value);
  }

  @override
  void dispose() {
    floor.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final f = floor.text.trim();
    final u = username.text.trim();
    final p = password.text;
    if (f.isEmpty || u.isEmpty || p.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Floor, username aur kam az kam 6 characters ka password likhein.')));
      return;
    }
    if (posHalls.contains(f)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ye floor pehle se mojood hai.')));
      return;
    }
    setState(() => busy = true);
    try {
      await FloorCashierAccounts.create(floor: f, username: u, password: p);
      setState(() {
        posHalls.add(f);
        posTables[f] = <String>[];
        posOrderTakers[f] = <String>[];
        posDefaultHallByBranch[posActiveBranch] ??= f;
        floor.clear();
        username.clear();
        password.clear();
      });
      await _reload();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Floor aur cashier login create ho gaye.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Account create nahi hua: $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _remove(String name) async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Cashier account remove karein?'),
      content: Text('$name ka login is device ki POS access list se hata diya jayega. Firebase Authentication account delete nahi hoga.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
      ],
    ));
    if (yes != true) return;
    await FloorCashierAccounts.remove(name);
    if (mounted) setState(() => accounts.remove(name));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Floors & Cashier Logins')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
        'Sirf Owner yahan floor aur us floor ka aik cashier account bana sakta hai. Cashier login username/password se hoga aur usay sirf assigned floor milega. Password Firebase Authentication mein secure hota hai; app password save nahi karti.',
      ))),
      const SizedBox(height: 12),
      TextField(controller: floor, decoration: const InputDecoration(labelText: 'New floor name', prefixIcon: Icon(Icons.apartment))),
      const SizedBox(height: 10),
      TextField(controller: username, decoration: const InputDecoration(labelText: 'Cashier username', prefixIcon: Icon(Icons.person_outline))),
      const SizedBox(height: 10),
      TextField(controller: password, obscureText: hide, decoration: InputDecoration(
        labelText: 'Cashier password (minimum 6 characters)',
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(onPressed: () => setState(() => hide = !hide), icon: Icon(hide ? Icons.visibility : Icons.visibility_off)),
      )),
      const SizedBox(height: 14),
      SizedBox(height: 48, child: FilledButton.icon(
        onPressed: busy ? null : _create,
        icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
        label: const Text('Create Floor + Cashier Login'),
      )),
      const SizedBox(height: 20),
      const Text('EXISTING FLOOR ACCOUNTS', style: TextStyle(fontWeight: FontWeight.w900)),
      if (accounts.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('Abhi koi floor cashier account create nahi hua.')),
      ...accounts.entries.map((entry) => Card(child: ListTile(
        leading: const Icon(Icons.badge, color: posRed),
        title: Text(entry.key, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('Username: ${entry.value['username']}'),
        trailing: IconButton(onPressed: () => _remove(entry.key), icon: const Icon(Icons.delete_outline)),
      ))),
    ]),
  );
}
