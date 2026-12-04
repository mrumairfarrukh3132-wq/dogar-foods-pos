import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'offline_services.dart';
const posRed=Color(0xFFC62828);
double posOpeningCash = 0;
final List<Map<String, dynamic>> posCashExpenses = [];

// Cashier-specific hall defaults (local prototype; persistence/auth will be connected later).
final Map<String, Map<String, dynamic>> posStaffProfiles = {
  'Owner — umairfarrukh3132@gmail.com': {
    'role': 'Owner', 'email': 'umairfarrukh3132@gmail.com', 'defaultHall': 'Ground Floor', 'canChangeHall': true,
  },
};
String posCurrentCashier = 'Owner — umairfarrukh3132@gmail.com';
String get posCashierDefaultHall {
  final profile = posStaffProfiles[posCurrentCashier];
  final assigned = profile?['defaultHall'] as String?;
  return assigned != null && posHalls.contains(assigned) ? assigned : posDefaultHall;
}

// Printer routing preferences. These store configuration only; no physical driver is connected yet.
String posPrinterMode = 'Separate Printers';
String posBillPrinter = 'Receipt Printer';
String posKotPrinter = 'Kitchen Printer';
String posPrinterConnection = 'Bluetooth';
String get posEffectiveKotPrinter => posPrinterMode == 'Single Printer' ? posBillPrinter : posKotPrinter;


String posRestaurantName='My Restaurant';
String posRestaurantAddress='';
String posRestaurantPhone='';
String posRestaurantLogoBase64='';
String posRestaurantDisplayText='Restaurant Dashboard';
String posCurrency='PKR';
final List<String> posBranches=['Main Branch'];
String posActiveBranch='Main Branch';
final Map<String,List<String>> posHallsByBranch={'Main Branch':['Ground Floor','Basement Hall','Rooftop','1st Floor','2nd Floor','Outdoor Seating']};
final Map<String,Map<String,List<String>>> posTablesByBranch={'Main Branch':{for(final h in posHallsByBranch['Main Branch']!) h:List.generate(30,(i)=>'Table ${i+1}')}};
final Map<String,Map<String,List<String>>> posOrderTakersByBranch={'Main Branch':{for(final h in posHallsByBranch['Main Branch']!) h:<String>[]}};
// Each order taker has an explicit list of tables assigned within their hall.
final Map<String,Map<String,Map<String,List<String>>>> posOrderTakerTablesByBranch={'Main Branch':{for(final h in posHallsByBranch['Main Branch']!) h:<String, List<String>>{}}};
// Default hall is configured independently for every branch.
final Map<String,String> posDefaultHallByBranch={'Main Branch':'Ground Floor'};
List<String> get posHalls => posHallsByBranch.putIfAbsent(posActiveBranch,()=>[]);
Map<String,List<String>> get posTables => posTablesByBranch.putIfAbsent(posActiveBranch,()=>{for(final h in posHalls) h:<String>[]});
Map<String,List<String>> get posOrderTakers => posOrderTakersByBranch.putIfAbsent(posActiveBranch,()=>{for(final h in posHalls) h:<String>[]});
String get posDefaultHall {
 final current=posDefaultHallByBranch[posActiveBranch];
 return current!=null && posHalls.contains(current) ? current : (posHalls.isNotEmpty?posHalls.first:'');
}

