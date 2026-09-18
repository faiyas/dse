import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dse_procurement/database/database_helper.dart';
import 'package:dse_procurement/repositories/budget_repository.dart';
import 'package:dse_procurement/repositories/actual_budget_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/actual_student_repository.dart';
import 'package:dse_procurement/services/comparison_service.dart';

class FakePathProviderPlatform extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_comp_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakePathProviderPlatform();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.database;
  });

  group('Estimation vs. Actual Comparison Engine Tests', () {
    test('Calculates Variance Deltas & Percentages Accurately (Prompt Scenario 26)', () async {
      final db = await DatabaseHelper.instance.database;
      final estStudentRepo = StudentRepository();
      final actStudentRepo = ActualStudentRepository();
      final estBudgetRepo = BudgetRepository();
      final actBudgetRepo = ActualBudgetRepository();
      final comparisonService = ComparisonService();

      final now = DateTime.now().toIso8601String();
      final testAyId = await db.insert('academic_years', {
        'name': '2026-2027-CompTest',
        'is_active': 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });

      final regId = await db.insert('regions', {
        'name': 'Comp Region',
        'code': 'CR1',
        'created_at': now,
        'updated_at': now,
      });

      final zoneId = await db.insert('zones', {
        'region_id': regId,
        'name': 'Comp Zone',
        'code': 'CZ1',
        'created_at': now,
        'updated_at': now,
      });

      final schoolId = await db.insert('schools', {
        'zone_id': zoneId,
        'name': 'Comp School',
        'udise_code': '33010100555',
        'created_at': now,
        'updated_at': now,
      });

      final classLevels = await db.query('class_levels');
      final classId = classLevels.isNotEmpty ? classLevels.first['id'] as int : 1;

      // 1. Students: Estimated = 10,000 (5,000 boys + 5,000 girls), Actual = 9,650 (4,825 boys + 4,825 girls)
      await estStudentRepo.saveStudentCountsMatrix(
        schoolId: schoolId,
        academicYearId: testAyId,
        rows: [
          StudentCountRow(
            schoolId: schoolId,
            academicYearId: testAyId,
            classLevelId: classId,
            className: classLevels.first['name'] as String,
            boysCount: 5000,
            girlsCount: 5000,
          ),
        ],
      );

      await actStudentRepo.saveStudentCount(
        schoolId: schoolId,
        academicYearId: testAyId,
        classLevelId: classId,
        boysCount: 4825,
        girlsCount: 4825,
      );

      // 2. Budget: Estimated = ₹50,00,000, Actual = ₹48,00,000
      await estBudgetRepo.saveBudgetAllocations(
        academicYearId: testAyId,
        clothBudget: 1000000.0,
        stitchingBudget: 1000000.0,
        ncertBooks: 1000000.0,
        samacheerBooks: 1000000.0,
        ncertNotes: 500000.0,
        samacheerNotes: 500000.0,
      );

      await actBudgetRepo.saveBudgetAllocations(
        academicYearId: testAyId,
        clothBudget: 960000.0,
        stitchingBudget: 960000.0,
        ncertBooks: 960000.0,
        samacheerBooks: 960000.0,
        ncertNotes: 480000.0,
        samacheerNotes: 480000.0,
      );

      // 3. Compute Comparison Matrix
      final report = await comparisonService.getComparisonData(testAyId, '2026-2027-CompTest');

      // Check Total Students Row
      final studentRow = report.rows.where((r) => r.fieldName == 'Total Students').first;
      expect(studentRow.estimatedValue, 10000);
      expect(studentRow.actualValue, 9650);
      expect(studentRow.variance, -350); // 9,650 - 10,000 = -350
      expect(studentRow.variancePercentage, closeTo(-3.5, 0.01));

      // Check Total Budget Row
      final budgetRow = report.rows.where((r) => r.fieldName == 'Total Sanctioned Budget').first;
      expect(budgetRow.estimatedValue, 5000000.0);
      expect(budgetRow.actualValue, 4800000.0);
      expect(budgetRow.variance, -200000.0); // -₹2,00,000
      expect(budgetRow.variancePercentage, closeTo(-4.0, 0.01));
    });
  });
}
