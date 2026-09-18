import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/services/sanction_report_service.dart';
import 'package:dse_procurement/services/excel_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_sanction_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Official Statutory Sanction Report Tests', () {
    int ayId = 1;

    test('Calculates separated OEBC & SC Sanction Statements for Academic Year 2026-27', () async {
      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      final service = SanctionReportService();

      // 1. Insert Academic Year
      ayId = await db.insert('academic_years', {
        'name': '2026-27',
        'is_active': 1,
        'is_archived': 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      // 2. Ensure Regions
      final regionNames = ['Puducherry', 'Karaikal', 'Mahe', 'Yanam'];
      for (var r in regionNames) {
        final existing = await db.query('regions', where: 'name = ?', whereArgs: [r]);
        if (existing.isEmpty) {
          await db.insert('regions', {
            'name': r,
            'code': r.substring(0, 3).toUpperCase(),
            'status': 'Active',
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });
        }
      }

      // 3. Ensure Zone & Schools
      final regRows = await db.query('regions');
      final schools = <int>[];
      for (var reg in regRows) {
        final regId = reg['id'] as int;
        final regName = reg['name'] as String;
        final zoneId = await db.insert('zones', {
          'region_id': regId,
          'name': '$regName Zone',
          'code': '${regName.substring(0, 2).toUpperCase()}Z',
          'status': 'Active',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        final sId = await db.insert('schools', {
          'zone_id': zoneId,
          'name': 'Govt School $regName',
          'udise_code': '34000${regId}001',
          'management_type': 'Government',
          'status': 'Active',
          'created_at': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        });
        schools.add(sId);
      }

      // 4. Ensure Caste Categories SC and OEBC
      int casteScId = 1;
      final scRes = await db.query('caste_categories', where: 'code = ?', whereArgs: ['SC']);
      if (scRes.isNotEmpty) {
        casteScId = scRes.first['id'] as int;
      } else {
        casteScId = await db.insert('caste_categories', {
          'name': 'Scheduled Caste',
          'code': 'SC',
        });
      }

      int casteOebcId = 2;
      final oebcRes = await db.query('caste_categories', where: 'code = ?', whereArgs: ['OEBC']);
      if (oebcRes.isNotEmpty) {
        casteOebcId = oebcRes.first['id'] as int;
      } else {
        casteOebcId = await db.insert('caste_categories', {
          'name': 'Other Economically Backward Classes',
          'code': 'OEBC',
        });
      }

      // 5. Ensure Class Levels
      final classNames = [
        'LKG', 'UKG',
        'Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5',
        'Class 6', 'Class 7', 'Class 8',
        'Class 9', 'Class 10', 'Class 11', 'Class 12'
      ];
      final Map<String, int> classIdMap = {};
      for (int i = 0; i < classNames.length; i++) {
        final existing = await db.query('class_levels', where: 'name = ?', whereArgs: [classNames[i]]);
        if (existing.isNotEmpty) {
          classIdMap[classNames[i]] = existing.first['id'] as int;
        } else {
          final cid = await db.insert('class_levels', {
            'name': classNames[i],
            'display_order': i + 1,
          });
          classIdMap[classNames[i]] = cid;
        }
      }

      // 6. Ensure Uniform Items with Dynamic Rates
      final shirtItemId = await db.insert('uniform_items', {
        'name': 'Shirt Material',
        'code': 'SHIRT_MAT_SC',
        'item_type': 'Cloth',
        'unit': 'meter',
        'rate_per_meter': 61.81,
      });
      final pantItemId = await db.insert('uniform_items', {
        'name': 'Pant Material',
        'code': 'PANT_MAT_SC',
        'item_type': 'Cloth',
        'unit': 'meter',
        'rate_per_meter': 156.90,
      });
      final chudiItemId = await db.insert('uniform_items', {
        'name': 'Chudi Pant',
        'code': 'CHUDI_MAT_SC',
        'item_type': 'Cloth',
        'unit': 'meter',
        'rate_per_meter': 89.54,
      });
      final overcoatItemId = await db.insert('uniform_items', {
        'name': 'Overcoat',
        'code': 'OVERCOAT_MAT_SC',
        'item_type': 'Cloth',
        'unit': 'meter',
        'rate_per_meter': 68.15,
      });

      // 7. Insert Configurations
      for (var cEntry in classIdMap.entries) {
        await db.insert('uniform_configurations', {
          'uniform_item_id': shirtItemId,
          'class_level_id': cEntry.value,
          'gender': 'All',
          'meter': 1.25, // 2.50m for 2 sets
        });
        await db.insert('uniform_configurations', {
          'uniform_item_id': pantItemId,
          'class_level_id': cEntry.value,
          'gender': 'All',
          'meter': 1.30,
        });
        await db.insert('uniform_configurations', {
          'uniform_item_id': chudiItemId,
          'class_level_id': cEntry.value,
          'gender': 'Girls',
          'meter': 1.40,
        });
        await db.insert('uniform_configurations', {
          'uniform_item_id': overcoatItemId,
          'class_level_id': cEntry.value,
          'gender': 'Girls',
          'meter': 0.75,
        });
      }

      // 8. Insert Student Census (Both SC and OEBC)
      for (var schId in schools) {
        for (var cEntry in classIdMap.entries) {
          final studentCountId = await db.insert('student_counts', {
            'school_id': schId,
            'academic_year_id': ayId,
            'class_level_id': cEntry.value,
            'boys_count': 100,
            'girls_count': 100,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          });
          await db.insert('caste_student_counts', {
            'student_count_id': studentCountId,
            'caste_category_id': casteScId,
            'boys_count': 50,
            'girls_count': 50,
          });
          await db.insert('caste_student_counts', {
            'student_count_id': studentCountId,
            'caste_category_id': casteOebcId,
            'boys_count': 50,
            'girls_count': 50,
          });
        }
      }

      // Generate the report
      final report = await service.generateOfficialUniformSanctionReport(ayId, isActual: false);

      expect(report.academicYearName, '2026-27');
      expect(report.previousAcademicYearName, anyOf('2025-26', '2025-2026'));

      // 1. SC Statement 1 Heading & Exact Wording
      expect(
        report.statement1.heading,
        'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF I TO VIII SC STUDENTS FOR THE ACADEMIC YEAR 2026-27',
      );
      expect(report.statement1.rows.length, 4);
      expect(report.statement1.rows[0].item, 'Shirt Material for boys and Girls (I to VIII)');
      expect(report.statement1.rows[1].item, 'Pant/Skiirt Material for boys and Girls (I to VIII)');
      expect(report.statement1.rows[2].item, 'Chudi Pant for Girls (VI to VIII)');
      expect(report.statement1.rows[3].item, 'Overcoat for girls (VI to VIII)');
      expect(report.statement1.totalRow.item, 'Total');

      // 2. SC Statement 2 Heading & Exact Wording
      expect(
        report.statement2.heading,
        'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF LKG &UKG ,IX to XII std SC STUDENTS FOR THE ACADEMIC YEAR 2026-27',
      );
      expect(report.statement2.rows.length, 4);
      expect(report.statement2.rows[0].item, 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)');
      expect(report.statement2.rows[1].item, 'Pant/Skiirt Material for boys and Girls (LKG &UKG ,IX to XII std)');
      expect(report.statement2.rows[2].item, 'Chudi Pant for Girls (IX to XII std)');
      expect(report.statement2.rows[3].item, 'Overcoat for girls (IX to XII std)');
      expect(report.statement2.totalRow.item, 'Total');

      // 3. Separate OEBC Statement Heading & Rows
      expect(
        report.oebcStatement.heading,
        'REGION - WISE EXPENDITURE SANCTION TOWARDS SUPPLY OF UNIFORM MATERIALS IN RESPECT OF OEBC STUDENTS FOR THE ACADEMIC YEAR 2026-27',
      );
      expect(report.oebcStatement.rows.length, 8);
      expect(report.oebcStatement.rows[0].item, 'Shirt Material for boys and Girls (I to VIII)');
      expect(report.oebcStatement.rows[1].item, 'Pant/Skiirt Material for boys and Girls (I to VIII)');
      expect(report.oebcStatement.rows[2].item, 'Chudi Pant for Girls (VI to VIII)');
      expect(report.oebcStatement.rows[3].item, 'Overcoat for girls (VI to VIII)');
      expect(report.oebcStatement.rows[4].item, 'Shirt Material for boys and Girls (LKG &UKG ,IX to XII std)');
      expect(report.oebcStatement.rows[5].item, 'Pant/Skiirt Material for boys and Girls (LKG &UKG ,IX to XII std)');
      expect(report.oebcStatement.rows[6].item, 'Chudi Pant for Girls (IX to XII std)');
      expect(report.oebcStatement.rows[7].item, 'Overcoat for girls (IX to XII std)');
      expect(report.oebcStatement.totalRow.item, 'Total');

      // Calculations check
      expect(report.statement1.rows[0].puducherryReq, greaterThan(0));
      expect(report.statement1.rows[0].puducherryCost, greaterThan(0));
      expect(report.statement1.rows[0].totalRequirement, greaterThan(0));
      expect(report.statement1.rows[0].totalCost, greaterThan(0));

      expect(report.oebcStatement.rows[0].totalCost, greaterThan(0));
      expect(report.scCombinedGrandTotalRow.totalCost, greaterThan(0));
      expect(
        report.scCombinedGrandTotalRow.totalCost,
        closeTo(report.statement1.totalRow.totalCost + report.statement2.totalRow.totalCost, 0.01),
      );
      expect(
        report.allCategoriesCombinedGrandTotalRow.totalCost,
        closeTo(report.scCombinedGrandTotalRow.totalCost + report.oebcStatement.totalRow.totalCost, 0.01),
      );
    });

    test('Excel Export generates multi-sheet workbook with SC and OEBC statements', () async {
      final service = SanctionReportService();
      final report = await service.generateOfficialUniformSanctionReport(ayId);

      final excelService = ExcelService();
      final path = await excelService.generateOfficialSanctionReportExcel(report);

      expect(path, isNotEmpty);
      expect(File(path).existsSync(), isTrue);
    });
  });
}
