import 'package:flutter/material.dart';
const posRed=Color(0xFFC62828);

// Editable restaurant-wide configuration. Bills and KOTs read these values at render time.
String posRestaurantName='Dogar Foods & Sajji';
String posRestaurantAddress='';
String posRestaurantPhone='';
String posCurrency='PKR';
final List<String> posBranches=['Main Branch'];
String posActiveBranch='Main Branch';
final Map<String,List<String>> posHallsByBranch={'Main Branch':['Ground Floor','Basement Hall','Rooftop','1st Floor','2nd Floor','Outdoor Seating']};
final Map<String,Map<String,List<String>>> posTablesByBranch={'Main Branch':{for(final h in posHallsByBranch['Main Branch']!) h:List.generate(30,(i)=>'Table ${i+1}')}};
final Map<String,Map<String,List<String>>> posOrderTakersByBranch={'Main Branch':{for(final h in posHallsByBranch['Main Branch']!) h:<String>[]}};
// Each branch owns its own floors, tables and order-taker lists.
List<String> get posHalls => posHallsByBranch.putIfAbsent(posActiveBranch,()=>[]);
Map<String,List<String>> get posTables => posTablesByBranch.putIfAbsent(posActiveBranch,()=>{for(final h in posHalls) h:<String>[]});
Map<String,List<String>> get posOrderTakers => posOrderTakersByBranch.putIfAbsent(posActiveBranch,()=>{for(final h in posHalls) h:<String>[]});
final Map<String,double> posMenu={
 'Chicken Sajji':1250,'Half Sajji':700,'Chicken Karahi':1800,'Mutton Karahi':3200,
 'Seekh Kabab':350,'Chicken Tikka':450,'Roghni Naan':80,'Cold Drink':100,'Raita':120,
};

class MenuManagementPage extends StatefulWidget{const MenuManagementPage({super.key});@override State<MenuManagementPage> createState()=>_MenuManagementPageState();}
class _MenuManagementPageState extends State<MenuManagementPage>{
 void edit(String? oldName){final name=TextEditingController(text:oldName??''),price=TextEditingController(text:oldName==null?'':posMenu[oldName]!.toStringAsFixed(0));
 showDialog(context:context,builder:(d)=>AlertDialog(title:Text(oldName==null?'Add Menu Item':'Edit Menu Item'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Item name')),TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Price'))]),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:(){final p=double.tryParse(price.text);if(name.text.trim().isNotEmpty&&p!=null){setState((){if(oldName!=null)posMenu.remove(oldName);posMenu[name.text.trim()]=p;});Navigator.pop(d);}},child:const Text('Save'))]));}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Menu & Prices')),floatingActionButton:FloatingActionButton(onPressed:()=>edit(null),backgroundColor:posRed,child:const Icon(Icons.add)),body:ListView(children:posMenu.entries.map((e)=>ListTile(title:Text(e.key),subtitle:Text('Rs ${e.value.toStringAsFixed(0)}'),trailing:Wrap(children:[IconButton(onPressed:()=>edit(e.key),icon:const Icon(Icons.edit)),IconButton(onPressed:()=>setState(()=>posMenu.remove(e.key)),icon:const Icon(Icons.delete_outline))]))).toList()));
}
class StaffManagementPage extends StatefulWidget{const StaffManagementPage({super.key});@override State<StaffManagementPage> createState()=>_StaffManagementPageState();}
class _StaffManagementPageState extends State<StaffManagementPage>{final staff=<String>['Owner — umairfarrukh3132@gmail.com'];@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Staff & Roles')),body:ListView(children:staff.map((s)=>ListTile(leading:const Icon(Icons.person,color:posRed),title:Text(s))).toList()));}

class PosSettings{const PosSettings(this.name,this.currency,this.address,this.phone);final String name,currency,address,phone;}
class PosSettingsPage extends StatefulWidget{const PosSettingsPage({super.key,required this.name,required this.currency,required this.address,required this.phone});final String name,currency,address,phone;@override State<PosSettingsPage> createState()=>_PosSettingsPageState();}
class _PosSettingsPageState extends State<PosSettingsPage>{
 late final name=TextEditingController(text:widget.name),address=TextEditingController(text:widget.address),phone=TextEditingController(text:widget.phone);
 late String currency=widget.currency;
 final currencies=<String>['PKR','USD','EUR','GBP','AED','SAR','QAR','KWD','BHD','OMR','INR','BDT','CNY','JPY','TRY','CAD','AUD','NZD','CHF','SGD','MYR','IDR','THB','LKR','NPR','AFN','RUB','ZAR','NGN','KES','EGP','BRL','MXN','KRW'];
 @override void dispose(){name.dispose();address.dispose();phone.dispose();super.dispose();}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Restaurant Settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
 TextField(controller:name,decoration:const InputDecoration(labelText:'Restaurant name')),
 TextField(controller:address,decoration:const InputDecoration(labelText:'Restaurant address')),
 TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone number')),
 DropdownButtonFormField<String>(initialValue:currency,items:currencies.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>currency=v??currency),decoration:const InputDecoration(labelText:'Currency')),
 const SizedBox(height:12),FilledButton(onPressed:()=>Navigator.pop(c,PosSettings(name.text.trim(),currency,address.text.trim(),phone.text.trim())),child:const Text('Save Settings')),
 const ListTile(leading:Icon(Icons.print,color:posRed),title:Text('Printer setup'),subtitle:Text('Bluetooth / Wi-Fi / LAN / USB-OTG hardware integration pending')),
 const ListTile(leading:Icon(Icons.cloud_sync,color:posRed),title:Text('Cloud & Offline Sync'),subtitle:Text('Firebase and local database integration pending'))
 ]));
}

