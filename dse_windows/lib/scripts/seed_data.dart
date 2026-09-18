import 'dart:io';
import 'package:excel/excel.dart';
import '../core/database/database_helper.dart';

class SeedDataService {
  Future<void> seedFromExcel(String filePath) async {
    var bytes = File(filePath).readAsBytesSync();
    var excel = Excel.decodeBytes(bytes);
    final db = await DatabaseHelper.instance.database;

    // We will do a basic seeding for Region, Zone, and School from "Distribution list " sheet
    final sheet = excel.tables['Distribution list '];
    if (sheet == null) return;

    for (var i = 1; i < sheet.maxRows; i++) {
      final row = sheet.row(i);
      if (row.isEmpty || row[1] == null) continue;

      final regionName = row[3]?.value?.toString().trim() ?? '';
      final zoneName = row[4]?.value?.toString().trim() ?? '';
      final udiseCode = row[1]?.value?.toString().trim() ?? '';
      final schoolName = row[2]?.value?.toString().trim() ?? '';
      final schoolType = row[5]?.value?.toString().trim() ?? 'GOVT';

      // Insert Region
      var regionRes = await db.query('Region', where: 'name = ?', whereArgs: [regionName]);
      int regionId;
      if (regionRes.isEmpty) {
        regionId = await db.insert('Region', {'name': regionName, 'code': regionName});
      } else {
        regionId = regionRes.first['id'] as int;
      }

      // Insert Zone
      var zoneRes = await db.query('Zone', where: 'name = ?', whereArgs: [zoneName]);
      int zoneId;
      if (zoneRes.isEmpty) {
        zoneId = await db.insert('Zone', {'name': zoneName, 'code': zoneName, 'region_id': regionId});
      } else {
        zoneId = zoneRes.first['id'] as int;
      }

      // Insert School
      var schoolRes = await db.query('School', where: 'udise_code = ?', whereArgs: [udiseCode]);
      if (schoolRes.isEmpty) {
        await db.insert('School', {
          'name': schoolName,
          'udise_code': udiseCode,
          'zone_id': zoneId,
          'school_type': schoolType,
        });
      }
    }
  }
}