Future<void> posSaveConfiguration() async {
  await PosOfflineStore.saveConfiguration({
    'restaurantName': posRestaurantName, 'restaurantAddress': posRestaurantAddress,
    'restaurantPhone': posRestaurantPhone, 'restaurantLogoBase64': posRestaurantLogoBase64, 'restaurantDisplayText': posRestaurantDisplayText, 'currency': posCurrency,
    'branches': posBranches, 'activeBranch': posActiveBranch,
    'hallsByBranch': posHallsByBranch, 'tablesByBranch': posTablesByBranch,
    'orderTakersByBranch': posOrderTakersByBranch,
    'orderTakerTablesByBranch': posOrderTakerTablesByBranch,
    'defaultHallByBranch': posDefaultHallByBranch,
    'menu': posMenu, 'menuPrepMinutes': posMenuPrepMinutes, 'menuCategories': posMenuCategories,
    'menuCategoryByItem': posMenuCategoryByItem, 'menuCategoryIcons': posMenuCategoryIcons,
    'printerMode': posPrinterMode, 'billPrinter': posBillPrinter,
    'kotPrinter': posKotPrinter, 'printerConnection': posPrinterConnection,
    'staffProfiles': posStaffProfiles, 'openingCash': posOpeningCash,
    'cashExpenses': posCashExpenses,
  });
}

final List<String> posMenuCategories=['Food','Drinks','Other'];
final Map<String,double> posMenu={};
final Map<String,int> posMenuPrepMinutes={};
final Map<String,String> posMenuCategoryByItem={};
final Map<String,String> posMenuCategoryIcons={'Food':'restaurant','Drinks':'local_cafe','Other':'category'};
String posDefaultCategoryIcon(String name) {
 final n=name.toLowerCase();
 if(n.contains('drink')||n.contains('beverage')||n.contains('juice')||n.contains('tea')||n.contains('coffee')) return 'local_cafe';
 if(n.contains('fast')||n.contains('burger')||n.contains('pizza')||n.contains('sandwich')) return 'fastfood';
 if(n.contains('dessert')||n.contains('sweet')||n.contains('cake')||n.contains('ice cream')) return 'cake';
 if(n.contains('bbq')||n.contains('grill')||n.contains('sajji')) return 'outdoor_grill';
 if(n.contains('breakfast')||n.contains('egg')) return 'egg_alt';
 if(n.contains('rice')||n.contains('biryani')) return 'rice_bowl';
 if(n.contains('seafood')||n.contains('fish')) return 'set_meal';
 if(n.contains('snack')) return 'tapas';
 return 'restaurant';
}
IconData posCategoryIcon(String? key) {
 switch(key) {
  case 'fastfood': return Icons.fastfood;
  case 'local_cafe': return Icons.local_cafe;
  case 'cake': return Icons.cake;
  case 'outdoor_grill': return Icons.outdoor_grill;
  case 'egg_alt': return Icons.egg_alt;
  case 'rice_bowl': return Icons.rice_bowl;
  case 'set_meal': return Icons.set_meal;
  case 'tapas': return Icons.tapas;
  case 'local_pizza': return Icons.local_pizza;
  case 'lunch_dining': return Icons.lunch_dining;
  case 'icecream': return Icons.icecream;
  case 'bakery_dining': return Icons.bakery_dining;
  case 'category': return Icons.category;
  default: return Icons.restaurant;
 }
}
const Map<String,String> posCategoryIconLabels={
 'restaurant':'Food / Meal','fastfood':'Fast Food','local_cafe':'Drinks / Tea / Coffee',
 'cake':'Desserts / Sweets','outdoor_grill':'BBQ / Sajji','egg_alt':'Breakfast',
 'rice_bowl':'Rice / Biryani','set_meal':'Seafood','tapas':'Snacks',
 'local_pizza':'Pizza','lunch_dining':'Dining','icecream':'Ice Cream',
 'bakery_dining':'Bakery','category':'Other'
};

