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
  final GlobalKey _floorCanvasKey = GlobalKey();
  final TransformationController _floorTransform = TransformationController();
  final Map<int, Offset> _dragPositions = {};
  final Map<int, Offset> _dragGrabOffsets = {};
  int? _selectedTableId;
  final TextEditingController _moveStepController = TextEditingController(text: '10');

  Future<void> _moveSelectedBy(double dx, double dy) async {
    final id = _selectedTableId;
    if (id == null) return;
    Map<String, Object?>? item;
    for (final t in tables) { if (t['id'] == id) { item = t; break; } }
    if (item == null) return;
    final step = double.tryParse(_moveStepController.text.trim()) ?? 10;
    if (step <= 0) return;
    final current = _dragPositions[id] ?? Offset((item['x'] as num).toDouble(), (item['y'] as num).toDouble());
    final next = Offset((current.dx + dx * step).clamp(0.0, 1400.0 - _tableWidth(item)).toDouble(), (current.dy + dy * step).clamp(0.0, 1000.0 - _tableHeight(item)).toDouble());
    setState(() => _dragPositions[id] = next);
    await AppDb.instance.moveTable(id, next.dx, next.dy);
    item['x'] = next.dx;
    item['y'] = next.dy;
  }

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
    final name = TextEditingController(text: 'T${tables.length + 1}');
    final capacity = TextEditingController(text: '4');
    final width = TextEditingController(text: '72');
    final height = TextEditingController(text: '72');
    String kind = 'Table';
    String shape = 'round';
    await showDialog(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialog) => AlertDialog(
        title: const Text('Add table or private cabin'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: kind,
            decoration: const InputDecoration(labelText: 'Item type'),
            items: const [DropdownMenuItem(value: 'Table', child: Text('Dining table')), DropdownMenuItem(value: 'Cabin', child: Text('Private cabin'))],
            onChanged: (v) => setDialog(() => kind = v ?? 'Table'),
          ),
          const SizedBox(height: 12),
          TextField(controller: capacity, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Number of persons (any number)')),
          const SizedBox(height: 8),
          TextField(controller: width, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Width (pixels)')),
          TextField(controller: height, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Height (pixels)')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: shape,
            decoration: const InputDecoration(labelText: 'Shape'),
            items: const [
              DropdownMenuItem(value: 'round', child: Text('Round')),
              DropdownMenuItem(value: 'square', child: Text('Square')),
              DropdownMenuItem(value: 'rectangle', child: Text('Rectangle')),
            ],
            onChanged: (v) => setDialog(() => shape = v ?? 'round'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () async {
            final seats = int.tryParse(capacity.text);
            final w = double.tryParse(width.text);
            final h = double.tryParse(height.text);
            if (name.text.trim().isNotEmpty && hallId != null && seats != null && seats > 0 && w != null && h != null && w >= 44 && h >= 44) {
              await AppDb.instance.addTable(hallId: hallId!, name: name.text.trim(), capacity: seats, shape: shape, kind: kind, width: w, height: h, x: 24 + (tables.length % 4) * 110, y: 24 + (tables.length ~/ 4) * 110);
              if (mounted) { Navigator.pop(dialogContext); await refresh(); }
            }
          }, child: const Text('Add to floor')),
        ],
      ),
    ));
  }

  Future<void> editTableDialog(Map<String,Object?> t) async {
    final id=t['id'] as int;final name=TextEditingController(text:t['name'] as String);final pax=TextEditingController(text:'${t['capacity']}');final w=TextEditingController(text:'${_tableWidth(t)}');final h=TextEditingController(text:'${_tableHeight(t)}');String shape=t['shape'] as String;String kind=(t['kind'] as String?)??'Table';
    await showDialog(context:context,builder:(c)=>StatefulBuilder(builder:(c,setD)=>AlertDialog(title:Text('Edit ${t['name']}'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:name,decoration:const InputDecoration(labelText:'Table name')),
      TextField(controller:pax,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Number of persons')),
      TextField(controller:w,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Width (pixels)')),
      TextField(controller:h,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Height (pixels)')),
      DropdownButtonFormField<String>(value:kind,decoration:const InputDecoration(labelText:'Type'),items:const [DropdownMenuItem(value:'Table',child:Text('Dining table')),DropdownMenuItem(value:'Cabin',child:Text('Private cabin'))],onChanged:(v)=>setD(()=>kind=v??'Table')),
      DropdownButtonFormField<String>(value:shape,decoration:const InputDecoration(labelText:'Shape'),items:const [DropdownMenuItem(value:'round',child:Text('Round')),DropdownMenuItem(value:'square',child:Text('Square')),DropdownMenuItem(value:'rectangle',child:Text('Rectangle'))],onChanged:(v)=>setD(()=>shape=v??'round')),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()async{final cap=int.tryParse(pax.text);final width=double.tryParse(w.text);final height=double.tryParse(h.text);if(name.text.trim().isNotEmpty&&cap!=null&&cap>0&&width!=null&&height!=null&&width>=44&&height>=44){await AppDb.instance.updateTable(id,name:name.text.trim(),capacity:cap,shape:shape,kind:kind,width:width,height:height);if(mounted){Navigator.pop(c);await refresh();}}},child:const Text('Save changes'))])));
  }
  double _tableWidth(Map<String,Object?> t)=>(t['width'] as num?)?.toDouble()??((t['capacity'] as int)<=4?66.0:(t['capacity'] as int)<=6?78.0:(t['capacity'] as int)<=8?94.0:108.0);
  double _tableHeight(Map<String,Object?> t)=>(t['height'] as num?)?.toDouble()??((t['shape']=='round'||t['shape']=='square')?_tableWidth(t):68.0+((t['capacity'] as int)>8?8:0));

  Widget _tableDraggable(Map<String,Object?> t) {
    final id = t['id'] as int;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) => tableActions(t, details.globalPosition),
      onPanStart: (details) {
        final render = _floorCanvasKey.currentContext?.findRenderObject() as RenderBox?;
        if (render == null) return;
        // Keep the exact point grabbed, so the table stays under the finger.
        _dragGrabOffsets[id] = details.localPosition;
        setState(() => _dragPositions[id] = Offset(
          (t['x'] as num).toDouble(),
          (t['y'] as num).toDouble(),
        ));
      },
      onPanUpdate: (details) {
        final render = _floorCanvasKey.currentContext?.findRenderObject() as RenderBox?;
        final grab = _dragGrabOffsets[id];
        if (render == null || grab == null) return;
        // globalToLocal accounts for the InteractiveViewer zoom transform.
        final pointer = render.globalToLocal(details.globalPosition);
        final next = Offset(
          (pointer.dx - grab.dx).clamp(0.0, 1400.0 - _tableWidth(t)),
          (pointer.dy - grab.dy).clamp(0.0, 1000.0 - _tableHeight(t)),
        );
        setState(() => _dragPositions[id] = next);
      },
      onPanEnd: (_) async {
        final position = _dragPositions[id];
        _dragGrabOffsets.remove(id);
        if (position == null) return;

        // Snap the dropped item to the nearest horizontal row by aligning
        // its vertical centre with another table/cabin's vertical centre.
        const snapDistance = 24.0;
        final itemHeight = _tableHeight(t);
        var finalY = position.dy;
        var nearestDistance = snapDistance;
        for (final other in tables) {
          final otherId = other['id'] as int;
          if (otherId == id) continue;
          final otherTop = _dragPositions[otherId]?.dy ??
              (other['y'] as num).toDouble();
          final otherCenter = otherTop + _tableHeight(other) / 2;
          final thisCenter = position.dy + itemHeight / 2;
          final distance = (thisCenter - otherCenter).abs();
          if (distance < nearestDistance) {
            nearestDistance = distance;
            finalY = (otherCenter - itemHeight / 2)
                .clamp(0.0, 1000.0 - itemHeight)
                .toDouble();
          }
        }

        final snapped = Offset(position.dx, finalY);
        if (mounted) {
          setState(() => _dragPositions[id] = snapped);
        }
        await AppDb.instance.moveTable(id, snapped.dx, snapped.dy);
        t['x'] = snapped.dx;
        t['y'] = snapped.dy;
      },
      onPanCancel: () {
        _dragGrabOffsets.remove(id);
        setState(() => _dragPositions.remove(id));
      },
      child: _floorItem(t),
    );
  }

  Future<void> dropCatalogItem(Map<String, Object?> item, Offset globalOffset) async {
    final render = _floorCanvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (render == null || hallId == null) return;
    final local = render.globalToLocal(globalOffset);
    final capacity = item['capacity'] as int;
    final kind = item['kind'] as String;
    final shape = item['shape'] as String;
    final name = '${kind == 'Cabin' ? 'Cabin' : 'T'}${tables.length + 1}';
    await AppDb.instance.addTable(
      hallId: hallId!, name: name, capacity: capacity, shape: shape, kind: kind,
      x: (local.dx - 40).clamp(0, 1320).toDouble(),
      y: (local.dy - 40).clamp(0, 920).toDouble(),
    );
    await refresh();
  }

  Future<void> tableActions(Map<String,Object?> t, Offset globalPosition) async {
    final id=t['id'] as int;
    final selected=await showMenu<String>(
      context:context,
      position:RelativeRect.fromLTRB(globalPosition.dx,globalPosition.dy,globalPosition.dx,globalPosition.dy),
      items:[
        PopupMenuItem(value:'Available',child:Row(children:[Icon(Icons.check_circle,color:Colors.green),SizedBox(width:10),Text('Free / Available')])),
        PopupMenuItem(value:'Occupied',child:Row(children:[Icon(Icons.people,color:Colors.red),SizedBox(width:10),Text('Occupied')])),
        PopupMenuItem(value:'Cleaning',child:Row(children:[Icon(Icons.cleaning_services,color:Colors.orange),SizedBox(width:10),Text('Cleaning')])),
        PopupMenuItem(value:'Reserved',child:Row(children:[Icon(Icons.event_available,color:Colors.blue),SizedBox(width:10),Text('Reserved')])),
        PopupMenuItem(value:'Out of Service',child:Row(children:[Icon(Icons.block,color:Colors.grey),SizedBox(width:10),Text('Out of service')])),
        const PopupMenuDivider(),
        const PopupMenuItem(value:'select',child:Row(children:[Icon(Icons.open_with),SizedBox(width:10),Text('Select for precise movement')])),
        const PopupMenuItem(value:'copy',child:Row(children:[Icon(Icons.copy_outlined),SizedBox(width:10),Text('Copy table / cabin')])),
        const PopupMenuItem(value:'edit',child:Row(children:[Icon(Icons.edit_outlined),SizedBox(width:10),Text('Edit table')])),
        const PopupMenuItem(value:'delete',child:Row(children:[Icon(Icons.delete_outline,color:Colors.red),SizedBox(width:10),Text('Delete table')])),
      ],
    );
    if(selected==null||!mounted)return;
    if(selected=='select'){
      setState(() => _selectedTableId = id);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${t['name']} selected — use arrow controls to move it.')));
      return;
    }
    if(selected=='copy'){
      final kind=(t['kind'] as String?)??'Table';
      final width=_tableWidth(t);
      final height=_tableHeight(t);
      final sourceX=(t['x'] as num).toDouble();
      final sourceY=(t['y'] as num).toDouble();
      final copyX=sourceX;
      final copyY=sourceY;
      final prefix=kind=='Cabin'?'C':'T';
      final copyName='$prefix${tables.length+1}';
      await AppDb.instance.addTable(
        hallId:hallId!,
        name:copyName,
        capacity:(t['capacity'] as num).toInt(),
        shape:t['shape'] as String,
        kind:kind,
        width:width,
        height:height,
        x:copyX,
        y:copyY,
      );
      await refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('${kind=='Cabin'?'Cabin':'Table'} copied at the same position as $copyName. Select it to move.')),
      );
      return;
    }
    if(selected=='edit'){await editTableDialog(t);return;}
    if(selected=='delete'){
      final ok=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('Delete table?'),content:Text('Delete ${t['name']} permanently?'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('Delete'))]));
      if(ok==true){await AppDb.instance.deleteTable(id);await refresh();}
      return;
    }
    if(selected=='Occupied' && t['status']!='Occupied'){
      final guests=TextEditingController(text:'${t['capacity']}');
      final seated=await showDialog<int>(context:context,builder:(c)=>AlertDialog(
        title:Text('Seat guests at ${t['name']}'),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Enter the actual number of guests seated. Waiting list will reduce automatically.'),
          const SizedBox(height:12),
          TextField(controller:guests,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Guests seated',border:OutlineInputBorder())),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),
          FilledButton(onPressed:(){final n=int.tryParse(guests.text);if(n!=null&&n>0)Navigator.pop(c,n);},child:const Text('Confirm seating')),
        ],
      ));
      if(seated==null||!mounted)return;
      final consumed=await AppDb.instance.seatGuestsFromWaitlist(seated);
      await AppDb.instance.setStatus(id,'Occupied');
      await refresh();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${seated} guests seated • ${consumed} removed from waiting list')));
      return;
    }
    if(selected=='Occupied' && t['status']=='Occupied'){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('This table is already occupied; waiting list was not changed again.')));
      return;
    }
    await AppDb.instance.setStatus(id,selected);
    await refresh();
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
    return Scaffold(appBar:AppBar(title:const Text('DOGAR FLOOR MANAGER',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:19,fontWeight:FontWeight.w800,letterSpacing:.5)),centerTitle:false,actions:[PopupMenuButton<String>(initialValue:role,onSelected:(v)=>setState(()=>role=v),itemBuilder:(c)=>['Owner','Manager','GRO'].map((v)=>PopupMenuItem(value:v,child:Text(v))).toList(),icon:const Icon(Icons.badge_outlined))]),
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
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:stats.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,childAspectRatio:1.28,crossAxisSpacing:12,mainAxisSpacing:12),itemBuilder:(c,i){final s=stats[i];return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[Icon(Icons.circle,color:s.$3,size:20),const SizedBox(height:8),Text('${s.$2}',style:const TextStyle(fontSize:26,height:1,fontWeight:FontWeight.w800)),const SizedBox(height:5),Text(s.$1,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13,height:1.1))])));}),
      const SizedBox(height:16),Text('Hall: ${halls.firstWhere((h)=>h['id']==hallId)['floor_name']}',style:Theme.of(context).textTheme.titleMedium),
    ]));
  }

  Widget floorPlan() => Column(children:[
    Padding(padding:const EdgeInsets.fromLTRB(12,10,12,8),child:Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,spacing:8,runSpacing:8,children:[
      Text('FLOOR PLAN  •  Touch and drag to move',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)),
      OutlinedButton.icon(onPressed:showDropTables,icon:const Icon(Icons.dashboard_customize_outlined),label:const Text('Drop Tables')),
      FilledButton.icon(onPressed:addTableDialog,icon:const Icon(Icons.add),label:const Text('Add Table')),
    ])),
    Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),child:Wrap(spacing:10,runSpacing:6,children:['Available','Reserved','Occupied','Cleaning','Out of Service'].map((s)=>Row(mainAxisSize:MainAxisSize.min,children:[CircleAvatar(radius:5,backgroundColor:statusColor(s)),const SizedBox(width:4),Text(s,style:const TextStyle(fontSize:11))])).toList())),
    if (_selectedTableId != null && tables.any((t) => t['id'] == _selectedTableId))
      Card(margin:const EdgeInsets.fromLTRB(12,4,12,8),child:Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),child:Row(children:[
        Expanded(child:Text('Move: ${tables.firstWhere((t)=>t['id']==_selectedTableId)['name']}',style:const TextStyle(fontWeight:FontWeight.bold))),
        const Text('Step'),
        SizedBox(width:58,child:TextField(controller:_moveStepController,keyboardType:TextInputType.number,textAlign:TextAlign.center,decoration:const InputDecoration(isDense:true,contentPadding:EdgeInsets.symmetric(vertical:7,horizontal:5),border:OutlineInputBorder()))),
        const SizedBox(width:6),
        IconButton(tooltip:'Move left',visualDensity:VisualDensity.compact,onPressed:()=>_moveSelectedBy(-1,0),icon:const Icon(Icons.arrow_left)),
        Column(mainAxisSize:MainAxisSize.min,children:[
          IconButton(tooltip:'Move up',visualDensity:VisualDensity.compact,onPressed:()=>_moveSelectedBy(0,-1),icon:const Icon(Icons.arrow_drop_up)),
          IconButton(tooltip:'Move down',visualDensity:VisualDensity.compact,onPressed:()=>_moveSelectedBy(0,1),icon:const Icon(Icons.arrow_drop_down)),
        ]),
        IconButton(tooltip:'Move right',visualDensity:VisualDensity.compact,onPressed:()=>_moveSelectedBy(1,0),icon:const Icon(Icons.arrow_right)),
        IconButton(tooltip:'Deselect',visualDensity:VisualDensity.compact,onPressed:()=>setState(()=>_selectedTableId=null),icon:const Icon(Icons.close)),
      ]))),
    Expanded(child:InteractiveViewer(transformationController:_floorTransform,panEnabled:false,scaleEnabled:true,constrained:false,minScale:.45,maxScale:2.5,boundaryMargin:const EdgeInsets.all(220),child:Container(key:_floorCanvasKey,width:1400,height:1000,color:Theme.of(context).colorScheme.surface,child:Stack(children:[
      for(final t in tables) Positioned(left:_dragPositions[t['id'] as int]?.dx ?? (t['x'] as num).toDouble(),top:_dragPositions[t['id'] as int]?.dy ?? (t['y'] as num).toDouble(),child:_tableDraggable(t)),
      if(tables.isEmpty) const Center(child:Text('No tables yet. Tap Add Table or Drop Tables.',textAlign:TextAlign.center)),
    ])))),
  ]);

  Future<void> showDropTables() async {
    final presets=<Map<String,Object?>>[
      {'label':'2 Person','kind':'Table','capacity':2,'shape':'round'},{'label':'4 Person','kind':'Table','capacity':4,'shape':'round'},{'label':'6 Person','kind':'Table','capacity':6,'shape':'square'},{'label':'8 Person','kind':'Table','capacity':8,'shape':'rectangle'},{'label':'10 Person','kind':'Table','capacity':10,'shape':'rectangle'},{'label':'12 Person','kind':'Table','capacity':12,'shape':'rectangle'},{'label':'2 Person Cabin','kind':'Cabin','capacity':2,'shape':'square'},{'label':'4 Person Cabin','kind':'Cabin','capacity':4,'shape':'rectangle'},{'label':'6 Person Cabin','kind':'Cabin','capacity':6,'shape':'rectangle'},
    ];
    await showModalBottomSheet(context:context,isScrollControlled:true,showDragHandle:true,builder:(c)=>SafeArea(child:Padding(padding:const EdgeInsets.fromLTRB(16,8,16,20),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Drop tables & cabins',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),
      const SizedBox(height:6),const Text('Choose a preset to add it to the floor. Move it wherever you want.'),
      const SizedBox(height:14),
      GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:presets.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:3,childAspectRatio:1.12,crossAxisSpacing:10,mainAxisSpacing:10),itemBuilder:(ctx,i){final p=presets[i];return InkWell(borderRadius:BorderRadius.circular(14),onTap:()async{final kind=p['kind'] as String;final cap=p['capacity'] as int;final shape=p['shape'] as String;await AppDb.instance.addTable(hallId:hallId!,name:'${kind=='Cabin'?'C':'T'}${tables.length+1}',capacity:cap,shape:shape,kind:kind,x:30+(tables.length%5)*150,y:30+(tables.length~/5)*150);if(mounted){Navigator.pop(c);await refresh();}},child:Container(decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(14),border:Border.all(color:Theme.of(context).colorScheme.outlineVariant)),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Icon(p['kind']=='Cabin'?Icons.meeting_room_outlined:Icons.table_restaurant_outlined,size:27,color:Theme.of(context).colorScheme.primary),const SizedBox(height:7),Text(p['label'] as String,textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.w700,fontSize:11))])));}),
      const SizedBox(height:10),SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:(){Navigator.pop(c);addTableDialog();},icon:const Icon(Icons.tune),label:const Text('Custom table / cabin'))),
    ]))));
  }

  Widget _catalogTile(String title, String subtitle, int capacity, String kind, String shape, double width, double height) {
    final data = <String, Object?>{'capacity': capacity, 'kind': kind, 'shape': shape};
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Draggable<Map<String, Object?>>(
        data: data,
        feedback: Material(
          color: Colors.transparent,
          child: _shapePreview(width, height, shape, capacity, kind),
        ),
        childWhenDragging: Opacity(opacity: .35, child: _shapePreview(width, height, shape, capacity, kind)),
        child: SizedBox(width: 112, child: Column(children: [
          _shapePreview(width * .72, height * .72, shape, capacity, kind),
          const SizedBox(height: 4),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          Text(subtitle, style: const TextStyle(fontSize: 10), textAlign: TextAlign.center),
        ])),
      ),
    );
  }

  Widget _shapePreview(double width, double height, String shape, int capacity, String kind) => Container(
    width: width, height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.5),
      borderRadius: BorderRadius.circular(shape == 'round' ? 100 : shape == 'square' ? 10 : 8),
    ),
    child: Center(child: Text(kind == 'Cabin' ? 'C\n$capacity' : '$capacity', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
  );

  Widget _floorItem(Map<String, Object?> t) {
    final capacity = t['capacity'] as int;
    final kind = (t['kind'] as String?) ?? 'Table';
    final shape = t['shape'] as String;
    final width = _tableWidth(t);
    final height = _tableHeight(t);
    return Container(
      width: width, height: height,
      decoration: BoxDecoration(
        color: statusColor(t['status'] as String).withOpacity(.16),
        border: Border.all(color: statusColor(t['status'] as String), width: 2),
        borderRadius: BorderRadius.circular(shape == 'round' ? 100 : shape == 'square' ? 10 : 8),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(t['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('$capacity seats', style: const TextStyle(fontSize: 10)),
        if (kind == 'Cabin') const Text('PRIVATE', style: TextStyle(fontSize: 8, letterSpacing: 1)),
        if (t['status'] == 'Occupied' && t['started_at'] != null) OccupancyClock(startedAt: t['started_at'] as String),
      ]),
    );
  }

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
            final totalWaiting = rows.fold<int>(0, (sum, w) => sum + ((w['pax'] as num?)?.toInt() ?? 0));
            if (rows.isEmpty) {
              return const Center(child: Text('No guests waiting'));
            }
            return ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups, size: 30),
                    title: const Text('People waiting'),
                    trailing: Text('$totalWaiting', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                    subtitle: Text('${rows.length} waiting parties • updates automatically when guests are seated'),
                  ),
                ),
                ...rows.map((w) => Card(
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
                )),
              ],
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