class BranchManagementPage extends StatefulWidget{const BranchManagementPage({super.key});@override State<BranchManagementPage> createState()=>_BranchManagementPageState();}
class _BranchManagementPageState extends State<BranchManagementPage>{
 Future<void> _edit([String? old]) async {final c=TextEditingController(text:old??'');final v=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:Text(old==null?'Add Branch':'Rename Branch'),content:TextField(controller:c,decoration:const InputDecoration(labelText:'Branch name')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,c.text.trim()),child:const Text('Save'))]));c.dispose();if(v!=null&&v.isNotEmpty&&!posBranches.contains(v))setState((){if(old==null){posBranches.add(v);posHallsByBranch[v]=['Ground Floor','Basement Hall','Rooftop','1st Floor','2nd Floor','Outdoor Seating'];posTablesByBranch[v]={for(final h in posHallsByBranch[v]!) h:List.generate(30,(i)=>'Table ${i+1}')};posOrderTakersByBranch[v]={for(final h in posHallsByBranch[v]!) h:<String>[]};}else{final i=posBranches.indexOf(old);if(i>=0){posBranches[i]=v;posHallsByBranch[v]=posHallsByBranch.remove(old)??<String>[];posTablesByBranch[v]=posTablesByBranch.remove(old)??<String,List<String>>{};posOrderTakersByBranch[v]=posOrderTakersByBranch.remove(old)??<String,List<String>>{};if(posActiveBranch==old)posActiveBranch=v;}}});}
 void _remove(String b){if(posBranches.length<2)return;setState((){posBranches.remove(b);posHallsByBranch.remove(b);posTablesByBranch.remove(b);posOrderTakersByBranch.remove(b);if(posActiveBranch==b)posActiveBranch=posBranches.first;});}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Branches')),floatingActionButton:FloatingActionButton(onPressed:()=>_edit(),backgroundColor:posRed,child:const Icon(Icons.add)),body:ListView(children:posBranches.map((b)=>ListTile(leading:Icon(Icons.store,color:b==posActiveBranch?Colors.green:posRed),title:Text(b),subtitle:Text(b==posActiveBranch?'Active branch':'Tap to make active'),onTap:()=>setState(()=>posActiveBranch=b),trailing:Wrap(children:[IconButton(onPressed:()=>_edit(b),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>_remove(b),icon:const Icon(Icons.delete_outline))]))).toList()));
}
