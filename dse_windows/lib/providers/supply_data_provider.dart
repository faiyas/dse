import 'package:flutter/foundation.dart';
import '../core/database/database_helper.dart';

class ClassLevel {
  final int? id;
  final String name;
  final String code;
  final int orderIdx;

  ClassLevel({this.id, required this.name, required this.code, required this.orderIdx});

  factory ClassLevel.fromMap(Map<String, dynamic> map) {
    return ClassLevel(
      id: map['id'],
      name: map['name'],
      code: map['code'],
      orderIdx: map['order_idx'],
    );
  }
}

class Textbook {
  final int? id;
  final String name;
  final String code;
  final String subject;
  final int classLevelId;
  final String curriculum;
  final double rate;
  final int oldStock;

  Textbook({
    this.id,
    required this.name,
    required this.code,
    required this.subject,
    required this.classLevelId,
    required this.curriculum,
    required this.rate,
    required this.oldStock,
  });

  factory Textbook.fromMap(Map<String, dynamic> map) {
    return Textbook(
      id: map['id'],
      name: map['name'],
      code: map['code'],
      subject: map['subject'],
      classLevelId: map['class_level_id'],
      curriculum: map['curriculum'],
      rate: map['rate'] ?? 0.0,
      oldStock: map['old_stock'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'code': code,
      'subject': subject,
      'class_level_id': classLevelId,
      'curriculum': curriculum,
      'rate': rate,
      'old_stock': oldStock,
    };
  }
}

class NotebookItem {
  final int? id;
  final String name;
  final int pages;
  final String notebookType;
  final double cost;
  final int oldStock;

  NotebookItem({
    this.id,
    required this.name,
    required this.pages,
    required this.notebookType,
    required this.cost,
    required this.oldStock,
  });

  factory NotebookItem.fromMap(Map<String, dynamic> map) {
    return NotebookItem(
      id: map['id'],
      name: map['name'],
      pages: map['pages'],
      notebookType: map['notebook_type'],
      cost: map['cost'] ?? 0.0,
      oldStock: map['old_stock'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'pages': pages,
      'notebook_type': notebookType,
      'cost': cost,
      'old_stock': oldStock,
    };
  }
}

class UniformItem {
  final int? id;
  final String name;
  final int genderTypeId;
  final int statusId;

  UniformItem({
    this.id,
    required this.name,
    required this.genderTypeId,
    required this.statusId,
  });

  factory UniformItem.fromMap(Map<String, dynamic> map) {
    return UniformItem(
      id: map['id'],
      name: map['name'],
      genderTypeId: map['gender_type_id'],
      statusId: map['status_id'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'gender_type_id': genderTypeId,
      'status_id': statusId,
    };
  }
}

class UniformConfiguration {
  final int? id;
  final int classLevelId;
  final int genderId;
  final int itemId;
  final double meter;

  UniformConfiguration({
    this.id,
    required this.classLevelId,
    required this.genderId,
    required this.itemId,
    required this.meter,
  });

  factory UniformConfiguration.fromMap(Map<String, dynamic> map) {
    return UniformConfiguration(
      id: map['id'],
      classLevelId: map['class_level_id'],
      genderId: map['gender_id'],
      itemId: map['item_id'],
      meter: map['meter'] ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'class_level_id': classLevelId,
      'gender_id': genderId,
      'item_id': itemId,
      'meter': meter,
    };
  }
}

class NotebookConfiguration {
  final int? id;
  final int classLevelId;
  final int notebookItemId;
  final String curriculum;
  final int quantity;

  NotebookConfiguration({
    this.id,
    required this.classLevelId,
    required this.notebookItemId,
    required this.curriculum,
    required this.quantity,
  });

