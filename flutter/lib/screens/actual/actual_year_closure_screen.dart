import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/academic_year_provider.dart';
import '../../repositories/actual_year_closure_repository.dart';
import '../../services/actual_calculation_service.dart';
import '../../services/actual_stock_service.dart';

class ActualYearClosureScreen extends StatefulWidget {
  const ActualYearClosureScreen({super.key});

  @override
  State<ActualYearClosureScreen> createState() => _ActualYearClosureScreenState();
}

class _ActualYearClosureScreenState extends State<ActualYearClosureScreen> {
  final ActualYearClosureRepository _closureRepo = ActualYearClosureRepository();
  final ActualCalculationService _calcService = ActualCalculationService();
  final ActualStockService _stockService = ActualStockService();

  ActualYearClosureModel? _closure;
  ActualOverallMetrics? _metrics;
  List<ActualStockSummaryItem> _stockItems = [];
  bool _isLoading = true;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _loadClosureData();
  }

  Future<void> _loadClosureData() async {
    setState(() => _isLoading = true);
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;

    if (ayId != null) {
      final c = await _closureRepo.getClosureStatus(ayId);
      final m = await _calcService.calculateOverallMetrics(ayId);
      final s = await _stockService.calculateActualStockSummary(ayId);

      if (mounted) {
        setState(() {
          _closure = c;
          _metrics = m;
          _stockItems = s;
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _verifyYear() async {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    setState(() => _isProcessing = true);
    await _closureRepo.updateClosureStatus(
      academicYearId: ayId,
      status: 'VERIFIED',
      closedBy: 'Administrator',
      notes: 'All actual census, budgets, and disbursements verified.',
    );
    await _loadClosureData();
    setState(() => _isProcessing = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Academic Year Actuals marked as VERIFIED.'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  void _finalizeYear() async {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finalize Academic Session?'),
        content: const Text(
          'Finalizing this session will lock the actual transactions and compute final physical closing stock ready for carry-forward into subsequent academic sessions.\n\nAre you sure you want to proceed?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal.shade800, foregroundColor: Colors.white),
            child: const Text('Finalize & Lock Session'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isProcessing = true);
    await _closureRepo.updateClosureStatus(
      academicYearId: ayId,
      status: 'FINALIZED',
      closedBy: 'Administrator',
      notes: 'Finalized and physical closing stock frozen for carry-forward.',
    );
    await _loadClosureData();
    setState(() => _isProcessing = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Academic Session FINALIZED successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _reopenYear() async {
    final ayProvider = Provider.of<AcademicYearProvider>(context, listen: false);
    final ayId = ayProvider.activeYearId;
    if (ayId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reopen Finalized Academic Session?'),
        content: const Text(
          'Reopening will change the status back to DRAFT for corrections. Be aware that if subsequent academic years have already consumed this session’s closing stock, modifications will require reconciliation.\n\nProceed?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.amber.shade800, foregroundColor: Colors.white),
            child: const Text('Reopen to Draft'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isProcessing = true);
    await _closureRepo.updateClosureStatus(
      academicYearId: ayId,
      status: 'DRAFT',
      closedBy: 'Administrator',
      notes: 'Reopened for post-finalization audit correction.',
    );
    await _loadClosureData();
    setState(() => _isProcessing = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Academic Session reopened to DRAFT.'),
          backgroundColor: Colors.blueGrey,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ayProvider = Provider.of<AcademicYearProvider>(context);
    final status = _closure?.status ?? 'DRAFT';
    final m = _metrics;

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      appBar: AppBar(
        title: Text('Actual Year Closing & Carry-Forward Preparation (${ayProvider.activeYearName})'),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Workflow Step Header
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Annual Session Finalization Workflow',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _buildStepBadge('1. DRAFT', status == 'DRAFT', Colors.grey),
                            _buildStepArrow(),
                            _buildStepBadge('2. VERIFIED', status == 'VERIFIED', Colors.orange),
                            _buildStepArrow(),
                            _buildStepBadge('3. FINALIZED', status == 'FINALIZED', Colors.green),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (status == 'DRAFT')
                              ElevatedButton.icon(
                                onPressed: _isProcessing ? null : _verifyYear,
                                icon: const Icon(Icons.check_circle_outline, size: 16),
                                label: const Text('Verify Actual Data'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.orange.shade800,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            if (status == 'VERIFIED') ...[
                              ElevatedButton.icon(
                                onPressed: _isProcessing ? null : _finalizeYear,
                                icon: const Icon(Icons.lock_outline, size: 16),
                                label: const Text('Finalize Academic Session'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green.shade800,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              OutlinedButton.icon(
                                onPressed: _isProcessing ? null : _reopenYear,
                                icon: const Icon(Icons.edit, size: 16),
                                label: const Text('Back to Draft'),
                              ),
                            ],
                            if (status == 'FINALIZED')
                              OutlinedButton.icon(
                                onPressed: _isProcessing ? null : _reopenYear,
                                icon: const Icon(Icons.lock_open_outlined, size: 16),
                                label: const Text('Reopen Session (Audit Correction)'),
                                style: OutlinedButton.styleFrom(foregroundColor: Colors.amber.shade900),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Verification Summary Table
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pre-Closing Audit Verification Summary',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 16),
                        Table(
                          border: TableBorder.all(color: Colors.grey.shade200),
                          children: [
                            TableRow(
                              decoration: BoxDecoration(color: Colors.teal.shade50),
                              children: const [
                                Padding(padding: EdgeInsets.all(10), child: Text('Audit Check Parameter', style: TextStyle(fontWeight: FontWeight.bold))),
                                Padding(padding: EdgeInsets.all(10), child: Text('Calculated Final Value', style: TextStyle(fontWeight: FontWeight.bold))),
                                Padding(padding: EdgeInsets.all(10), child: Text('Reconciliation Status', style: TextStyle(fontWeight: FontWeight.bold))),
                              ],
                            ),
                            TableRow(
                              children: [
                                const Padding(padding: EdgeInsets.all(10), child: Text('Total Enrolled Students')),
                                Padding(padding: const EdgeInsets.all(10), child: Text('${m?.totalStudents ?? 0}')),
                                const Padding(padding: EdgeInsets.all(10), child: Text('✅ Census Recorded', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold))),
                              ],
                            ),
                            TableRow(
                              children: [
                                const Padding(padding: EdgeInsets.all(10), child: Text('Sanctioned Budget vs Expenditure')),
                                Padding(padding: const EdgeInsets.all(10), child: Text('Alloc: ₹${(m?.totalBudget ?? 0).toStringAsFixed(0)} | Exp: ₹${(m?.totalExpenditure ?? 0).toStringAsFixed(0)}')),
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    m?.isBudgetExceeded == true ? '⚠️ Over-run: ₹${m?.excessBudget.toStringAsFixed(0)}' : '✅ Within Budget',
                                    style: TextStyle(color: m?.isBudgetExceeded == true ? Colors.red : Colors.green, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            TableRow(
                              children: [
                                const Padding(padding: EdgeInsets.all(10), child: Text('Physical Closing Stock Units')),
                                Padding(padding: const EdgeInsets.all(10), child: Text('${m?.totalClosingStock ?? 0} Units')),
                                const Padding(padding: EdgeInsets.all(10), child: Text('📦 Ready for Carry-Forward', style: TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.bold))),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildStepBadge(String label, bool isActive, Color activeColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isActive ? activeColor.withOpacity(0.15) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isActive ? activeColor : Colors.grey.shade300, width: isActive ? 2 : 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isActive ? activeColor : Colors.grey.shade600,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildStepArrow() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 12),
      child: Icon(Icons.arrow_forward, size: 16, color: Colors.grey),
    );
  }
}
