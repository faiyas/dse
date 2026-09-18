import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart';
import 'dart:io';

void main() async {
  sqfliteFfiInit();
  var databaseFactory = databaseFactoryFfi;
  final dbPath = await databaseFactory.getDatabasesPath();
  final path = join(dbPath, 'dse_windows.db');

  Database db = await databaseFactory.openDatabase(path);

  print('Applying DB patches...');
  await db.execute('CREATE TABLE IF NOT EXISTS UniformConfiguration (id INTEGER PRIMARY KEY AUTOINCREMENT, class_level_id INTEGER, gender_id INTEGER, item_id INTEGER, meter REAL)');
  await db.execute('CREATE TABLE IF NOT EXISTS NotebookConfiguration (id INTEGER PRIMARY KEY AUTOINCREMENT, class_level_id INTEGER, notebook_item_id INTEGER, curriculum TEXT, quantity INTEGER)');
  
  print('Done patching DB!');
  await db.close();
  exit(0);
}
