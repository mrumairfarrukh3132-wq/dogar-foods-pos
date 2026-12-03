import 'package:flutter/material.dart';
import 'management.dart';
void main()=>runApp(const DogarApp());
const red=Color(0xFFC62828);
const halls=['Ground Floor','Basement Hall','Rooftop','1st Floor','2nd Floor','Outdoor Seating'];
const menu=<String,double>{'Chicken Sajji':1250,'Half Sajji':700,'Chicken Karahi':1800,'Mutton Karahi':3200,'Seekh Kabab':350,'Chicken Tikka':450,'Roghni Naan':80,'Cold Drink':100,'Raita':120};
class Order { Order(this.no,this.type,this.hall,this.table,this.served,this.items,this.total,this.currency); final int no; final String type,hall,table,served,currency; final Map<String,int> items; final double total; }
class DogarApp extends StatelessWidget {const DogarApp({super.key}); @override Widget build(BuildContext c)=>MaterialApp(title:'Dogar Foods & Sajji POS',debugShowCheckedModeBanner:false,theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:red),scaffoldBackgroundColor:const Color(0xfff7f7f8)),home:const Home());}
class Home extends StatefulWidget {const Home({super.key}); @override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{
 final orders=<Order>[]; int next=1001; String currency='PKR',restaurant='Dogar Foods & Sajji';
 void open(Widget w)=>Navigator.push(context,MaterialPageRoute(builder:(_)=>w));
 double get sales=>orders.fold(0,(s,o)=>s+o.total);
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text(restaurant,style:const TextStyle(fontWeight:FontWeight.w900))),drawer:Drawer(child:ListView(children:[
 const DrawerHeader(decoration:BoxDecoration(color:red),child:Text('DOGAR POS CONTROL PANEL',style:TextStyle(color:Colors.white,fontWeight:FontWeight.w900,fontSize:20))),
 _nav(c,Icons.add_shopping_cart,'New Order',()=>open(NewOrder(no:next,currency:currency,onSave:(o)=>setState(()=>{orders.insert(0,o);next++;})))),
 _nav(c,Icons.receipt_long,'All Orders',()=>open(OrdersPage(orders:orders))),
 _nav(c,Icons.soup_kitchen,'Kitchen KOT',()=>open(KitchenPage(orders:orders))),
 _nav(c,Icons.table_restaurant,'Halls & Tables',()=>open(const HallsPage())),
 _nav(c,Icons.restaurant_menu,'Menu & Prices',()=>open(const MenuManagementPage())),
 _nav(c,Icons.groups,'Staff & Roles',()=>open(const StaffManagementPage())),
 _nav(c,Icons.analytics,'Sales Reports',()=>open(ReportsPage(orders:orders,currency:currency))),
 _nav(c,Icons.settings,'Restaurant Settings',()async{final v=await Navigator.push<PosSettings>(c,MaterialPageRoute(builder:(_)=>PosSettingsPage(name:restaurant,currency:currency)));if(v!=null)setState(()=>{restaurant=v.name;currency=v.currency;});})
 ])),body:ListView(padding:const EdgeInsets.all(16),children:[
 Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:red,borderRadius:BorderRadius.circular(20)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('WELCOME BACK',style:TextStyle(color:Colors.white70)),SizedBox(height:8),Text('Restaurant Dashboard',style:TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w900)),Text('Orders • Kitchen • Billing • Service',style:TextStyle(color:Colors.white70))])),
 const SizedBox(height:14),Row(children:[Expanded(child:_stat('TODAY ORDERS','${orders.length}')),const SizedBox(width:10),Expanded(child:_stat('TOTAL SALES','$currency ${sales.toStringAsFixed(0)}'))]),
 const SizedBox(height:18),const Text('QUICK ACTIONS',style:TextStyle(fontWeight:FontWeight.w900)),
 GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,childAspectRatio:1.5,children:[
 _tile('New Order',Icons.add_shopping_cart,()=>open(NewOrder(no:next,currency:currency,onSave:(o)=>setState(()=>{orders.insert(0,o);next++;})))),
 _tile('Orders',Icons.receipt_long,()=>open(OrdersPage(orders:orders))),
 _tile('Kitchen KOT',Icons.soup_kitchen,()=>open(KitchenPage(orders:orders))),
 _tile('Halls & Tables',Icons.table_restaurant,()=>open(const HallsPage()))]),
 const Text('MANAGEMENT',style:TextStyle(fontWeight:FontWeight.w900)),
 ListTile(leading:const Icon(Icons.restaurant_menu,color:red),title:const Text('Menu & Prices'),onTap:()=>open(const MenuManagementPage())),
 ListTile(leading:const Icon(Icons.groups,color:red),title:const Text('Staff & Roles'),onTap:()=>open(const StaffManagementPage())),
 ListTile(leading:const Icon(Icons.analytics,color:red),title:const Text('Sales Reports'),onTap:()=>open(ReportsPage(orders:orders,currency:currency)))
 ]));
}
Widget _nav(BuildContext c,IconData i,String t,VoidCallback f)=>ListTile(leading:Icon(i,color:red),title:Text(t),onTap:(){Navigator.pop(c);f();});
Widget _stat(String t,String v)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(v,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:20)),Text(t,style:const TextStyle(fontSize:10))])));
Widget _tile(String t,IconData i,VoidCallback f)=>Card(child:InkWell(onTap:f,child:Padding(padding:const EdgeInsets.all(14),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(i,color:red,size:28),Text(t,style:const TextStyle(fontWeight:FontWeight.bold))]))));
class NewOrder extends StatefulWidget {const NewOrder({super.key,required this.no,required this.currency,required this.onSave});final int no;final String currency;final ValueChanged<Order> onSave;@override State<NewOrder> createState()=>_NewOrderState();}
class _NewOrderState extends State<NewOrder>{String type='Dine-in',hall=halls.first,table='Table 1';final served=TextEditingController(),discount=TextEditingController(text:'0');final cart=<String,int>{};double get subtotal=>cart.entries.fold(0,(s,e)=>s+menu[e.key]!*e.value);@override void dispose(){served.dispose();discount.dispose();super.dispose();}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text('New Order #${widget.no}')),body:ListView(padding:const EdgeInsets.all(14),children:[
 DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'Order Type'),items:['Dine-in','Takeaway','Delivery','Online'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>type=v??type)),
 if(type=='Dine-in')...[
 DropdownButtonFormField<String>(initialValue:hall,decoration:const InputDecoration(labelText:'Hall / Floor'),items:halls.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>hall=v??hall)),
 DropdownButtonFormField<String>(initialValue:table,decoration:const InputDecoration(labelText:'Table'),items:List.generate(30,(i)=>'Table ${i+1}').map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>table=v??table))],
 TextField(controller:served,decoration:const InputDecoration(labelText:'Served By — Order Taker')),
 const SizedBox(height:10),const Text('MENU ITEMS',style:TextStyle(fontWeight:FontWeight.w900)),
 ...menu.entries.map((e)=>Card(child:ListTile(title:Text(e.key),subtitle:Text('${widget.currency} ${e.value.toStringAsFixed(0)}'),trailing:Row(mainAxisSize:MainAxisSize.min,children:[
 IconButton(onPressed:()=>setState(()=>{final n=(cart[e.key]??0)-1;if(n<=0){cart.remove(e.key);}else{cart[e.key]=n;}}),icon:const Icon(Icons.remove_circle_outline)),
 Text('${cart[e.key]??0}'),IconButton(onPressed:()=>setState(()=>cart[e.key]=(cart[e.key]??0)+1),icon:const Icon(Icons.add_circle,color:red))])))),
 TextField(controller:discount,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Discount amount')),
 Card(color:const Color(0xffffeeee),child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
 const Text('ITEMIZED BILL SUMMARY',style:TextStyle(fontWeight:FontWeight.w900)),
 ...cart.entries.map((e)=>Row(children:[Expanded(child:Text('${e.key} × ${e.value}')),Text('${widget.currency} ${(menu[e.key]!*e.value).toStringAsFixed(0)}')])),
 Text('Subtotal: ${widget.currency} ${subtotal.toStringAsFixed(0)}'),
 Text('Total: ${widget.currency} ${(subtotal-(double.tryParse(discount.text)??0)).clamp(0,subtotal).toStringAsFixed(0)}',style:const TextStyle(fontWeight:FontWeight.w900,color:red,fontSize:20))]))),
 FilledButton(onPressed:cart.isEmpty||served.text.trim().isEmpty?null:(){final d=(double.tryParse(discount.text)??0).clamp(0,subtotal);widget.onSave(Order(widget.no,type,type=='Dine-in'?hall:'—',type=='Dine-in'?table:'—',served.text.trim(),Map.of(cart),subtotal-d,widget.currency));Navigator.pop(c);},child:const Text('SAVE ORDER & GENERATE BILL'))
 ]));}
