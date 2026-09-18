import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import 'excel_service.dart';

class StatisticMetricItem {
  final String label;
  final String value;
  final String? subtitle;

  const StatisticMetricItem({
    required this.label,
    required this.value,
    this.subtitle,
  });
}

class StatisticsPrintPayload {
  final String title;
  final String subtitle;
  final String academicYearName;
  final String modeName; // 'Actual Sanction' or 'Expected Estimation'
  final List<StatisticMetricItem> kpis;
  final List<String> tableHeaders;
  final List<List<String>> tableRows;
  final List<String>? grandTotalRow;
  final String? notes;
  final Uint8List? chartImageBytes;
  final String? chartImageBase64;

  const StatisticsPrintPayload({
    required this.title,
    required this.subtitle,
    required this.academicYearName,
    this.modeName = 'Operational Mode',
    this.kpis = const [],
    required this.tableHeaders,
    required this.tableRows,
    this.grandTotalRow,
    this.notes,
    this.chartImageBytes,
    this.chartImageBase64,
  });
}

class StatisticsPrintService {
  static final NumberFormat _currencyFmt = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _numFmt = NumberFormat.decimalPattern('en_IN');

  static String formatCurrency(num amount) => _currencyFmt.format(amount);
  static String formatNumber(num number) => _numFmt.format(number);

