import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDb {
  AppDb._();
  static final AppDb instance=AppDb._();
  Database? _db;
  Future<void> init() async {
    final dir=await getDatabasesPath();
    _db=await openDatabase(p.join(dir,'dogar_floor_manager.db'),version:3,onUpgrade:(db,oldVersion,newVersion)async{if(oldVersion<2){await db.execute("ALTER TABLE tables ADD COLUMN kind TEXT NOT NULL DEFAULT 'Table'");}if(oldVersion<3){await db.execute('ALTER TABLE tables ADD COLUMN width REAL');await db.execute('ALTER TABLE tables ADD COLUMN height REAL');}},onCreate:(db,v)async{
      await db.execute('CREATE TABLE halls(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT NOT NULL,floor_name TEXT NOT NULL,created_at TEXT NOT NULL)');
      await db.execute("""CREATE TABLE tables(id INTEGER PRIMARY KEY AUTOINCREMENT,hall_id INTEGER NOT NULL,name TEXT NOT NULL,capacity INTEGER NOT NULL,shape TEXT NOT NULL,kind TEXT NOT NULL DEFAULT 'Table',width REAL,height REAL,x REAL NOT NULL,y REAL NOT NULL,status TEXT NOT NULL DEFAULT 'Available',started_at TEXT,created_at TEXT NOT NULL,FOREIGN KEY(hall_id) REFERENCES halls(id))""");
      await db.execute('CREATE TABLE occupancy_history(id INTEGER PRIMARY KEY AUTOINCREMENT,table_id INTEGER NOT NULL,started_at TEXT NOT NULL,ended_at TEXT NOT NULL,duration_seconds INTEGER NOT NULL)');
      await db.execute('CREATE TABLE reservations(id INTEGER PRIMARY KEY AUTOINCREMENT,table_id INTEGER,guest TEXT NOT NULL,phone TEXT,pax INTEGER NOT NULL,reserved_at TEXT NOT NULL,note TEXT,status TEXT NOT NULL DEFAULT "Booked")');
      await db.execute('CREATE TABLE waitlist(id INTEGER PRIMARY KEY AUTOINCREMENT,guest TEXT NOT NULL,phone TEXT,pax INTEGER NOT NULL,created_at TEXT NOT NULL,status TEXT NOT NULL DEFAULT "Waiting")');
    });
    await _db!.execute('PRAGMA foreign_keys = ON');
  }
  Database get db=>_db!;
  Future<int> addHall(String name,String floor)=>db.insert('halls',{'name':name,'floor_name':floor,'created_at':DateTime.now().toUtc().toIso8601String()});
  Future<List<Map<String,Object?>>> halls()=>db.query('halls',orderBy:'id');
  Future<int> addTable({required int hallId,required String name,required int capacity,required String shape,String kind='Table',double? width,double? height,required double x,required double y})=>db.insert('tables',{'hall_id':hallId,'name':name,'capacity':capacity,'shape':shape,'kind':kind,'width':width,'height':height,'x':x,'y':y,'status':'Available','created_at':DateTime.now().toUtc().toIso8601String()});
  Future<List<Map<String,Object?>>> tables(int hall)=>db.query('tables',where:'hall_id=?',whereArgs:[hall],orderBy:'id');
  Future<void> moveTable(int id,double x,double y)=>db.update('tables',{'x':x,'y':y},where:'id=?',whereArgs:[id]);
  Future<void> updateTable(int id,{required String name,required int capacity,required String shape,required String kind,required double width,required double height})=>db.update('tables',{'name':name,'capacity':capacity,'shape':shape,'kind':kind,'width':width,'height':height},where:'id=?',whereArgs:[id]);
  Future<void> deleteTable(int id)=>db.delete('tables',where:'id=?',whereArgs:[id]);
  Future<void> setStatus(int id,String status)=>db.update('tables',{'status':status,'started_at':status=='Occupied'?DateTime.now().toUtc().toIso8601String():null},where:'id=?',whereArgs:[id]);
  Future<void> seat(int id)=>db.update('tables',{'status':'Occupied','started_at':DateTime.now().toUtc().toIso8601String()},where:'id=?',whereArgs:[id]);
  Future<void> finish(int id)async{
    final rows=await db.query('tables',where:'id=?',whereArgs:[id],limit:1);
    if(rows.isNotEmpty&&rows.first['started_at']!=null){
      final start=DateTime.parse(rows.first['started_at'] as String);final end=DateTime.now().toUtc();
      await db.insert('occupancy_history',{'table_id':id,'started_at':start.toIso8601String(),'ended_at':end.toIso8601String(),'duration_seconds':end.difference(start).inSeconds});
    }
    await db.update('tables',{'status':'Cleaning','started_at':null},where:'id=?',whereArgs:[id]);
  }
  Future<int> addReservation({int? tableId,required String guest,required String phone,required int pax,required DateTime at,required String note})=>db.insert('reservations',{'table_id':tableId,'guest':guest,'phone':phone,'pax':pax,'reserved_at':at.toUtc().toIso8601String(),'note':note,'status':'Booked'});
  Future<List<Map<String,Object?>>> reservations()=>db.query('reservations',where:'status=?',whereArgs:['Booked'],orderBy:'reserved_at');
  Future<int> addWait(String guest,String phone,int pax)=>db.insert('waitlist',{'guest':guest,'phone':phone,'pax':pax,'created_at':DateTime.now().toUtc().toIso8601String(),'status':'Waiting'});
  Future<List<Map<String,Object?>>> waitlist()=>db.query('waitlist',where:'status=?',whereArgs:['Waiting'],orderBy:'created_at');
  Future<int> seatGuestsFromWaitlist(int guestCount) async {
    if (guestCount <= 0) return 0;
    return db.transaction<int>((txn) async {
      var remaining = guestCount;
      var consumed = 0;
      final waiting = await txn.query(
        'waitlist',
        columns: ['id', 'pax'],
        where: 'status=?',
        whereArgs: ['Waiting'],
        orderBy: 'created_at ASC, id ASC',
      );
      for (final row in waiting) {
        if (remaining <= 0) break;
        final id = row['id'] as int;
        final pax = (row['pax'] as num).toInt();
        final take = pax < remaining ? pax : remaining;
        final left = pax - take;
        if (left == 0) {
          await txn.update('waitlist', {'status': 'Seated', 'pax': 0}, where: 'id=?', whereArgs: [id]);
        } else {
          await txn.update('waitlist', {'pax': left}, where: 'id=?', whereArgs: [id]);
        }
        remaining -= take;
        consumed += take;
      }
      return consumed;
    });
  }
  Future<void> removeWait(int id)=>db.update('waitlist',{'status':'Seated'},where:'id=?',whereArgs:[id]);
}
