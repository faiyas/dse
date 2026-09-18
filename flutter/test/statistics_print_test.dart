import 'package:flutter_test/flutter_test.dart';
import 'package:dse_procurement/services/statistics_print_service.dart';

void main() {
  group('StatisticsPrintService Tests', () {
    test('generatePrintableHtml produces complete HTML with headers, KPIs, table, and print trigger', () {
      const payload = StatisticsPrintPayload(
        title: 'Executive System Overview & Scheme Distribution Analytics',
        subtitle: 'Directorate of School Education, Puducherry',
        academicYearName: '2026-27',
        modeName: 'Consolidated MIS Statistics',
        kpis: [
          StatisticMetricItem(
            label: 'Total Beneficiaries',
            value: '45,210',
            subtitle: 'Boys: 22,100 | Girls: 23,110',
          ),
          StatisticMetricItem(
            label: 'Total Scheme Outlay',
            value: '₹1,24,50,000.00',
            subtitle: 'State Budgetary Fund',
          ),
        ],
        tableHeaders: [
          'Scheme / Module',
          'Target Demand',
          'Opening Stock',
          'Dispatched',
          'Allocated Budget',
        ],
        tableRows: [
          [
            'Uniforms Scheme (Garments/Shoes/Bags)',
            '45,210',
            '2,500',
            '42,710',
            '₹45,00,000.00',
          ],
          [
            'NCERT Textbooks',
            '30,000',
            '1,200',
            '28,800',
            '₹30,00,000.00',
          ],
        ],
        grandTotalRow: [
          'CONSOLIDATED TOTAL',
          '75,210',
          '3,700',
          '71,510',
          '₹75,00,000.00',
        ],
        notes: 'Verification test for statutory statistics print generation.',
      );

      final html = StatisticsPrintService.generatePrintableHtml(payload);

      expect(html, contains('Directorate of School Education, Puducherry'));
      expect(html, contains('Executive System Overview & Scheme Distribution Analytics'));
      expect(html, contains('45,210'));
      expect(html, contains('₹1,24,50,000.00'));
      expect(html, contains('Uniforms Scheme (Garments/Shoes/Bags)'));
      expect(html, contains('window.print()'));
      expect(html, contains('Prepared By (Section Officer)'));
    });

    test('generateShareableText produces structured plain text / Markdown table for sharing', () {
      const payload = StatisticsPrintPayload(
        title: 'Central Warehouse Stock vs School Demand Analytics',
        subtitle: 'Directorate of School Education, Puducherry',
        academicYearName: '2026-27',
        kpis: [
          StatisticMetricItem(
            label: 'Needed Demand',
            value: '12,500 Mtrs',
          ),
        ],
        tableHeaders: ['Item Code', 'Item Name', 'Needed Demand', 'Closing Balance'],
        tableRows: [
          ['SHIRT_BOY', 'Boys Shirt Cloth', '6,250 Mtrs', '1,200 Mtrs'],
        ],
      );

      final text = StatisticsPrintService.generateShareableText(payload);

      expect(text, contains('DIRECTORATE OF SCHOOL EDUCATION, PUDUCHERRY'));
      expect(text, contains('CENTRAL WAREHOUSE STOCK VS SCHOOL DEMAND ANALYTICS'));
      expect(text, contains('Needed Demand: 12,500 Mtrs'));
      expect(text, contains('SHIRT_BOY | Boys Shirt Cloth | 6,250 Mtrs | 1,200 Mtrs'));
    });

    test('Graph / Chart Statistics Payload formats properly for visual charts', () {
      const payload = StatisticsPrintPayload(
        title: '📊 Scheme-Wise Financial Allocation Bar Graph (₹)',
        subtitle: 'Directorate of School Education, Puducherry • Comparative Graph Analytics',
        academicYearName: '2026-27',
        modeName: 'Visual Bar Chart Statistics',
        tableHeaders: ['Group / Timeline', 'Allocated Budget', 'Actual Spend'],
        tableRows: [
          ['Cloth Fabric', '₹45,00,000', '₹42,10,000'],
          ['Stitching', '₹28,00,000', '₹26,50,000'],
        ],
        grandTotalRow: ['CONSOLIDATED TOTAL', '₹73,00,000', '₹68,60,000'],
      );

      final html = StatisticsPrintService.generatePrintableHtml(payload);
      expect(html, contains('📊 Scheme-Wise Financial Allocation Bar Graph (₹)'));
      expect(html, contains('Cloth Fabric'));
      expect(html, contains('₹45,00,000'));
      expect(html, contains('CONSOLIDATED TOTAL'));

      final csv = StatisticsPrintService.generateCsv(payload);
      expect(csv, contains('"Cloth Fabric","₹45,00,000","₹42,10,000"'));
    });

    test('generateMultiGraphPrintableHtml produces consolidated multi-chart print dossier', () {
      final g1 = const StatisticsPrintPayload(
        title: '📊 Scheme Allocation Bar Graph',
        subtitle: 'Directorate of School Education, Puducherry',
        academicYearName: '2026-27',
        modeName: 'Financial Ceilings',
        tableHeaders: ['Scheme', 'Outlay'],
        tableRows: [
          ['Uniforms', '₹45,00,000'],
        ],
      );

      final g2 = const StatisticsPrintPayload(
        title: '🍩 Inventory Distribution Donut Chart',
        subtitle: 'Directorate of School Education, Puducherry',
        academicYearName: '2026-27',
        modeName: 'Logistics Stream',
        tableHeaders: ['Stream', 'Quantity'],
        tableRows: [
          ['Dispatched', '45,210'],
        ],
      );

      final html = StatisticsPrintService.generateMultiGraphPrintableHtml(
        [g1, g2],
        documentTitle: 'Executive Dashboard Multi-Graph Dossier',
        academicYearName: '2026-27',
      );

      expect(html, contains('Executive Dashboard Multi-Graph Dossier'));
      expect(html, contains('📊 Scheme Allocation Bar Graph'));
      expect(html, contains('🍩 Inventory Distribution Donut Chart'));
      expect(html, contains('Uniforms'));
      expect(html, contains('45,210'));
      expect(html, contains('window.print()'));
    });
  });
}
