import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;

    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    _database = await _initDB('dse_local.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: (db, oldVersion, newVersion) async {
        // Drop and recreate during development
        final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
        for (var table in tables) {
          if (table['name'] != 'sqlite_sequence') {
            await db.execute("DROP TABLE IF EXISTS \${table['name']}");
          }
        }
        await _createDB(db, newVersion);
      },
    );
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullType = 'TEXT';
    const boolType = 'BOOLEAN NOT NULL DEFAULT 0';
    const intType = 'INTEGER NOT NULL';
    const intNullType = 'INTEGER';
    const realType = 'REAL NOT NULL';

    await db.execute('CREATE TABLE AcademicYear (id $idType, name $textType, start_date $textType, end_date $textType, is_active $boolType)');
    await db.execute('CREATE TABLE ClassLevel (id $idType, name $textType, code $textType, order_idx $intType)');
    await db.execute('CREATE TABLE Region (id $idType, name $textType, code $textType, description $textNullType)');
    await db.execute('CREATE TABLE Zone (id $idType, name $textType, code $textType, region_id $intType, head_name $textNullType, mobile_number $textNullType, FOREIGN KEY (region_id) REFERENCES Region (id))');
    await db.execute('CREATE TABLE School (id $idType, name $textType, udise_code $textType, zone_id $intType, school_type $textType, village $textNullType, address $textNullType, FOREIGN KEY (zone_id) REFERENCES Zone (id))');
    
    await db.execute('CREATE TABLE Status (id $idType, name $textType)');
    await db.execute('CREATE TABLE Gender (id $idType, name $textType)');
    await db.execute('CREATE TABLE CasteCategory (id $idType, name $textType)');
    
    await db.execute('CREATE TABLE UniformItem (id $idType, name $textType, gender_type_id $intType, status_id $intType, FOREIGN KEY (gender_type_id) REFERENCES Gender(id))');
    await db.execute('CREATE TABLE Textbook (id $idType, name $textType, code $textType, subject $textType, class_level_id $intType, curriculum $textType, rate $realType, old_stock $intType, FOREIGN KEY (class_level_id) REFERENCES ClassLevel(id))');
    await db.execute('CREATE TABLE NotebookItem (id $idType, name $textType, pages $intType, notebook_type $textType, cost $realType, old_stock $intType)');
    
    await db.execute('CREATE TABLE UniformConfiguration (id $idType, class_level_id $intType, gender_id $intType, item_id $intType, meter $realType)');
    await db.execute('CREATE TABLE NotebookConfiguration (id $idType, class_level_id $intType, notebook_item_id $intType, curriculum $textType, quantity $intType)');
    
    await db.execute('CREATE TABLE StudentCount (id $idType, school_id $intType, class_level_id $intType, academic_year_id $intType, boys_count $intType, girls_count $intType)');
    await db.execute('CREATE TABLE CasteStudentCount (id $idType, student_count_id $intType, caste_category_id $intType, boys_count $intType, girls_count $intType)');
    
    await db.execute('CREATE TABLE UniformDistribution (id $idType, school_id $intType, class_level_id $intType, item_id $intType, academic_year_id $intType, boys_count $intType, girls_count $intType, distributed_quantity $intType, distribution_date $textType)');
    await db.execute('CREATE TABLE TextbookDistribution (id $idType, school_id $intType, class_level_id $intType, textbook_id $intType, academic_year_id $intType, boys_count $intType, girls_count $intType, old_stock $intType)');
    await db.execute('CREATE TABLE NotebookDistribution (id $idType, school_id $intType, class_level_id $intType, notebook_item_id $intType, academic_year_id $intType, boys_count $intType, girls_count $intType, old_stock $intType)');
    
    await db.execute('CREATE TABLE TailoringCost (id $idType, class_level_id $intType, gender_id $intType, item_id $intType, academic_year_id $intType, cost $realType)');
    await db.execute('CREATE TABLE GlobalBudget (id $idType, academic_year_id $intType, uniform_budget $realType, ncert_books_budget $realType, samacheer_books_budget $realType, ncert_notes_budget $realType, samacheer_notes_budget $realType)');
    
    // Add default values for statuses and gender to make UI testing easier
    await db.execute("INSERT INTO Status (name) VALUES ('Active'), ('Inactive')");
    await db.execute("INSERT INTO Gender (name) VALUES ('Boys'), ('Girls'), ('Both')");
    await db.execute("INSERT INTO ClassLevel (name, code, order_idx) VALUES ('LKG', 'LKG', 1), ('UKG', 'UKG', 2), ('Class 1', 'CLASS-1', 3), ('Class 2', 'CLASS-2', 4)");
    await db.execute("INSERT INTO CasteCategory (name) VALUES ('SC'), ('ST'), ('OBC'), ('General')");
  }

  Future close() async {
    final db = await instance.database;
    db.close();
  }
}
