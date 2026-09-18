import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

// Screens — Master Data
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/dashboard/uniform_dashboard_screen.dart';
import 'screens/master_data/region_management_screen.dart';
import 'screens/master_data/zone_management_screen.dart';
import 'screens/master_data/school_management_screen.dart';
import 'screens/master_data/budget_management_screen.dart';

// Screens — Configuration
import 'screens/configuration/academic_year_screen.dart';
import 'screens/master_data/textbook_home_screen.dart';
import 'screens/master_data/textbook_management_screen.dart';
import 'screens/master_data/notebook_management_screen.dart';
import 'screens/master_data/uniform_management_screen.dart';
import 'screens/configuration/uniform_configuration_screen.dart';
import 'screens/configuration/tailoring_cost_screen.dart';
import 'screens/configuration/notebook_configuration_screen.dart';

// Screens — Distribution
import 'screens/distribution/student_count_screen.dart';
import 'screens/distribution/textbook_distribution_screen.dart';
import 'screens/distribution/notebook_distribution_screen.dart';
import 'screens/distribution/uniform_distribution_screen.dart';

// Screens — Reports
import 'screens/reports/govt_annexure_report_screen.dart';
import 'screens/reports/general_reports_screen.dart';
import 'screens/reports/uniform_reports_screen.dart';

// Providers
import 'providers/master_data_provider.dart';
import 'providers/supply_data_provider.dart';
import 'providers/app_provider.dart';
import 'providers/distribution_data_provider.dart';

// Widgets
import 'widgets/app_sidebar.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()..loadInitialData()),
        ChangeNotifierProvider(create: (_) => MasterDataProvider()..loadRegions()),
        ChangeNotifierProvider(create: (_) => SupplyDataProvider()),
        ChangeNotifierProvider(create: (_) => DistributionDataProvider()..loadSchools()),
      ],
      child: const DSEWindowsApp(),
    ),
  );
}

class DSEWindowsApp extends StatelessWidget {
  const DSEWindowsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return FluentApp(
      title: 'DSE Portal',
      debugShowCheckedModeBanner: false,
      theme: FluentThemeData(
        accentColor: AccentColor.swatch({
          'darkest': const Color(0xFF3730a3),
          'darker': const Color(0xFF4338ca),
          'dark': const Color(0xFF4f46e5),
          'normal': const Color(0xFF6366f1),
          'light': const Color(0xFF818cf8),
          'lighter': const Color(0xFFa5b4fc),
          'lightest': const Color(0xFFc7d2fe),
        }),
        visualDensity: VisualDensity.standard,
        fontFamily: 'Segoe UI',
        micaBackgroundColor: const Color(0xFFF9FAFB),
      ),
      home: const MainAppShell(),
    );
  }
}

/// Flat ordered list of all screens — index must match constants in app_sidebar.dart
final List<Widget> _allScreens = [
  const DashboardScreen(),         // 0  kDashboard
  const RegionManagementScreen(),  // 1  kRegions
  const ZoneManagementScreen(),    // 2  kZones
  const SchoolManagementScreen(),  // 3  kSchools
  const BudgetManagementScreen(),  // 4  kBudget
  const AcademicYearScreen(),      // 5  kAcademicYear
  const TextbookManagementScreen(), // 6 kTextbooks
  const NotebookManagementScreen(), // 7 kNotebooks
  const UniformManagementScreen(),  // 8 kUniforms
  const UniformConfigurationScreen(), // 9 kUniformConfig
  const TailoringCostScreen(),      // 10 kTailoringCosts
  const NotebookConfigurationScreen(), // 11 kNotebookConfig
  const StudentCountScreen(),       // 12 kStudentCounts
  const TextbookDistributionScreen(), // 13 kTextbookDist
  const NotebookDistributionScreen(), // 14 kNotebookDist
  const UniformDistributionScreen(),  // 15 kUniformDist
  const GovtAnnexureReportScreen(), // 16 kGovtAnnexure
  const GeneralReportsScreen(),     // 17 kGeneralReports
  const UniformDashboardScreen(),   // 18 kUniformDashboard
  const UniformReportsScreen(),     // 19 kUniformReports
  const TextbookHomeScreen(),       // 20 kTextbookHome
];

class MainAppShell extends StatefulWidget {
  const MainAppShell({super.key});

  @override
  State<MainAppShell> createState() => _MainAppShellState();
}

class _MainAppShellState extends State<MainAppShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AppSidebar(
          selectedIndex: _selectedIndex,
          onIndexChanged: (i) => setState(() => _selectedIndex = i),
        ),
        Expanded(
          child: IndexedStack(
            index: _selectedIndex,
            children: _allScreens,
          ),
        ),
      ],
    );
  }
}
