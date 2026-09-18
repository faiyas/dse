import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Central Warehouse Stock Maintenance & Rollover Tests', () {
    test('Leftover stock at end of year carries over to Central Warehouse and does not insert school old stock', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 1,
        onCreate: (db, version) async {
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
            )
          ''');
          await db.execute('''
            CREATE TABLE textbooks (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              code TEXT NOT NULL UNIQUE,
              syllabus TEXT NOT NULL,
              class_level_id INTEGER NOT NULL,
              subject TEXT NOT NULL,
              medium TEXT NOT NULL,
              rate REAL NOT NULL,
              total_stock INTEGER NOT NULL,
              book_type TEXT NOT NULL DEFAULT 'GENERAL',
              cross_syllabus_allowed INTEGER NOT NULL DEFAULT 0,
              applicable_classes TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE textbook_distributions (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              academic_year_id INTEGER NOT NULL,
              school_id INTEGER NOT NULL,
              textbook_id INTEGER NOT NULL,
              sc_beneficiaries INTEGER NOT NULL,
              oebc_beneficiaries INTEGER NOT NULL,
              old_stock INTEGER NOT NULL DEFAULT 0,
              distributed_quantity INTEGER NOT NULL,
              UNIQUE(academic_year_id, school_id, textbook_id)
            )
          ''');
        },
      );

      final now = DateTime.now().toIso8601String();

      // 1. Setup Academic Year 2025-2026
      final ay1 = await db.insert('academic_years', {
        'name': '2025-2026',
        'start_date': '2025-06-01',
        'end_date': '2026-05-31',
        'is_active': 1,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      // 2. Setup a textbook with 5000 units in central warehouse
      final tbId = await db.insert('textbooks', {
        'name': 'Tamil Primer Class 6',
        'code': 'TB_TAM_C6',
        'syllabus': 'Samacheer',
        'class_level_id': 6,
        'subject': 'Tamil',
        'medium': 'Tamil',
        'rate': 45.0,
        'total_stock': 5000,
        'book_type': 'LANGUAGE',
        'cross_syllabus_allowed': 1,
        'applicable_classes': 'Class 6',
        'created_at': now,
        'updated_at': now,
      });

      // 3. Dispatch 3200 units to School 101 in 2025-2026
      await db.insert('textbook_distributions', {
        'academic_year_id': ay1,
        'school_id': 101,
        'textbook_id': tbId,
        'sc_beneficiaries': 1000,
        'oebc_beneficiaries': 2200,
        'old_stock': 0,
        'distributed_quantity': 3200,
      });

      // 4. Verify warehouse available balance in AY1 = 5000 - 3200 = 1800 units
      final dists = await db.rawQuery('''
        SELECT SUM(distributed_quantity) as total_dist
        FROM textbook_distributions
        WHERE academic_year_id = ? AND textbook_id = ?
      ''', [ay1, tbId]);
      final dispatched = (dists.first['total_dist'] as num).toInt();
      expect(dispatched, 3200);

      // 5. Carry forward to next Academic Year (2026-2027)
      final ay2 = await db.insert('academic_years', {
        'name': '2026-2027',
        'start_date': '2026-06-01',
        'end_date': '2027-05-31',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      // Trigger warehouse rollover
      final tbList = await db.query('textbooks');
      final tbDists = await db.rawQuery('''
        SELECT textbook_id, SUM(distributed_quantity) as total_dist
        FROM textbook_distributions
        WHERE academic_year_id = ?
        GROUP BY textbook_id
      ''', [ay1]);

      for (var tb in tbList) {
        final id = tb['id'] as int;
        final currentStock = tb['total_stock'] as int;
        final match = tbDists.where((d) => d['textbook_id'] == id).firstOrNull;
        final distInPrev = (match?['total_dist'] as num? ?? 0).toInt();
        final leftover = (currentStock - distInPrev) > 0 ? (currentStock - distInPrev) : 0;
        await db.update('textbooks', {'total_stock': leftover}, where: 'id = ?', whereArgs: [id]);
      }

      // 6. Verify warehouse stock updated to 1800 in Central Warehouse
      final updatedTb = await db.query('textbooks', where: 'id = ?', whereArgs: [tbId]);
      expect(updatedTb.first['total_stock'], 1800);

      // 7. Verify NO dummy distribution records exist for ay2 (Schools start clean)
      final ay2Dists = await db.query('textbook_distributions', where: 'academic_year_id = ?', whereArgs: [ay2]);
      expect(ay2Dists.isEmpty, true);

      await db.close();
    });
  });
}