class MenuManagementPage extends StatefulWidget{const MenuManagementPage({super.key});@override State<MenuManagementPage> createState()=>_MenuManagementPageState();}
class _MenuManagementPageState extends State<MenuManagementPage>{
 Future<String?> _ask(String title,[String initial='']) async {final c=TextEditingController(text:initial);final v=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true,decoration:const InputDecoration(labelText:'Name')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,c.text.trim()),child:const Text('Save'))]));c.dispose();return v;}
 Future<void> _category([String? old]) async {
  final name=TextEditingController(text:old??'');
  String selectedIcon=posMenuCategoryIcons[old]??posDefaultCategoryIcon(old??'');
  await showDialog<void>(context:context,builder:(d)=>StatefulBuilder(builder:(d,setD)=>AlertDialog(
   title:Text(old==null?'Add Menu Category':'Edit Menu Category'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    TextField(controller:name,autofocus:true,decoration:const InputDecoration(labelText:'Category name',hintText:'e.g. Fast Food, Drinks, BBQ')),
    const SizedBox(height:14),const Text('Choose category icon',style:TextStyle(fontWeight:FontWeight.w800)),
    const SizedBox(height:8),
    Wrap(spacing:8,runSpacing:8,children:posCategoryIconLabels.entries.map((e)=>ChoiceChip(
     avatar:Icon(posCategoryIcon(e.key),size:18,color:selectedIcon==e.key?Colors.white:posRed),
     label:Text(e.value),selected:selectedIcon==e.key,
     selectedColor:posRed,labelStyle:TextStyle(color:selectedIcon==e.key?Colors.white:Colors.black87,fontSize:12),
     onSelected:(_)=>setD(()=>selectedIcon=e.key),
    )).toList())
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),
    FilledButton(onPressed:(){
     final n=name.text.trim();if(n.isEmpty)return;
     setState((){
      if(old!=null&&old!=n){
       final i=posMenuCategories.indexOf(old);if(i>=0)posMenuCategories[i]=n;
       posMenuCategoryIcons.remove(old);
       for(final k in posMenuCategoryByItem.keys.toList()){if(posMenuCategoryByItem[k]==old)posMenuCategoryByItem[k]=n;}
      } else if(old==null&&!posMenuCategories.contains(n)){posMenuCategories.add(n);}
      posMenuCategoryIcons[n]=selectedIcon;
     });
     posSaveConfiguration();Navigator.pop(d);
    },child:const Text('Save'))]
  )));
  name.dispose();
 }
 Future<void> _item([String? old]) async {
  final name=TextEditingController(text:old??''),price=TextEditingController(text:old==null?'':posMenu[old]!.toStringAsFixed(0));
  String category=old==null?posMenuCategories.first:posMenuCategoryByItem[old]??posMenuCategories.first;
  final prep=TextEditingController(text:old==null?'10':(posMenuPrepMinutes[old]??10).toString());
  await showDialog<void>(context:context,builder:(d)=>StatefulBuilder(builder:(d,setD)=>AlertDialog(title:Text(old==null?'Add Menu Item':'Edit Menu Item'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
   TextField(controller:name,decoration:const InputDecoration(labelText:'Item name')),
   TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Price')),
   TextField(controller:prep,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Preparation time (minutes)',helperText:'Time needed to prepare this item in the kitchen.')),
   const SizedBox(height:8),DropdownButtonFormField<String>(initialValue:category,decoration:const InputDecoration(labelText:'Category'),items:posMenuCategories.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setD(()=>category=v??category)),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:(){final p=double.tryParse(price.text);final minutes=int.tryParse(prep.text);final n=name.text.trim();if(n.isEmpty||p==null||p<0||minutes==null||minutes<1)return;setState((){if(old!=null&&old!=n){posMenu.remove(old);posMenuPrepMinutes.remove(old);posMenuCategoryByItem.remove(old);}posMenu[n]=p;posMenuPrepMinutes[n]=minutes;posMenuCategoryByItem[n]=category;});posSaveConfiguration();Navigator.pop(d);},child:const Text('Save'))])));
  name.dispose();price.dispose();prep.dispose();
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Menu & Categories')),floatingActionButton:FloatingActionButton.extended(onPressed:()=>_item(),backgroundColor:posRed,icon:const Icon(Icons.add),label:const Text('Add Item')),body:ListView(padding:const EdgeInsets.all(12),children:[
  Card(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[const Expanded(child:Text('MENU CATEGORIES',style:TextStyle(fontWeight:FontWeight.w900))),IconButton(onPressed:()=>_category(),icon:const Icon(Icons.create_new_folder_outlined,color:posRed),tooltip:'Add category')]))),
  ...posMenuCategories.map((cat)=>Card(clipBehavior:Clip.antiAlias,child:ExpansionTile(key:ValueKey(cat),leading:Icon(posCategoryIcon(posMenuCategoryIcons[cat]??posDefaultCategoryIcon(cat)),color:posRed),title:Text(cat,style:const TextStyle(fontWeight:FontWeight.w900)),subtitle:Text('${posMenuCategoryByItem.values.where((v)=>v==cat).length} items'),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='rename')_category(cat);if(v=='delete'&&posMenuCategories.length>1)setState((){posMenuCategories.remove(cat);posMenuCategoryIcons.remove(cat);for(final k in posMenuCategoryByItem.keys.toList()){if(posMenuCategoryByItem[k]==cat)posMenuCategoryByItem[k]='Other';}if(!posMenuCategories.contains('Other'))posMenuCategories.add('Other');posMenuCategoryIcons.putIfAbsent('Other',()=> 'category');});},itemBuilder:(_)=>const [PopupMenuItem(value:'rename',child:Text('Rename')),PopupMenuItem(value:'delete',child:Text('Delete category'))]),children:[
   ...posMenu.entries.where((e)=>(posMenuCategoryByItem[e.key]??'Other')==cat).map((e)=>ListTile(title:Text(e.key),subtitle:Text('PKR ${e.value.toStringAsFixed(0)} • ${posMenuPrepMinutes[e.key]??10} min prep'),trailing:Wrap(children:[IconButton(onPressed:()=>_item(e.key),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>setState((){posMenu.remove(e.key);posMenuPrepMinutes.remove(e.key);posMenuCategoryByItem.remove(e.key);}),icon:const Icon(Icons.delete_outline))]))),
   Padding(padding:const EdgeInsets.all(10),child:TextButton.icon(onPressed:()=>_item(),icon:const Icon(Icons.add),label:Text('Add item in $cat'))),
  ]))),
 ]));
}
class StaffManagementPage extends StatefulWidget {
  const StaffManagementPage({super.key});
  @override State<StaffManagementPage> createState()=>_StaffManagementPageState();
}
class _StaffManagementPageState extends State<StaffManagementPage> {
  Future<void> _addStaff() async {
    final name=TextEditingController();
    final email=TextEditingController();
    String role='Cashier';
    String hall=posHalls.contains(posDefaultHall)?posDefaultHall:(posHalls.isNotEmpty?posHalls.first:'');
    bool canChange=false;
    await showDialog<void>(context:context,builder:(d)=>StatefulBuilder(builder:(d,setD)=>AlertDialog(
      title:const Text('Add Staff Member'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Staff name')),
        TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Firebase login email')),
        DropdownButtonFormField<String>(initialValue:role,decoration:const InputDecoration(labelText:'Role'),items:['Manager','Cashier','Order Taker','Kitchen'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setD(()=>role=v??role)),
        DropdownButtonFormField<String>(initialValue:hall.isEmpty?null:hall,decoration:const InputDecoration(labelText:'Assigned default hall / floor'),items:posHalls.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setD(()=>hall=v??hall)),
        CheckboxListTile(value:canChange,onChanged:(v)=>setD(()=>canChange=v??false),title:const Text('Allow cashier to change own default hall'),contentPadding:EdgeInsets.zero),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d),child:const Text('Save'))],
    )));
    final n=name.text.trim(); final e=email.text.trim().toLowerCase(); name.dispose(); email.dispose();
    if(n.isEmpty||e.isEmpty)return;
    setState(()=>posStaffProfiles[n]={'role':role,'email':e,'defaultHall':hall,'canChangeHall':canChange});
  }
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Staff, Cashiers & Floor Defaults')),
    floatingActionButton:FloatingActionButton.extended(onPressed:_addStaff,backgroundColor:posRed,icon:const Icon(Icons.person_add),label:const Text('Add Staff')),
    body:ListView(padding:const EdgeInsets.all(12),children:[
      const Card(child:Padding(padding:EdgeInsets.all(12),child:Text('Owner/Manager har cashier ka default floor assign kar sakta hai. Cashier ko apna floor badalne ki ijazat alag se di ja sakti hai. Login/authentication abhi connect nahi; current cashier selection is prototype session setting.',style:TextStyle(fontSize:13)))),
      const Padding(padding:EdgeInsets.all(8),child:Text('CURRENT CASHIER SESSION',style:TextStyle(fontWeight:FontWeight.w900))),
      Card(child:Padding(padding:const EdgeInsets.all(12),child:DropdownButtonFormField<String>(
        initialValue:posStaffProfiles.containsKey(posCurrentCashier)?posCurrentCashier:posStaffProfiles.keys.first,
        decoration:const InputDecoration(labelText:'Select active cashier for this device'),
        items:posStaffProfiles.keys.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
        onChanged:(v){if(v!=null)setState(()=>posCurrentCashier=v);},
      ))),
      ...posStaffProfiles.entries.map((entry)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Icon(Icons.person,color:posRed),const SizedBox(width:8),Expanded(child:Text(entry.key,style:const TextStyle(fontWeight:FontWeight.w900))),if(entry.key==posCurrentCashier)const Chip(label:Text('Active'))]),
        Text('Role: ${entry.value['role']} • Login: ${entry.value['email'] ?? 'Not set'}'),
        DropdownButtonFormField<String>(
          initialValue:posHalls.contains(entry.value['defaultHall'])?entry.value['defaultHall'] as String:null,
          decoration:const InputDecoration(labelText:'Default hall / floor'),
          items:posHalls.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
          onChanged:(v){if(v!=null)setState(()=>entry.value['defaultHall']=v);},
        ),
        SwitchListTile(contentPadding:EdgeInsets.zero,value:entry.value['canChangeHall']==true,onChanged:(v)=>setState(()=>entry.value['canChangeHall']=v),title:const Text('Cashier can change own default hall')),
        if(entry.key!= 'Owner — umairfarrukh3132@gmail.com')Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>setState(()=>posStaffProfiles.remove(entry.key)),icon:const Icon(Icons.delete_outline),label:const Text('Remove staff'))),
      ])))),
    ]),
  );
}

