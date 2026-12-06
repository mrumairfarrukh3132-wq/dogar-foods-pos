import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'data/app_db.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.instance.init();
  runApp(const DogarFloorApp());
}

class DogarFloorApp extends StatelessWidget {
  const DogarFloorApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Dogar Floor Manager',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffb8862b), brightness: Brightness.light), useMaterial3: true, scaffoldBackgroundColor: const Color(0xfff5f3ef)),
    darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffd5a94d), brightness: Brightness.dark), useMaterial3: true),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String,Object?>> halls = [];
  List<Map<String,Object?>> tables = [];
  int? hallId;
  int tab = 0;
  String role = 'Owner';
  bool loading = true;

  @override
  void initState() { super.initState(); refresh(); }

  Future<void> refresh() async {
    final h = await AppDb.instance.halls();
    if (h.isEmpty) {
      final id = await AppDb.instance.addHall('Main Hall', 'Ground Floor');
      for (var i=1;i<=8;i++) {
        await AppDb.instance.addTable(hallId:id, name:'T$i', capacity:i%3==0?6:4, shape:i%2==0?'round':'rectangle', x:30.0+((i-1)%4)*88, y:30.0+((i-1)~/4)*100);
      }
    }
    final hs = await AppDb.instance.halls();
    final selected = hallId ?? (hs.isNotEmpty ? hs.first['id'] as int : null);
    final ts = selected == null ? <Map<String,Object?>>[] : await AppDb.instance.tables(selected);
    if (mounted) setState(() { halls=hs; hallId=selected; tables=ts; loading=false; });
  }

  Color statusColor(String s) => switch(s) {'Available'=>Colors.green, 'Reserved'=>Colors.blue, 'Occupied'=>Colors.red, 'Cleaning'=>Colors.amber.shade800, _=>Colors.grey};
  int count(String s) => tables.where((t)=>t['status']==s).length;

  Future<void> addHallDialog() async {
    final name=TextEditingController(); final floor=TextEditingController(text:'Ground Floor');
    await showDialog(context:context,builder:(c)=>AlertDialog(title:const Text('Add hall / floor'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Hall name')),TextField(controller:floor,decoration:const InputDecoration(labelText:'Floor / section'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(name.text.trim().isNotEmpty){final id=await AppDb.instance.addHall(name.text.trim(),floor.text.trim());if(mounted){Navigator.pop(c);setState(()=>hallId=id);await refresh();}}},child:const Text('Save'))]));
  }

  Future<void> addTableDialog() async {
    final name=TextEditingController(text:'T${tables.length+1}'); final cap=TextEditingController(text:'4');
    await showDialog(context:context,builder:(c)=>AlertDialog(title:const Text('Add table'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Table / cabin name')),TextField(controller:cap,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Seating capacity'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{final n=int.tryParse(cap.text)??4;if(name.text.trim().isNotEmpty&&hallId!=null){await AppDb.instance.addTable(hallId:hallId!,name:name.text.trim(),capacity:n,shape:'round',x:24+(tables.length%4)*88,y:24+(tables.length~/4)*100);if(mounted){Navigator.pop(c);await refresh();}}},child:const Text('Add'))]));
  }

  Future<void> tableActions(Map<String,Object?> t) async {
    final id=t['id'] as int; final status=t['status'] as String;
    await showModalBottomSheet(context:context,isScrollControlled:true,builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('${t['name']}  •  ${t['capacity']} seats',style:Theme.of(context).textTheme.titleLarge),
      Text('Status: $status'),
      if(status=='Occupied' && t['started_at']!=null) Text('Started: ${DateFormat('hh:mm a').format(DateTime.parse(t['started_at'] as String).toLocal())}'),
      const SizedBox(height:12),
      Wrap(spacing:8,runSpacing:8,children:[
        if(status=='Available'||status=='Reserved') FilledButton.icon(onPressed:()async{await AppDb.instance.seat(id);if(mounted){Navigator.pop(c);await refresh();}},icon:const Icon(Icons.play_arrow),label:const Text('Seat guests')),
        if(status=='Occupied') FilledButton.icon(onPressed:()async{await AppDb.instance.finish(id);if(mounted){Navigator.pop(c);await refresh();}},icon:const Icon(Icons.check),label:const Text('Finish / Cleaning')),
        if(status=='Cleaning') FilledButton.icon(onPressed:()async{await AppDb.instance.setStatus(id,'Available');if(mounted){Navigator.pop(c);await refresh();}},icon:const Icon(Icons.cleaning_services),label:const Text('Mark available')),
        OutlinedButton(onPressed:()async{await AppDb.instance.setStatus(id,'Out of Service');if(mounted){Navigator.pop(c);await refresh();}},child:const Text('Out of service')),
        OutlinedButton(onPressed:()async{await AppDb.instance.setStatus(id,'Available');if(mounted){Navigator.pop(c);await refresh();}},child:const Text('Set available')),
        OutlinedButton(onPressed:()async{await reservationDialog(id);if(mounted)Navigator.pop(c);},child:const Text('Reserve')),
      ]),
      const SizedBox(height:8)
    ]))));
  }

  Future<void> reservationDialog(int? tableId) async {
    final guest=TextEditingController();final phone=TextEditingController();final pax=TextEditingController(text:'2'); final note=TextEditingController();
    DateTime date=DateTime.now().add(const Duration(hours:1));
    await showDialog(context:context,builder:(c)=>StatefulBuilder(builder:(c,setD)=>AlertDialog(title:const Text('New reservation'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:guest,decoration:const InputDecoration(labelText:'Guest name')),
      TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone')),
      TextField(controller:pax,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Guests')),
      TextField(controller:note,decoration:const InputDecoration(labelText:'Instructions')),
      ListTile(contentPadding:EdgeInsets.zero,title:Text(DateFormat('dd MMM yyyy  hh:mm a').format(date)),trailing:const Icon(Icons.schedule),onTap:()async{final d=await showDatePicker(context:c,firstDate:DateTime.now(),lastDate:DateTime.now().add(const Duration(days:365)),initialDate:date);if(d!=null){final t=await showTimePicker(context:c,initialTime:TimeOfDay.fromDateTime(date));if(t!=null)setD(()=>date=DateTime(d.year,d.month,d.day,t.hour,t.minute));}})
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(guest.text.trim().isNotEmpty){await AppDb.instance.addReservation(tableId:tableId,guest:guest.text.trim(),phone:phone.text,pax:int.tryParse(pax.text)??1,at:date,note:note.text);if(tableId!=null)await AppDb.instance.setStatus(tableId,'Reserved');if(mounted){Navigator.pop(c);await refresh();}}},child:const Text('Save'))])));
  }

  @override
  Widget build(BuildContext context) {
    if(loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    final pages=[dashboard(),floorPlan(),reservations(),waitlist()];
    return Scaffold(appBar:AppBar(title:const Text('DOGAR  •  FLOOR MANAGER',style:TextStyle(fontWeight:FontWeight.w800,letterSpacing:1)),actions:[PopupMenuButton<String>(initialValue:role,onSelected:(v)=>setState(()=>role=v),itemBuilder:(c)=>['Owner','Manager','GRO'].map((v)=>PopupMenuItem(value:v,child:Text(v))).toList(),icon:const Icon(Icons.badge_outlined))]),
      body:pages[tab],
      floatingActionButton:tab==1?FloatingActionButton.extended(onPressed:addTableDialog,icon:const Icon(Icons.add),label:const Text('Add table')):tab==0?FloatingActionButton(onPressed:addHallDialog,child:const Icon(Icons.add)):null,
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [NavigationDestination(icon:Icon(Icons.dashboard_outlined),label:'Dashboard'),NavigationDestination(icon:Icon(Icons.grid_view),label:'Floor plan'),NavigationDestination(icon:Icon(Icons.event),label:'Bookings'),NavigationDestination(icon:Icon(Icons.people_outline),label:'Waitlist')]));
  }

  Widget dashboard(){
    final stats=[('Total tables',tables.length,Colors.blueGrey),('Available',count('Available'),Colors.green),('Reserved',count('Reserved'),Colors.blue),('Occupied',count('Occupied'),Colors.red),('Cleaning',count('Cleaning'),Colors.orange),('Out of service',count('Out of Service'),Colors.grey)];
    return RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
      Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xff30271b),Color(0xff80602b)]),borderRadius:BorderRadius.circular(22)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('DOGAR FOODS & SAJJI',style:TextStyle(color:Colors.white70,letterSpacing:2)),SizedBox(height:8),Text('Floor overview',style:TextStyle(color:Colors.white,fontSize:26,fontWeight:FontWeight.bold)),Text('Fully offline • Data stays on this device',style:TextStyle(color:Colors.white70))])),
      const SizedBox(height:16),
      SizedBox(height:46,child:ListView(scrollDirection:Axis.horizontal,children:halls.map((h)=>Padding(padding:const EdgeInsets.only(right:8),child:ChoiceChip(label:Text('${h['name']}'),selected:hallId==h['id'],onSelected:(_){setState(()=>hallId=h['id'] as int);refresh();}))).toList())),
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:stats.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,childAspectRatio:1.65,crossAxisSpacing:12,mainAxisSpacing:12),itemBuilder:(c,i){final s=stats[i];return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Icon(Icons.circle,color:s.$3),Text('${s.$2}',style:const TextStyle(fontSize:28,fontWeight:FontWeight.bold)),Text(s.$1)])));}),
      const SizedBox(height:16),Text('Hall: ${halls.firstWhere((h)=>h['id']==hallId)['floor_name']}',style:Theme.of(context).textTheme.titleMedium),
    ]));
  }

  Widget floorPlan()=>Column(children:[
    Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:10,runSpacing:8,children:['Available','Reserved','Occupied','Cleaning','Out of Service'].map((s)=>Row(mainAxisSize:MainAxisSize.min,children:[CircleAvatar(radius:5,backgroundColor:statusColor(s)),const SizedBox(width:4),Text(s,style:const TextStyle(fontSize:11))])).toList())),
    Expanded(child:LayoutBuilder(builder:(c,box)=>InteractiveViewer(minScale:.5,maxScale:2.5,boundaryMargin:const EdgeInsets.all(100),child:SizedBox(width:900,height:650,child:Stack(children:[
      for(final t in tables) Positioned(left:(t['x'] as num).toDouble(),top:(t['y'] as num).toDouble(),child:GestureDetector(onTap:()=>tableActions(t),onPanUpdate:(d)async{final nx=((t['x'] as num).toDouble()+d.delta.dx).clamp(0,820).toDouble();final ny=((t['y'] as num).toDouble()+d.delta.dy).clamp(0,570).toDouble();await AppDb.instance.moveTable(t['id'] as int,nx,ny);await refresh();},child:Container(width:76,height:76,decoration:BoxDecoration(color:statusColor(t['status'] as String).withOpacity(.16),border:Border.all(color:statusColor(t['status'] as String),width:2),borderRadius:BorderRadius.circular(t['shape']=='round'?50:12)),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Text(t['name'] as String,style:const TextStyle(fontWeight:FontWeight.bold)),Text('${t['capacity']} seats',style:const TextStyle(fontSize:10)),if(t['status']=='Occupied'&&t['started_at']!=null) OccupancyClock(startedAt:t['started_at'] as String)])))),
    ]))))),
  ]);

  Widget reservations()=>FutureBuilder<List<Map<String,Object?>>>(future:AppDb.instance.reservations(),builder:(c,s){final rows=s.data??[];return ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:()=>reservationDialog(null),icon:const Icon(Icons.add),label:const Text('New reservation')),const SizedBox(height:12),...rows.map((r)=>Card(child:ListTile(leading:const Icon(Icons.event_available),title:Text(r['guest'] as String),subtitle:Text('${r['phone']} • ${DateFormat('dd MMM, hh:mm a').format(DateTime.parse(r['reserved_at'] as String).toLocal())}'),trailing:Text('${r['status']}'))))]);});

  Widget waitlist() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: addWaitDialog,
          icon: const Icon(Icons.person_add),
          label: const Text('Add waiting guest'),
        ),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: AppDb.instance.waitlist(),
          builder: (context, snapshot) {
            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return const Center(child: Text('No guests waiting'));
            }
            return ListView(
              children: rows.map((w) => Card(
                child: ListTile(
                  title: Text(w['guest'] as String),
                  subtitle: Text(
                    '${w['pax']} guests • waiting since ${DateFormat('hh:mm a').format(DateTime.parse(w['created_at'] as String).toLocal())}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.check_circle),
                    onPressed: () async {
                      await AppDb.instance.removeWait(w['id'] as int);
                      if (mounted) setState(() {});
                    },
                  ),
                ),
              )).toList(),
            );
          },
        ),
      ),
    ],
  );

  Future<void> addWaitDialog() async {
    final n=TextEditingController();final p=TextEditingController();final pax=TextEditingController(text:'2');
    await showDialog(context:context,builder:(c)=>AlertDialog(title:const Text('Add to waitlist'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:n,decoration:const InputDecoration(labelText:'Guest name')),TextField(controller:p,decoration:const InputDecoration(labelText:'Phone')),TextField(controller:pax,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Guests'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{if(n.text.trim().isNotEmpty){await AppDb.instance.addWait(n.text.trim(),p.text,int.tryParse(pax.text)??1);if(mounted){Navigator.pop(c);setState((){});}}},child:const Text('Add'))]));
  }
}

class OccupancyClock extends StatefulWidget {
  final String startedAt;
  const OccupancyClock({super.key,required this.startedAt});
  @override
  State<OccupancyClock> createState()=>_OccupancyClockState();
}
class _OccupancyClockState extends State<OccupancyClock>{
  late DateTime start;
  @override void initState(){super.initState();start=DateTime.parse(widget.startedAt).toLocal();}
  @override Widget build(BuildContext context){final d=DateTime.now().difference(start);final h=d.inHours.toString().padLeft(2,'0');final m=(d.inMinutes%60).toString().padLeft(2,'0');return Text('$h:$m',style:const TextStyle(fontSize:10,fontWeight:FontWeight.bold));}
}
