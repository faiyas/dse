# DSE Procurement & Distribution Management System

[![Flutter Desktop](https://img.shields.io/badge/Flutter-Desktop%20(Windows)-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)](https://dart.dev)
[![Database](https://img.shields.io/badge/Database-SQLite%20(FFI)-003B57?logo=sqlite)](https://sqlite.org)
[![Tests](https://img.shields.io/badge/Tests-All%20Suites%20Passing-44CC11)](test)
[![License](https://img.shields.io/badge/Government-Directorate%20of%20School%20Education%2C%20Puducherry-002147)](https://schooledn.py.gov.in)

> **Official Software Platform for the Directorate of School Education (DSE), Government of Puducherry.**  
> An end-to-end multi-tier procurement, student census aggregation, inventory control, and statutory government sanction automation system for **Uniforms**, **Textbooks (NCERT & Samacheer)**, **Notebooks (Exercise & Cursive)**, **Footwear (Shoes)**, **School Bags**, and **Stitching Subsidies**.

---

## Table of Contents
- [1. Executive Summary & Core Schemes](#1-executive-summary--core-schemes)
- [2. System & Codebase Structure](#2-system--codebase-structure)
  - [Architecture Layers](#architecture-layers)
  - [Project Directory Tree](#project-directory-tree)
  - [Database Schema & Data Dictionary](#database-schema--data-dictionary)
- [3. End-to-End Operational Flow](#3-end-to-end-operational-flow)
  - [Data Lifecycle Flowchart](#data-lifecycle-flowchart)
  - [Phase 1: Academic Year & Master Hierarchy Setup](#phase-1-academic-year--master-hierarchy-setup)
  - [Phase 2: Student Census & Demographics Aggregation](#phase-2-student-census--demographics-aggregation)
  - [Phase 3: Welfare Scheme Specification & Quota Rules](#phase-3-welfare-scheme-specification--quota-rules)
  - [Phase 4: 3-Tier Inventory & Warehouse Logistics](#phase-4-3-tier-inventory--warehouse-logistics)
  - [Phase 5: Dynamic Indent & Procurement Calculation](#phase-5-dynamic-indent--procurement-calculation)
  - [Phase 6: Statutory Sanction Statements & Official Reporting](#phase-6-statutory-sanction-statements--official-reporting)
  - [Phase 7: Academic Year Closure & Stock Rollover](#phase-7-academic-year-closure--stock-rollover)
- [4. Step-by-Step User Guide (How to Use the Application)](#4-step-by-step-user-guide-how-to-use-the-application)
  - [4.1 Launching the App & App Lock Authentication](#41-launching-the-app--app-lock-authentication)
  - [4.2 Switching Academic Sessions & Data Modes](#42-switching-academic-sessions--data-modes)
  - [4.3 Configuring Schools & Enabling Welfare Schemes](#43-configuring-schools--enabling-welfare-schemes)
  - [4.4 Managing Student Census (Data Matrix & Excel Bulk Upload)](#44-managing-student-census-data-matrix--excel-bulk-upload)
  - [4.5 Setting Up Scheme Catalogs, Rates & Entitlement Quotas](#45-setting-up-scheme-catalogs-rates--entitlement-quotas)
  - [4.6 Operating Central Warehouse Stock on Hand & Zonal Depots](#46-operating-central-warehouse-stock-on-hand--zonal-depots)
  - [4.7 Generating & Exporting Official Indents & Reports](#47-generating--exporting-official-indents--reports)
  - [4.8 Printing Statutory Sanction Orders & Directorate Annexures](#48-printing-statutory-sanction-orders--directorate-annexures)
  - [4.9 System Administration, Backup, Restore & Test Seeding](#49-system-administration-backup-restore--test-seeding)
- [5. Setup & Installation](#5-setup--installation)
- [6. Running Automated Tests](#6-running-automated-tests)
- [7. Git Repository Synchronization & Push](#7-git-repository-synchronization--push)
- [8. Directorate Information & Contact](#8-directorate-information--contact)

---

## 1. Executive Summary & Core Schemes

Every academic year, the Directorate of School Education (DSE), Government of Puducherry, procures and distributes essential educational welfare materials to over a hundred thousand eligible government and government-aided school students across four geographically isolated regions: **Puducherry**, **Karaikal**, **Mahe**, and **Yanam**.

This enterprise Windows desktop application replaces manual spreadsheets and paper-intensive indents with an automated, audit-compliant system governing 5 critical welfare schemes:

1. **Free Supply of Uniforms & Stitching Charges**:
   - Fabric meter allocation (Shirting, Suiting, Churidar/Salwar) with statutory **2-set annual multiplier**.
   - Direct-benefit tailoring subsidy reimbursements segmented by demographic caste (**SC**, **OEBC**, **General**).
2. **Free Supply of Textbooks**:
   - **NCERT Syllabus**: Standards I to XII in English and regional mediums.
   - **Samacheer Kalvi Syllabus**: Trimester terms (Term 1, 2, 3) and full-year editions.
   - Cross-syllabus language entitlement rules (e.g., regional language textbooks issued to NCERT schools).
3. **Free Supply of Notebooks**:
   - **Exercise Notebooks**: 80-page, 120-page, 160-page, and 200-page specifications (Composition, Four-Line, Graph, Long Ruled, Long Unruled, Short Ruled, Two-Line Accounts).
   - **Cursive Writing Notebooks**: Dedicated English Cursive and Tamil Cursive series with Higher Secondary stream-specific counts.
4. **Free Supply of Footwear (Shoes) & School Bags**:
   - Standard-specific allocations in pairs and units.
5. **Multi-Tier Stock Logistics & Statutory Indents**:
   - Dynamic indenting with Central Warehouse **Stock On Hand** deductions, contingency buffers (+3.0% / +5.0%), publisher discount deductions, and 8-row financial sanction orders for Cabinet/Treasury approval.

---

## 2. System & Codebase Structure

### Architecture Layers

The software follows a clean, decoupled multi-layered architecture:

```
+---------------------------------------------------------------------------------+
|                           PRESENTATION LAYER (FLUTTER)                          |
|  - DesktopShell (Sidebar, Header, Year Picker, Mode Switcher, Security Lock)     |
|  - Screen Views: Dashboard, Students, Uniforms, Textbooks, Notebooks, Reports   |
|  - Custom DataTables with 2D horizontal scrolling & dynamic responsive layouts  |
+---------------------------------------------------------------------------------+
                                         |
                                         v
+---------------------------------------------------------------------------------+
|                       STATE MANAGEMENT & PROVIDERS LAYER                        |
|  - AcademicYearProvider  (Year session lifecycle & reactive query rebinding)    |
|  - DataModeProvider      (Toggle between Estimation and Actual census modes)    |
|  - SecurityProvider      (SHA-256 PIN auth, auto-lock timeout, privilege gates) |
|  - NavigationProvider    (Module routing and nested view state)                 |
+---------------------------------------------------------------------------------+
                                         |
                                         v
+---------------------------------------------------------------------------------+
|                         BUSINESS SERVICES & ENGINES                             |
|  - ReportService               (Statutory indents, combined stock, 4 regions)   |
|  - ExcelService                (XLSX generation, 2-tab Zone-Region Abstract)    |
|  - ProcurementBudgetService    (Ceilings, financial allocations, expenditure)   |
|  - UniformCalculationService   (2-set fabric multipliers, tailoring subsidies)  |
|  - NotebookCalculationService  (Exercise & Cursive quota aggregators)           |
|  - SanctionReportService       (8-row SC/OEBC Cabinet financial sanctions)      |
|  - BackupService               (Encrypted sqlite snapshot backup & restore)     |
+---------------------------------------------------------------------------------+
                                         |
                                         v
+---------------------------------------------------------------------------------+
|                         REPOSITORIES & DAO LAYER                                |
|  - AcademicYearRepository      - SchoolRepository        - StudentRepository    |
|  - TextbookRepository          - UniformRepository       - NotebookRepository   |
|  - WarehouseStockRepository    - ZoneHeadStockRepository - BudgetRepository     |
+---------------------------------------------------------------------------------+
                                         |
                                         v
+---------------------------------------------------------------------------------+
|                       LOCAL PERSISTENCE (SQLite FFI)                            |
|  - File: dse_procurement.sqlite (Embedded offline database)                     |
|  - ACID transactional integrity, foreign key cascades, dynamic schema migrator |
+---------------------------------------------------------------------------------+
```

### Project Directory Tree

```
dse_procurement/
├── assets/
│   └── images/                       # State emblem, official badges, background assets
├── lib/
│   ├── core/
│   │   ├── app_snackbar.dart         # Standardized user notification banners
│   │   ├── app_theme.dart            # Official government color tokens & Material 3 styles
│   │   └── crypto_utils.dart         # Security hashing and encryption utilities
│   ├── database/
│   │   └── database_helper.dart      # SQLite connection manager, schema migrations, wipe & seed
│   ├── models/                       # Domain data transfer & report entities
│   │   ├── cloth_material_requirement_model.dart
│   │   ├── item_wise_indent_model.dart
│   │   ├── procurement_budget_model.dart
│   │   ├── sanction_report_model.dart
│   │   ├── scheme_financial_abstract_model.dart
│   │   ├── school_wise_cloth_requirement_model.dart
│   │   ├── school_wise_pieces_requirement_model.dart
│   │   ├── stitching_cost_model.dart
│   │   └── student_model.dart
│   ├── providers/                    # Reactive state containers
│   │   ├── academic_year_provider.dart
│   │   ├── actual_data_provider.dart
│   │   ├── comparison_provider.dart
│   │   ├── data_mode_provider.dart
│   │   ├── navigation_provider.dart
│   │   └── security_provider.dart
│   ├── repositories/                 # Data access layer interfacing with SQLite
│   │   ├── academic_year_repository.dart
│   │   ├── actual_budget_repository.dart
│   │   ├── actual_notebook_repository.dart
│   │   ├── actual_procurement_repository.dart
│   │   ├── actual_stock_repository.dart
│   │   ├── actual_student_repository.dart
│   │   ├── actual_textbook_repository.dart
│   │   ├── actual_uniform_repository.dart
│   │   ├── actual_year_closure_repository.dart
│   │   ├── budget_repository.dart
│   │   ├── master_dropdown_repository.dart
│   │   ├── notebook_repository.dart
│   │   ├── procurement_budget_repository.dart
│   │   ├── region_repository.dart
│   │   ├── school_repository.dart
│   │   ├── student_repository.dart
│   │   ├── textbook_repository.dart
│   │   ├── uniform_repository.dart
│   │   ├── warehouse_stock_repository.dart
│   │   ├── zone_head_stock_repository.dart
│   │   └── zone_repository.dart
│   ├── screens/                      # User interface controllers & views
│   │   ├── actual/                   # Mid-year actual count & variance reconciliation
│   │   ├── admin/                    # Masters: Academic sessions, schools, central stock
│   │   ├── dashboard/                # Analytics KPIs, executive charts & summaries
│   │   ├── lock/                     # PIN keypad and auto-lock security barrier
│   │   ├── notebooks/                # Notebook catalogs, ruling configurations, distribution
│   │   ├── reports/                  # Sanctions, Indents, School-Wise Pieces & Financial Abstracts
│   │   ├── settings/                 # Backup, restore, app security, and test data seed
│   │   ├── shell/                    # Desktop sidebar, top bar, breadcrumb navigation
│   │   ├── students/                 # Student census matrix, caste filters & bulk import
│   │   ├── textbooks/                # NCERT and Samacheer catalogs, allocations & stock
│   │   └── uniforms/                 # Fabric rules, tailoring subsidies, shoes & bags
│   ├── services/                     # Business logic, math engines & document serializers
│   │   ├── actual_import_service.dart
│   │   ├── actual_report_service.dart
│   │   ├── backup_service.dart
│   │   ├── excel_service.dart        # Multi-tab XLSX export with Zone-Region Abstract
│   │   ├── notebook_calculation_service.dart
│   │   ├── procurement_budget_service.dart
│   │   ├── report_service.dart       # Indent calculations with dynamic stock on hand
│   │   ├── sanction_report_service.dart
│   │   ├── statistics_print_service.dart
│   │   └── uniform_calculation_service.dart
│   ├── widgets/                      # Reusable UI controls (Action toolbars, scroll wrappers, charts)
│   └── main.dart                     # Application bootstrap and provider initializers
├── test/                             # Automated test suites covering logic, schemas & exports
├── windows/                          # Windows native C++ runner, icon assets & manifest
├── pubspec.yaml                      # Flutter dependencies and asset registrations
└── README.md                         # Project documentation
```

### Database Schema & Data Dictionary

The underlying embedded SQLite database enforces strict relational foreign-key integrity across academic sessions:

| Table | Primary / Unique Keys | Purpose & Key Fields |
| :--- | :--- | :--- |
| `academic_years` | `id` (PK), `name` (Unique) | Academic cycles (e.g. `2027-2028`), active state flag. |
| `regions` | `id` (PK), `code` (Unique) | The 4 regions: `PUDUCHERRY`, `KARAIKAL`, `MAHE`, `YANAM`. |
| `zones` | `id` (PK), `region_id` (FK) | Inspectorate zones headed by Zone Inspecting Officers. |
| `schools` | `id` (PK), `udise_code` (Unique) | Educational institutions, category (Govt/Aided), Zone assignment. |
| `school_benefit_settings`| `school_id` (FK) | Scheme flags: `ncert_enabled`, `samacheer_enabled`, `notebook_enabled`, `uniform_enabled`, `shoe_enabled`, `bag_enabled`. |
| `student_counts` | `id` (PK), `school_id`, `academic_year_id`, `class_level_id` | Enrolled Boys and Girls headcounts per class standard (LKG to XII). |
| `caste_student_counts` | `id` (PK), `student_count_id` | Caste segregation (`SC`, `OEBC`, `General`) per class headcount. |
| `uniform_items` | `id` (PK), `code` (Unique) | Fabric titles, unit price, shirting/suiting/churidar specifications. |
| `textbooks` | `id` (PK), `code` (Unique) | Book catalog, syllabus (`NCERT` vs `Samacheer`), medium, standard, unit price. |
| `notebook_items` | `id` (PK), `code` (Unique) | Notebook catalog, ruling, page count, notebook type (`Exercise` vs `Cursive`), unit price. |
| `notebook_configurations`| `notebook_item_id`, `class_level_id` | Standard quota: Number of notebooks issued per enrolled student in each standard. |
| `warehouse_stock_entries`| `academic_year_id`, `scheme_type`, `item_id` | Central State Warehouse inventory: Opening stock & supplier receipts (Stock On Hand). |
| `zone_head_stock_entries`| `academic_year_id`, `zone_id`, `item_id` | Zonal depot quota distributions dispatched from the Central Warehouse. |
| `global_budgets` | `academic_year_id` (Unique) | Statutory budget caps for Uniforms, Textbooks, Notebooks, and Tailoring. |

---

## 3. End-to-End Operational Flow

### Data Lifecycle Flowchart

```mermaid
flowchart TD
    subgraph S1["PHASE 1: Foundation & Master Setup"]
        A["Set Active Academic Session (e.g., 2027-2028)"] --> B["Configure 4 Regions & Inspectorate Zones"]
        B --> C["Register Schools & Toggle Entitlement Schemes"]
        C --> D["Establish Annual Global Budget Ceilings"]
    end

    subgraph S2["PHASE 2: Student Census Collection"]
        E["Enter Student Census (Boys & Girls across SC, OEBC, General)"]
        E --> F{"Choose Working Data Mode"}
        F -->|"Tender Planning"| G["Estimation Mode (Gross Enrolled Demand)"]
        F -->|"Ground Verification"| H["Actual Mode (Post-Admission Tallied)"]
    end

    subgraph S3["PHASE 3: Welfare Scheme Specification & Quota Rules"]
        I["Uniform Fabric Mult (2 Sets) & Tailoring Rates"]
        J["Textbook Allocation & Language Cross-Syllabus Rules"]
        K["Notebook Quota Mapping (Exercise & Cursive per Class)"]
        L["Footwear (Shoes) & School Bag Rules"]
    end

    subgraph S4["PHASE 4: 3-Tier Logistics & Stock Control"]
        M["Central Warehouse Inward (Supplier Receipts + Opening Stock = Stock on Hand)"]
        M --> N["Zone Head Depot Allocations (Inward from Central)"]
        N --> O["School-Level Inward & Beneficiary Distribution"]
    end

    subgraph S5["PHASE 5: Indent & Procurement Calculation"]
        P["Gross Statutory Demand = Census Headcount × Scheme Multipliers"]
        P --> Q["Deduct Central Warehouse Stock on Hand (Dynamic fallback to '0')"]
        Q --> R["Net Indent Requirement = Gross Demand - Stock on Hand"]
        R --> S["Add Buffer Contingency (+3.0% / +5.0%) & Deduct Publisher Discount"]
        S --> T["Final Sanction Quantity & Financial Outlay"]
    end

    subgraph S6["PHASE 6: Official Sanctions & Directorate Reporting"]
        U["School-Wise Pieces Requirement Report (Dual-Tab Excel with Zone-Region Abstract)"]
        V["Statutory Indent Statements (Combined Sum, Consolidated, 4 Regional Views)"]
        W["8-Row Cabinet Sanction Orders (SC & OEBC Financial Subsidies)"]
    end

    subgraph S7["PHASE 7: Year Closure & Rollover"]
        X["Closing Stock Reconciliation at Central & Zonal Depots"]
        X --> Y["Automated Rollover of Surplus Stock to Next Session"]
    end

    S1 --> S2
    S2 --> S3
    S3 --> S4
    S4 --> S5
    S5 --> S6
    S6 --> S7
```

### Phase Breakdown

- **Phase 1: Academic Year & Master Hierarchy Setup**:  
  Sets the active operational context. All database tables strictly isolate data by `academic_year_id`. Masters define the 4 regions (*Puducherry, Karaikal, Mahe, Yanam*), inspectorate zones, and schools. Each school has independent toggles for whether its students receive Uniforms, Textbooks (NCERT / Samacheer), Notebooks, Shoes, or Bags.
- **Phase 2: Student Census & Demographics Aggregation**:  
  Headcounts are categorized by 16 standard levels (LKG, UKG, Class I through Class X, plus Class XI & XII General and Accounts streams) and 3 caste communities (*SC*, *OEBC*, *General*).  
  - *Estimation Mode*: Used to initiate government tenders and bulk mill indents months in advance.  
  - *Actual Mode*: Captured after admissions close for exact distribution, audit reconciliation, and variance analysis.
- **Phase 3: Welfare Scheme Specification & Quota Rules**:  
  - *Uniforms*: Calculates required shirting, suiting, and churidar cloth lengths based on grade-level specs and applies the statutory **2-set multiplier**. Configures caste-specific tailoring cost subsidies.  
  - *Textbooks*: Maps textbooks to classes; applies language rules to allocate Samacheer language books to NCERT schools.  
  - *Notebooks*: Maps standard-specific quotas (e.g. 4 composition books + 2 four-lined books for Class 3) across exercise and cursive catalogs.  
  - *Shoes & Bags*: Sets standard-level eligibility criteria.
- **Phase 4: 3-Tier Inventory & Warehouse Logistics**:  
  Maintains inventory across 3 levels:  
  1. *Tier 1 (Central Warehouse)*: Inward stock from mills and printers + previous year rollover.  
  2. *Tier 2 (Zone Head Depots)*: Quota dispatches to regional inspectorates.  
  3. *Tier 3 (Schools)*: Direct receipt by school heads for beneficiary issuance.
- **Phase 5: Dynamic Indent & Procurement Calculation**:  
  Computes total net requirements:  
  $$\text{Net Indent Copies} = (\text{Enrolled Students} \times \text{Class Quota}) - \text{Warehouse Stock on Hand}$$  
  If stock on hand is 0 or unrecorded, the engine dynamically renders `0` (never blank), ensuring dynamic, uncorrupted calculations. It then adds a configurable buffer percentage (e.g. 3% or 5%) with title-level exclusions to arrive at final sanction orders.
- **Phase 6: Statutory Sanction Statements & Official Reporting**:  
  Generates Directorate-ready outputs:  
  - *School-Wise Pieces Requirement*: Comprehensive item requirements per school with a dedicated **Zone & Region Abstract** tab grouping totals by zone, region, and state.  
  - *Statutory Indents*: Tabbed views for *All 4 Regions (Combined Sum)*, *Consolidated*, *Puducherry*, *Karaikal*, *Mahe*, *Yanam*, and *Finance Abstract*.  
  - *Sanction Orders*: 8-row financial sanction statements for SC and OEBC welfare accounts ready for Treasury clearance.
- **Phase 7: Academic Year Closure & Stock Rollover**:  
  Reconciles physical inventory and automatically rolls over surplus balances into the opening stock of the subsequent academic session.

---

## 4. Step-by-Step User Guide (How to Use the Application)

### 4.1 Launching the App & App Lock Authentication
1. Launch `dse_procurement.exe` on Windows.
2. If **App Lock** is enabled, an authentication barrier will prompt for the **6-digit Master PIN**.
3. Enter your PIN via the on-screen numeric keypad or keyboard to unlock the dashboard.
4. *Tip:* Manage or change the PIN under **Settings $\rightarrow$ App Security**. When away from your desk, click **Lock Application** in the top navigation bar to secure sensitive financial data.

### 4.2 Switching Academic Sessions & Data Modes
1. **Academic Session**: Look at the top bar dropdown (e.g., `Session: 2027-2028`). Select any configured session. The entire application instantly re-binds all queries and inventory to that session.
2. **Data Mode Switcher**: In the header, toggle between **ESTIMATION** and **ACTUAL**:
   - Select **ESTIMATION** during annual planning and tender forecasting.
   - Select **ACTUAL** when ground admissions are finalized for precise distribution audits.

### 4.3 Configuring Schools & Enabling Welfare Schemes
1. Navigate to **Administration $\rightarrow$ Schools Directory**.
2. Select a Region and Zone to view affiliated schools.
3. Click any school row or **Edit School** to open **School Benefit Settings**:
   - Check or uncheck schemes: `NCERT Textbooks`, `Samacheer Textbooks`, `Exercise Notebooks`, `Cursive Notebooks`, `Uniforms`, `Shoes & Bags`.
   - Specify start/end standards (e.g., Primary School: Class 1 to 5).
4. Save the changes. Entitlements will instantly reflect in reports.

### 4.4 Managing Student Census (Data Matrix & Excel Bulk Upload)
1. Navigate to **Students $\rightarrow$ Student Demographics**.
2. Select a school to view its class-wise matrix (LKG to XII).
3. **Manual Entry**: Enter Boys and Girls counts for **SC**, **OEBC**, and **General** categories. Totals calculate dynamically.
4. **Excel Bulk Import**:
   - Click **Export Census Template** to download an Excel sheet with UDISE codes.
   - Fill in headcounts from schools.
   - Click **Import Census Excel** to ingest hundreds of schools simultaneously with instant data validation.

### 4.5 Setting Up Scheme Catalogs, Rates & Entitlement Quotas
- **Uniforms**: Open **Uniforms $\rightarrow$ Uniform Items** to define fabric types (e.g. Shirting, Suiting) and rates. Under **Tailoring Cost Config**, set subsidy rates per caste group.
- **Textbooks**: Open **Textbooks $\rightarrow$ NCERT Catalog** or **Samacheer Catalog** to manage title codes, classes, mediums, and unit rates.
- **Notebooks**: Open **Notebooks $\rightarrow$ Notebook Catalog** to configure notebook codes (e.g. `E_COMPO6`, `C_CURSIVE12`), ruling types, page counts, and stream specifications (General vs. Accounts). Under **Allocation Rules**, define how many books each student receives in every class.

### 4.6 Operating Central Warehouse Stock on Hand & Zonal Depots
1. Navigate to **Administration $\rightarrow$ Warehouse Stock** or the stock tab in each scheme module.
2. Select the Scheme: *Uniforms*, *NCERT*, *Samacheer*, or *Notebooks*.
3. Record:
   - **Opening Stock**: Carried over from last year or physical audit count.
   - **Stock Received**: Inward deliveries from suppliers/printers.
4. **Stock On Hand** is calculated as $\text{Opening Stock} + \text{Received Stock}$.
5. To allocate stock to inspectorates, open **Zone Head Stock** and dispatch quotas to specific zones.

### 4.7 Generating & Exporting Official Indents & Reports
1. Navigate to **Reports & Annexures $\rightarrow$ Statutory Indent Statement**.
2. Choose your filter options:
   - **Community**: `SC Students`, `OEBC Students`, or `All Communities`.
   - **Buffer %**: Adjust contingency buffer (e.g., 3.0% or 5.0%).
   - **Buffer Exclusions**: Exclude non-buffer items using the "Except" selector.
3. Review tabs:
   - **All 4 Regions (Combined Sum)**: Territory-wide summary showing *Actual Req*, *Stock On Hand* (dynamically falls back to 0), *Net Req*, *Buffer*, and *Final Sanction Copies*.
   - **All 4 Regions (Consolidated)**: Side-by-side regional comparison.
   - **Puducherry / Karaikal / Mahe / Yanam**: Region-specific breakdowns.
   - **Finance Abstract**: Budget ceiling vs. actual financial commitment.
4. **Exporting Excel (.xlsx)**:
   - Click **Export Excel (.xlsx)**.
   - In the **School-Wise Pieces Requirement** module, the exported Excel file includes two dedicated worksheets:
     - **Sheet 1 (`School_Wise_Pieces_Requirement`)**: Detailed item-by-item school breakdown.
     - **Sheet 2 (`Zone_Region_Abstract`)**: Complete 3-tier summary containing Zone Totals, Regional Totals, State Abstract Recap, and official signature blocks.

### 4.8 Printing Statutory Sanction Orders & Directorate Annexures
1. Navigate to **Reports $\rightarrow$ Sanction Reports**.
2. Select the statutory statement:
   - *Statement 1*: Classes I to VIII (Primary/Elementary).
   - *Statement 2*: LKG/UKG and Classes IX to XII (Secondary/Higher Secondary).
   - *8-Row Composite Sanction Statement*: Official cabinet layout.
3. Click **Print Official Statement** to preview and print high-resolution vector documents formatted for official DSE and Finance Department signatures.

### 4.9 System Administration, Backup, Restore & Test Seeding
1. Open **Settings & Security**:
   - **Create Backup**: Generates a timestamped, encrypted database snapshot in `C:\Users\<User>\AppData\Roaming\com.example\dse_procurement\DSEProcurement\backups\`.
   - **Restore Backup**: Restores an earlier snapshot in seconds.
   - **Test Data Tools (Wipe & Seed)**: For staging, demonstration, and quality audits, click **Wipe & Seed Single School Test Data** to reset the database and seed a sample school with all 14 classes, 280 students, and active notebook schemes.

---

## 5. Setup & Installation

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (Version 3.22.0 or newer).
- [Dart SDK](https://dart.dev/get-dart) (Version 3.4.0 or newer).
- Visual Studio 2022 with **Desktop development with C++** workload installed.
- Git.

### Clone and Install
```bash
# 1. Clone the repository
git clone https://github.com/faiyas/dse.git
cd dse/flutter

# 2. Fetch dependencies
flutter pub get

# 3. Verify Windows desktop support
flutter config --enable-windows-desktop
flutter doctor
```

### Running Locally
```bash
# Launch the application in Windows desktop mode
flutter run -d windows
```

### Building Release Executable
```bash
# Compile an optimized standalone Windows release executable
flutter build windows --release
```
The compiled release executable and bundle will be generated at:  
`build/windows/x64/runner/Release/`

---

## 6. Running Automated Tests

The repository contains extensive automated test suites covering database migrations, math engines, Excel imports/exports, deduplication, and statutory report formatting.

```bash
# Run the complete test suite
flutter test

# Run code analysis and verify lint compliance
dart analyze lib test
```

### Key Test Coverage Highlights
- **Academic Year Isolation**: Verifies complete transactional data isolation across sessions.
- **Sanction Statements**: Asserts 100% mathematical accuracy on statutory 8-row SC & OEBC sanction orders.
- **Fabric Calculation Engine**: Validates 2-set multiplier, gender fabric allocation, and tailoring reimbursements.
- **Cross-Syllabus Allocation**: Confirms proper issuance of Samacheer language books to NCERT schools.
- **Stock Rollover**: Confirms closing balance calculations roll over to subsequent academic sessions with zero data loss.
- **Excel Roundtrip & Zone-Region Abstract**: Validates export and multi-tab structure.
- **Indent Deduplication & Dynamic Stock**: Validates that stock on hand defaults to '0' dynamically and calculates correct net sanction quantities.

---

## 7. Git Repository Synchronization & Push

Only clean, required Flutter project files are tracked in this repository (all build folders, local test databases, and legacy code have been excluded).

To review your local status and push your commits to GitHub from your command line:

```powershell
# 1. Navigate to the project root
cd D:\project\dse

# 2. Review git status
git status

# 3. Push to your GitHub repository
git push origin main
```

---

## 8. Directorate Information & Contact

**Directorate of School Education (DSE)**  
Government of Puducherry  
Perunthalaivar Kamarajar Centenary Educational Complex,  
Anna Nagar, Puducherry - 605 005.  
Official Website: [https://schooledn.py.gov.in](https://schooledn.py.gov.in)