class PrinterRoutingPage extends StatefulWidget {
  const PrinterRoutingPage({super.key});
  @override State<PrinterRoutingPage> createState()=>_PrinterRoutingPageState();
}
class _PrinterRoutingPageState extends State<PrinterRoutingPage> {
  final bill=TextEditingController(text:posBillPrinter);
  final kot=TextEditingController(text:posKotPrinter);
  @override void dispose(){bill.dispose();kot.dispose();super.dispose();}
  void _save(){posPrinterMode=posPrinterMode;posBillPrinter=bill.text.trim().isEmpty?'Receipt Printer':bill.text.trim();posKotPrinter=kot.text.trim().isEmpty?'Kitchen Printer':kot.text.trim();posSaveConfiguration();ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Printer routing preferences saved on this device.')));}
  @override Widget build(BuildContext c)=>Scaffold(
    appBar:AppBar(title:const Text('Bill & KOT Printer Routing')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      const Text('PRINTER MODE',style:TextStyle(fontWeight:FontWeight.w900)),
      RadioListTile<String>(value:'Separate Printers',groupValue:posPrinterMode,title:const Text('Separate Printers'),subtitle:const Text('Customer bill → receipt printer; Kitchen KOT → kitchen printer'),onChanged:(v)=>setState(()=>posPrinterMode=v??posPrinterMode)),
      RadioListTile<String>(value:'Single Printer',groupValue:posPrinterMode,title:const Text('Single Printer'),subtitle:const Text('Customer bill aur Kitchen KOT dono aik printer par'),onChanged:(v)=>setState(()=>posPrinterMode=v??posPrinterMode)),
      DropdownButtonFormField<String>(initialValue:posPrinterConnection,decoration:const InputDecoration(labelText:'Connection type'),items:['Bluetooth','Wi-Fi / LAN','USB / OTG'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>posPrinterConnection=v??posPrinterConnection)),
      TextField(controller:bill,decoration:const InputDecoration(labelText:'Bill / Receipt printer name')),
      if(posPrinterMode=='Separate Printers')TextField(controller:kot,decoration:const InputDecoration(labelText:'Kitchen KOT printer name')),
      const SizedBox(height:12),
      FilledButton.icon(onPressed:_save,icon:const Icon(Icons.save),label:const Text('Save Printer Settings')),
      const Divider(height:28),
      ListTile(leading:const Icon(Icons.receipt_long,color:posRed),title:Text('Customer Bill → ${posBillPrinter}')),
      ListTile(leading:const Icon(Icons.soup_kitchen,color:posRed),title:Text('Kitchen KOT → ${posEffectiveKotPrinter}')),
      OutlinedButton.icon(onPressed:()=>showDialog<void>(context:context,builder:(d)=>AlertDialog(title:const Text('Test Print'),content:const Text('Printer profile test option is ready, lekin Bluetooth/Wi-Fi/USB physical print driver abhi integrate nahi hua. Is liye abhi paper print verify nahi ho sakta.'),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('OK'))])),icon:const Icon(Icons.print),label:const Text('Test Printer Connection')),
      OutlinedButton.icon(onPressed:()=>showDialog<void>(context:context,builder:(d)=>AlertDialog(title:const Text('Reprint Options'),content:const Text('Bill aur KOT ke reprint actions aglay print-driver integration ke sath physical printer par kaam karenge.'),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('OK'))])),icon:const Icon(Icons.refresh),label:const Text('Bill / KOT Reprint Options')),
      const ListTile(leading:Icon(Icons.info_outline),title:Text('Hardware status'),subtitle:Text('Routing preferences only. Actual ESC/POS Bluetooth, Wi-Fi/LAN or USB-OTG printing is not connected yet.')),
    ]),
  );
}