  /// Generates a print-ready HTML document with embedded CSS print styles and auto-print trigger
  static String generatePrintableHtml(StatisticsPrintPayload payload) {
    final nowStr = DateFormat('dd-MMM-yyyy hh:mm a').format(DateTime.now());

    final kpiCardsHtml = payload.kpis.map((kpi) {
      return '''
      <div class="kpi-card">
        <div class="kpi-label">${kpi.label}</div>
        <div class="kpi-value">${kpi.value}</div>
        ${kpi.subtitle != null ? '<div class="kpi-sub">${kpi.subtitle}</div>' : ''}
      </div>
      ''';
    }).join('\n');

    final chartImageHtml = (payload.chartImageBytes != null || payload.chartImageBase64 != null)
        ? '''
        <div class="chart-visual-box" style="text-align: center; margin: 18px 0 22px 0; page-break-inside: avoid;">
          <img src="data:image/png;base64,${payload.chartImageBase64 ?? base64Encode(payload.chartImageBytes!)}" style="max-width: 95%; max-height: 420px; border: 1px solid #cbd5e1; border-radius: 8px; box-shadow: 0 4px 6px -1px rgba(0,0,0,0.08);" />
        </div>
        '''
        : '';

    final int colCount = payload.tableHeaders.length;
    final bool isWideTable = colCount >= 20;
    final bool isMediumTable = colCount >= 12 && colCount < 20;
    final String tableFontSize = isWideTable ? '6.8pt' : (isMediumTable ? '8pt' : '9.5pt');
    final String cellPadding = isWideTable ? '2px 3px' : (isMediumTable ? '4px 6px' : '6px 8px');
    final String pageMargin = isWideTable ? '6mm 8mm' : '10mm 12mm';

    final theadHtml;
    if (colCount == 30) {
      theadHtml = '''
      <tr style="background:#1e3a8a; color:#ffffff; font-size:7pt; text-align:center;">
        <th rowspan="2" style="vertical-align:middle; text-align:center; min-width:24px;">Std</th>
        <th rowspan="2" style="vertical-align:middle; min-width:55px; text-align:left;">Code</th>
        <th rowspan="2" style="vertical-align:middle; min-width:130px; text-align:left;">Title / Specification</th>
        <th rowspan="2" style="vertical-align:middle; text-align:right; min-width:32px;">Rate (₹)</th>
        <th colspan="6" style="text-align:center; background:#1e3a8a; border-left:1.5px solid #fff; border-right:1.5px solid #fff;">PUDUCHERRY</th>
        <th colspan="6" style="text-align:center; background:#1e40af; border-right:1.5px solid #fff;">KARAIKAL</th>
        <th colspan="6" style="text-align:center; background:#1d4ed8; border-right:1.5px solid #fff;">MAHE</th>
        <th colspan="6" style="text-align:center; background:#2563eb; border-right:1.5px solid #fff;">YANAM</th>
        <th colspan="2" style="text-align:center; background:#0f172a; border-left:2px solid #fff;">TOTAL</th>
      </tr>
      <tr style="background:#334155; color:#ffffff; font-size:6.2pt; text-align:center;">
        <th>Actual</th><th>Stock</th><th>Net</th><th>Addl</th><th>Total</th><th>Cost (₹)</th>
        <th>Actual</th><th>Stock</th><th>Net</th><th>Addl</th><th>Total</th><th>Cost (₹)</th>
        <th>Actual</th><th>Stock</th><th>Net</th><th>Addl</th><th>Total</th><th>Cost (₹)</th>
        <th>Actual</th><th>Stock</th><th>Net</th><th>Addl</th><th>Total</th><th>Cost (₹)</th>
        <th>Total Copies</th><th>Total Cost (₹)</th>
      </tr>
      ''';
    } else {
      theadHtml = '<tr>' + payload.tableHeaders.map((h) => '<th>$h</th>').join('') + '</tr>';
    }

    final tbodyHtml = payload.tableRows.map((row) {
      final firstCell = row.isNotEmpty ? row.first.trim() : '';
      final isCategoryHeader = firstCell.startsWith('===');
      final isTotalRow = firstCell.toLowerCase().contains('total') || firstCell.toLowerCase().contains('grand');

      final cells = row.asMap().entries.map((entry) {
        final idx = entry.key;
        final cell = entry.value;
        final isNum = double.tryParse(cell.replaceAll(',', '').replaceAll('₹', '').trim()) != null;
        final align = (idx > 0 && isNum) ? 'right' : 'left';
        final weight = (isTotalRow || isCategoryHeader) ? 'bold' : 'normal';
        return '<td style="text-align: $align; font-weight: $weight;">$cell</td>';
      }).join('');

      if (isTotalRow) {
        return '<tr class="total-row" style="background:#fef3c7; font-weight:bold; color:#0f172a; border-top:2px solid #0f172a; border-bottom:2px solid #0f172a;">$cells</tr>';
      } else if (isCategoryHeader) {
        return '<tr style="background:#e0e7ff; font-weight:bold; color:#1e1b4b;">$cells</tr>';
      }
      return '<tr>$cells</tr>';
    }).join('\n');

    String tfootHtml = '';
    if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
      final footCells = payload.grandTotalRow!.asMap().entries.map((entry) {
        final idx = entry.key;
        final cell = entry.value;
        final isNum = double.tryParse(cell.replaceAll(',', '').replaceAll('₹', '').trim()) != null;
        final align = (idx > 0 && isNum) ? 'right' : 'left';
        return '<td style="text-align: $align; font-weight: bold;">$cell</td>';
      }).join('');
      tfootHtml = '<tfoot><tr class="total-row" style="background:#fef3c7; font-weight:bold; border-top:2px solid #0f172a; border-bottom:2px solid #0f172a;">$footCells</tr></tfoot>';
    }

    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>${payload.title} - Directorate of School Education</title>
  <style>
    @page {
      size: A4 landscape;
      margin: $pageMargin;
    }
    body {
      font-family: 'Segoe UI', -apple-system, Arial, sans-serif;
      color: #1e293b;
      margin: 0;
      padding: ${isWideTable ? '10px' : '20px'};
      background: #ffffff;
      font-size: ${isWideTable ? '8pt' : '10pt'};
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    .header-container {
      text-align: center;
      border-bottom: 2px solid #1e3a8a;
      padding-bottom: 8px;
      margin-bottom: 12px;
    }
    .gov-title {
      font-size: ${isWideTable ? '12pt' : '14pt'};
      font-weight: 900;
      color: #0f172a;
      letter-spacing: 0.8px;
      text-transform: uppercase;
      margin: 0 0 2px 0;
    }
    .sub-title {
      font-size: ${isWideTable ? '9.5pt' : '11pt'};
      color: #1e3a8a;
      font-weight: 700;
      margin: 0 0 2px 0;
    }
    .meta-bar {
      display: flex;
      justify-content: space-between;
      font-size: ${isWideTable ? '7.5pt' : '8.5pt'};
      color: #475569;
      margin-top: 4px;
      padding-top: 4px;
      border-top: 0.5px solid #e2e8f0;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-bottom: 14px;
      font-size: $tableFontSize;
      page-break-inside: auto;
    }
    thead {
      display: table-header-group;
    }
    tr {
      page-break-inside: avoid;
      page-break-after: auto;
    }
    th {
      background-color: #1e3a8a;
      color: #ffffff;
      font-weight: bold;
      text-align: left;
      padding: $cellPadding;
      border: 0.8px solid #94a3b8;
      font-size: $tableFontSize;
    }
    td {
      padding: $cellPadding;
      border: 0.8px solid #cbd5e1;
    }
    tr:nth-child(even) {
      background-color: #f8fafc;
    }
    .total-row {
      background-color: #fef3c7 !important;
      font-weight: bold;
    }
    .kpi-card {
      flex: 1;
      min-width: 140px;
      background: #f8fafc;
      border: 1px solid #cbd5e1;
      border-radius: 6px;
      padding: 8px 12px;
      box-sizing: border-box;
    }
    .kpi-label {
      font-size: 7.5pt;
      color: #64748b;
      font-weight: 600;
      text-transform: uppercase;
      margin-bottom: 2px;
    }
    .kpi-value {
      font-size: 13pt;
      font-weight: 800;
      color: #0f172a;
    }
    .kpi-sub {
      font-size: 7pt;
      color: #94a3b8;
      margin-top: 2px;
    }
    .notes-box {
      font-size: 9pt;
      color: #475569;
      background: #f1f5f9;
      padding: 10px;
      border-radius: 4px;
      border-left: 3px solid #3b82f6;
      margin-top: 16px;
    }
    .signatory-section {
      margin-top: 36px;
      display: flex;
      justify-content: space-between;
      font-size: 9pt;
      font-weight: 600;
      color: #1e293b;
      page-break-inside: avoid;
    }
    .footer {
      margin-top: 24px;
      display: flex;
      justify-content: space-between;
      font-size: 8.5pt;
      color: #64748b;
      padding-top: 10px;
      border-top: 1px dashed #cbd5e1;
      page-break-inside: avoid;
    }
    @media print {
      body {
        padding: 0;
      }
      .no-print {
        display: none !important;
      }
      .chart-visual-box {
        page-break-inside: avoid;
      }
    }
  </style>
  <script>
    window.onload = function() {
      // Auto open print dialogue
      window.print();
    };
  </script>
</head>
<body>
  <div class="header-container">
    <div class="gov-title">Directorate of School Education, Puducherry</div>
    <div class="sub-title">${payload.title}</div>
    <div class="meta-bar">
      <span><strong>Academic Session:</strong> ${payload.academicYearName}</span>
      <span><strong>Data Mode:</strong> ${payload.modeName}</span>
      <span><strong>Generated On:</strong> $nowStr</span>
    </div>
  </div>

  ${payload.kpis.isNotEmpty ? '<div class="kpis-container" style="display: flex; gap: 12px; margin-bottom: 16px; flex-wrap: wrap;">' + kpiCardsHtml + '</div>' : ''}

  $chartImageHtml

  <table>
    <thead>
      <tr>$theadHtml</tr>
    </thead>
    <tbody>
      $tbodyHtml
    </tbody>
    $tfootHtml
  </table>

  ${payload.notes != null && payload.notes!.isNotEmpty ? '<div class="notes-box"><strong>Notes & Remarks:</strong> ${payload.notes}</div>' : ''}

  <div class="signatory-section">
    <div>Prepared By (Section Officer)</div>
    <div>Verified By (Superintendent)</div>
    <div>Director of School Education</div>
  </div>

  <div class="footer">
    <span>DSE Statutory Procurement & Supply MIS System • Government of Puducherry</span>
    <span>Page 1 of 1</span>
  </div>
</body>
</html>
    ''';
  }

  /// Opens the printable HTML document directly in system default browser / print preview
  static Future<String> printStatisticsHtml(
    BuildContext context,
    StatisticsPrintPayload payload,
  ) async {
    try {
      final htmlContent = generatePrintableHtml(payload);
      final tempDir = Directory.systemTemp.createTempSync('dse_stat_print_');
      final safeTitle = payload.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filePath = '${tempDir.path}${Platform.pathSeparator}${safeTitle}_${payload.academicYearName.replaceAll("-", "_")}.html';

      final file = File(filePath);
      await file.writeAsString(htmlContent);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.print, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Opening Print Preview for: ${payload.title}'),
                ),
                TextButton(
                  onPressed: () => ExcelService.openFileWithSystemDefault(filePath),
                  child: const Text('RE-OPEN', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            backgroundColor: AppTheme.primaryNavy,
            duration: const Duration(seconds: 4),
          ),
        );
      }

      await ExcelService.openFileWithSystemDefault(filePath);
      return filePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Generates clean structured plain-text / Markdown summary for sharing via email, WhatsApp, notes
  static String generateShareableText(StatisticsPrintPayload payload) {
    final buffer = StringBuffer();
    final nowStr = DateFormat('dd-MMM-yyyy hh:mm a').format(DateTime.now());

    buffer.writeln('====================================================');
    buffer.writeln('🏛️ DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY');
    buffer.writeln('📊 ${payload.title.toUpperCase()}');
    buffer.writeln('📅 Session: ${payload.academicYearName} | Mode: ${payload.modeName}');
    buffer.writeln('⏱️ Generated: $nowStr');
    buffer.writeln('====================================================\n');

    if (payload.kpis.isNotEmpty) {
      buffer.writeln('📌 KEY PERFORMANCE INDICATORS & TOTALS:');
      for (var kpi in payload.kpis) {
        buffer.writeln('  • ${kpi.label}: ${kpi.value}${kpi.subtitle != null ? " (${kpi.subtitle})" : ""}');
      }
      buffer.writeln();
    }

    buffer.writeln('📋 DETAILED BREAKDOWN TABLE:');
    buffer.writeln(payload.tableHeaders.join(' | '));
    buffer.writeln(List.filled(payload.tableHeaders.length, '---').join(' | '));

    for (var row in payload.tableRows) {
      buffer.writeln(row.join(' | '));
    }

    if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
      buffer.writeln(List.filled(payload.tableHeaders.length, '===').join(' | '));
      buffer.writeln(payload.grandTotalRow!.join(' | '));
    }

    if (payload.notes != null && payload.notes!.isNotEmpty) {
      buffer.writeln('\n📝 Notes & Remarks: ${payload.notes}');
    }

    buffer.writeln('\n---\nOfficial MIS Report Generated by DSE Procurement System');
    return buffer.toString();
  }

  /// Copies formatted statistics to Clipboard for instant sharing
  static Future<void> shareStatisticsToClipboard(
    BuildContext context,
    StatisticsPrintPayload payload,
  ) async {
    final text = generateShareableText(payload);
    await Clipboard.setData(ClipboardData(text: text));

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${payload.title} statistics copied to clipboard! Ready to share.'),
              ),
            ],
          ),
          backgroundColor: AppTheme.successGreen,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Exports statistics as a clean CSV file
  /// Generates formatted CSV string from payload
  static String generateCsv(StatisticsPrintPayload payload) {
    final buffer = StringBuffer();
    buffer.writeln('"DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY"');
    buffer.writeln('"${payload.title}"');
    buffer.writeln('"Session: ${payload.academicYearName}","Mode: ${payload.modeName}"');
    buffer.writeln('');

    if (payload.kpis.isNotEmpty) {
      buffer.writeln('"KEY INDICATORS"');
      for (var kpi in payload.kpis) {
        buffer.writeln('"${kpi.label}","${kpi.value}"');
      }
      buffer.writeln('');
    }

    buffer.writeln(payload.tableHeaders.map((h) => '"$h"').join(','));
    for (var row in payload.tableRows) {
      buffer.writeln(row.map((cell) => '"${cell.replaceAll('"', '""')}"').join(','));
    }

    if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
      buffer.writeln(payload.grandTotalRow!.map((cell) => '"${cell.replaceAll('"', '""')}"').join(','));
    }

    return buffer.toString();
  }

  /// Exports table statistics as CSV (.csv) file
  static Future<String> exportStatisticsCsv(
    BuildContext context,
    StatisticsPrintPayload payload,
  ) async {
    try {
      final csvContent = generateCsv(payload);
      final tempDir = Directory.systemTemp.createTempSync('dse_stat_csv_');
      final safeTitle = payload.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filePath = '${tempDir.path}${Platform.pathSeparator}${safeTitle}_${payload.academicYearName.replaceAll("-", "_")}.csv';

      final file = File(filePath);
      await file.writeAsString(csvContent);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Statistics CSV exported:\n$filePath'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN FILE',
              textColor: Colors.white,
              onPressed: () => ExcelService.openFileWithSystemDefault(filePath),
            ),
          ),
        );
      }

      return filePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV Export Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Generates and saves Excel (.xlsx) workbook directly matching displayed table
  static Future<String> exportStatisticsExcel(
    BuildContext context,
    StatisticsPrintPayload payload,
  ) async {
    try {
      final excel = Excel.createExcel();
      final sheetName = payload.title.replaceAll(RegExp(r'[^\w\s-]'), '').trim();
      final safeSheetName = sheetName.length > 28 ? sheetName.substring(0, 28) : sheetName;
      final sheet = excel[safeSheetName.isEmpty ? 'Statistics_Report' : safeSheetName];

      // 1. Header & Title Block
      sheet.appendRow([TextCellValue(payload.title.toUpperCase())]);
      sheet.appendRow([TextCellValue(payload.subtitle)]);
      sheet.appendRow([
        TextCellValue('Academic Session: ${payload.academicYearName} • Mode: ${payload.modeName}'),
      ]);
      sheet.appendRow([
        TextCellValue('Generated on: ${DateFormat('dd-MMM-yyyy hh:mm a').format(DateTime.now())}'),
      ]);
      sheet.appendRow([]);

      // 2. KPI Summary Block (if present)
      if (payload.kpis.isNotEmpty) {
        sheet.appendRow([TextCellValue('KEY PERFORMANCE INDICATORS')]);
        final kpiHeader = <CellValue>[];
        final kpiValues = <CellValue>[];
        for (var k in payload.kpis) {
          kpiHeader.add(TextCellValue(k.label));
          kpiValues.add(TextCellValue('${k.value}${k.subtitle != null ? " (${k.subtitle})" : ""}'));
        }
        sheet.appendRow(kpiHeader);
        sheet.appendRow(kpiValues);
        sheet.appendRow([]);
      }

      // 3. Table Headers
      sheet.appendRow(payload.tableHeaders.map((h) => TextCellValue(h)).toList());

      // 4. Data Rows
      for (var row in payload.tableRows) {
        final cellValues = <CellValue>[];
        for (var c in row) {
          final cellStr = c.trim();
          final cleanNum = cellStr.replaceAll('₹', '').replaceAll(',', '').replaceAll('%', '').trim();
          final intVal = int.tryParse(cleanNum);
          final doubleVal = double.tryParse(cleanNum);

          if (intVal != null && !cellStr.contains('.') && !cellStr.startsWith('0') && intVal.toString() == cleanNum) {
            cellValues.add(IntCellValue(intVal));
          } else if (doubleVal != null && !cellStr.startsWith('00')) {
            cellValues.add(DoubleCellValue(doubleVal));
          } else {
            cellValues.add(TextCellValue(cellStr));
          }
        }
        sheet.appendRow(cellValues);
      }

      // 5. Grand Total Row (if present)
      if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
        final totalCells = <CellValue>[];
        for (var c in payload.grandTotalRow!) {
          final cellStr = c.trim();
          final cleanNum = cellStr.replaceAll('₹', '').replaceAll(',', '').replaceAll('%', '').trim();
          final intVal = int.tryParse(cleanNum);
          final doubleVal = double.tryParse(cleanNum);

          if (intVal != null && !cellStr.contains('.') && intVal.toString() == cleanNum) {
            totalCells.add(IntCellValue(intVal));
          } else if (doubleVal != null) {
            totalCells.add(DoubleCellValue(doubleVal));
          } else {
            totalCells.add(TextCellValue(cellStr));
          }
        }
        sheet.appendRow(totalCells);
      }

      // 6. Notes (if present)
      if (payload.notes != null && payload.notes!.isNotEmpty) {
        sheet.appendRow([]);
        sheet.appendRow([TextCellValue('Notes: ${payload.notes!}')]);
      }

      if (excel.tables.keys.length > 1) {
        excel.delete('Sheet1');
      }

      final bytes = excel.save();
      if (bytes == null) throw Exception('Excel encoding failed');

      final sanitizedName = payload.title
          .replaceAll(RegExp(r'[^\w\s-]'), '')
          .replaceAll(' ', '_')
          .trim();
      final defaultFileName = '${sanitizedName}_${payload.academicYearName.replaceAll("-", "_")}.xlsx';

      String? savePath;
      try {
        savePath = await FilePicker.platform.saveFile(
          dialogTitle: 'Select Location to Save Excel File',
          fileName: defaultFileName,
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
        );
      } catch (_) {}

      if (savePath == null || savePath.trim().isEmpty) {
        final tempDir = Directory.systemTemp.createTempSync('dse_excel_');
        savePath = '${tempDir.path}${Platform.pathSeparator}$defaultFileName';
      }

      if (!savePath.toLowerCase().endsWith('.xlsx')) {
        savePath = '$savePath.xlsx';
      }

      savePath = ExcelService.normalizeFilePath(savePath);
      final file = File(savePath);
      await file.writeAsBytes(bytes);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Statistics Excel exported successfully:\n$savePath'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN FILE',
              textColor: Colors.white,
              onPressed: () => ExcelService.openFileWithSystemDefault(savePath!),
            ),
          ),
        );
      }

      return savePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel Export Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Displays an interactive modal popup for Printing and Sharing
  /// Exports the visual chart as a PNG image file
  static Future<String> exportGraphImageAsPng(
    BuildContext context,
    StatisticsPrintPayload payload,
    Uint8List imageBytes,
  ) async {
    try {
      final sanitizedName = payload.title
          .replaceAll(RegExp(r'[^\w\s-]'), '')
          .replaceAll(' ', '_')
          .trim();
      final defaultFileName = '${sanitizedName}_Graph_${payload.academicYearName.replaceAll("-", "_")}.png';

      String? savePath;
      try {
        savePath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Graph Image (PNG)',
          fileName: defaultFileName,
          type: FileType.custom,
          allowedExtensions: ['png'],
        );
      } catch (_) {}

      if (savePath == null || savePath.trim().isEmpty) {
        final tempDir = Directory.systemTemp.createTempSync('dse_graph_img_');
        savePath = '${tempDir.path}${Platform.pathSeparator}$defaultFileName';
      }

      if (!savePath.toLowerCase().endsWith('.png')) {
        savePath = '$savePath.png';
      }

      savePath = ExcelService.normalizeFilePath(savePath);
      final file = File(savePath);
      await file.writeAsBytes(imageBytes);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Visual graph image saved successfully:\n$savePath'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN IMAGE',
              textColor: Colors.white,
              onPressed: () => ExcelService.openFileWithSystemDefault(savePath!),
            ),
          ),
        );
      }
      return savePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image Export Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Exports multiple selected graph statistics into a single consolidated Excel workbook with a sheet per graph
  static Future<String> exportMultipleGraphsExcel(
    BuildContext context,
    List<StatisticsPrintPayload> payloads, {
    String workbookTitle = 'Consolidated_Graphs_Analytics',
    String academicYearName = 'Active_Session',
  }) async {
    try {
      final excel = Excel.createExcel();

      for (int i = 0; i < payloads.length; i++) {
        final payload = payloads[i];
        final cleanTitle = payload.title.replaceAll(RegExp(r'[^\w\s-]'), '').trim();
        var safeSheetName = cleanTitle.length > 25 ? cleanTitle.substring(0, 25) : cleanTitle;
        if (safeSheetName.isEmpty) safeSheetName = 'Graph_${i + 1}';

        // ensure sheet name is unique in workbook
        int count = 1;
        var uniqueName = safeSheetName;
        while (excel.tables.containsKey(uniqueName)) {
          uniqueName = '${safeSheetName}_$count';
          count++;
        }

        final sheet = excel[uniqueName];

        // Title Block
        sheet.appendRow([TextCellValue(payload.title.toUpperCase())]);
        sheet.appendRow([TextCellValue(payload.subtitle)]);
        sheet.appendRow([
          TextCellValue('Academic Session: ${payload.academicYearName} • Mode: ${payload.modeName}'),
        ]);
        sheet.appendRow([
          TextCellValue('Generated on: ${DateFormat('dd-MMM-yyyy hh:mm a').format(DateTime.now())}'),
        ]);
        sheet.appendRow([]);

        // KPI Block
        if (payload.kpis.isNotEmpty) {
          sheet.appendRow([TextCellValue('KEY PERFORMANCE INDICATORS')]);
          final kpiHeader = <CellValue>[];
          final kpiValues = <CellValue>[];
          for (var k in payload.kpis) {
            kpiHeader.add(TextCellValue(k.label));
            kpiValues.add(TextCellValue('${k.value}${k.subtitle != null ? " (${k.subtitle})" : ""}'));
          }
          sheet.appendRow(kpiHeader);
          sheet.appendRow(kpiValues);
          sheet.appendRow([]);
        }

        // Table Headers
        sheet.appendRow(payload.tableHeaders.map((h) => TextCellValue(h)).toList());

        // Data Rows
        for (var row in payload.tableRows) {
          final cellValues = <CellValue>[];
          for (var c in row) {
            final cellStr = c.trim();
            final cleanNum = cellStr.replaceAll('₹', '').replaceAll(',', '').replaceAll('%', '').trim();
            final intVal = int.tryParse(cleanNum);
            final doubleVal = double.tryParse(cleanNum);

            if (intVal != null && !cellStr.contains('.') && !cellStr.startsWith('0') && intVal.toString() == cleanNum) {
              cellValues.add(IntCellValue(intVal));
            } else if (doubleVal != null && !cellStr.startsWith('00')) {
              cellValues.add(DoubleCellValue(doubleVal));
            } else {
              cellValues.add(TextCellValue(cellStr));
            }
          }
          sheet.appendRow(cellValues);
        }

        // Grand Total Row
        if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
          final totalCells = <CellValue>[];
          for (var c in payload.grandTotalRow!) {
            final cellStr = c.trim();
            final cleanNum = cellStr.replaceAll('₹', '').replaceAll(',', '').replaceAll('%', '').trim();
            final intVal = int.tryParse(cleanNum);
            final doubleVal = double.tryParse(cleanNum);

            if (intVal != null && !cellStr.contains('.') && intVal.toString() == cleanNum) {
              totalCells.add(IntCellValue(intVal));
            } else if (doubleVal != null) {
              totalCells.add(DoubleCellValue(doubleVal));
            } else {
              totalCells.add(TextCellValue(cellStr));
            }
          }
          sheet.appendRow(totalCells);
        }

        if (payload.notes != null && payload.notes!.isNotEmpty) {
          sheet.appendRow([]);
          sheet.appendRow([TextCellValue('Notes: ${payload.notes!}')]);
        }
      }

      if (excel.tables.keys.length > 1) {
        excel.delete('Sheet1');
      }

      final bytes = excel.save();
      if (bytes == null) throw Exception('Excel encoding failed');

      final defaultFileName = '${workbookTitle}_${academicYearName.replaceAll("-", "_")}.xlsx';

      String? savePath;
      try {
        savePath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Consolidated Selected Graphs Excel',
          fileName: defaultFileName,
          type: FileType.custom,
          allowedExtensions: ['xlsx'],
        );
      } catch (_) {}

      if (savePath == null || savePath.trim().isEmpty) {
        final tempDir = Directory.systemTemp.createTempSync('dse_graphs_excel_');
        savePath = '${tempDir.path}${Platform.pathSeparator}$defaultFileName';
      }

      if (!savePath.toLowerCase().endsWith('.xlsx')) {
        savePath = '$savePath.xlsx';
      }

      savePath = ExcelService.normalizeFilePath(savePath);
      final file = File(savePath);
      await file.writeAsBytes(bytes);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Consolidated graphs exported to Excel:\n$savePath'),
            backgroundColor: AppTheme.successGreen,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'OPEN FILE',
              textColor: Colors.white,
              onPressed: () => ExcelService.openFileWithSystemDefault(savePath!),
            ),
          ),
        );
      }
      return savePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Multi-Graph Excel Export Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Generates a consolidated print dossier containing multiple selected graphs with visual charts, KPIs, and data tables
  static String generateMultiGraphPrintableHtml(
    List<StatisticsPrintPayload> payloads, {
    String documentTitle = 'Consolidated Visual Analytics & Graphs Dossier',
    String academicYearName = 'Active Session',
  }) {
    final nowStr = DateFormat('dd-MMM-yyyy hh:mm a').format(DateTime.now());

    final sectionsHtml = payloads.map((payload) {
      final kpiCardsHtml = payload.kpis.map((kpi) {
        return '''
        <div class="kpi-card">
          <div class="kpi-label">${kpi.label}</div>
          <div class="kpi-value">${kpi.value}</div>
          ${kpi.subtitle != null ? '<div class="kpi-sub">${kpi.subtitle}</div>' : ''}
        </div>
        ''';
      }).join('\n');

      final theadHtml = payload.tableHeaders
          .map((h) => '<th>$h</th>')
          .join('');

      final tbodyHtml = payload.tableRows.map((row) {
        final cells = row.asMap().entries.map((entry) {
          final idx = entry.key;
          final cell = entry.value;
          final isNum = double.tryParse(cell.replaceAll(',', '').replaceAll('₹', '').trim()) != null;
          final align = (idx > 0 && isNum) ? 'right' : 'left';
          return '<td style="text-align: $align;">$cell</td>';
        }).join('');
        return '<tr>$cells</tr>';
      }).join('\n');

      String tfootHtml = '';
      if (payload.grandTotalRow != null && payload.grandTotalRow!.isNotEmpty) {
        final footCells = payload.grandTotalRow!.asMap().entries.map((entry) {
          final idx = entry.key;
          final cell = entry.value;
          final isNum = double.tryParse(cell.replaceAll(',', '').replaceAll('₹', '').trim()) != null;
          final align = (idx > 0 && isNum) ? 'right' : 'left';
          return '<td style="text-align: $align; font-weight: bold;">$cell</td>';
        }).join('');
        tfootHtml = '<tfoot><tr class="total-row">$footCells</tr></tfoot>';
      }

      final imageHtml = (payload.chartImageBytes != null || payload.chartImageBase64 != null)
          ? '''
          <div class="chart-visual-box" style="text-align: center; margin: 16px 0;">
            <img src="data:image/png;base64,${payload.chartImageBase64 ?? base64Encode(payload.chartImageBytes!)}" style="max-width: 95%; max-height: 380px; border: 1px solid #cbd5e1; border-radius: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.06);" />
          </div>
          '''
          : '';

      return '''
      <div class="graph-section" style="page-break-inside: avoid; margin-bottom: 36px; padding-bottom: 24px; border-bottom: 2px solid #cbd5e1;">
        <div style="display: flex; justify-content: space-between; align-items: baseline; margin-bottom: 12px;">
          <h2 style="font-size: 13pt; color: #1e3a8a; margin: 0; text-transform: uppercase;">${payload.title}</h2>
          <span style="font-size: 9pt; color: #64748b; font-weight: bold;">${payload.modeName}</span>
        </div>
        $imageHtml
        ${payload.kpis.isNotEmpty ? '<div class="kpi-grid">$kpiCardsHtml</div>' : ''}
        <table>
          <thead><tr>$theadHtml</tr></thead>
          <tbody>$tbodyHtml</tbody>
          $tfootHtml
        </table>
        ${payload.notes != null && payload.notes!.isNotEmpty ? '<div class="notes-box"><strong>Notes:</strong> ${payload.notes}</div>' : ''}
      </div>
      ''';
    }).join('\n');

    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>$documentTitle</title>
  <style>
    @page {
      size: A4 landscape;
      margin: 12mm 15mm;
    }
    body {
      font-family: 'Segoe UI', Arial, sans-serif;
      color: #1e293b;
      margin: 0;
      padding: 20px;
      background: #ffffff;
      font-size: 11pt;
    }
    .header-container {
      text-align: center;
      border-bottom: 2px solid #1e3a8a;
      padding-bottom: 12px;
      margin-bottom: 24px;
    }
    .gov-title {
      font-size: 16pt;
      font-weight: bold;
      color: #0f172a;
      letter-spacing: 0.5px;
      text-transform: uppercase;
      margin: 0 0 4px 0;
    }
    .sub-title {
      font-size: 11.5pt;
      color: #334155;
      font-weight: 600;
      margin: 0 0 4px 0;
    }
    .meta-bar {
      display: flex;
      justify-content: space-between;
      font-size: 9.5pt;
      color: #64748b;
      margin-top: 8px;
    }
    .kpi-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
      gap: 12px;
      margin: 12px 0 16px 0;
    }
    .kpi-card {
      background: #f8fafc;
      border: 1px solid #cbd5e1;
      border-radius: 6px;
      padding: 8px 12px;
      border-left: 4px solid #1e3a8a;
    }
    .kpi-label {
      font-size: 8pt;
      font-weight: 600;
      color: #64748b;
      text-transform: uppercase;
    }
    .kpi-value {
      font-size: 13pt;
      font-weight: bold;
      color: #0f172a;
      margin: 2px 0;
    }
    .kpi-sub {
      font-size: 7.5pt;
      color: #475569;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-top: 10px;
      font-size: 9.5pt;
    }
    th {
      background-color: #1e3a8a;
      color: #ffffff;
      font-weight: bold;
      text-align: left;
      padding: 7px 10px;
      border: 1px solid #1e3a8a;
      font-size: 8.5pt;
      text-transform: uppercase;
    }
    td {
      padding: 6px 10px;
      border: 1px solid #cbd5e1;
    }
    tr:nth-child(even) {
      background-color: #f8fafc;
    }
    .total-row {
      background-color: #e2e8f0 !important;
      border-top: 2px solid #0f172a;
      border-bottom: 2px solid #0f172a;
    }
    .notes-box {
      font-size: 8.5pt;
      color: #475569;
      background: #f1f5f9;
      padding: 8px 10px;
      border-radius: 4px;
      border-left: 3px solid #3b82f6;
      margin-top: 10px;
    }
    .footer {
      margin-top: 36px;
      display: flex;
      justify-content: space-between;
      font-size: 9pt;
      color: #64748b;
      padding-top: 16px;
      border-top: 1px dashed #cbd5e1;
      page-break-inside: avoid;
    }
    .signature-box {
      text-align: center;
      min-width: 180px;
    }
    .signature-line {
      border-bottom: 1px solid #94a3b8;
      height: 35px;
      margin-bottom: 6px;
    }
    @media print {
      body { padding: 0; }
      .no-print { display: none; }
      .graph-section { page-break-inside: avoid; }
    }
  </style>
  <script>
    window.onload = function() {
      setTimeout(function() { window.print(); }, 500);
    };
  </script>
</head>
<body>
  <div class="header-container">
    <div class="gov-title">DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY</div>
    <div class="sub-title">$documentTitle</div>
    <div class="meta-bar">
      <span><strong>Academic Session:</strong> $academicYearName</span>
      <span><strong>Scope:</strong> Consolidated Multi-Graph Analytics</span>
      <span><strong>Generated On:</strong> $nowStr</span>
    </div>
  </div>

  $sectionsHtml

  <div class="footer">
    <div class="signature-box">
      <div class="signature-line"></div>
      <div>Prepared By (Statistical Inspector)</div>
    </div>
    <div class="signature-box">
      <div class="signature-line"></div>
      <div>Verified By (Section Officer)</div>
    </div>
    <div class="signature-box">
      <div class="signature-line"></div>
      <div>Approved By (Director of School Education)</div>
    </div>
  </div>
</body>
</html>
''';
  }