  factory NotebookConfiguration.fromMap(Map<String, dynamic> map) {
    return NotebookConfiguration(
      id: map['id'],
      classLevelId: map['class_level_id'],
      notebookItemId: map['notebook_item_id'],
      curriculum: map['curriculum'],
      quantity: map['quantity'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'class_level_id': classLevelId,
      'notebook_item_id': notebookItemId,
      'curriculum': curriculum,
      'quantity': quantity,
    };
  }
}

class TailoringCost {
  final int? id;
  final int classLevelId;
  final int genderId;
  final int itemId;
  final int academicYearId;
  final double cost;

  TailoringCost({
    this.id,
    required this.classLevelId,
    required this.genderId,
    required this.itemId,
    required this.academicYearId,
    required this.cost,
  });

  factory TailoringCost.fromMap(Map<String, dynamic> map) {
    return TailoringCost(
      id: map['id'],
      classLevelId: map['class_level_id'],
      genderId: map['gender_id'],
      itemId: map['item_id'],
      academicYearId: map['academic_year_id'],
      cost: map['cost'] ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'class_level_id': classLevelId,
      'gender_id': genderId,
      'item_id': itemId,
      'academic_year_id': academicYearId,
      'cost': cost,
    };
  }
}

class SupplyDataProvider with ChangeNotifier {
  List<Textbook> _textbooks = [];
  List<NotebookItem> _notebooks = [];
  List<UniformItem> _uniforms = [];
  List<ClassLevel> _classLevels = [];
  
  List<UniformConfiguration> _uniformConfigs = [];
  List<NotebookConfiguration> _notebookConfigs = [];
  List<TailoringCost> _tailoringCosts = [];
  
  // Required lookup data
  List<Map<String, dynamic>> _genders = [];
  List<Map<String, dynamic>> _statuses = [];

  bool _isLoading = false;

  List<Textbook> get textbooks => _textbooks;
  List<NotebookItem> get notebooks => _notebooks;
  List<UniformItem> get uniforms => _uniforms;
  List<ClassLevel> get classLevels => _classLevels;
  
  List<UniformConfiguration> get uniformConfigs => _uniformConfigs;
  List<NotebookConfiguration> get notebookConfigs => _notebookConfigs;
  List<TailoringCost> get tailoringCosts => _tailoringCosts;
  
  List<Map<String, dynamic>> get genders => _genders;
  List<Map<String, dynamic>> get statuses => _statuses;
  bool get isLoading => _isLoading;

  Future<void> loadClassLevels() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('ClassLevel', orderBy: 'order_idx ASC');
      _classLevels = result.map((map) => ClassLevel.fromMap(map)).toList();
      
      _genders = await db.query('Gender');
      _statuses = await db.query('Status');
      
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading lookup data: \$e');
    }
  }

  Future<void> loadTextbooks() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('Textbook', orderBy: 'name ASC');
      _textbooks = result.map((map) => Textbook.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading textbooks: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveTextbook(Textbook textbook) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (textbook.id != null) {
        await db.update('Textbook', textbook.toMap(), where: 'id = ?', whereArgs: [textbook.id]);
      } else {
        final map = textbook.toMap();
        map.remove('id');
        await db.insert('Textbook', map);
      }
      await loadTextbooks();
    } catch (e) {
      debugPrint('Error saving textbook: \$e');
    }
  }

  Future<void> deleteTextbook(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('Textbook', where: 'id = ?', whereArgs: [id]);
      await loadTextbooks();
    } catch (e) {
      debugPrint('Error deleting textbook: \$e');
    }
  }