class PosSettings{const PosSettings(this.name,this.currency,this.address,this.phone,this.logoBase64,this.displayText);final String name,currency,address,phone,logoBase64,displayText;}
class PosSettingsPage extends StatefulWidget{const PosSettingsPage({super.key,required this.name,required this.currency,required this.address,required this.phone,required this.logoBase64,required this.displayText});final String name,currency,address,phone,logoBase64,displayText;@override State<PosSettingsPage> createState()=>_PosSettingsPageState();}
class _PosSettingsPageState extends State<PosSettingsPage>{
 late final name=TextEditingController(text:widget.name),address=TextEditingController(text:widget.address),phone=TextEditingController(text:widget.phone),displayText=TextEditingController(text:widget.displayText);
 late String currency=widget.currency,logoBase64=widget.logoBase64;
 final currencies=<String>['PKR','USD','EUR','GBP','AED','SAR','QAR','KWD','BHD','OMR','INR','BDT','CNY','JPY','TRY','CAD','AUD','NZD','CHF','SGD','MYR','IDR','THB','LKR','NPR','AFN','RUB','ZAR','NGN','KES','EGP','BRL','MXN','KRW'];
 @override void dispose(){name.dispose();address.dispose();phone.dispose();displayText.dispose();super.dispose();}
 Future<void> _pickLogo() async {final picked=await FilePicker.platform.pickFiles(type:FileType.image,withData:true,allowMultiple:false);if(picked==null||picked.files.isEmpty)return;final bytes=picked.files.single.bytes;if(bytes!=null&&bytes.isNotEmpty)setState(()=>logoBase64=base64Encode(bytes));}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Restaurant Settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
 const Text('RESTAURANT BRANDING',style:TextStyle(fontWeight:FontWeight.w900)),
 Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16)),child:Column(children:[
 Container(width:86,height:86,padding:const EdgeInsets.all(5),child:logoBase64.isEmpty?const Icon(Icons.restaurant,color:posRed,size:48):Image.memory(base64Decode(logoBase64),fit:BoxFit.contain)),
 Text(displayText.text.isEmpty?'Restaurant Dashboard':displayText.text,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),
 OutlinedButton.icon(onPressed:_pickLogo,icon:const Icon(Icons.photo_library_outlined),label:Text(logoBase64.isEmpty?'Upload Restaurant Logo':'Change Restaurant Logo')),
 if(logoBase64.isNotEmpty)TextButton.icon(onPressed:()=>setState(()=>logoBase64=''),icon:const Icon(Icons.delete_outline),label:const Text('Remove Logo')),
 ])),
 TextField(controller:displayText,decoration:const InputDecoration(labelText:'Text shown beside logo'),onChanged:(_)=>setState((){})),
 const SizedBox(height:16),
 TextField(controller:name,decoration:const InputDecoration(labelText:'Restaurant name')),
 TextField(controller:address,decoration:const InputDecoration(labelText:'Restaurant address')),
 TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone number')),
 DropdownButtonFormField<String>(initialValue:currency,items:currencies.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>currency=v??currency),decoration:const InputDecoration(labelText:'Currency')),
 const SizedBox(height:16),const Text('DEFAULT HALL / FLOOR',style:TextStyle(fontWeight:FontWeight.w900)),
 DropdownButtonFormField<String>(initialValue:posHalls.contains(posDefaultHall)?posDefaultHall:null,items:posHalls.map((h)=>DropdownMenuItem(value:h,child:Text(h))).toList(),onChanged:(v){if(v!=null)setState(()=>posDefaultHallByBranch[posActiveBranch]=v);},decoration:const InputDecoration(labelText:'New orders will open on this hall')),
 const SizedBox(height:12),FilledButton(onPressed:()=>Navigator.pop(c,PosSettings(name.text.trim(),currency,address.text.trim(),phone.text.trim(),logoBase64,displayText.text.trim().isEmpty?'Restaurant Dashboard':displayText.text.trim())),child:const Text('Save Settings')),
 ListTile(leading:const Icon(Icons.print,color:posRed),title:const Text('Printer setup'),subtitle:const Text('Bill aur KOT ke liye separate ya single printer'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const PrinterRoutingPage()))),
 const ListTile(leading:Icon(Icons.cloud_sync,color:posRed),title:Text('Cloud & Offline Sync'),subtitle:Text('Firebase and local database integration pending'))
 ]));
}