class OrdersPage extends StatelessWidget {const OrdersPage({super.key,required this.orders});final List<Order> orders;@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('All Orders')),body:ListView(children:orders.map((o)=>ListTile(title:Text('#${o.no} • ${o.type} • ${o.currency} ${o.total.toStringAsFixed(0)}'),subtitle:Text('Served By: ${o.served}\n${o.hall} / ${o.table}'),onTap:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>BillPage(o))))).toList()));}
class BillPage extends StatelessWidget {const BillPage(this.o,{super.key});final Order o;@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:Text('Customer Bill #${o.no}')),body:ListView(padding:const EdgeInsets.all(18),children:[const Center(child:Text('DOGAR FOODS & SAJJI',style:TextStyle(fontWeight:FontWeight.w900,fontSize:20))),const Center(child:Text('CUSTOMER RECEIPT')),const Divider(),Text('Order #${o.no}\nType: ${o.type}\nHall: ${o.hall}\nTable: ${o.table}\nServed By: ${o.served}'),const Divider(),...o.items.entries.map((e)=>Row(children:[Expanded(child:Text('${e.key} × ${e.value}')),Text('${o.currency} ${(menu[e.key]!*e.value).toStringAsFixed(0)}')])),const Divider(),Text('TOTAL: ${o.currency} ${o.total.toStringAsFixed(0)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:20,color:red))]));}
class KitchenPage extends StatelessWidget {const KitchenPage({super.key,required this.orders});final List<Order> orders;@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Kitchen KOT Queue')),body:ListView(children:orders.map((o)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('KOT #${o.no} • ${o.type}',style:const TextStyle(color:red,fontWeight:FontWeight.w900,fontSize:18)),Text('${o.hall} / ${o.table} • Served By: ${o.served}'),const Divider(),...o.items.entries.map((e)=>Text('${e.value} × ${e.key}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)))])))).toList()));}
class HallsPage extends StatelessWidget {const HallsPage({super.key});@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Halls & Tables')),body:ListView(children:halls.map((h)=>ListTile(leading:const Icon(Icons.table_restaurant,color:red),title:Text(h),subtitle:const Text('30 starter tables'))).toList()));}
class ReportsPage extends StatelessWidget {const ReportsPage({super.key,required this.orders,required this.currency});final List<Order> orders;final String currency;@override Widget build(BuildContext c){final s=orders.fold<double>(0,(v,o)=>v+o.total);return Scaffold(appBar:AppBar(title:const Text('Sales Reports')),body:ListView(children:[ListTile(title:const Text('Orders'),trailing:Text('${orders.length}')),ListTile(title:const Text('Gross Sales'),trailing:Text('$currency ${s.toStringAsFixed(0)}')),ListTile(title:const Text('Average Order'),trailing:Text('$currency ${(orders.isEmpty?0:s/orders.length).toStringAsFixed(0)}')),const ListTile(title:Text('Note'),subtitle:Text('This starter build stores orders in memory only. Database, login, cloud sync and offline storage are not yet connected.'))]));}}