  // Notebook Methods
  Future<void> loadNotebooks() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('NotebookItem', orderBy: 'name ASC');
      _notebooks = result.map((map) => NotebookItem.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading notebooks: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveNotebook(NotebookItem notebook) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (notebook.id != null) {
        await db.update('NotebookItem', notebook.toMap(), where: 'id = ?', whereArgs: [notebook.id]);
      } else {
        final map = notebook.toMap();
        map.remove('id');
        await db.insert('NotebookItem', map);
      }
      await loadNotebooks();
    } catch (e) {
      debugPrint('Error saving notebook: \$e');
    }
  }

  Future<void> deleteNotebook(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('NotebookItem', where: 'id = ?', whereArgs: [id]);
      await loadNotebooks();
    } catch (e) {
      debugPrint('Error deleting notebook: \$e');
    }
  }

  // Uniform Methods
  Future<void> loadUniforms() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('UniformItem', orderBy: 'name ASC');
      _uniforms = result.map((map) => UniformItem.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading uniforms: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveUniform(UniformItem uniform) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (uniform.id != null) {
        await db.update('UniformItem', uniform.toMap(), where: 'id = ?', whereArgs: [uniform.id]);
      } else {
        final map = uniform.toMap();
        map.remove('id');
        await db.insert('UniformItem', map);
      }
      await loadUniforms();
    } catch (e) {
      debugPrint('Error saving uniform: \$e');
    }
  }

  Future<void> deleteUniform(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('UniformItem', where: 'id = ?', whereArgs: [id]);
      await loadUniforms();
    } catch (e) {
      debugPrint('Error deleting uniform: \$e');
    }
  }

  // Uniform Configuration Methods
  Future<void> loadUniformConfigs() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('UniformConfiguration');
      _uniformConfigs = result.map((map) => UniformConfiguration.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading uniform configs: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveUniformConfig(UniformConfiguration config) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (config.id != null) {
        await db.update('UniformConfiguration', config.toMap(), where: 'id = ?', whereArgs: [config.id]);
      } else {
        final map = config.toMap();
        map.remove('id');
        await db.insert('UniformConfiguration', map);
      }
      await loadUniformConfigs();
    } catch (e) {
      debugPrint('Error saving uniform config: \$e');
    }
  }

  Future<void> deleteUniformConfig(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('UniformConfiguration', where: 'id = ?', whereArgs: [id]);
      await loadUniformConfigs();
    } catch (e) {
      debugPrint('Error deleting uniform config: \$e');
    }
  }

  // Notebook Configuration Methods
  Future<void> loadNotebookConfigs() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('NotebookConfiguration');
      _notebookConfigs = result.map((map) => NotebookConfiguration.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading notebook configs: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveNotebookConfig(NotebookConfiguration config) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (config.id != null) {
        await db.update('NotebookConfiguration', config.toMap(), where: 'id = ?', whereArgs: [config.id]);
      } else {
        final map = config.toMap();
        map.remove('id');
        await db.insert('NotebookConfiguration', map);
      }
      await loadNotebookConfigs();
    } catch (e) {
      debugPrint('Error saving notebook config: \$e');
    }
  }

  Future<void> deleteNotebookConfig(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('NotebookConfiguration', where: 'id = ?', whereArgs: [id]);
      await loadNotebookConfigs();
    } catch (e) {
      debugPrint('Error deleting notebook config: \$e');
    }
  }

  // Tailoring Cost Methods
  Future<void> loadTailoringCosts() async {
    _isLoading = true;
    notifyListeners();

    try {
      final db = await DatabaseHelper.instance.database;
      final result = await db.query('TailoringCost');
      _tailoringCosts = result.map((map) => TailoringCost.fromMap(map)).toList();
    } catch (e) {
      debugPrint('Error loading tailoring costs: \$e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveTailoringCost(TailoringCost cost) async {
    try {
      final db = await DatabaseHelper.instance.database;
      if (cost.id != null) {
        await db.update('TailoringCost', cost.toMap(), where: 'id = ?', whereArgs: [cost.id]);
      } else {
        final map = cost.toMap();
        map.remove('id');
        await db.insert('TailoringCost', map);
      }
      await loadTailoringCosts();
    } catch (e) {
      debugPrint('Error saving tailoring cost: \$e');
    }
  }

  Future<void> deleteTailoringCost(int id) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.delete('TailoringCost', where: 'id = ?', whereArgs: [id]);
      await loadTailoringCosts();
    } catch (e) {
      debugPrint('Error deleting tailoring cost: \$e');
    }
  }
}
