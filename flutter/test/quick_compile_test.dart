import 'package:flutter_test/flutter_test.dart';
import 'package:dse_procurement/services/excel_service.dart';
import 'package:dse_procurement/services/report_service.dart';
import 'package:dse_procurement/models/school_wise_pieces_requirement_model.dart';
import 'package:dse_procurement/repositories/warehouse_stock_repository.dart';
import 'package:dse_procurement/repositories/notebook_repository.dart';
import 'package:dse_procurement/repositories/textbook_repository.dart';
import 'package:dse_procurement/screens/uniforms/uniform_stock_screen.dart';
import 'package:dse_procurement/screens/notebooks/notebook_stock_screen.dart';
import 'package:dse_procurement/screens/notebooks/notebook_master_screen.dart';
import 'package:dse_procurement/screens/textbooks/textbook_master_screen.dart';
import 'package:dse_procurement/screens/textbooks/ncert/ncert_stock_screen.dart';
import 'package:dse_procurement/screens/textbooks/samacheer/samacheer_stock_screen.dart';
import 'package:dse_procurement/screens/reports/item_wise_indent_screen.dart';
import 'package:dse_procurement/screens/reports/reports_screen.dart';
import 'package:dse_procurement/models/item_wise_indent_model.dart';
import 'package:dse_procurement/database/database_helper.dart';

void main() {
  test('compile check', () {
    expect(ExcelService, isNotNull);
    expect(ReportService, isNotNull);
    expect(WarehouseStockRepository, isNotNull);
    expect(NotebookRepository, isNotNull);
    expect(TextbookRepository, isNotNull);
    expect(DatabaseHelper, isNotNull);
    expect(ItemWiseIndentScreen, isNotNull);
    expect(ReportsScreen, isNotNull);
  });
}


