import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import '../../providers/master_data_provider.dart';
import '../../providers/app_provider.dart';

class BudgetManagementScreen extends StatefulWidget {
  const BudgetManagementScreen({super.key});

  @override
  State<BudgetManagementScreen> createState() => _BudgetManagementScreenState();
}

class _BudgetManagementScreenState extends State<BudgetManagementScreen> {
  final _formKey = GlobalKey<FormState>();
  
  final _uniformController = TextEditingController();
  final _ncertBooksController = TextEditingController();
  final _samacheerBooksController = TextEditingController();
  final _ncertNotesController = TextEditingController();
  final _samacheerNotesController = TextEditingController();

  GlobalBudget? _currentBudget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<MasterDataProvider>(context, listen: false).loadBudgets();
      _loadCurrentBudget();
    });
  }

  void _loadCurrentBudget() {
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    final masterProvider = Provider.of<MasterDataProvider>(context, listen: false);
    
    if (appProvider.activeAcademicYearId != null) {
      final budget = masterProvider.budgets.where((b) => b.academicYearId == appProvider.activeAcademicYearId).firstOrNull;
      if (budget != null) {
        setState(() {
          _currentBudget = budget;
          _uniformController.text = budget.uniformBudget.toString();
          _ncertBooksController.text = budget.ncertBooksBudget.toString();
          _samacheerBooksController.text = budget.samacheerBooksBudget.toString();
          _ncertNotesController.text = budget.ncertNotesBudget.toString();
          _samacheerNotesController.text = budget.samacheerNotesBudget.toString();
        });
      }
    }
  }

  void _saveBudget() {
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    if (appProvider.activeAcademicYearId == null) {
      displayInfoBar(context, builder: (context, close) => const InfoBar(
        title: Text('No Active Academic Year'),
        content: Text('Please select an active academic year before setting budget.'),
        severity: InfoBarSeverity.error,
      ));
      return;
    }

    final newBudget = GlobalBudget(
      id: _currentBudget?.id,
      academicYearId: appProvider.activeAcademicYearId!,
      uniformBudget: double.tryParse(_uniformController.text) ?? 0,
      ncertBooksBudget: double.tryParse(_ncertBooksController.text) ?? 0,
      samacheerBooksBudget: double.tryParse(_samacheerBooksController.text) ?? 0,
      ncertNotesBudget: double.tryParse(_ncertNotesController.text) ?? 0,
      samacheerNotesBudget: double.tryParse(_samacheerNotesController.text) ?? 0,
    );

    Provider.of<MasterDataProvider>(context, listen: false).saveBudget(newBudget);
    
    displayInfoBar(context, builder: (context, close) => const InfoBar(
      title: Text('Success'),
      content: Text('Global budget saved successfully!'),
      severity: InfoBarSeverity.success,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    if (appProvider.activeAcademicYearId == null) {
      return const Center(child: Text('Please activate an Academic Year from the Dashboard first.'));
    }

    return ScaffoldPage(
      header: const PageHeader(
        title: Text('Global Budget Management'),
      ),
      content: Padding(
        padding: const EdgeInsets.all(24.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Set budget allocations for \${appProvider.activeAcademicYearName}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: InfoLabel(
                      label: 'Uniforms Budget (₹)',
                      child: TextBox(
                        controller: _uniformController,
                        placeholder: '0.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: InfoLabel(
                      label: 'NCERT Books Budget (₹)',
                      child: TextBox(
                        controller: _ncertBooksController,
                        placeholder: '0.00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: InfoLabel(
                      label: 'Samacheer Books Budget (₹)',
                      child: TextBox(
                        controller: _samacheerBooksController,
                        placeholder: '0.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: InfoLabel(
                      label: 'NCERT Notebooks Budget (₹)',
                      child: TextBox(
                        controller: _ncertNotesController,
                        placeholder: '0.00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: InfoLabel(
                      label: 'Samacheer Notebooks Budget (₹)',
                      child: TextBox(
                        controller: _samacheerNotesController,
                        placeholder: '0.00',
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(child: SizedBox()), // Empty spacer
                ],
              ),
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _saveBudget,
                child: const Text('Save Budget Allocations'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