  /// Opens the multi-graph print dossier in system browser
  static Future<String> printMultipleGraphsHtml(
    BuildContext context,
    List<StatisticsPrintPayload> payloads, {
    String documentTitle = 'Consolidated Visual Analytics & Graphs Dossier',
    String academicYearName = 'Active Session',
  }) async {
    try {
      final htmlContent = generateMultiGraphPrintableHtml(
        payloads,
        documentTitle: documentTitle,
        academicYearName: academicYearName,
      );
      final tempDir = Directory.systemTemp.createTempSync('dse_multigraph_');
      final filePath = '${tempDir.path}${Platform.pathSeparator}Consolidated_Graphs_${academicYearName.replaceAll("-", "_")}.html';

      final file = File(filePath);
      await file.writeAsString(htmlContent);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.print, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Opened Consolidated Multi-Graph Print Dossier:\n$filePath'),
                ),
              ],
            ),
            backgroundColor: AppTheme.primaryNavy,
            duration: const Duration(seconds: 4),
          ),
        );
      }

      await ExcelService.openFileWithSystemDefault(filePath);
      return filePath;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print Dossier Error: $e'), backgroundColor: Colors.red),
        );
      }
      return '';
    }
  }

  /// Displays an interactive modal popup for Printing and Sharing a single graph
  static void showPrintShareModal(
    BuildContext context,
    StatisticsPrintPayload payload,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primaryNavy.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.analytics_outlined, color: AppTheme.primaryNavy, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    payload.title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                  ),
                  Text(
                    'Session: ${payload.academicYearName} • ${payload.modeName}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select an action to print official statement format, save high-resolution graph image, or export statistics:',
                style: TextStyle(fontSize: 13, color: AppTheme.textMain),
              ),
              const SizedBox(height: 16),

              // Option 1: Print Official Document (with Visual Graph Image if available)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Colors.indigo.shade100),
                ),
                tileColor: Colors.indigo.shade50.withValues(alpha: 0.5),
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.primaryNavy,
                  child: Icon(Icons.print, color: Colors.white, size: 20),
                ),
                title: Text(
                  payload.chartImageBytes != null ? 'Print Official Report (with Visual Graph + Data)' : 'Print Official Statistics Report',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: const Text('Opens full-page government print layout with visual graph, KPIs & signatures', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  printStatisticsHtml(context, payload);
                },
              ),
              const SizedBox(height: 10),

              // Option 2: Export Graph Image (.png) (if image is present)
              if (payload.chartImageBytes != null) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: Colors.amber.shade200),
                  ),
                  tileColor: Colors.amber.shade50.withValues(alpha: 0.5),
                  leading: CircleAvatar(
                    backgroundColor: Colors.amber.shade800,
                    child: const Icon(Icons.image, color: Colors.white, size: 20),
                  ),
                  title: const Text('Export Visual Graph Image (.png)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: const Text('Save crisp high-definition 300 DPI PNG graphic for presentations & memos', style: TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () {
                    Navigator.pop(ctx);
                    exportGraphImageAsPng(context, payload, payload.chartImageBytes!);
                  },
                ),
                const SizedBox(height: 10),
              ],

              // Option 3: Export Excel (.xlsx)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Colors.teal.shade100),
                ),
                tileColor: Colors.teal.shade50.withValues(alpha: 0.5),
                leading: CircleAvatar(
                  backgroundColor: Colors.teal.shade700,
                  child: const Icon(Icons.table_chart, color: Colors.white, size: 20),
                ),
                title: const Text('Export Exact Displayed Statistics (.xlsx)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Exact layout with columns, KPI figures and totals formatted for Excel', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  exportStatisticsExcel(context, payload);
                },
              ),
              const SizedBox(height: 10),

              // Option 4: Copy to Clipboard / Share Text
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Colors.blueGrey.shade100),
                ),
                tileColor: Colors.blueGrey.shade50.withValues(alpha: 0.5),
                leading: const CircleAvatar(
                  backgroundColor: Colors.blueGrey,
                  child: Icon(Icons.copy_all, color: Colors.white, size: 20),
                ),
                title: const Text('Copy Formatted Summary to Clipboard', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Formatted text table ready to paste in WhatsApp, Email, or Memo', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  shareStatisticsToClipboard(context, payload);
                },
              ),
              const SizedBox(height: 10),

              // Option 5: Export CSV
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: Colors.green.shade100),
                ),
                tileColor: Colors.green.shade50.withValues(alpha: 0.5),
                leading: CircleAvatar(
                  backgroundColor: Colors.green.shade700,
                  child: const Icon(Icons.table_view, color: Colors.white, size: 20),
                ),
                title: const Text('Export Statistics (.csv)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Plain CSV format compatible with data tools and spreadsheets', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  exportStatisticsCsv(context, payload);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Displays an interactive Multi-Graph Selector Dialog allowing the user to select multiple graphs and export them as a batch
  static void showMultiGraphExportModal(
    BuildContext context, {
    required String pageTitle,
    required String academicYearName,
    required List<StatisticsPrintPayload> availableGraphs,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => _MultiGraphExportDialog(
        pageTitle: pageTitle,
        academicYearName: academicYearName,
        availableGraphs: availableGraphs,
      ),
    );
  }
}

