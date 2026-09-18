import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:dse_procurement/repositories/academic_year_repository.dart';
import 'package:dse_procurement/repositories/region_repository.dart';
import 'package:dse_procurement/repositories/zone_repository.dart';
import 'package:dse_procurement/repositories/school_repository.dart';
import 'package:dse_procurement/repositories/student_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/services/textbook_calculation_service.dart';

class FakeCrossSyllabusPathProvider extends PathProviderPlatform {
  String? _path;
  @override
  Future<String?> getApplicationSupportPath() async {
    _path ??= Directory.systemTemp.createTempSync('dse_cs_test_').path;
    return _path;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = FakeCrossSyllabusPathProvider();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Cross-Syllabus Samacheer Language Book Distribution to NCERT Schools', () {
    late AcademicYearRepository ayRepo;
    late RegionRepository regionRepo;
    late ZoneRepository zoneRepo;
    late SchoolRepository schoolRepo;
    late StudentRepository studentRepo;
    late TextbookRepository tbRepo;
    late TextbookCalculationService calcService;

    late int ayId;
    late int ncertSchoolId;
    late int samacheerSchoolId;
    late int class6Id;
    late int class7Id;
    late int class8Id;

    setUpAll(() async {
      ayRepo = AcademicYearRepository();
      regionRepo = RegionRepository();
      zoneRepo = ZoneRepository();
      schoolRepo = SchoolRepository();
      studentRepo = StudentRepository();
      tbRepo = TextbookRepository();
      calcService = TextbookCalculationService();

      final activeAy = await ayRepo.getActiveAcademicYear();
      ayId = activeAy!.id;

      final regId = await regionRepo.addRegion(name: 'Central Region', code: 'REG_CENTRAL');
      final zId = await zoneRepo.addZone(regionId: regId, name: 'Zone C1', code: 'ZONE_C1');

      ncertSchoolId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Government Central Model School (NCERT)',
        udiseCode: '34020100101',
      );

      samacheerSchoolId = await schoolRepo.addSchool(
        zoneId: zId,
        name: 'Government High School (Samacheer)',
        udiseCode: '34020100102',
      );

      final classes = await studentRepo.getClassLevels();
      class6Id = classes.firstWhere((c) => c.name == 'Class 6').id;
      class7Id = classes.firstWhere((c) => c.name == 'Class 7').id;
      class8Id = classes.firstWhere((c) => c.name == 'Class 8').id;
    });

    test('1. Master Catalog: Add multi-class Samacheer Language book and verify configurations', () async {
      final bookId = await tbRepo.addTextbook(
        name: 'Tamil Language Textbook (Classes 6-8)',
        code: 'SAM_TAMIL_C68',
        syllabus: 'Samacheer',
        classLevelId: class6Id,
        subject: 'Tamil',
        medium: 'Tamil',
        rate: 80.0,
        totalStock: 5000,
        bookType: 'LANGUAGE',
        crossSyllabusAllowed: true,
        applicableClasses: 'Class 6, Class 7, Class 8',
        classLevelIds: [class6Id, class7Id, class8Id],
      );

      expect(bookId > 0, isTrue);

      final books = await tbRepo.getTextbooks();
      final book = books.firstWhere((b) => b.id == bookId);

      expect(book.isLanguage, isTrue);
      expect(book.isCrossSyllabusEligible, isTrue);
      expect(book.classList, containsAll(['Class 6', 'Class 7', 'Class 8']));

      final configs = await tbRepo.getTextbookConfigurations();
      final bookConfigs = configs.where((c) => c.textbookId == bookId).toList();

      expect(bookConfigs.length, equals(3));
      final configuredClassIds = bookConfigs.map((c) => c.classLevelId).toList();
      expect(configuredClassIds, containsAll([class6Id, class7Id, class8Id]));
    });

    test('2. Multi-Class Census Aggregation: Sum census across Class 6, 7, 8 in NCERT school', () async {
      // Seed Student Census for NCERT School:
      // Class 6: 25 Boys, 25 Girls = 50 students
      // Class 7: 20 Boys, 25 Girls = 45 students
      // Class 8: 30 Boys, 25 Girls = 55 students
      // Total across Class 6-8 = 150 students
      await studentRepo.saveStudentCountsMatrix(
        schoolId: ncertSchoolId,
        academicYearId: ayId,
        rows: [
          StudentCountRow(
            schoolId: ncertSchoolId,
            academicYearId: ayId,
            classLevelId: class6Id,
            className: 'Class 6',
            boysCount: 25,
            girlsCount: 25,
          ),
          StudentCountRow(
            schoolId: ncertSchoolId,
            academicYearId: ayId,
            classLevelId: class7Id,
            className: 'Class 7',
            boysCount: 20,
            girlsCount: 25,
          ),
          StudentCountRow(
            schoolId: ncertSchoolId,
            academicYearId: ayId,
            classLevelId: class8Id,
            className: 'Class 8',
            boysCount: 30,
            girlsCount: 25,
          ),
        ],
      );

      final books = await tbRepo.getTextbooks();
      final tamilBook = books.firstWhere((b) => b.code == 'SAM_TAMIL_C68');

      final censusDemand = await tbRepo.getSchoolCensusBeneficiariesForTextbook(
        schoolId: ncertSchoolId,
        academicYearId: ayId,
        textbookId: tamilBook.id,
      );

      expect(censusDemand['total_count'], equals(150));
      expect(censusDemand['sc_count'], equals(74));
      expect(censusDemand['oebc_count'], equals(76));
    });

