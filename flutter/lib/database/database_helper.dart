import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('dse_procurement.sqlite');
    return _database!;
  }

  Future<String> getDatabasePath() async {
    final docsDir = await getApplicationSupportDirectory();
    final dbFolder = Directory(p.join(docsDir.path, 'DSEProcurement'));
    return p.join(dbFolder.path, 'dse_procurement.sqlite');
  }

  Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  Future<Database> _initDB(String filePath) async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasePath();
    final dbFolder = Directory(p.dirname(dbPath));
    if (!await dbFolder.exists()) {
      await dbFolder.create(recursive: true);
    }
    debugPrint('Database Path: $dbPath');

    return await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: _createDB,
        onUpgrade: _onUpgradeDB,
        onOpen: _onOpenDB,
      ),
    );
  }

  Future<void> _onOpenDB(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
    await _ensureNotebookSchema(db);
    await _ensureNotebookElectiveSchema(db);
    await _ensureZoneSchema(db);
    await _ensureSchoolBenefitSchema(db);
    await _ensureTextbookCrossSyllabusSchema(db);
    await _ensureUniformSchema(db);
    await _ensureBudgetSchema(db);
    await _ensureActualSchema(db);
    await _ensureWarehouseStockSchema(db);
    await _ensureZoneHeadStockSchema(db);
    await _ensureDirectorateGodownSchema(db);
  }

  Future<void> ensureBudgetSchemaPublic() async {
    final db = await database;
    await _ensureBudgetSchema(db);
  }

  Future<void> _ensureBudgetSchema(Database db) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info(global_budgets)');
      final cols = info.map((c) => c['name'] as String).toSet();
      if (!cols.contains('shoe_budget')) {
        await db.execute(
          'ALTER TABLE global_budgets ADD COLUMN shoe_budget REAL NOT NULL DEFAULT 0.0;',
        );
      }
      if (!cols.contains('bag_budget')) {
        await db.execute(
          'ALTER TABLE global_budgets ADD COLUMN bag_budget REAL NOT NULL DEFAULT 0.0;',
        );
      }

      await db.execute('''
        CREATE TABLE IF NOT EXISTS procurement_budget_allocations (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          community TEXT NOT NULL,
          region TEXT NOT NULL,
          fund_provided REAL NOT NULL DEFAULT 0.0,
          samacheer_expost_facto REAL NOT NULL DEFAULT 0.0,
          ncert_books_override REAL,
          samacheer_books_override REAL,
          shoe_override REAL,
          bag_override REAL,
          uniform_cloth_override REAL,
          stitching_override REAL,
          notebook_override REAL,
          notes TEXT,
          updated_at TEXT NOT NULL,
          UNIQUE(academic_year_id, community, region),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      final pInfo = await db.rawQuery(
        'PRAGMA table_info(procurement_budget_allocations)',
      );
      final pCols = pInfo.map((c) => c['name'] as String).toSet();
      if (!pCols.contains('bag_override')) {
        await db.execute(
          'ALTER TABLE procurement_budget_allocations ADD COLUMN bag_override REAL;',
        );
      }
    } catch (_) {}
  }

  Future<void> ensureWarehouseStockSchemaPublic() async {
    final db = await database;
    await _ensureWarehouseStockSchema(db);
  }

  Future<void> _ensureWarehouseStockSchema(Database db) async {
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS warehouse_stock_entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          scheme_type TEXT NOT NULL,
          item_id INTEGER NOT NULL,
          opening_stock REAL NOT NULL DEFAULT 0,
          received_stock REAL NOT NULL DEFAULT 0,
          stock_unit TEXT NOT NULL DEFAULT 'Meters',
          region_id INTEGER DEFAULT 1,
          region_name TEXT DEFAULT 'Puducherry',
          source_academic_year_id INTEGER,
          remarks TEXT,
          updated_at TEXT NOT NULL,
          UNIQUE(academic_year_id, scheme_type, item_id, region_name),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      final tableInfo = await db.rawQuery(
        'PRAGMA table_info(warehouse_stock_entries)',
      );
      final colNames = tableInfo.map((c) => c['name'] as String).toSet();
      if (!colNames.contains('stock_unit')) {
        await db.execute(
          "ALTER TABLE warehouse_stock_entries ADD COLUMN stock_unit TEXT NOT NULL DEFAULT 'Meters';",
        );
      }
      if (!colNames.contains('region_id')) {
        await db.execute(
          "ALTER TABLE warehouse_stock_entries ADD COLUMN region_id INTEGER DEFAULT 1;",
        );
      }
      if (!colNames.contains('region_name')) {
        await db.execute(
          "ALTER TABLE warehouse_stock_entries ADD COLUMN region_name TEXT DEFAULT 'Puducherry';",
        );
      }

      // Check if table has UNIQUE constraint containing region_name
      final masterRes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type='table' AND name='warehouse_stock_entries'",
      );
      if (masterRes.isNotEmpty) {
        final sql = masterRes.first['sql'] as String? ?? '';
        final cleanSql = sql.replaceAll(' ', '').replaceAll('\n', '').replaceAll('\r', '');
        final hasRegionInUnique = cleanSql.contains('UNIQUE(academic_year_id,scheme_type,item_id,region_name)') ||
            cleanSql.contains('UNIQUE(academic_year_id,scheme_type,region_name,item_id)');
        if (!hasRegionInUnique) {
          await db.execute('PRAGMA foreign_keys = OFF;');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS warehouse_stock_entries_migration (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              academic_year_id INTEGER NOT NULL,
              scheme_type TEXT NOT NULL,
              item_id INTEGER NOT NULL,
              opening_stock REAL NOT NULL DEFAULT 0,
              received_stock REAL NOT NULL DEFAULT 0,
              stock_unit TEXT NOT NULL DEFAULT 'Meters',
              region_id INTEGER DEFAULT 1,
              region_name TEXT DEFAULT 'Puducherry',
              source_academic_year_id INTEGER,
              remarks TEXT,
              updated_at TEXT NOT NULL,
              UNIQUE(academic_year_id, scheme_type, item_id, region_name),
              FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
            );
          ''');
          await db.execute('''
            INSERT OR IGNORE INTO warehouse_stock_entries_migration (id, academic_year_id, scheme_type, item_id, opening_stock, received_stock, stock_unit, region_id, region_name, source_academic_year_id, remarks, updated_at)
            SELECT id, academic_year_id, scheme_type, item_id, opening_stock, received_stock, 
                   COALESCE(stock_unit, 'Meters'), 
                   COALESCE(region_id, 1), 
                   COALESCE(region_name, 'Puducherry'), 
                   source_academic_year_id, remarks, updated_at
            FROM warehouse_stock_entries;
          ''');
          await db.execute('DROP TABLE warehouse_stock_entries;');
          await db.execute(
            'ALTER TABLE warehouse_stock_entries_migration RENAME TO warehouse_stock_entries;',
          );
          await db.execute('PRAGMA foreign_keys = ON;');
        }
      }
    } catch (_) {}
  }

  Future<void> ensureZoneHeadStockSchemaPublic() async {
    final db = await database;
    await _ensureZoneHeadStockSchema(db);
  }

  Future<void> _ensureZoneHeadStockSchema(Database db) async {
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS zone_head_stock_entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          scheme_type TEXT NOT NULL,
          zone_id INTEGER NOT NULL,
          item_id INTEGER NOT NULL,
          opening_stock REAL NOT NULL DEFAULT 0,
          allocated_stock REAL NOT NULL DEFAULT 0,
          stock_unit TEXT NOT NULL DEFAULT 'Units',
          source_academic_year_id INTEGER,
          remarks TEXT,
          updated_at TEXT NOT NULL,
          UNIQUE(academic_year_id, scheme_type, zone_id, item_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (zone_id) REFERENCES zones (id) ON DELETE CASCADE
        );
      ''');
    } catch (_) {}
  }

  Future<void> ensureDirectorateGodownSchemaPublic() async {
    final db = await database;
    await _ensureDirectorateGodownSchema(db);
  }

  Future<void> _ensureDirectorateGodownSchema(Database db) async {
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS directorate_godown_stocks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          scheme_type TEXT NOT NULL,
          item_id INTEGER NOT NULL,
          item_code TEXT NOT NULL,
          item_name TEXT NOT NULL,
          class_name TEXT,
          subject TEXT,
          region_name TEXT NOT NULL DEFAULT 'Puducherry',
          zone_name TEXT,
          previous_godown_stock REAL NOT NULL DEFAULT 0.0,
          report_buffer_qty REAL NOT NULL DEFAULT 0.0,
          manual_addition_qty REAL NOT NULL DEFAULT 0.0,
          sanctioned_buffer_qty REAL NOT NULL DEFAULT 0.0,
          is_buffer_manual_override INTEGER NOT NULL DEFAULT 0,
          total_available_qty REAL NOT NULL DEFAULT 0.0,
          issued_qty REAL NOT NULL DEFAULT 0.0,
          current_balance_qty REAL NOT NULL DEFAULT 0.0,
          notes TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          UNIQUE(academic_year_id, scheme_type, item_id, region_name),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      final info = await db.rawQuery('PRAGMA table_info(directorate_godown_stocks)');
      final cols = info.map((c) => c['name'] as String).toSet();
      if (!cols.contains('class_name')) {
        await db.execute('ALTER TABLE directorate_godown_stocks ADD COLUMN class_name TEXT;');
      }
      if (!cols.contains('subject')) {
        await db.execute('ALTER TABLE directorate_godown_stocks ADD COLUMN subject TEXT;');
      }
      if (!cols.contains('zone_name')) {
        await db.execute('ALTER TABLE directorate_godown_stocks ADD COLUMN zone_name TEXT;');
      }
      if (!cols.contains('report_buffer_qty')) {
        await db.execute('ALTER TABLE directorate_godown_stocks ADD COLUMN report_buffer_qty REAL NOT NULL DEFAULT 0.0;');
      }
      if (!cols.contains('manual_addition_qty')) {
        await db.execute('ALTER TABLE directorate_godown_stocks ADD COLUMN manual_addition_qty REAL NOT NULL DEFAULT 0.0;');
      }

      await db.execute('''
        CREATE TABLE IF NOT EXISTS directorate_godown_transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          godown_stock_id INTEGER NOT NULL,
          academic_year_id INTEGER NOT NULL,
          scheme_type TEXT NOT NULL,
          item_id INTEGER NOT NULL,
          transaction_type TEXT NOT NULL DEFAULT 'ISSUE',
          quantity REAL NOT NULL,
          recipient_type TEXT NOT NULL,
          recipient_name TEXT NOT NULL,
          school_id INTEGER,
          issue_date TEXT NOT NULL,
          notes TEXT,
          created_at TEXT NOT NULL,
          FOREIGN KEY (godown_stock_id) REFERENCES directorate_godown_stocks (id) ON DELETE CASCADE,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');
    } catch (_) {}
  }

  Future<void> ensureSchoolBenefitSchemaPublic() async {
    final db = await database;
    await _ensureSchoolBenefitSchema(db);
  }

  Future<void> _ensureSchoolBenefitSchema(Database db) async {
    try {
      final sInfo = await db.rawQuery('PRAGMA table_info(schools)');
      final sCols = sInfo.map((c) => c['name'] as String).toSet();
      if (!sCols.contains('management_type')) {
        await db.execute(
          "ALTER TABLE schools ADD COLUMN management_type TEXT NOT NULL DEFAULT 'Government';",
        );
      }
    } catch (_) {}

    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS school_benefit_settings (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          school_id INTEGER NOT NULL UNIQUE,
          uniform_enabled INTEGER NOT NULL DEFAULT 1,
          uniform_classes TEXT,
          ncert_enabled INTEGER NOT NULL DEFAULT 1,
          ncert_classes TEXT,
          samacheer_enabled INTEGER NOT NULL DEFAULT 1,
          samacheer_classes TEXT,
          notebook_enabled INTEGER NOT NULL DEFAULT 1,
          cursive_notebook_enabled INTEGER NOT NULL DEFAULT 1,
          cursive_notebook_classes TEXT,
          exercise_notebook_enabled INTEGER NOT NULL DEFAULT 1,
          exercise_notebook_classes TEXT,
          FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE
        );
      ''');
    } catch (_) {}

    try {
      final info = await db.rawQuery(
        'PRAGMA table_info(school_benefit_settings)',
      );
      final columnNames = info.map((c) => c['name'] as String).toSet();

      if (!columnNames.contains('uniform_classes')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN uniform_classes TEXT;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('ncert_classes')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN ncert_classes TEXT;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('samacheer_classes')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN samacheer_classes TEXT;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('cursive_notebook_enabled')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN cursive_notebook_enabled INTEGER NOT NULL DEFAULT 1;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('cursive_notebook_classes')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN cursive_notebook_classes TEXT;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('exercise_notebook_enabled')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN exercise_notebook_enabled INTEGER NOT NULL DEFAULT 1;',
          );
        } catch (_) {}
      }
      if (!columnNames.contains('exercise_notebook_classes')) {
        try {
          await db.execute(
            'ALTER TABLE school_benefit_settings ADD COLUMN exercise_notebook_classes TEXT;',
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _ensureZoneSchema(Database db) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info(zones)');
      final columnNames = info.map((c) => c['name'] as String).toSet();

      if (!columnNames.contains('head_name')) {
        await db.execute('ALTER TABLE zones ADD COLUMN head_name TEXT;');
      }
      if (!columnNames.contains('head_designation')) {
        await db.execute('ALTER TABLE zones ADD COLUMN head_designation TEXT;');
      }
      if (!columnNames.contains('phone')) {
        await db.execute('ALTER TABLE zones ADD COLUMN phone TEXT;');
      }
    } catch (_) {}
  }

  Future<void> _ensureNotebookSchema(Database db) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info(notebook_items)');
      final columnNames = info.map((c) => c['name'] as String).toSet();

      if (!columnNames.contains('type') ||
          !columnNames.contains('class_level_id')) {
        await db.execute('DROP TABLE IF EXISTS notebook_distributions;');
        await db.execute('DROP TABLE IF EXISTS notebook_configurations;');
        await db.execute('DROP TABLE IF EXISTS notebook_items;');

        await db.execute('''
          CREATE TABLE notebook_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            code TEXT NOT NULL UNIQUE,
            type TEXT NOT NULL,
            class_level_id INTEGER NOT NULL DEFAULT 1,
            ruling_type TEXT NOT NULL,
            page_count INTEGER NOT NULL DEFAULT 80,
            rate REAL NOT NULL DEFAULT 0.0,
            total_stock INTEGER NOT NULL DEFAULT 0,
            applicable_classes TEXT,
            is_elective INTEGER NOT NULL DEFAULT 0,
            class_11_count INTEGER NOT NULL DEFAULT 0,
            class_11_acc_count INTEGER NOT NULL DEFAULT 0,
            class_12_count INTEGER NOT NULL DEFAULT 0,
            class_12_acc_count INTEGER NOT NULL DEFAULT 0,
            elective_regions TEXT NOT NULL DEFAULT 'All Regions',
            elective_region_counts TEXT,
            FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE
          );
        ''');

        await db.execute('''
          CREATE TABLE notebook_configurations (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            class_level_id INTEGER NOT NULL,
            notebook_item_id INTEGER NOT NULL,
            quantity_per_student INTEGER NOT NULL DEFAULT 1,
            FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
            FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
          );
        ''');

        await db.execute('''
          CREATE TABLE notebook_distributions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            academic_year_id INTEGER NOT NULL,
            school_id INTEGER NOT NULL,
            notebook_item_id INTEGER NOT NULL,
            sc_beneficiaries INTEGER NOT NULL DEFAULT 0,
            oebc_beneficiaries INTEGER NOT NULL DEFAULT 0,
            old_stock INTEGER NOT NULL DEFAULT 0,
            distributed_quantity INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
            FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
            FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
          );
        ''');
      }
    } catch (_) {}
  }

  Future<void> _onUpgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _ensureNotebookSchema(db);
    }
  }

  Future<void> _createDB(Database db, int version) async {
    // Enable Foreign Keys
    await db.execute('PRAGMA foreign_keys = ON;');

    // 1. Security Settings
    await db.execute('''
      CREATE TABLE security_settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        security_type TEXT NOT NULL, -- 'pin' or 'passcode'
        salt TEXT NOT NULL,
        password_hash TEXT NOT NULL,
        failed_attempts INTEGER NOT NULL DEFAULT 0,
        lock_until TEXT,
        is_configured INTEGER NOT NULL DEFAULT 0
      );
    ''');

    // 2. Academic Years
    await db.execute('''
      CREATE TABLE academic_years (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        start_date TEXT,
        end_date TEXT,
        is_active INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    // 3. Regions
    await db.execute('''
      CREATE TABLE regions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT NOT NULL UNIQUE,
        description TEXT,
        status TEXT NOT NULL DEFAULT 'Active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    // 4. Zones
    await db.execute('''
      CREATE TABLE zones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        region_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        code TEXT NOT NULL UNIQUE,
        head_name TEXT,
        head_designation TEXT,
        phone TEXT,
        status TEXT NOT NULL DEFAULT 'Active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (region_id) REFERENCES regions (id) ON DELETE CASCADE
      );
    ''');

    // 5. Schools
    await db.execute('''
      CREATE TABLE schools (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        zone_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        udise_code TEXT NOT NULL UNIQUE,
        management_type TEXT NOT NULL DEFAULT 'Government',
        address TEXT,
        headmaster_name TEXT,
        phone TEXT,
        status TEXT NOT NULL DEFAULT 'Active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (zone_id) REFERENCES zones (id) ON DELETE CASCADE
      );
    ''');

    // 6. School Benefit Settings
    await db.execute('''
      CREATE TABLE school_benefit_settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        school_id INTEGER NOT NULL UNIQUE,
        uniform_enabled INTEGER NOT NULL DEFAULT 1,
        uniform_classes TEXT,
        ncert_enabled INTEGER NOT NULL DEFAULT 1,
        ncert_classes TEXT,
        samacheer_enabled INTEGER NOT NULL DEFAULT 1,
        samacheer_classes TEXT,
        notebook_enabled INTEGER NOT NULL DEFAULT 1,
        cursive_notebook_enabled INTEGER NOT NULL DEFAULT 1,
        cursive_notebook_classes TEXT,
        exercise_notebook_enabled INTEGER NOT NULL DEFAULT 1,
        exercise_notebook_classes TEXT,
        uniform_start_class TEXT,
        uniform_end_class TEXT,
        ncert_start_class TEXT,
        ncert_end_class TEXT,
        samacheer_start_class TEXT,
        samacheer_end_class TEXT,
        notebook_start_class TEXT,
        notebook_end_class TEXT,
        FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE
      );
    ''');

    // 7. Class Levels
    await db.execute('''
      CREATE TABLE class_levels (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        display_order INTEGER NOT NULL
      );
    ''');

    // 8. Caste Categories
    await db.execute('''
      CREATE TABLE caste_categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        code TEXT NOT NULL UNIQUE
      );
    ''');

    // 9. Student Counts
    await db.execute('''
      CREATE TABLE student_counts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        school_id INTEGER NOT NULL,
        academic_year_id INTEGER NOT NULL,
        class_level_id INTEGER NOT NULL,
        boys_count INTEGER NOT NULL DEFAULT 0,
        girls_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (school_id, academic_year_id, class_level_id),
        FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE
      );
    ''');

    // 10. Caste Student Counts
    await db.execute('''
      CREATE TABLE caste_student_counts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_count_id INTEGER NOT NULL,
        caste_category_id INTEGER NOT NULL,
        boys_count INTEGER NOT NULL DEFAULT 0,
        girls_count INTEGER NOT NULL DEFAULT 0,
        UNIQUE (student_count_id, caste_category_id),
        FOREIGN KEY (student_count_id) REFERENCES student_counts (id) ON DELETE CASCADE,
        FOREIGN KEY (caste_category_id) REFERENCES caste_categories (id) ON DELETE CASCADE
      );
    ''');

    // 11. Uniform Items
    await db.execute('''
      CREATE TABLE uniform_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT NOT NULL UNIQUE,
        description TEXT,
        unit TEXT NOT NULL DEFAULT 'Meters',
        rate_per_meter REAL NOT NULL DEFAULT 0.0,
        item_type TEXT NOT NULL DEFAULT 'Garment',
        is_active INTEGER NOT NULL DEFAULT 1
      );
    ''');

    // 12. Uniform Configurations
    await db.execute('''
      CREATE TABLE uniform_configurations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        class_level_id INTEGER NOT NULL,
        gender TEXT NOT NULL, -- 'Boys' or 'Girls'
        uniform_item_id INTEGER NOT NULL,
        meter REAL NOT NULL DEFAULT 0.0,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
        FOREIGN KEY (uniform_item_id) REFERENCES uniform_items (id) ON DELETE CASCADE
      );
    ''');

    // 13. Tailoring Costs
    await db.execute('''
      CREATE TABLE tailoring_costs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        class_level_id INTEGER NOT NULL,
        gender TEXT NOT NULL,
        uniform_item_id INTEGER NOT NULL,
        cost REAL NOT NULL DEFAULT 0.0,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
        FOREIGN KEY (uniform_item_id) REFERENCES uniform_items (id) ON DELETE CASCADE
      );
    ''');

    // 14. Uniform Distributions
    await db.execute('''
      CREATE TABLE uniform_distributions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academic_year_id INTEGER NOT NULL,
        school_id INTEGER NOT NULL,
        uniform_item_id INTEGER NOT NULL,
        target_qty INTEGER NOT NULL DEFAULT 0,
        old_stock INTEGER NOT NULL DEFAULT 0,
        distributed_qty INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
        FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
        FOREIGN KEY (uniform_item_id) REFERENCES uniform_items (id) ON DELETE CASCADE
      );
    ''');

    // 15. Textbooks
    await db.execute('''
      CREATE TABLE textbooks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT NOT NULL UNIQUE,
        syllabus TEXT NOT NULL, -- 'NCERT' or 'Samacheer'
        class_level_id INTEGER NOT NULL,
        subject TEXT NOT NULL,
        medium TEXT NOT NULL DEFAULT 'English',
        rate REAL NOT NULL DEFAULT 0.0,
        total_stock INTEGER NOT NULL DEFAULT 0,
        book_type TEXT NOT NULL DEFAULT 'GENERAL',
        cross_syllabus_allowed INTEGER NOT NULL DEFAULT 0,
        applicable_classes TEXT,
        is_elective INTEGER NOT NULL DEFAULT 0,
        class_11_count INTEGER NOT NULL DEFAULT 0,
        class_11_acc_count INTEGER NOT NULL DEFAULT 0,
        class_12_count INTEGER NOT NULL DEFAULT 0,
        class_12_acc_count INTEGER NOT NULL DEFAULT 0,
        elective_regions TEXT NOT NULL DEFAULT 'All Regions',
        elective_region_counts TEXT,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE
      );
    ''');

    // 16. Textbook Distributions
    await db.execute('''
      CREATE TABLE textbook_distributions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academic_year_id INTEGER NOT NULL,
        school_id INTEGER NOT NULL,
        textbook_id INTEGER NOT NULL,
        sc_beneficiaries INTEGER NOT NULL DEFAULT 0,
        oebc_beneficiaries INTEGER NOT NULL DEFAULT 0,
        old_stock INTEGER NOT NULL DEFAULT 0,
        distributed_quantity INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
        FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
        FOREIGN KEY (textbook_id) REFERENCES textbooks (id) ON DELETE CASCADE
      );
    ''');

    // 17. Textbook Configurations
    await db.execute('''
      CREATE TABLE textbook_configurations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        class_level_id INTEGER NOT NULL,
        textbook_id INTEGER NOT NULL,
        quantity_per_student INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
        FOREIGN KEY (textbook_id) REFERENCES textbooks (id) ON DELETE CASCADE
      );
    ''');

    // 17. Notebook Items
    await db.execute('''
      CREATE TABLE notebook_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        code TEXT NOT NULL UNIQUE,
        type TEXT NOT NULL, -- 'Cursive' or 'Exercise'
        class_level_id INTEGER NOT NULL DEFAULT 1,
        ruling_type TEXT NOT NULL, -- 'Single Line', 'Two Line', 'Four Line', 'Square Grid', 'Unruled'
        page_count INTEGER NOT NULL DEFAULT 80,
        rate REAL NOT NULL DEFAULT 0.0,
        total_stock INTEGER NOT NULL DEFAULT 0,
        applicable_classes TEXT,
        is_elective INTEGER NOT NULL DEFAULT 0,
        class_11_count INTEGER NOT NULL DEFAULT 0,
        class_11_acc_count INTEGER NOT NULL DEFAULT 0,
        class_12_count INTEGER NOT NULL DEFAULT 0,
        class_12_acc_count INTEGER NOT NULL DEFAULT 0,
        elective_regions TEXT NOT NULL DEFAULT 'All Regions',
        elective_region_counts TEXT,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE
      );
    ''');

    // 18. Notebook Configurations
    await db.execute('''
      CREATE TABLE notebook_configurations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        class_level_id INTEGER NOT NULL,
        notebook_item_id INTEGER NOT NULL,
        quantity_per_student INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
        FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
      );
    ''');

    // 19. Notebook Distributions
    await db.execute('''
      CREATE TABLE notebook_distributions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academic_year_id INTEGER NOT NULL,
        school_id INTEGER NOT NULL,
        notebook_item_id INTEGER NOT NULL,
        sc_beneficiaries INTEGER NOT NULL DEFAULT 0,
        oebc_beneficiaries INTEGER NOT NULL DEFAULT 0,
        old_stock INTEGER NOT NULL DEFAULT 0,
        distributed_quantity INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
        FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
        FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
      );
    ''');

    // 20. Global Budgets
    await db.execute('''
      CREATE TABLE global_budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academic_year_id INTEGER NOT NULL UNIQUE,
        cloth_budget REAL NOT NULL DEFAULT 0.0,
        stitching_budget REAL NOT NULL DEFAULT 0.0,
        shoe_budget REAL NOT NULL DEFAULT 0.0,
        bag_budget REAL NOT NULL DEFAULT 0.0,
        ncert_books REAL NOT NULL DEFAULT 0.0,
        samacheer_books REAL NOT NULL DEFAULT 0.0,
        ncert_notes REAL NOT NULL DEFAULT 0.0,
        samacheer_notes REAL NOT NULL DEFAULT 0.0,
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
      );
    ''');

    // 21. Procurement Budget Allocations (Region & Community wise)
    await db.execute('''
      CREATE TABLE procurement_budget_allocations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academic_year_id INTEGER NOT NULL,
        community TEXT NOT NULL,
        region TEXT NOT NULL,
        fund_provided REAL NOT NULL DEFAULT 0.0,
        samacheer_expost_facto REAL NOT NULL DEFAULT 0.0,
        ncert_books_override REAL,
        samacheer_books_override REAL,
        shoe_override REAL,
        uniform_cloth_override REAL,
        stitching_override REAL,
        notebook_override REAL,
        notes TEXT,
        updated_at TEXT NOT NULL,
        UNIQUE(academic_year_id, community, region),
        FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
      );
    ''');

    // Indexes for Search Optimization
    await db.execute('CREATE INDEX idx_regions_code ON regions(code);');
    await db.execute('CREATE INDEX idx_zones_code ON zones(code);');
    await db.execute('CREATE INDEX idx_schools_udise ON schools(udise_code);');
    await db.execute(
      'CREATE INDEX idx_student_counts_school_year ON student_counts(school_id, academic_year_id);',
    );

    // Populate Initial Static Seed Data
    await _seedStaticData(db);
  }

  Future<void> _seedStaticData(Database db) async {
    // Seed Class Levels
    final classes = [
      'LKG',
      'UKG',
      'Class 1',
      'Class 2',
      'Class 3',
      'Class 4',
      'Class 5',
      'Class 6',
      'Class 7',
      'Class 8',
      'Class 9',
      'Class 10',
      'Class 11',
      'Class 12',
    ];
    for (int i = 0; i < classes.length; i++) {
      await db.insert('class_levels', {
        'name': classes[i],
        'display_order': i + 1,
      });
    }

    // Seed Caste Categories (SC and OEBC only)
    final castes = [
      {'name': 'Scheduled Caste', 'code': 'SC'},
      {'name': 'Other Economically Backward Class', 'code': 'OEBC'},
    ];
    for (var c in castes) {
      await db.insert('caste_categories', c);
    }

    // Seed Initial Academic Year
    final nowStr = DateTime.now().toIso8601String();
    final ayId = await db.insert('academic_years', {
      'name': '2025-2026',
      'start_date': '2025-06-01',
      'end_date': '2026-05-31',
      'is_active': 1,
      'is_archived': 0,
      'created_at': nowStr,
      'updated_at': nowStr,
    });

    // Seed Initial Global Budget for 2025-2026 with clean 0.0 baseline
    await db.insert('global_budgets', {
      'academic_year_id': ayId,
      'cloth_budget': 0.0,
      'stitching_budget': 0.0,
      'shoe_budget': 0.0,
      'bag_budget': 0.0,
      'ncert_books': 0.0,
      'samacheer_books': 0.0,
      'ncert_notes': 0.0,
      'samacheer_notes': 0.0,
    });

    // Ensure Master Dropdown table exists with ZERO seed records
    await _seedMasterDropdowns(db);
  }

  Future<void> _seedMasterDropdowns(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS master_dropdown_options (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        value TEXT NOT NULL,
        display_order INTEGER DEFAULT 0,
        is_active INTEGER DEFAULT 1,
        UNIQUE(category, value)
      );
    ''');

    // Default Class Levels (LKG, UKG, Class 1 to 12 including Acc streams) in Master Dropdowns
    final defaultClassLevels = [
      'LKG',
      'UKG',
      'Class 1',
      'Class 2',
      'Class 3',
      'Class 4',
      'Class 5',
      'Class 6',
      'Class 7',
      'Class 8',
      'Class 9',
      'Class 10',
      'Class 11',
      'Class 12',
    ];

    for (int i = 0; i < defaultClassLevels.length; i++) {
      final name = defaultClassLevels[i];
      final exists = await db.query(
        'master_dropdown_options',
        where: 'category = ? AND LOWER(TRIM(value)) = ?',
        whereArgs: ['ClassLevel', name.toLowerCase()],
      );
      if (exists.isEmpty) {
        await db.insert('master_dropdown_options', {
          'category': 'ClassLevel',
          'value': name,
          'display_order': i + 1,
          'is_active': 1,
        });
      }

      // Also ensure present in class_levels table
      try {
        final clExists = await db.query(
          'class_levels',
          where: 'LOWER(TRIM(name)) = ?',
          whereArgs: [name.toLowerCase()],
        );
        if (clExists.isEmpty) {
          await db.insert('class_levels', {
            'name': name,
            'display_order': i + 1,
          });
        }
      } catch (_) {}
    }
  }

  Future<void> ensureTextbookConfigSchemaPublic() async {
    final db = await database;
    await _seedMasterDropdowns(db);
    await _ensureTextbookCrossSyllabusSchema(db);
    await _ensureNotebookElectiveSchema(db);

    // Merge any notebook_items pointing to legacy 45/46 to 41/42
    try {
      await db.execute(
        'UPDATE notebook_items SET class_level_id = 41 WHERE class_level_id = 45;',
      );
      await db.execute(
        'UPDATE notebook_items SET class_level_id = 42 WHERE class_level_id = 46;',
      );
      await db.execute(
        "DELETE FROM master_dropdown_options WHERE category = 'ClassLevel' AND (LOWER(value) LIKE '%11%acc%' OR LOWER(value) LIKE '%12%acc%');",
      );

      // Clean up legacy redundant E_ACC_ duplicate notebook items
      final dupCodes = [
        'E_ACC_DIARY11',
        'E_ACC_LONGRULED11',
        'E_ACC_LONGUNRULED11',
        'E_ACC_DIARY12',
        'E_ACC_LONGRULED12',
        'E_ACC_LONGUNRULED12',
        'E_ACC_ACCTS11',
        'E_ACC_ACCTS12',
      ];
      for (var code in dupCodes) {
        final items = await db.query(
          'notebook_items',
          where: 'code = ?',
          whereArgs: [code],
        );
        for (var item in items) {
          final id = item['id'] as int;
          await db.delete(
            'warehouse_stock_entries',
            where: 'item_id = ? AND scheme_type = ?',
            whereArgs: [id, 'NOTEBOOK'],
          );
          await db.delete(
            'notebook_configurations',
            where: 'notebook_item_id = ?',
            whereArgs: [id],
          );
          await db.delete(
            'notebook_distributions',
            where: 'notebook_item_id = ?',
            whereArgs: [id],
          );
          await db.delete('notebook_items', where: 'id = ?', whereArgs: [id]);
        }
      }

      await db.execute(
        "DELETE FROM notebook_configurations WHERE class_level_id IN (45, 46);",
      );

      await db.execute(
        "UPDATE notebook_items SET class_level_id = 41, applicable_classes = 'Class 11' WHERE code IN ('E_LONGRULED11', 'E_LONGUNRULED11');",
      );
      await db.execute(
        "UPDATE notebook_items SET class_level_id = 42, applicable_classes = 'Class 12' WHERE code IN ('E_LONGRULED12', 'E_LONGUNRULED12');",
      );
      await db.execute(
        "UPDATE notebook_items SET class_level_id = 41, applicable_classes = 'Class 11, Class 12' WHERE code = 'E_ACC_ACCTS';",
      );

      // Ensure configurations exist for Class 11 and Class 12
      final configsToEnsure = [
        {'code': 'E_DIARY1', 'c11_qty': 1, 'c12_qty': 1},
        {'code': 'E_LONGRULED11', 'c11_qty': 8, 'c12_qty': 0},
        {'code': 'E_LONGUNRULED11', 'c11_qty': 2, 'c12_qty': 0},
        {'code': 'E_LONGRULED12', 'c11_qty': 0, 'c12_qty': 8},
        {'code': 'E_LONGUNRULED12', 'c11_qty': 0, 'c12_qty': 2},
        {'code': 'E_ACC_ACCTS', 'c11_qty': 1, 'c12_qty': 1},
      ];
      for (var conf in configsToEnsure) {
        final nbs = await db.query(
          'notebook_items',
          where: 'code = ?',
          whereArgs: [conf['code']],
        );
        if (nbs.isNotEmpty) {
          final nbId = nbs.first['id'] as int;
          final c11Qty = conf['c11_qty'] as int;
          final c12Qty = conf['c12_qty'] as int;
          if (c11Qty > 0) {
            final ex = await db.query(
              'notebook_configurations',
              where: 'class_level_id = ? AND notebook_item_id = ?',
              whereArgs: [41, nbId],
            );
            if (ex.isEmpty) {
              await db.insert('notebook_configurations', {
                'class_level_id': 41,
                'notebook_item_id': nbId,
                'quantity_per_student': c11Qty,
              });
            }
          }
          if (c12Qty > 0) {
            final ex = await db.query(
              'notebook_configurations',
              where: 'class_level_id = ? AND notebook_item_id = ?',
              whereArgs: [42, nbId],
            );
            if (ex.isEmpty) {
              await db.insert('notebook_configurations', {
                'class_level_id': 42,
                'notebook_item_id': nbId,
                'quantity_per_student': c12Qty,
              });
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _ensureNotebookElectiveSchema(Database db) async {
    try {
      final nbInfo = await db.rawQuery('PRAGMA table_info(notebook_items)');
      final nbCols = nbInfo.map((c) => c['name'] as String).toSet();

      if (!nbCols.contains('applicable_classes')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN applicable_classes TEXT;',
        );
      }
      if (!nbCols.contains('is_elective')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN is_elective INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!nbCols.contains('class_11_count')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN class_11_count INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!nbCols.contains('class_11_acc_count')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN class_11_acc_count INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!nbCols.contains('class_12_count')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN class_12_count INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!nbCols.contains('class_12_acc_count')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN class_12_acc_count INTEGER NOT NULL DEFAULT 0;',
        );
      }
      if (!nbCols.contains('elective_regions')) {
        await db.execute(
          "ALTER TABLE notebook_items ADD COLUMN elective_regions TEXT NOT NULL DEFAULT 'All Regions';",
        );
      }
      if (!nbCols.contains('elective_region_counts')) {
        await db.execute(
          'ALTER TABLE notebook_items ADD COLUMN elective_region_counts TEXT;',
        );
      }
    } catch (_) {}
  }

  Future<void> _ensureTextbookCrossSyllabusSchema(Database db) async {
    try {
      final tInfo = await db.rawQuery('PRAGMA table_info(textbooks)');
      final tCols = tInfo.map((c) => c['name'] as String).toSet();

      if (!tCols.contains('book_type')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN book_type TEXT NOT NULL DEFAULT 'GENERAL';",
        );
      }
      if (!tCols.contains('cross_syllabus_allowed')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN cross_syllabus_allowed INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('applicable_classes')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN applicable_classes TEXT;",
        );
      }
      if (!tCols.contains('is_elective')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN is_elective INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('class_11_count')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN class_11_count INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('class_11_acc_count')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN class_11_acc_count INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('class_12_count')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN class_12_count INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('class_12_acc_count')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN class_12_acc_count INTEGER NOT NULL DEFAULT 0;",
        );
      }
      if (!tCols.contains('elective_regions')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN elective_regions TEXT NOT NULL DEFAULT 'All Regions';",
        );
      }
      if (!tCols.contains('elective_region_counts')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN elective_region_counts TEXT;",
        );
      }
      if (!tCols.contains('is_vocational')) {
        await db.execute(
          "ALTER TABLE textbooks ADD COLUMN is_vocational INTEGER NOT NULL DEFAULT 0;",
        );
      }

      // Auto-qualify Samacheer Language / Tamil textbooks
      await db.execute('''
        UPDATE textbooks 
        SET book_type = 'LANGUAGE', cross_syllabus_allowed = 1 
        WHERE (syllabus LIKE '%Samacheer%') 
          AND (LOWER(subject) LIKE '%tamil%' OR LOWER(name) LIKE '%tamil%' OR LOWER(subject) LIKE '%language%' OR LOWER(code) LIKE '%tamil%');
      ''');
    } catch (_) {}

    try {
      final dInfo = await db.rawQuery(
        'PRAGMA table_info(textbook_distributions)',
      );
      final dCols = dInfo.map((c) => c['name'] as String).toSet();

      if (!dCols.contains('class_name')) {
        await db.execute(
          'ALTER TABLE textbook_distributions ADD COLUMN class_name TEXT;',
        );
      }
      if (!dCols.contains('cross_syllabus')) {
        await db.execute(
          'ALTER TABLE textbook_distributions ADD COLUMN cross_syllabus INTEGER NOT NULL DEFAULT 0;',
        );
      }
    } catch (_) {}

    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS textbook_configurations (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          class_level_id INTEGER NOT NULL,
          textbook_id INTEGER NOT NULL,
          quantity_per_student INTEGER NOT NULL DEFAULT 1,
          FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE,
          FOREIGN KEY (textbook_id) REFERENCES textbooks (id) ON DELETE CASCADE
        );
      ''');
    } catch (_) {}

    await _ensureUniformSchema(db);
  }

  Future<void> ensureUniformSchemaPublic() async {
    final db = await database;
    await _ensureUniformSchema(db);
  }

  Future<void> _ensureUniformSchema(Database db) async {
    try {
      final uInfo = await db.rawQuery('PRAGMA table_info(uniform_items)');
      final uCols = uInfo.map((c) => c['name'] as String).toSet();
      if (!uCols.contains('rate_per_meter')) {
        await db.execute(
          'ALTER TABLE uniform_items ADD COLUMN rate_per_meter REAL NOT NULL DEFAULT 0.0;',
        );
      }
      if (!uCols.contains('item_type')) {
        await db.execute(
          "ALTER TABLE uniform_items ADD COLUMN item_type TEXT NOT NULL DEFAULT 'Garment';",
        );
      }
      if (!uCols.contains('is_active')) {
        await db.execute(
          "ALTER TABLE uniform_items ADD COLUMN is_active INTEGER NOT NULL DEFAULT 1;",
        );
      }
    } catch (_) {}
  }

  Future<void> ensureMasterDropdownSchemaPublic() async {
    final db = await database;
    await _seedMasterDropdowns(db);
  }

  Future<void> ensureActualSchemaPublic() async {
    final db = await database;
    await _ensureActualSchema(db);
  }

  Future<void> _ensureActualSchema(Database db) async {
    try {
      // 1. Actual Student Counts
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_student_counts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          school_id INTEGER NOT NULL,
          academic_year_id INTEGER NOT NULL,
          class_level_id INTEGER NOT NULL,
          boys_count INTEGER NOT NULL DEFAULT 0,
          girls_count INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          UNIQUE (school_id, academic_year_id, class_level_id),
          FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (class_level_id) REFERENCES class_levels (id) ON DELETE CASCADE
        );
      ''');

      // 2. Actual Caste Student Counts
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_caste_student_counts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          actual_student_count_id INTEGER NOT NULL,
          caste_category_id INTEGER NOT NULL,
          boys_count INTEGER NOT NULL DEFAULT 0,
          girls_count INTEGER NOT NULL DEFAULT 0,
          UNIQUE (actual_student_count_id, caste_category_id),
          FOREIGN KEY (actual_student_count_id) REFERENCES actual_student_counts (id) ON DELETE CASCADE,
          FOREIGN KEY (caste_category_id) REFERENCES caste_categories (id) ON DELETE CASCADE
        );
      ''');

      // 3. Actual Global Budgets
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_budgets (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL UNIQUE,
          cloth_budget REAL NOT NULL DEFAULT 0.0,
          stitching_budget REAL NOT NULL DEFAULT 0.0,
          shoe_budget REAL NOT NULL DEFAULT 0.0,
          bag_budget REAL NOT NULL DEFAULT 0.0,
          ncert_books REAL NOT NULL DEFAULT 0.0,
          samacheer_books REAL NOT NULL DEFAULT 0.0,
          ncert_notes REAL NOT NULL DEFAULT 0.0,
          samacheer_notes REAL NOT NULL DEFAULT 0.0,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      final bInfo = await db.rawQuery('PRAGMA table_info(actual_budgets)');
      final bCols = bInfo.map((c) => c['name'] as String).toSet();
      if (!bCols.contains('shoe_budget')) {
        await db.execute(
          'ALTER TABLE actual_budgets ADD COLUMN shoe_budget REAL NOT NULL DEFAULT 0.0;',
        );
      }
      if (!bCols.contains('bag_budget')) {
        await db.execute(
          'ALTER TABLE actual_budgets ADD COLUMN bag_budget REAL NOT NULL DEFAULT 0.0;',
        );
      }

      // 4. Actual Textbook Prices (Year-specific actual book price)
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_textbook_prices (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          textbook_id INTEGER NOT NULL,
          actual_rate REAL NOT NULL DEFAULT 0.0,
          effective_date TEXT,
          UNIQUE (academic_year_id, textbook_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (textbook_id) REFERENCES textbooks (id) ON DELETE CASCADE
        );
      ''');

      // 5. Actual Textbook Distributions
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_textbook_distributions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          school_id INTEGER NOT NULL,
          textbook_id INTEGER NOT NULL,
          sc_beneficiaries INTEGER NOT NULL DEFAULT 0,
          oebc_beneficiaries INTEGER NOT NULL DEFAULT 0,
          old_stock INTEGER NOT NULL DEFAULT 0,
          received_quantity INTEGER NOT NULL DEFAULT 0,
          distributed_quantity INTEGER NOT NULL DEFAULT 0,
          actual_rate REAL NOT NULL DEFAULT 0.0,
          class_name TEXT,
          cross_syllabus INTEGER NOT NULL DEFAULT 0,
          status TEXT NOT NULL DEFAULT 'DRAFT',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          UNIQUE (academic_year_id, school_id, textbook_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
          FOREIGN KEY (textbook_id) REFERENCES textbooks (id) ON DELETE CASCADE
        );
      ''');

      // 6. Actual Uniform Distributions
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_uniform_distributions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          school_id INTEGER NOT NULL,
          uniform_item_id INTEGER NOT NULL,
          target_qty INTEGER NOT NULL DEFAULT 0,
          old_stock INTEGER NOT NULL DEFAULT 0,
          received_qty INTEGER NOT NULL DEFAULT 0,
          distributed_qty INTEGER NOT NULL DEFAULT 0,
          actual_cloth_cost REAL NOT NULL DEFAULT 0.0,
          actual_stitching_cost REAL NOT NULL DEFAULT 0.0,
          status TEXT NOT NULL DEFAULT 'DRAFT',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          UNIQUE (academic_year_id, school_id, uniform_item_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
          FOREIGN KEY (uniform_item_id) REFERENCES uniform_items (id) ON DELETE CASCADE
        );
      ''');

      // 7. Actual Notebook Distributions
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_notebook_distributions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          school_id INTEGER NOT NULL,
          notebook_item_id INTEGER NOT NULL,
          sc_beneficiaries INTEGER NOT NULL DEFAULT 0,
          oebc_beneficiaries INTEGER NOT NULL DEFAULT 0,
          old_stock INTEGER NOT NULL DEFAULT 0,
          received_quantity INTEGER NOT NULL DEFAULT 0,
          distributed_quantity INTEGER NOT NULL DEFAULT 0,
          actual_rate REAL NOT NULL DEFAULT 0.0,
          status TEXT NOT NULL DEFAULT 'DRAFT',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          UNIQUE (academic_year_id, school_id, notebook_item_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (school_id) REFERENCES schools (id) ON DELETE CASCADE,
          FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
        );
      ''');

      // 7b. Actual Notebook Prices (Year-specific actual notebook price override)
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_notebook_prices (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          notebook_item_id INTEGER NOT NULL,
          actual_rate REAL NOT NULL DEFAULT 0.0,
          effective_date TEXT,
          UNIQUE (academic_year_id, notebook_item_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (notebook_item_id) REFERENCES notebook_items (id) ON DELETE CASCADE
        );
      ''');

      // 7c. Actual Uniform Prices (Year-specific actual cloth and stitching rates)
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_uniform_prices (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          uniform_item_id INTEGER NOT NULL,
          actual_cloth_cost REAL NOT NULL DEFAULT 0.0,
          actual_stitching_cost REAL NOT NULL DEFAULT 0.0,
          effective_date TEXT,
          UNIQUE (academic_year_id, uniform_item_id),
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE,
          FOREIGN KEY (uniform_item_id) REFERENCES uniform_items (id) ON DELETE CASCADE
        );
      ''');

      // 8. Actual Procurements
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_procurements (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          material_type TEXT NOT NULL, -- 'NCERT_BOOK', 'SAMACHEER_BOOK', 'NOTEBOOK', 'UNIFORM_CLOTH'
          item_id INTEGER NOT NULL,
          item_name TEXT NOT NULL,
          item_code TEXT NOT NULL,
          sanctioned_quantity INTEGER NOT NULL DEFAULT 0,
          procured_quantity INTEGER NOT NULL DEFAULT 0,
          received_quantity INTEGER NOT NULL DEFAULT 0,
          unit_rate REAL NOT NULL DEFAULT 0.0,
          total_cost REAL NOT NULL DEFAULT 0.0,
          vendor_name TEXT,
          invoice_number TEXT,
          received_date TEXT,
          status TEXT NOT NULL DEFAULT 'RECEIVED',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      // 9. Actual Stock Transactions / Audit Ledger
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_stock_transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL,
          material_type TEXT NOT NULL, -- 'NCERT_BOOK', 'SAMACHEER_BOOK', 'NOTEBOOK', 'UNIFORM_ITEM'
          item_id INTEGER NOT NULL,
          transaction_type TEXT NOT NULL, -- 'OPENING_CARRY_FORWARD', 'PROCUREMENT_IN', 'DISTRIBUTION_OUT', 'ADJUSTMENT'
          quantity INTEGER NOT NULL,
          balance_after INTEGER NOT NULL DEFAULT 0,
          stock_source TEXT NOT NULL DEFAULT 'MANUAL', -- 'CARRIED_FORWARD', 'NEW_PURCHASE', 'MANUAL'
          source_academic_year_id INTEGER,
          notes TEXT,
          created_at TEXT NOT NULL,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      // 10. Actual Year Closures
      await db.execute('''
        CREATE TABLE IF NOT EXISTS actual_year_closures (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          academic_year_id INTEGER NOT NULL UNIQUE,
          status TEXT NOT NULL DEFAULT 'DRAFT', -- 'DRAFT', 'VERIFIED', 'FINALIZED'
          closed_by TEXT,
          closed_at TEXT,
          notes TEXT,
          FOREIGN KEY (academic_year_id) REFERENCES academic_years (id) ON DELETE CASCADE
        );
      ''');

      // Indexes for Actual layer query performance
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_actual_student_counts ON actual_student_counts(school_id, academic_year_id);',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_actual_textbook_dist ON actual_textbook_distributions(academic_year_id, school_id);',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_actual_uniform_dist ON actual_uniform_distributions(academic_year_id, school_id);',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_actual_notebook_dist ON actual_notebook_distributions(academic_year_id, school_id);',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_actual_stock_tx ON actual_stock_transactions(academic_year_id, material_type, item_id);',
      );
    } catch (_) {}
  }

  /// Clears only Estimation census, scheme distribution registries, and warehouse entries
  Future<void> clearEstimationData({int? academicYearId}) async {
    final db = await database;
    await db.transaction((txn) async {
      final whereClause = academicYearId != null
          ? 'academic_year_id = ?'
          : null;
      final whereArgs = academicYearId != null ? [academicYearId] : null;

      if (academicYearId != null) {
        await txn.rawDelete(
          '''
          DELETE FROM caste_student_counts
          WHERE student_count_id IN (
            SELECT id FROM student_counts WHERE academic_year_id = ?
          )
        ''',
          [academicYearId],
        );
      } else {
        await txn.delete('caste_student_counts');
      }

      await txn.delete(
        'student_counts',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'uniform_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'textbook_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'notebook_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'warehouse_stock_entries',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'zone_head_stock_entries',
        where: whereClause,
        whereArgs: whereArgs,
      );
    });
  }

  /// Clears only Actual operational records (actual census, actual budgets, actual distributions, actual stocks)
  Future<void> clearActualData({int? academicYearId}) async {
    final db = await database;
    await db.transaction((txn) async {
      final whereClause = academicYearId != null
          ? 'academic_year_id = ?'
          : null;
      final whereArgs = academicYearId != null ? [academicYearId] : null;

      if (academicYearId != null) {
        await txn.rawDelete(
          '''
          DELETE FROM actual_caste_student_counts
          WHERE actual_student_count_id IN (
            SELECT id FROM actual_student_counts WHERE academic_year_id = ?
          )
        ''',
          [academicYearId],
        );
      } else {
        await txn.delete('actual_caste_student_counts');
      }

      await txn.delete(
        'actual_student_counts',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_uniform_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_textbook_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_notebook_distributions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_procurements',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_stock_transactions',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_uniform_prices',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_textbook_prices',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_notebook_prices',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_year_closures',
        where: whereClause,
        whereArgs: whereArgs,
      );
      await txn.delete(
        'actual_budgets',
        where: whereClause,
        whereArgs: whereArgs,
      );
    });
  }

  /// Completely wipes all application data with ZERO seed data remaining
  Future<void> wipeAllApplicationData() async {
    final db = await database;
    final tables = [
      'actual_year_closures',
      'actual_stock_transactions',
      'actual_procurements',
      'actual_notebook_distributions',
      'actual_uniform_distributions',
      'actual_textbook_distributions',
      'actual_textbook_prices',
      'actual_budgets',
      'actual_caste_student_counts',
      'actual_student_counts',
      'school_benefit_settings',
      'student_counts',
      'uniform_distributions',
      'uniform_tailoring_costs',
      'uniform_configurations',
      'uniform_items',
      'textbook_distributions',
      'textbook_configurations',
      'textbooks',
      'notebook_distributions',
      'notebook_configurations',
      'notebook_items',
      'caste_categories',
      'global_budgets',
      'schools',
      'zones',
      'regions',
      'academic_years',
      'master_dropdown_options',
      'class_levels',
      'zone_head_stock_entries',
      'warehouse_stock_entries',
    ];
    await db.transaction((txn) async {
      for (var t in tables) {
        try {
          await txn.delete(t);
        } catch (_) {}
      }
    });
  }

  /// Wipes all operational data and seeds exactly 1 school with 1 census across all classes with Exercise Notebooks enabled
  Future<void> wipeAndSeedSingleSchoolExerciseTestData() async {
    final db = await database;
    await executeWipeAndSeedSingleSchool(db);
  }

  /// Reusable static executor to wipe and seed single-school testing environment
  static Future<void> executeWipeAndSeedSingleSchool(Database db) async {
    final operationalTables = [
      'actual_year_closures',
      'actual_stock_transactions',
      'actual_procurements',
      'actual_notebook_distributions',
      'actual_uniform_distributions',
      'actual_textbook_distributions',
      'actual_textbook_prices',
      'actual_budgets',
      'actual_caste_student_counts',
      'actual_student_counts',
      'school_benefit_settings',
      'caste_student_counts',
      'student_counts',
      'notebook_distributions',
      'textbook_distributions',
      'uniform_distributions',
      'warehouse_stock_entries',
      'zone_head_stock_entries',
      'schools',
    ];

    await db.transaction((txn) async {
      for (var t in operationalTables) {
        try {
          await txn.delete(t);
        } catch (_) {}
      }
    });

    // 1. Academic Year
    int ayId = 8;
    final ayRows = await db.query('academic_years', where: 'is_active = 1', limit: 1);
    if (ayRows.isNotEmpty) {
      ayId = ayRows.first['id'] as int;
    } else {
      final anyAy = await db.query('academic_years', orderBy: 'id DESC', limit: 1);
      if (anyAy.isNotEmpty) {
        ayId = anyAy.first['id'] as int;
        await db.update('academic_years', {'is_active': 1}, where: 'id = ?', whereArgs: [ayId]);
      } else {
        ayId = await db.insert('academic_years', {
          'name': '2027-2028',
          'start_date': '2027-06-01',
          'end_date': '2028-05-31',
          'is_active': 1,
          'is_archived': 0,
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
    }

    // 2. Region & Zone
    int zoneId = 38;
    final zoneRows = await db.query('zones', limit: 1);
    if (zoneRows.isNotEmpty) {
      zoneId = zoneRows.first['id'] as int;
    } else {
      int regId = 9;
      final regRows = await db.query('regions', limit: 1);
      if (regRows.isNotEmpty) {
        regId = regRows.first['id'] as int;
      } else {
        regId = await db.insert('regions', {
          'name': 'PUDUCHERRY',
          'code': 'PY01',
          'status': 'Active',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
      zoneId = await db.insert('zones', {
        'region_id': regId,
        'name': 'DIS, ZONE 1',
        'code': '1',
        'status': 'Active',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }

    // 3. Caste Categories
    int scId = 6;
    int oebcId = 7;
    final scRows = await db.query('caste_categories', where: "UPPER(code) = 'SC'");
    if (scRows.isNotEmpty) {
      scId = scRows.first['id'] as int;
    } else {
      scId = await db.insert('caste_categories', {'name': 'Scheduled Caste', 'code': 'SC'});
    }
    final oebcRows = await db.query('caste_categories', where: "UPPER(code) = 'OEBC'");
    if (oebcRows.isNotEmpty) {
      oebcId = oebcRows.first['id'] as int;
    } else {
      oebcId = await db.insert('caste_categories', {'name': 'Other Economically Backward Class', 'code': 'OEBC'});
    }

    // 4. Insert Exactly ONE School
    final schoolId = await db.insert('schools', {
      'udise_code': '34020100101',
      'name': 'MODEL GOVERNMENT HIGHER SECONDARY SCHOOL, PUDUCHERRY',
      'zone_id': zoneId,
      'management_type': 'Government',
      'status': 'Active',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    // 5. Insert School Benefit Settings for this school
    await db.insert('school_benefit_settings', {
      'school_id': schoolId,
      'uniform_enabled': 0,
      'uniform_classes': '',
      'ncert_enabled': 0,
      'ncert_classes': '',
      'samacheer_enabled': 0,
      'samacheer_classes': '',
      'notebook_enabled': 1,
      'cursive_notebook_enabled': 0,
      'cursive_notebook_classes': '',
      'exercise_notebook_enabled': 1,
      'exercise_notebook_classes': 'LKG,UKG,Class 1,Class 2,Class 3,Class 4,Class 5,Class 6,Class 7,Class 8,Class 9,Class 10,Class 11,Class 12',
    });

    // 6. Insert ONE Census across all classes
    final classLevels = await db.query('class_levels', orderBy: 'display_order ASC');
    final validClasses = classLevels.where((cl) {
      final name = (cl['name'] as String? ?? '').trim().toLowerCase();
      return !name.contains('(acc)');
    }).toList();

    final nowStr = DateTime.now().toIso8601String();
    for (var cl in validClasses) {
      final clId = cl['id'] as int;
      // 10 OEBC (5 boys, 5 girls) + 10 SC (5 boys, 5 girls) = 20 students per class
      final scHeaderId = await db.insert('student_counts', {
        'school_id': schoolId,
        'academic_year_id': ayId,
        'class_level_id': clId,
        'boys_count': 10,
        'girls_count': 10,
        'created_at': nowStr,
        'updated_at': nowStr,
      });

      // OEBC caste counts
      await db.insert('caste_student_counts', {
        'student_count_id': scHeaderId,
        'caste_category_id': oebcId,
        'boys_count': 5,
        'girls_count': 5,
      });

      // SC caste counts
      await db.insert('caste_student_counts', {
        'student_count_id': scHeaderId,
        'caste_category_id': scId,
        'boys_count': 5,
        'girls_count': 5,
      });
    }
  }
}
