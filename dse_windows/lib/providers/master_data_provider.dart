import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

class Region {
  final int? id;
  final String name;
  final String code;
  final String? description;

  Region({this.id, required this.name, required this.code, this.description});

  factory Region.fromMap(Map<String, dynamic> map) {
    return Region(
      id: map['id'],
      name: map['name'],
      code: map['code'],
      description: map['description'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'code': code,
      'description': description,
    };
  }
}

class Zone {
  final int? id;
  final String name;
  final String code;
  final int regionId;
  final String? headName;
  final String? mobileNumber;

  Zone({this.id, required this.name, required this.code, required this.regionId, this.headName, this.mobileNumber});

  factory Zone.fromMap(Map<String, dynamic> map) {
    return Zone(
      id: map['id'],
      name: map['name'],
      code: map['code'],
      regionId: map['region_id'],
      headName: map['head_name'],
      mobileNumber: map['mobile_number'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'code': code,
      'region_id': regionId,
      'head_name': headName,
      'mobile_number': mobileNumber,
    };
  }
}

class School {
  final int? id;
  final String name;
  final String udiseCode;
  final int zoneId;
  final String schoolType;
  final String? village;
  final String? address;

  School({
    this.id,
    required this.name,
    required this.udiseCode,
    required this.zoneId,
    required this.schoolType,
    this.village,
    this.address,
  });

  factory School.fromMap(Map<String, dynamic> map) {
    return School(
      id: map['id'],
      name: map['name'],
      udiseCode: map['udise_code'],
      zoneId: map['zone_id'],
      schoolType: map['school_type'],
      village: map['village'],
      address: map['address'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'udise_code': udiseCode,
      'zone_id': zoneId,
      'school_type': schoolType,
      'village': village,
      'address': address,
    };
  }
}

class GlobalBudget {
  final int? id;
  final int academicYearId;
  final double uniformBudget;
  final double ncertBooksBudget;
  final double samacheerBooksBudget;
  final double ncertNotesBudget;
  final double samacheerNotesBudget;

  GlobalBudget({
    this.id,
    required this.academicYearId,
    required this.uniformBudget,
    required this.ncertBooksBudget,
    required this.samacheerBooksBudget,
    required this.ncertNotesBudget,
    required this.samacheerNotesBudget,
  });

  factory GlobalBudget.fromMap(Map<String, dynamic> map) {
    return GlobalBudget(
      id: map['id'],
      academicYearId: map['academic_year_id'],
      uniformBudget: map['uniform_budget'],
      ncertBooksBudget: map['ncert_books_budget'],
      samacheerBooksBudget: map['samacheer_books_budget'],
      ncertNotesBudget: map['ncert_notes_budget'],
      samacheerNotesBudget: map['samacheer_notes_budget'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'academic_year_id': academicYearId,
      'uniform_budget': uniformBudget,
      'ncert_books_budget': ncertBooksBudget,
      'samacheer_books_budget': samacheerBooksBudget,
      'ncert_notes_budget': ncertNotesBudget,
      'samacheer_notes_budget': samacheerNotesBudget,
    };
  }
}

class MasterDataProvider with ChangeNotifier {
  List<Region> _regions = [];
  List<Zone> _zones = [];
  List<School> _schools = [];
  List<GlobalBudget> _budgets = [];
  bool _isLoading = false;

  List<Region> get regions => _regions;
  List<Zone> get zones => _zones;
  List<School> get schools => _schools;
  List<GlobalBudget> get budgets => _budgets;
  bool get isLoading => _isLoading;

  Future<void> loadRegions() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('Region', orderBy: 'name ASC');
      _regions = result.map((map) => Region.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading regions: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addRegion(Region region) async {
    try {
      final db = await DatabaseHelper.instance.database;
      final map = region.toMap();
      map.remove('id'); // DB auto increments
      await db.insert('Region', map);
      await loadRegions();
    } catch (e) {
      debugPrint('Error adding region: \$e');
    }
  }

  Future<void> updateRegion(Region region) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.update(
        'Region',
        region.toMap(),
        where: 'id = ?',
        whereArgs: [region.id],
      );
      await loadRegions();
    } catch (e) {
      debugPrint('Error updating region: \$e');
    }
  }

  Future<void> deleteRegion(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete(
        'Region',
        where: 'id = ?',
        whereArgs: [id],
      );
      await loadRegions();
    } catch (e) {
      debugPrint('Error deleting region: \$e');
    }
  }

  // Zone Methods
  Future<void> loadZones() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('Zone', orderBy: 'name ASC');
      _zones = result.map((map) => Zone.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading zones: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addZone(Zone zone) async {
    try {
      final db = await DatabaseHelper.instance.database;
      final map = zone.toMap();
      map.remove('id'); 
      await db.insert('Zone', map);
      await loadZones();
    } catch (e) {
      debugPrint('Error adding zone: \$e');
    }
  }

  Future<void> updateZone(Zone zone) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.update(
        'Zone',
        zone.toMap(),
        where: 'id = ?',
        whereArgs: [zone.id],
      );
      await loadZones();
    } catch (e) {
      debugPrint('Error updating zone: \$e');
    }
  }

  Future<void> deleteZone(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete(
        'Zone',
        where: 'id = ?',
        whereArgs: [id],
      );
      await loadZones();
    } catch (e) {
      debugPrint('Error deleting zone: \$e');
    }
  }

  // School Methods
  Future<void> loadSchools() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('School', orderBy: 'name ASC');
      _schools = result.map((map) => School.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading schools: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addSchool(School school) async {
    try {
      final db = await DatabaseHelper.instance.database;
      final map = school.toMap();
      map.remove('id'); 
      await db.insert('School', map);
      await loadSchools();
    } catch (e) {
      debugPrint('Error adding school: \$e');
    }
  }

  Future<void> updateSchool(School school) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.update(
        'School',
        school.toMap(),
        where: 'id = ?',
        whereArgs: [school.id],
      );
      await loadSchools();
    } catch (e) {
      debugPrint('Error updating school: \$e');
    }
  }

  Future<void> deleteSchool(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete(
        'School',
        where: 'id = ?',
        whereArgs: [id],
      );
      await loadSchools();
    } catch (e) {
      debugPrint('Error deleting school: \$e');
    }
  }

  // Budget Methods
  Future<void> loadBudgets() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('GlobalBudget');
      _budgets = result.map((map) => GlobalBudget.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading budgets: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveBudget(GlobalBudget budget) async {
    try {
      final db = await DatabaseHelper.instance.database;
      
      if (budget.id != null) {
        // Update existing
        await db.update(
          'GlobalBudget',
          budget.toMap(),
          where: 'id = ?',
          whereArgs: [budget.id],
        );
      } else {
        // Insert new
        final map = budget.toMap();
        map.remove('id');
        await db.insert('GlobalBudget', map);
      }
      
      await loadBudgets();
    } catch (e) {
      debugPrint('Error saving budget: \$e');
    }
  }
}
