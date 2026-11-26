import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_theme.dart';
import '../../database/database_helper.dart';
import '../../widgets/dashboard/dashboard_header.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isWiping = false;

  Future<void> _start4StepWipeFlow() async {
    // Step 1/4
    final step1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 10),
            Text('Clear All Data (Step 1/4)'),
          ],
        ),
        content: const Text(
          'Are you sure you want to clear all data? This action will permanently erase all schools, student census, scheme allocations, and custom configurations.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Proceed to Step 2 ➔'),
          ),
        ],
      ),
    );

    if (step1 != true || !mounted) return;

    // Step 2/4
    final step2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.deepOrange),
            SizedBox(width: 10),
            Text('WARNING: Data Loss Imminent (Step 2/4)'),
          ],
        ),
        content: const Text(
          'All local database tables, uniform catalogs, textbook items, tailoring rates, and budget allocations will be PERMANENTLY DELETED.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Proceed to Step 3 ➔'),
          ),
        ],
      ),
    );

    if (step2 != true || !mounted) return;

    // Step 3/4
    final step3 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.report_problem, color: Colors.red),
            SizedBox(width: 10),
            Text('CRITICAL WARNING: No Seed Data (Step 3/4)'),
          ],
        ),
        content: const Text(
          'This operation will perform a complete factory wipe. The application will be reset to a completely blank state with NO seed data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Proceed to Final Step ➔'),
          ),
        ],
      ),
    );

    if (step3 != true || !mounted) return;

    // Step 4/4
    final confirmController = TextEditingController();
    final step4 = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          final isMatch = confirmController.text.trim() == 'DELETE ALL DATA';
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.delete_forever, color: Colors.red),
                SizedBox(width: 10),
                Text('FINAL CONFIRMATION (Step 4/4)'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'To confirm permanent destruction of all application database tables, type DELETE ALL DATA in uppercase below:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmController,
                  onChanged: (_) => setDlgState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Type DELETE ALL DATA',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isMatch ? Colors.red : Colors.grey,
                ),
                onPressed: isMatch ? () => Navigator.pop(ctx, true) : null,
                child: const Text('WIPE ALL DATA PERMANENTLY'),
              ),
            ],
          );
        },
      ),
    );

    if (step4 != true || !mounted) return;

    // Execute Factory Reset / Wipe
    setState(() => _isWiping = true);
    await DatabaseHelper.instance.wipeAllApplicationData();
    setState(() => _isWiping = false);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'All application data wiped successfully with zero seed data remaining.',
        ),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 4),
      ),
    );
  }

  bool _isSeedingTest = false;

  Future<void> _seedSingleSchoolTestData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Seed Single School Test Data'),
        content: const Text(
          'This will wipe all existing schools and census data and seed exactly ONE model school with ONE complete census across all classes and Exercise Notebook scheme enabled for testing.\n\nDo you want to proceed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('PROCEED'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isSeedingTest = true);
    try {
      await DatabaseHelper.instance.wipeAndSeedSingleSchoolExerciseTestData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Test Data Seeded: Exactly 1 School with 1 Census across all classes and Exercise Notebooks enabled!'),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error seeding test data: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSeedingTest = false);
      }
    }
  }

  Future<void> _clearEstimationDataDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.cleaning_services_outlined, color: Colors.indigo),
            SizedBox(width: 10),
            Text('Clear Estimation Census & Allocations'),
          ],
        ),
        content: const Text(
          'This will delete all Estimation student counts, caste student census, uniform/textbook/notebook distribution records, and warehouse stock entries.\n\nMaster schools and catalog items will NOT be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Estimation Data'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isWiping = true);
      await DatabaseHelper.instance.clearEstimationData();
      setState(() => _isWiping = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Estimation census and distribution allocations cleared successfully.'),
            backgroundColor: Colors.indigo,
          ),
        );
      }
    }
  }

  Future<void> _clearActualDataDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_sweep_outlined, color: Colors.teal),
            SizedBox(width: 10),
            Text('Clear Actual Operational Records'),
          ],
        ),
        content: const Text(
          'This will delete all Actual verified student census, actual budget allocations & expenditures, actual distribution ledgers, actual invoice prices, and stock transactions.\n\nEstimation baseline, master schools, and catalogs will remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear Actual Records'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isWiping = true);
      await DatabaseHelper.instance.clearActualData();
      setState(() => _isWiping = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Actual operational records and distribution ledgers cleared successfully.'),
            backgroundColor: Colors.teal,
          ),
        );
      }
    }
  }

  int _schoolCount = 0;
  int _sessionCount = 0;
  int _studentCount = 0;
  int _catalogCount = 0;
  bool _isLoadingStats = true;

  @override
  void initState() {
    super.initState();
    _loadLiveStats();
  }

  Future<void> _loadLiveStats() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final scCount = (await db.rawQuery('SELECT COUNT(*) as c FROM schools')).first['c'] as int? ?? 0;
      final ayCount = (await db.rawQuery('SELECT COUNT(*) as c FROM academic_years')).first['c'] as int? ?? 0;
      final stdCount = (await db.rawQuery('SELECT COUNT(*) as c FROM student_counts')).first['c'] as int? ?? 0;
      final tbCount = (await db.rawQuery('SELECT COUNT(*) as c FROM textbooks')).first['c'] as int? ?? 0;
      final nbCount = (await db.rawQuery('SELECT COUNT(*) as c FROM notebook_items')).first['c'] as int? ?? 0;
      final uniCount = (await db.rawQuery('SELECT COUNT(*) as c FROM uniform_items')).first['c'] as int? ?? 0;

      if (mounted) {
        setState(() {
          _schoolCount = scCount;
          _sessionCount = ayCount;
          _studentCount = stdCount;
          _catalogCount = tbCount + nbCount + uniCount;
          _isLoadingStats = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  void _copyDbPath() {
    Clipboard.setData(ClipboardData(text: r'%APPDATA%\DSEProcurement\dse_procurement.sqlite'));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Database location copied to clipboard!'),
        backgroundColor: AppTheme.primaryNavy,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashboardHeader(
                  title: 'DSE Procurement & System Settings',
                  subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • SYSTEM SPECIFICATIONS & DATA LIFECYCLE',
                  contextText: 'Offline Standalone Mode • SQLite Local Database Engine',
                  statusBadgeText: 'v1.0.0 PRODUCTION',
                  statusBadgeColor: AppTheme.successGreen,
                  leadingIcon: const Icon(Icons.settings_suggest_outlined, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 14),

                // 2-Column Responsive Section: System Architecture & Database Metrics
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth > 780;
                    return isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: _buildSystemSpecsCard()),
                              const SizedBox(width: 20),
                              Expanded(flex: 5, child: _buildLiveMetricsCard()),
                            ],
                          )
                        : Column(
                            children: [
                              _buildSystemSpecsCard(),
                              const SizedBox(height: 20),
                              _buildLiveMetricsCard(),
                            ],
                          );
                  },
                ),
                const SizedBox(height: 20),

                // Data Privacy Banner
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppTheme.primaryNavy, AppTheme.primaryNavy.withOpacity(0.85)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primaryNavy.withOpacity(0.15),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: AppTheme.primaryGold,
                        size: 32,
                      ),
                      SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Data Privacy & Offline Security Guarantee',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'All student census matrices, scheme allocations, and financial budget figures remain strictly on your local computer. No cloud sync, telemetries, or external REST API dependencies exist.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Targeted Data Maintenance Section
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderLight),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.02),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.build_circle_outlined, color: AppTheme.primaryNavy, size: 22),
                          SizedBox(width: 10),
                          Text(
                            'Targeted Database Maintenance',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Cleanly reset specific data layers without deleting master schools, catalog items, or pricing rules.',
                        style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                      ),
                      const SizedBox(height: 18),

                      // Maintenance Grid
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth > 700;
                          return isWide
                              ? Row(
                                  children: [
                                    Expanded(child: _buildMaintenanceCard(
                                      title: 'Clear Estimation Baseline Data',
                                      description: 'Resets Estimation student census, caste headcounts, distribution registries, and warehouse entries to 0.',
                                      buttonText: 'Clear Estimation',
                                      icon: Icons.cleaning_services_outlined,
                                      accentColor: Colors.indigo,
                                      onPressed: _isWiping ? null : _clearEstimationDataDialog,
                                    )),
                                    const SizedBox(width: 16),
                                    Expanded(child: _buildMaintenanceCard(
                                      title: 'Clear Actual Operational Records',
                                      description: 'Deletes Actual verified student census, budget disbursements, distribution ledgers, and stock transactions.',
                                      buttonText: 'Clear Actual Records',
                                      icon: Icons.delete_sweep_outlined,
                                      accentColor: Colors.teal,
                                      onPressed: _isWiping ? null : _clearActualDataDialog,
                                    )),
                                  ],
                                )
                              : Column(
                                  children: [
                                    _buildMaintenanceCard(
                                      title: 'Clear Estimation Baseline Data',
                                      description: 'Resets Estimation student census, caste headcounts, distribution registries, and warehouse entries to 0.',
                                      buttonText: 'Clear Estimation',
                                      icon: Icons.cleaning_services_outlined,
                                      accentColor: Colors.indigo,
                                      onPressed: _isWiping ? null : _clearEstimationDataDialog,
                                    ),
                                    const SizedBox(height: 16),
                                    _buildMaintenanceCard(
                                      title: 'Clear Actual Operational Records',
                                      description: 'Deletes Actual verified student census, budget disbursements, distribution ledgers, and stock transactions.',
                                      buttonText: 'Clear Actual Records',
                                      icon: Icons.delete_sweep_outlined,
                                      accentColor: Colors.teal,
                                      onPressed: _isWiping ? null : _clearActualDataDialog,
                                    ),
                                  ],
                                );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Testing Environment: Seed Single School Test Data
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.school, color: Colors.green, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Testing Setup / 1 School, 1 Census (Exercise Notebooks)',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF166534),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Wipes all existing schools and census, seeding exactly 1 model school with 1 complete census across all classes and Exercise Notebooks enabled for testing.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.green.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF166534),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _isSeedingTest ? null : _seedSingleSchoolTestData,
                        icon: const Icon(Icons.science, size: 18),
                        label: Text(
                          _isSeedingTest ? 'Seeding...' : 'Seed 1 School Test Data',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Danger Zone: Factory Reset
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5F5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.delete_forever, color: Colors.red, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Factory Reset / Wipe All Application Data',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Permanently wipes all database tables with zero residual data. Requires 4 consecutive safety confirmations.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _isWiping ? null : _start4StepWipeFlow,
                        icon: const Icon(Icons.warning_amber_rounded, size: 18),
                        label: Text(
                          _isWiping ? 'Wiping...' : 'Clear All Data (4 Steps)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSystemSpecsCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.computer, color: AppTheme.primaryNavy, size: 20),
              SizedBox(width: 8),
              Text(
                'System Architecture',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          _buildSpecRow(
            icon: Icons.code,
            title: 'Database Engine',
            value: 'SQLite + FFI (Embedded)',
          ),
          _buildSpecRow(
            icon: Icons.folder_open,
            title: 'Storage Path',
            value: r'%APPDATA%\...\dse_procurement.sqlite',
            actionIcon: Icons.copy,
            onAction: _copyDbPath,
          ),
          _buildSpecRow(
            icon: Icons.offline_pin,
            title: 'Network Dependency',
            value: '0% (Standalone Offline-First)',
          ),
          _buildSpecRow(
            icon: Icons.lock_outline,
            title: 'Passcode Security',
            value: 'SHA-256 Hashed with Salt',
          ),
        ],
      ),
    );
  }

  Widget _buildLiveMetricsCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.insights, color: AppTheme.primaryNavy, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Live Database Health',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh, size: 18, color: AppTheme.textMuted),
                onPressed: _loadLiveStats,
                tooltip: 'Refresh Metrics',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 6),
          _isLoadingStats
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 2.2,
                  children: [
                    _buildMetricTile(
                      label: 'Registered Schools',
                      value: '$_schoolCount',
                      icon: Icons.school,
                      color: Colors.blue.shade700,
                    ),
                    _buildMetricTile(
                      label: 'Academic Sessions',
                      value: '$_sessionCount',
                      icon: Icons.calendar_month,
                      color: Colors.indigo.shade700,
                    ),
                    _buildMetricTile(
                      label: 'Student Census Rows',
                      value: '$_studentCount',
                      icon: Icons.people_alt,
                      color: Colors.teal.shade700,
                    ),
                    _buildMetricTile(
                      label: 'Catalog Items',
                      value: '$_catalogCount',
                      icon: Icons.inventory_2,
                      color: Colors.deepPurple.shade700,
                    ),
                  ],
                ),
        ],
      ),
    );
  }

  Widget _buildSpecRow({
    required IconData icon,
    required String title,
    required String value,
    IconData? actionIcon,
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppTheme.textMuted),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textMuted,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppTheme.textMain,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (actionIcon != null && onAction != null) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(actionIcon, size: 14, color: AppTheme.primaryNavy),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMaintenanceCard({
    required String title,
    required String description,
    required String buttonText,
    required IconData icon,
    required Color accentColor,
    required VoidCallback? onPressed,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accentColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.35),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: onPressed,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(buttonText),
            ),
          ),
        ],
      ),
    );
  }
}