class BranchManagementPage extends StatefulWidget{const BranchManagementPage({super.key,this.usedBranches=const {}});final Set<String> usedBranches;@override State<BranchManagementPage> createState()=>_BranchManagementPageState();}
class _BranchManagementPageState extends State<BranchManagementPage>{
 Future<void> _edit([String? old]) async {if(old!=null&&widget.usedBranches.contains(old)){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Is branch mein orders maujood hain; history ko safe rakhne ke liye rename blocked hai.')));return;}final c=TextEditingController(text:old??'');final v=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:Text(old==null?'Add Branch':'Rename Branch'),content:TextField(controller:c,decoration:const InputDecoration(labelText:'Branch name')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,c.text.trim()),child:const Text('Save'))]));c.dispose();if(v!=null&&v.isNotEmpty&&!posBranches.contains(v)){setState((){if(old==null){posBranches.add(v);posHallsByBranch[v]=['Ground Floor','Basement Hall','Rooftop','1st Floor','2nd Floor','Outdoor Seating'];posTablesByBranch[v]={for(final h in posHallsByBranch[v]!) h:List.generate(30,(i)=>'Table ${i+1}')};posOrderTakersByBranch[v]={for(final h in posHallsByBranch[v]!) h:<String>[]};posDefaultHallByBranch[v]='Ground Floor';}else{final i=posBranches.indexOf(old);if(i>=0){posBranches[i]=v;posHallsByBranch[v]=posHallsByBranch.remove(old)??<String>[];posTablesByBranch[v]=posTablesByBranch.remove(old)??<String,List<String>>{};posOrderTakersByBranch[v]=posOrderTakersByBranch.remove(old)??<String,List<String>>{};posDefaultHallByBranch[v]=posDefaultHallByBranch.remove(old)??'';if(posActiveBranch==old)posActiveBranch=v;}}});posSaveConfiguration();}}
 void _remove(String b){if(posBranches.length<2)return;if(widget.usedBranches.contains(b)){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Is branch mein purane orders hain; data safety ke liye delete blocked hai.')));return;}setState((){posBranches.remove(b);posHallsByBranch.remove(b);posTablesByBranch.remove(b);posOrderTakersByBranch.remove(b);posDefaultHallByBranch.remove(b);if(posActiveBranch==b)posActiveBranch=posBranches.first;});posSaveConfiguration();}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Branches')),floatingActionButton:FloatingActionButton(onPressed:()=>_edit(),backgroundColor:posRed,child:const Icon(Icons.add)),body:ListView(children:posBranches.map((b)=>ListTile(leading:Icon(Icons.store,color:b==posActiveBranch?Colors.green:posRed),title:Text(b),subtitle:Text(b==posActiveBranch?'Active branch':'Tap to make active'),onTap:(){setState(()=>posActiveBranch=b);posSaveConfiguration();},trailing:Wrap(children:[IconButton(onPressed:()=>_edit(b),icon:const Icon(Icons.edit_outlined)),IconButton(onPressed:()=>_remove(b),icon:const Icon(Icons.delete_outline))]))).toList()));
}


class PosQrMenuPage extends StatefulWidget {
  const PosQrMenuPage({super.key});
  @override State<PosQrMenuPage> createState() => _PosQrMenuPageState();
}
class _PosQrMenuPageState extends State<PosQrMenuPage> {
  late String branch = posActiveBranch;
  String get menuUrl => Uri.https(
    'www.dogarfoodsandsajji.com', '/menu',
    {'branch': branch},
  ).toString();
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Customer QR Menu')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('BRANCH QR CODE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        value: branch,
        decoration: const InputDecoration(labelText: 'Branch'),
        items: posBranches.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
        onChanged: (v) => setState(() => branch = v ?? branch),
      ),
      const SizedBox(height: 18),
      Center(child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: QrImageView(data: menuUrl, version: QrVersions.auto, size: 250),
      )),
      const SizedBox(height: 12),
      SelectableText(menuUrl, textAlign: TextAlign.center),
      const SizedBox(height: 12),
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
        'Important: QR code branch-specific menu URL banata hai. Customer menu ko live dikhane ke liye www.dogarfoodsandsajji.com par /menu page aur hosting mein is route ko publish karna zaroori hai. Is waqt QR generator app mein add hai; website menu page aur online ordering abhi deploy nahi huay.',
        style: TextStyle(fontSize: 13),
      ))),
      const Text('CURRENT MENU PREVIEW', style: TextStyle(fontWeight: FontWeight.w900)),
      ...posMenuCategories.map((cat) => ExpansionTile(
        title: Text(cat),
        children: posMenu.entries.where((e) => (posMenuCategoryByItem[e.key] ?? 'Other') == cat)
          .map((e) => ListTile(title: Text(e.key), trailing: Text('${posCurrency} ${e.value.toStringAsFixed(0)}'))).toList(),
      )),
    ]),
  );
}