/// Dialog widget for selecting multiple graphs and exporting them together
class _MultiGraphExportDialog extends StatefulWidget {
  final String pageTitle;
  final String academicYearName;
  final List<StatisticsPrintPayload> availableGraphs;

  const _MultiGraphExportDialog({
    required this.pageTitle,
    required this.academicYearName,
    required this.availableGraphs,
  });

  @override
  State<_MultiGraphExportDialog> createState() => _MultiGraphExportDialogState();
}

class _MultiGraphExportDialogState extends State<_MultiGraphExportDialog> {
  late List<bool> _selected;

  @override
  void initState() {
    super.initState();
    _selected = List<bool>.filled(widget.availableGraphs.length, true);
  }

  List<StatisticsPrintPayload> get _chosenPayloads {
    final list = <StatisticsPrintPayload>[];
    for (int i = 0; i < widget.availableGraphs.length; i++) {
      if (_selected[i]) list.add(widget.availableGraphs[i]);
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final totalSelected = _selected.where((s) => s).length;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryNavy.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.checklist_rtl_rounded, color: AppTheme.primaryNavy, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Export Selected Graphs & Analytics',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
                ),
                Text(
                  '${widget.pageTitle} • Session: ${widget.academicYearName}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 580,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Select Graphs to Include ($totalSelected of ${widget.availableGraphs.length} selected):',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textMain),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    final allSelected = _selected.every((s) => s);
                    setState(() {
                      _selected = List<bool>.filled(widget.availableGraphs.length, !allSelected);
                    });
                  },
                  child: Text(_selected.every((s) => s) ? 'Deselect All' : 'Select All'),
                ),
              ],
            ),
            const SizedBox(height: 8),

            Container(
              constraints: const BoxConstraints(maxHeight: 250),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.availableGraphs.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (ctx, idx) {
                  final g = widget.availableGraphs[idx];
                  return CheckboxListTile(
                    dense: true,
                    value: _selected[idx],
                    activeColor: AppTheme.primaryNavy,
                    title: Text(
                      g.title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    subtitle: Text(
                      '${g.tableHeaders.length} Columns • ${g.tableRows.length} Data Rows',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _selected[idx] = val ?? false;
                      });
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 18),

            const Text(
              'Choose Consolidated Export Format for Selected Graphs:',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.primaryNavy),
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryNavy,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.print, size: 18),
                    label: const Text('Print Selected Graphs Dossier', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: totalSelected == 0
                        ? null
                        : () {
                            Navigator.pop(context);
                            StatisticsPrintService.printMultipleGraphsHtml(
                              context,
                              _chosenPayloads,
                              documentTitle: '${widget.pageTitle} - Consolidated Graphs Dossier',
                              academicYearName: widget.academicYearName,
                            );
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: const Icon(Icons.table_chart, size: 18),
                    label: const Text('Export Selected to Excel (.xlsx)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: totalSelected == 0
                        ? null
                        : () {
                            Navigator.pop(context);
                            StatisticsPrintService.exportMultipleGraphsExcel(
                              context,
                              _chosenPayloads,
                              workbookTitle: '${widget.pageTitle.replaceAll(' ', '_')}_Graphs',
                              academicYearName: widget.academicYearName,
                            );
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// Reusable Page Action Button to trigger Multi-Graph Export on any dashboard/page
class MultiGraphPageExportButton extends StatelessWidget {
  final String pageTitle;
  final String academicYearName;
  final List<StatisticsPrintPayload> Function() getAvailableGraphs;

  const MultiGraphPageExportButton({
    super.key,
    required this.pageTitle,
    required this.academicYearName,
    required this.getAvailableGraphs,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.indigo.shade50,
        foregroundColor: AppTheme.primaryNavy,
        elevation: 0,
        side: BorderSide(color: Colors.indigo.shade200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.checklist_rtl_rounded, size: 16, color: AppTheme.primaryNavy),
      label: const Text(
        'Export Selected Graphs',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.primaryNavy),
      ),
      onPressed: () {
        final graphs = getAvailableGraphs();
        if (graphs.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No graphs available on this page to export')),
          );
          return;
        }
        StatisticsPrintService.showMultiGraphExportModal(
          context,
          pageTitle: pageTitle,
          academicYearName: academicYearName,
          availableGraphs: graphs,
        );
      },
    );
  }
}