    test('3. Cross-Syllabus Filter: NCERT catalog query retrieves NCERT books + Samacheer Language books', () async {
      // Add pure NCERT Mathematics book
      await tbRepo.addTextbook(
        name: 'NCERT Mathematics Class 6',
        code: 'NCERT_MATH_C6',
        syllabus: 'NCERT',
        classLevelId: class6Id,
        subject: 'Mathematics',
        medium: 'English',
        rate: 60.0,
        totalStock: 3000,
      );

      // Add pure Samacheer Social Science book (cross_syllabus_allowed = false)
      await tbRepo.addTextbook(
        name: 'Samacheer Social Science Class 6',
        code: 'SAM_SOC_C6',
        syllabus: 'Samacheer',
        classLevelId: class6Id,
        subject: 'Social Science',
        medium: 'Tamil',
        rate: 75.0,
        totalStock: 4000,
        bookType: 'GENERAL',
        crossSyllabusAllowed: false,
      );

      // Query for NCERT distribution screen
      final ncertScreenBooks = await tbRepo.getTextbooks(
        syllabusFilter: 'NCERT',
        includeCrossSyllabusForNcert: true,
      );

      final bookCodes = ncertScreenBooks.map((b) => b.code).toList();
      expect(bookCodes, contains('NCERT_MATH_C6'));
      expect(bookCodes, contains('SAM_TAMIL_C68')); // Allowed cross-syllabus
      expect(bookCodes, isNot(contains('SAM_SOC_C6'))); // Blocked regular Samacheer
    });

    test('4. Physical Distribution to NCERT school and Stock Deduction from Samacheer Inventory', () async {
      final allBooks = await tbRepo.getTextbooks();
      final tamilBook = allBooks.firstWhere((b) => b.code == 'SAM_TAMIL_C68');
      final mathBook = allBooks.firstWhere((b) => b.code == 'NCERT_MATH_C6');

      // Distribute 140 copies of Samacheer Tamil to NCERT School
      await tbRepo.saveTextbookDistribution(
        academicYearId: ayId,
        schoolId: ncertSchoolId,
        textbookId: tamilBook.id,
        scBeneficiaries: 75,
        oebcBeneficiaries: 75,
        oldStock: 10,
        distributedQuantity: 140, // 150 target - 10 old stock = 140 dispatched
        crossSyllabus: true,
      );

      // Distribute 50 copies of NCERT Math to NCERT School
      await tbRepo.saveTextbookDistribution(
        academicYearId: ayId,
        schoolId: ncertSchoolId,
        textbookId: mathBook.id,
        scBeneficiaries: 30,
        oebcBeneficiaries: 20,
        oldStock: 0,
        distributedQuantity: 50,
        crossSyllabus: false,
      );

      // Verify Warehouse Stock Summaries
      final stockSummaries = await tbRepo.getTextbookWarehouseStockSummary(ayId);

      final tamilStock = stockSummaries[tamilBook.id]!;
      expect(tamilStock['total_stock'], equals(5000));
      expect(tamilStock['distributed_qty'], equals(140));
      expect(tamilStock['available_stock'], equals(4860)); // 5000 - 140

      final mathStock = stockSummaries[mathBook.id]!;
      expect(mathStock['total_stock'], equals(3000));
      expect(mathStock['distributed_qty'], equals(50));
      expect(mathStock['available_stock'], equals(2950)); // 3000 - 50
    });

    test('5. Financial Routing & Budget Separation: Samacheer Scheme owns language cost, NCERT owns only NCERT cost', () async {
      // Calculate NCERT Syllabus Financial Summary
      final ncertFinancialSummary = await calcService.calculateTextbookSummary(
        academicYearId: ayId,
        syllabusFilter: 'NCERT',
      );

      // NCERT Math: 50 target * ₹60 = ₹3,000.00
      expect(ncertFinancialSummary.totalTargetQuantity, equals(50));
      expect(ncertFinancialSummary.totalTargetCost, equals(3000.0));
      expect(ncertFinancialSummary.totalDistributedQuantity, equals(50));
      expect(ncertFinancialSummary.totalDistributedCost, equals(3000.0));

      // Calculate Samacheer Syllabus Financial Summary
      final samacheerFinancialSummary = await calcService.calculateTextbookSummary(
        academicYearId: ayId,
        syllabusFilter: 'Samacheer',
      );

      // Samacheer Tamil: 150 target * ₹80 = ₹12,000.00 (Target Cost), 140 dist * ₹80 = ₹11,200.00
      expect(samacheerFinancialSummary.totalTargetQuantity, equals(150));
      expect(samacheerFinancialSummary.totalTargetCost, equals(12000.0));
      expect(samacheerFinancialSummary.totalDistributedQuantity, equals(140));
      expect(samacheerFinancialSummary.totalDistributedCost, equals(11200.0));
    });

    test('6. Distribution Retrieval: NCERT screen retrieves both NCERT and Cross-Syllabus Language distributions', () async {
      final ncertDists = await tbRepo.getTextbookDistributions(
        academicYearId: ayId,
        syllabusFilter: 'NCERT',
        includeCrossSyllabusForNcert: true,
      );

      expect(ncertDists.length, equals(2));
      final names = ncertDists.map((d) => d.textbookName).toList();
      expect(names, contains('NCERT Mathematics Class 6'));
      expect(names, contains('Tamil Language Textbook (Classes 6-8)'));

      final tamilDist = ncertDists.firstWhere((d) => d.textbookName == 'Tamil Language Textbook (Classes 6-8)');
      expect(tamilDist.crossSyllabus, isTrue);
      expect(tamilDist.syllabus, equals('Samacheer'));
      expect(tamilDist.schoolName, contains('NCERT'));
    });
  });
}
