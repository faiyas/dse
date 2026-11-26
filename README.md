# DSE Procurement & Distribution Management System

[![Flutter Desktop](https://img.shields.io/badge/Flutter-Desktop%20(Windows)-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)](https://dart.dev)
[![Database](https://img.shields.io/badge/Database-SQLite%20(FFI)-003B57?logo=sqlite)](https://sqlite.org)
[![Tests](https://img.shields.io/badge/Tests-All%20Suites%20Passing-44CC11)](test)
[![License](https://img.shields.io/badge/Copyright-1103TECHSTUDIOS-002147)](#9-copyright--ownership)

> **Official Software Platform for the Directorate of School Education (DSE), Government of Puducherry.**  
> An end-to-end multi-tier procurement, student census aggregation, inventory control, and statutory government sanction automation system for **Uniforms**, **Textbooks (NCERT & Samacheer)**, **Notebooks (Exercise & Cursive)**, **Footwear (Shoes)**, **School Bags**, and **Stitching Subsidies**.

---

## Table of Contents
- [1. Executive Summary & Core Schemes](#1-executive-summary--core-schemes)
- [2. System Architecture & Codebase Structure](#2-system-architecture--codebase-structure)
  - [Architecture Layers](#architecture-layers)
  - [Project Directory Tree](#project-directory-tree)
- [3. Complete Database Architecture & Relational Data Flows](#3-complete-database-architecture--relational-data-flows)
  - [Entity-Relationship Diagram (ERD)](#entity-relationship-diagram-erd)
  - [Database Schema & Data Dictionary (All Tables)](#database-schema--data-dictionary-all-tables)
  - [Detailed Database Flows (Each & Every DB Flow Explained)](#detailed-database-flows-each--every-db-flow-explained)
    - [DB Flow 1: Academic Session Isolation & Context Binding](#db-flow-1-academic-session-isolation--context-binding)
    - [DB Flow 2: Geographic Hierarchy & School Entitlements](#db-flow-2-geographic-hierarchy--school-entitlements)
    - [DB Flow 3: Student Census & Demographic Ingestion (SC, OEBC, General)](#db-flow-3-student-census--demographic-ingestion-sc-oebc-general)
    - [DB Flow 4: Dual Working Modes & Variance Reconciliation (Estimation vs. Actual)](#db-flow-4-dual-working-modes--variance-reconciliation-estimation-vs-actual)
    - [DB Flow 5: Uniform Fabric & Tailoring Cost Engine (2-Set Multiplier)](#db-flow-5-uniform-fabric--tailoring-cost-engine-2-set-multiplier)
    - [DB Flow 6: Textbook Curricula & Cross-Syllabus Allocation](#db-flow-6-textbook-curricula--cross-syllabus-allocation)
    - [DB Flow 7: Notebook Catalog & Standard Quotas (Exercise vs. Cursive)](#db-flow-7-notebook-catalog--standard-quotas-exercise-vs-cursive)
    - [DB Flow 8: 3-Tier Inventory & Warehouse Logistics Pipeline](#db-flow-8-3-tier-inventory--warehouse-logistics-pipeline)
    - [DB Flow 9: Indent Formulation & Net Sanction Engine (Dynamic Stock on Hand)](#db-flow-9-indent-formulation--net-sanction-engine-dynamic-stock-on-hand)
    - [DB Flow 10: Multi-Tab Report Generation (School-Wise Pieces with Zone-Region Abstract)](#db-flow-10-multi-tab-report-generation-school-wise-pieces-with-zone-region-abstract)
    - [DB Flow 11: Financial Governance, Overrides & Statutory Sanction Abstracts](#db-flow-11-financial-governance-overrides--statutory-sanction-abstracts)
    - [DB Flow 12: Year-End Closure, Surplus Rollover & Snapshot Integrity](#db-flow-12-year-end-closure-surplus-rollover--snapshot-integrity)
- [4. End-to-End Operational Flow](#4-end-to-end-operational-flow)
  - [Lifecycle Flowchart](#lifecycle-flowchart)
  - [Phase-by-Phase Operational Narrative](#phase-by-phase-operational-narrative)
- [5. Step-by-Step User Guide (How to Use the Application)](#5-step-by-step-user-guide-how-to-use-the-application)
  - [5.1 Launching the App & App Lock Authentication](#51-launching-the-app--app-lock-authentication)
  - [5.2 Switching Academic Sessions & Data Modes](#52-switching-academic-sessions--data-modes)
  - [5.3 Configuring Schools & Enabling Welfare Schemes](#53-configuring-schools--enabling-welfare-schemes)
  - [5.4 Managing Student Census (Data Matrix & Excel Bulk Upload)](#54-managing-student-census-data-matrix--excel-bulk-upload)
  - [5.5 Setting Up Scheme Catalogs, Rates & Entitlement Quotas](#55-setting-up-scheme-catalogs-rates--entitlement-quotas)
  - [5.6 Operating Central Warehouse Stock on Hand & Zonal Depots](#56-operating-central-warehouse-stock-on-hand--zonal-depots)
  - [5.7 Generating & Exporting Official Indents & Reports](#57-generating--exporting-official-indents--reports)
  - [5.8 Printing Statutory Sanction Orders & Directorate Annexures](#58-printing-statutory-sanction-orders--directorate-annexures)
  - [5.9 System Administration, Backup, Restore & Test Seeding](#59-system-administration-backup-restore--test-seeding)
- [6. Setup & Installation](#6-setup--installation)
- [7. Running Automated Tests](#7-running-automated-tests)
- [8. Git Repository Synchronization & Push](#8-git-repository-synchronization--push)
- [9. Copyright & Ownership](#9-copyright--ownership)

---

## 1. Executive Summary & Core Schemes

Every academic year, the Directorate of School Education (DSE), Government of Puducherry, procures and distributes educational welfare materials to over a hundred thousand eligible students across four Union Territory regions: **Puducherry**, **Karaikal**, **Mahe**, and **Yanam**.

This enterprise Windows desktop application replaces paper workflows with an automated, audit-compliant system governing 5 critical schemes:

1. **Free Supply of Uniforms & Stitching Charges**:
   - Fabric meter allocation (Shirting, Suiting, Churidar/Salwar) with statutory **2-set annual multiplier**.
   - Direct-benefit tailoring subsidy reimbursements segmented by demographic caste (**SC**, **OEBC**, **General**).
2. **Free Supply of Textbooks**:
   - **NCERT Syllabus**: Standards I to XII in English and regional mediums.
   - **Samacheer Kalvi Syllabus**: Trimester terms (Term 1, 2, 3) and full-year editions.
   - Cross-syllabus language entitlement rules (regional language textbooks issued to NCERT schools).
3. **Free Supply of Notebooks**:
   - **Exercise Notebooks**: 80p, 120p, 160p, and 200p specifications (Composition, Four-Line, Graph, Long Ruled, Long Unruled, Short Ruled, Accounts).
   - **Cursive Writing Notebooks**: Dedicated English Cursive and Tamil Cursive series with Higher Secondary stream counts.
4. **Free Supply of Footwear (Shoes) & School Bags**:
   - Standard-specific allocations in pairs and units.
5. **Multi-Tier Stock Logistics & Statutory Indents**:
   - Dynamic indenting with Central Warehouse **Stock On Hand** deductions, contingency buffers (+3.0% / +5.0%), publisher discount deductions, and 8-row financial sanction orders for Cabinet/Treasury approval.

---

## 2. System Architecture & Codebase Structure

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

---

## 3. Complete Database Architecture & Relational Data Flows

The application is powered by an embedded ACID-compliant SQLite relational database (`dse_procurement.sqlite`) using foreign key constraints (`PRAGMA foreign_keys = ON;`) and cascading rules (`ON DELETE CASCADE`).

### Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    academic_years ||--o{ student_counts : "scopes (Estimation)"
    academic_years ||--o{ actual_student_counts : "scopes (Actual)"
    academic_years ||--o{ warehouse_stock_entries : "inventory session"
    academic_years ||--o{ zone_head_stock_entries : "quota session"
    academic_years ||--o{ uniform_distributions : "tracks"
    academic_years ||--o{ textbook_distributions : "tracks"
    academic_years ||--o{ notebook_distributions : "tracks"
    academic_years ||--|| global_budgets : "allocates"
    academic_years ||--o{ procurement_budget_allocations : "sub-allocates"

    regions ||--o{ zones : "contains"
    zones ||--o{ schools : "inspects"
    schools ||--|| school_benefit_settings : "entitlement flags"

    schools ||--o{ student_counts : "enrolls"
    class_levels ||--o{ student_counts : "grades"
    student_counts ||--o{ caste_student_counts : "breaks down by caste"
    caste_categories ||--o{ caste_student_counts : "categorizes (SC, OEBC)"

    schools ||--o{ actual_student_counts : "verified enrolls"
    class_levels ||--o{ actual_student_counts : "grades"
    actual_student_counts ||--o{ actual_caste_student_counts : "breaks down verified"
    caste_categories ||--o{ actual_caste_student_counts : "categorizes"

    uniform_items ||--o{ uniform_configurations : "cloth specifications"
    class_levels ||--o{ uniform_configurations : "grade requirement"
    uniform_items ||--o{ tailoring_costs : "stitching rates"
    class_levels ||--o{ tailoring_costs : "grade rates"

    textbooks ||--o{ textbook_configurations : "curricula allocation"
    class_levels ||--o{ textbook_configurations : "prescribed for"

    notebook_items ||--o{ notebook_configurations : "notebook quotas"
    class_levels ||--o{ notebook_configurations : "prescribed for"

    warehouse_stock_entries }o--|| academic_years : "Central Stock on Hand"
    zone_head_stock_entries }o--|| zones : "Zonal Depot Allocation"
```

---

### Database Schema & Data Dictionary (All Tables)

#### Group A: Core Administrative & Hierarchy Master
1. `academic_years`: The root relational driver.
   - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT UNIQUE, e.g. `'2027-2028'`), `start_date` (TEXT), `end_date` (TEXT), `is_active` (INTEGER 0/1), `is_archived` (INTEGER 0/1), `created_at` (TEXT), `updated_at` (TEXT).
2. `regions`: Geographical territories of the Union Territory.
   - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT), `code` (TEXT UNIQUE: `'PUDUCHERRY'`, `'KARAIKAL'`, `'MAHE'`, `'YANAM'`), `description` (TEXT), `status` (TEXT), `created_at` (TEXT), `updated_at` (TEXT).
3. `zones`: Educational inspectorate subdivisions.
   - `id` (INTEGER PK AUTOINCREMENT), `region_id` (INTEGER FK $\rightarrow$ `regions.id` ON DELETE CASCADE), `name` (TEXT), `code` (TEXT UNIQUE), `head_name` (TEXT), `head_designation` (TEXT), `phone` (TEXT), `status` (TEXT), `created_at` (TEXT), `updated_at` (TEXT).
4. `schools`: Institutional directory.
   - `id` (INTEGER PK AUTOINCREMENT), `zone_id` (INTEGER FK $\rightarrow$ `zones.id` ON DELETE CASCADE), `name` (TEXT), `udise_code` (TEXT UNIQUE), `management_type` (TEXT: `'Government'` / `'Govt-Aided'`), `address` (TEXT), `headmaster_name` (TEXT), `phone` (TEXT), `status` (TEXT), `created_at` (TEXT), `updated_at` (TEXT).
5. `school_benefit_settings`: Granular entitlement switches per school.
   - `id` (INTEGER PK AUTOINCREMENT), `school_id` (INTEGER UNIQUE FK $\rightarrow$ `schools.id` ON DELETE CASCADE), `uniform_enabled` (INTEGER 0/1), `uniform_classes` (TEXT), `ncert_enabled` (INTEGER 0/1), `ncert_classes` (TEXT), `samacheer_enabled` (INTEGER 0/1), `samacheer_classes` (TEXT), `notebook_enabled` (INTEGER 0/1), `cursive_notebook_enabled` (INTEGER 0/1), `cursive_notebook_classes` (TEXT), `exercise_notebook_enabled` (INTEGER 0/1), `exercise_notebook_classes` (TEXT), `uniform_start_class` (TEXT), `uniform_end_class` (TEXT), `ncert_start_class` (TEXT), `ncert_end_class` (TEXT), `samacheer_start_class` (TEXT), `samacheer_end_class` (TEXT), `notebook_start_class` (TEXT), `notebook_end_class` (TEXT).
6. `class_levels`: Academic grade standards.
   - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT UNIQUE: `'LKG'`, `'UKG'`, `'Class 1'` through `'Class 12'`), `display_order` (INTEGER).
7. `caste_categories`: Statutory beneficiary demographic classifications.
   - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT UNIQUE), `code` (TEXT UNIQUE: `'SC'`, `'OEBC'`). Note: General category is computed dynamically as Total minus (SC + OEBC).

#### Group B: Student Census Demographics (Estimation Mode)
8. `student_counts`: Total enrollment by school, year, and class.
   - `id` (INTEGER PK AUTOINCREMENT), `school_id` (INTEGER FK $\rightarrow$ `schools.id`), `academic_year_id` (INTEGER FK $\rightarrow$ `academic_years.id`), `class_level_id` (INTEGER FK $\rightarrow$ `class_levels.id`), `boys_count` (INTEGER), `girls_count` (INTEGER), `created_at` (TEXT), `updated_at` (TEXT), `UNIQUE(school_id, academic_year_id, class_level_id)`.
9. `caste_student_counts`: Demographic breakdown of enrollments.
   - `id` (INTEGER PK AUTOINCREMENT), `student_count_id` (INTEGER FK $\rightarrow$ `student_counts.id` ON DELETE CASCADE), `caste_category_id` (INTEGER FK $\rightarrow$ `caste_categories.id`), `boys_count` (INTEGER), `girls_count` (INTEGER), `UNIQUE(student_count_id, caste_category_id)`.

#### Group C: Welfare Scheme Item Catalogs & Rules
10. `uniform_items`: Fabric materials catalog.
    - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT), `code` (TEXT UNIQUE: e.g. `'SHIRTING'`, `'SUITING'`, `'CHURIDAR'`), `unit` (TEXT: `'Meters'`), `rate_per_meter` (REAL), `item_type` (TEXT: `'Garment'`), `is_active` (INTEGER 0/1).
11. `uniform_configurations`: Fabric allocation quotas.
    - `id` (INTEGER PK AUTOINCREMENT), `class_level_id` (INTEGER FK), `gender` (TEXT: `'Boys'` / `'Girls'`), `uniform_item_id` (INTEGER FK $\rightarrow$ `uniform_items.id`), `meter` (REAL per single uniform set). Note: Engine multiplies this by 2 for the full annual requirement.
12. `tailoring_costs`: Stitching subsidy reimbursable rates.
    - `id` (INTEGER PK AUTOINCREMENT), `class_level_id` (INTEGER FK), `gender` (TEXT), `uniform_item_id` (INTEGER FK), `cost` (REAL per single uniform set).
13. `textbooks`: Textbook title master.
    - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT), `code` (TEXT UNIQUE), `syllabus` (TEXT: `'NCERT'` / `'Samacheer'`), `class_level_id` (INTEGER FK), `subject` (TEXT), `medium` (TEXT), `rate` (REAL), `total_stock` (INTEGER), `book_type` (TEXT: `'GENERAL'` / `'LANGUAGE'`), `cross_syllabus_allowed` (INTEGER 0/1), `applicable_classes` (TEXT), `is_elective` (INTEGER 0/1), `class_11_count` (INTEGER), `class_11_acc_count` (INTEGER), `class_12_count` (INTEGER), `class_12_acc_count` (INTEGER), `elective_regions` (TEXT), `elective_region_counts` (TEXT), `is_vocational` (INTEGER 0/1).
14. `textbook_configurations`: Textbook entitlement per standard.
    - `id` (INTEGER PK AUTOINCREMENT), `class_level_id` (INTEGER FK), `textbook_id` (INTEGER FK), `quantity_per_student` (INTEGER DEFAULT 1).
15. `notebook_items`: Notebook catalog (Exercise and Cursive).
    - `id` (INTEGER PK AUTOINCREMENT), `name` (TEXT), `code` (TEXT UNIQUE: e.g. `'E_COMPO6'`, `'C_CURSIVE12'`), `type` (TEXT: `'Exercise'` / `'Cursive'`), `class_level_id` (INTEGER FK), `ruling_type` (TEXT: `'Single Line'`, `'Two Line'`, `'Four Line'`, `'Graph'`, `'Unruled'`), `page_count` (INTEGER: 80, 120, 160, 200), `rate` (REAL), `total_stock` (INTEGER), `applicable_classes` (TEXT), `is_elective` (INTEGER 0/1), `class_11_count` (INTEGER), `class_11_acc_count` (INTEGER), `class_12_count` (INTEGER), `class_12_acc_count` (INTEGER), `elective_regions` (TEXT), `elective_region_counts` (TEXT).
16. `notebook_configurations`: Notebook quota issued per standard.
    - `id` (INTEGER PK AUTOINCREMENT), `class_level_id` (INTEGER FK), `notebook_item_id` (INTEGER FK), `quantity_per_student` (INTEGER).

#### Group D: 3-Tier Inventory & Warehouse Logistics
17. `warehouse_stock_entries`: Tier 1 State Central Warehouse inventory.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `scheme_type` (TEXT: `'Uniforms'`, `'NCERT'`, `'Samacheer'`, `'Notebooks'`), `item_id` (INTEGER), `opening_stock` (REAL), `received_stock` (REAL), `stock_unit` (TEXT), `region_id` (INTEGER), `region_name` (TEXT), `source_academic_year_id` (INTEGER), `remarks` (TEXT), `updated_at` (TEXT), `UNIQUE(academic_year_id, scheme_type, item_id, region_name)`.
    - **Formula**: $\text{Stock On Hand} = \text{opening\_stock} + \text{received\_stock}$.
18. `zone_head_stock_entries`: Tier 2 Zonal Depot quota allocations.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `scheme_type` (TEXT), `zone_id` (INTEGER FK $\rightarrow$ `zones.id`), `item_id` (INTEGER), `opening_stock` (REAL), `allocated_stock` (REAL), `stock_unit` (TEXT), `source_academic_year_id` (INTEGER), `remarks` (TEXT), `updated_at` (TEXT), `UNIQUE(academic_year_id, scheme_type, zone_id, item_id)`.
19. `uniform_distributions`: Tier 3 School-level uniform distribution registry.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `school_id` (INTEGER FK), `uniform_item_id` (INTEGER FK), `target_qty` (INTEGER), `old_stock` (INTEGER), `distributed_qty` (INTEGER).
20. `textbook_distributions`: Tier 3 School-level textbook distribution registry.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `school_id` (INTEGER FK), `textbook_id` (INTEGER FK), `sc_beneficiaries` (INTEGER), `oebc_beneficiaries` (INTEGER), `old_stock` (INTEGER), `distributed_quantity` (INTEGER), `class_name` (TEXT), `cross_syllabus` (INTEGER 0/1).
21. `notebook_distributions`: Tier 3 School-level notebook distribution registry.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `school_id` (INTEGER FK), `notebook_item_id` (INTEGER FK), `sc_beneficiaries` (INTEGER), `oebc_beneficiaries` (INTEGER), `old_stock` (INTEGER), `distributed_quantity` (INTEGER).

#### Group E: Budget & Financial Allocations
22. `global_budgets`: Annual statutory spending ceilings.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER UNIQUE FK), `cloth_budget` (REAL), `stitching_budget` (REAL), `shoe_budget` (REAL), `bag_budget` (REAL), `ncert_books` (REAL), `samacheer_books` (REAL), `ncert_notes` (REAL), `samacheer_notes` (REAL).
23. `procurement_budget_allocations`: Sub-allocated funds per region and community.
    - `id` (INTEGER PK AUTOINCREMENT), `academic_year_id` (INTEGER FK), `community` (TEXT: `'SC'` / `'OEBC'`), `region` (TEXT: `'Puducherry'`, etc.), `fund_provided` (REAL), `samacheer_expost_facto` (REAL), `ncert_books_override` (REAL), `samacheer_books_override` (REAL), `shoe_override` (REAL), `bag_override` (REAL), `uniform_cloth_override` (REAL), `stitching_override` (REAL), `notebook_override` (REAL), `notes` (TEXT), `updated_at` (TEXT), `UNIQUE(academic_year_id, community, region)`.

#### Group F: Actual Mode Mirror Tables
24. `actual_student_counts`: Actual verified student headcount post-admissions.
    - Structure mirrors `student_counts`.
25. `actual_caste_student_counts`: Actual demographic headcount post-admissions.
    - Structure mirrors `caste_student_counts`.
26. `actual_budgets`: Actual expenditure budget tracking.
    - Structure mirrors `global_budgets`.
27. `actual_textbook_prices`: Year-specific actual contract prices.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER FK), `textbook_id` (INTEGER FK), `actual_rate` (REAL), `effective_date` (TEXT), `UNIQUE(academic_year_id, textbook_id)`.
28. `actual_textbook_distributions`: Verified textbook receipts and issuances.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER FK), `school_id` (INTEGER FK), `textbook_id` (INTEGER FK), `sc_beneficiaries` (INTEGER), `oebc_beneficiaries` (INTEGER), `old_stock` (INTEGER), `received_quantity` (INTEGER), `distributed_quantity` (INTEGER), `actual_rate` (REAL), `class_name` (TEXT), `cross_syllabus` (INTEGER), `status` (TEXT: `'DRAFT'` / `'FINAL'`), `created_at` (TEXT), `updated_at` (TEXT).
29. `actual_uniform_distributions`: Verified uniform fabric receipts and issuances.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER FK), `school_id` (INTEGER FK), `uniform_item_id` (INTEGER FK), `target_qty` (INTEGER), `old_stock` (INTEGER), `received_qty` (INTEGER), `distributed_qty` (INTEGER), `actual_cloth_cost` (REAL), `actual_stitching_cost` (REAL), `status` (TEXT), `created_at` (TEXT), `updated_at` (TEXT).
30. `actual_notebook_distributions`: Verified notebook receipts and issuances.
    - Structure mirrors `actual_textbook_distributions`.
31. `actual_notebook_prices` & `actual_uniform_prices`: Year-specific supplier negotiated purchase rates.

#### Group G: Audit Ledger, Procurement Tracking & Session Closures
32. `actual_procurements`: Purchase orders and vendor shipments.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER FK), `material_type` (TEXT), `item_id` (INTEGER), `item_name` (TEXT), `item_code` (TEXT), `sanctioned_quantity` (INTEGER), `procured_quantity` (INTEGER), `received_quantity` (INTEGER), `unit_rate` (REAL), `total_cost` (REAL), `vendor_name` (TEXT), `invoice_number` (TEXT), `received_date` (TEXT), `status` (TEXT), `created_at` (TEXT), `updated_at` (TEXT).
33. `actual_stock_transactions`: Immutable double-entry inventory audit ledger.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER FK), `material_type` (TEXT), `item_id` (INTEGER), `transaction_type` (TEXT: `'OPENING_CARRY_FORWARD'`, `'PROCUREMENT_IN'`, `'DISTRIBUTION_OUT'`, `'ADJUSTMENT'`), `quantity` (INTEGER), `balance_after` (INTEGER), `stock_source` (TEXT), `source_academic_year_id` (INTEGER), `notes` (TEXT), `created_at` (TEXT).
34. `actual_year_closures`: Official administrative closure of an academic session.
    - `id` (INTEGER PK), `academic_year_id` (INTEGER UNIQUE FK), `status` (TEXT: `'DRAFT'`, `'VERIFIED'`, `'FINALIZED'`), `closed_by` (TEXT), `closed_at` (TEXT), `notes` (TEXT).

#### Group H: Security & Dropdown Masters
35. `security_settings`: Master PIN and passcode credentials.
    - `id` (INTEGER PK), `security_type` (TEXT: `'pin'`), `salt` (TEXT), `password_hash` (TEXT: SHA-256), `failed_attempts` (INTEGER), `lock_until` (TEXT), `is_configured` (INTEGER 0/1).
36. `master_dropdown_options`: Extensible UI dropdown dictionaries.
    - `id` (INTEGER PK), `category` (TEXT), `value` (TEXT), `display_order` (INTEGER), `is_active` (INTEGER 0/1), `UNIQUE(category, value)`.

---

### Detailed Database Flows (Each & Every DB Flow Explained)

#### DB Flow 1: Academic Session Isolation & Context Binding
```
[User Selects '2027-2028'] ──> AcademicYearProvider
                                       │
                                       ▼ (Binds active academic_year_id = 2)
  ┌────────────────────────────────────┴────────────────────────────────────┐
  ▼                                    ▼                                    ▼
SELECT FROM student_counts           SELECT FROM warehouse_stock_entries  SELECT FROM global_budgets
WHERE academic_year_id = 2           WHERE academic_year_id = 2           WHERE academic_year_id = 2
```
- **How it works**: Every transactional query includes `WHERE academic_year_id = ?`. When switching sessions in the header, all providers clear memory caches and query SQLite using the new session ID.
- **Data Integrity**: In case an academic session is purged, SQLite triggers `ON DELETE CASCADE` across all 14 linked operational tables, preventing orphaned records.

#### DB Flow 2: Geographic Hierarchy & School Entitlements
```
regions (Puducherry, Karaikal, Mahe, Yanam)
  └── zones (e.g. Zone 1, Zone 2, Mahe Inspectorate)
        └── schools (UDISE, Management: Government / Govt-Aided)
              └── school_benefit_settings (1:1 relation)
                    ├── ncert_enabled (0/1) & ncert_classes
                    ├── samacheer_enabled (0/1) & samacheer_classes
                    ├── exercise_notebook_enabled (0/1) & exercise_notebook_classes
                    ├── cursive_notebook_enabled (0/1) & cursive_notebook_classes
                    └── uniform_enabled (0/1) & uniform_classes
```
- **How it works**: Before calculating any requirement for a school, the system joins `schools` with `school_benefit_settings`. If `school_benefit_settings.exercise_notebook_enabled == 0`, all exercise notebook queries for that school evaluate to 0 regardless of student headcount.

#### DB Flow 3: Student Census & Demographic Ingestion (SC, OEBC, General)
```
[User / Excel Upload] 
         │
         ▼ INSERT INTO student_counts (school_id, academic_year_id, class_level_id, boys_count, girls_count)
         │  (Returns student_count_id)
         │
         ├──► INSERT INTO caste_student_counts (student_count_id, caste_category_id: SC, boys, girls)
         └──► INSERT INTO caste_student_counts (student_count_id, caste_category_id: OEBC, boys, girls)

[Calculation Pipeline]:
  Total Students = student_counts.boys_count + student_counts.girls_count
  SC Students    = caste_student_counts(SC).boys_count + caste_student_counts(SC).girls_count
  OEBC Students  = caste_student_counts(OEBC).boys_count + caste_student_counts(OEBC).girls_count
  General Count  = Total Students - (SC Students + OEBC Students)
```
- **How it works**: Demographic counts are segregated at the database level. Queries dynamically aggregate headcounts across class standards (LKG to XII) and caste groups.

#### DB Flow 4: Dual Working Modes & Variance Reconciliation (Estimation vs. Actual)
```
                        ┌──► Estimation Mode: Reads 'student_counts' & 'caste_student_counts'
[DataModeProvider] ─────┤
                        └──► Actual Mode:     Reads 'actual_student_counts' & 'actual_caste_student_counts'

[Variance Analysis Engine]:
SELECT 
  s.name AS school_name,
  cl.name AS class_name,
  (e.boys_count + e.girls_count) AS estimated_headcount,
  (a.boys_count + a.girls_count) AS actual_headcount,
  ((a.boys_count + a.girls_count) - (e.boys_count + e.girls_count)) AS variance_difference
FROM schools s
JOIN student_counts e ON s.id = e.school_id
LEFT JOIN actual_student_counts a ON s.id = a.school_id AND e.class_level_id = a.class_level_id
```
- **How it works**: Allows planners to compare estimated tendering headcounts against verified admissions. Surpluses or deficits are color-coded in the UI.

#### DB Flow 5: Uniform Fabric & Tailoring Cost Engine (2-Set Multiplier)
```
[Enrolled Students] ──► JOIN uniform_configurations (by class_level_id & gender)
                               │
                               ▼
  Single Set Cloth (Meters) = Enrolled Count × uniform_configurations.meter
  Statutory Total Cloth     = Single Set Cloth × 2.0 (Statutory 2-set multiplier)

[Tailoring Subsidy Pipeline]:
  JOIN tailoring_costs (by class_level_id, gender & caste_category)
  Single Set Tailoring Cost = Enrolled Count × tailoring_costs.cost
  Statutory Total Subsidy   = Single Set Tailoring Cost × 2.0 (Statutory 2-set multiplier)
```
- **How it works**: Government rules mandate two complete uniform sets per eligible student per academic year. The calculation service executes this multiplication inside database queries, ensuring audit compliance.

#### DB Flow 6: Textbook Curricula & Cross-Syllabus Allocation
```
[School Query] ──► Check school_benefit_settings.ncert_enabled vs samacheer_enabled
                         │
                         ▼
  SELECT t.* FROM textbooks t
  JOIN textbook_configurations tc ON t.id = tc.textbook_id
  WHERE (t.syllabus = 'NCERT' AND tc.class_level_id = ?)
     OR (t.syllabus = 'Samacheer' AND t.cross_syllabus_allowed = 1 
         AND t.book_type = 'LANGUAGE' AND tc.class_level_id = ?)
```
- **How it works**: NCERT curriculum schools in Puducherry require regional language textbooks (Tamil, Telugu, Malayalam, French) that are published under the state Samacheer Kalvi syllabus. The database flag `cross_syllabus_allowed = 1` dynamically cross-injects these language titles into NCERT school indents.

#### DB Flow 7: Notebook Catalog & Standard Quotas (Exercise vs. Cursive)
```
[Notebook Items Table]
  ├── type = 'Exercise' (Composition, Four-Line, Ruled, Unruled, Graph, Accounts)
  └── type = 'Cursive'  (English Cursive, Tamil Cursive)

[Indent Aggregation Query]:
SELECT 
  ni.code, ni.name, ni.type, ni.rate,
  SUM(
    CASE 
      -- Gate by school entitlement flags:
      WHEN ni.type = 'Exercise' AND sbs.exercise_notebook_enabled = 1 
        THEN (sc.boys_count + sc.girls_count) * nc.quantity_per_student
      WHEN ni.type = 'Cursive' AND sbs.cursive_notebook_enabled = 1 
        THEN (sc.boys_count + sc.girls_count) * nc.quantity_per_student
      ELSE 0 
    END
  ) AS gross_enrolled_demand
FROM notebook_items ni
JOIN notebook_configurations nc ON ni.id = nc.notebook_item_id
JOIN student_counts sc ON nc.class_level_id = sc.class_level_id
JOIN schools s ON sc.school_id = s.id
JOIN school_benefit_settings sbs ON s.id = sbs.school_id
GROUP BY ni.id
```
- **How it works**: Quotas defined in `notebook_configurations` multiply against enrolled student numbers while respecting school entitlement toggles. For Higher Secondary standards, specialized counts (`class_11_count`, `class_11_acc_count`, `class_12_count`, `class_12_acc_count`) accurately split Accounts stream students from General stream students.

#### DB Flow 8: 3-Tier Inventory & Warehouse Logistics Pipeline
```
[TIER 1: STATE CENTRAL WAREHOUSE]
  `warehouse_stock_entries`:
  Total Central Stock On Hand = opening_stock + received_stock (from Mills/Printers)
             │
             ▼ Outward Allocation
[TIER 2: ZONAL INSPECTORATE DEPOTS]
  `zone_head_stock_entries`:
  Zone Available Stock = opening_stock + allocated_stock (from Central)
             │
             ▼ Outward Dispatch
[TIER 3: BENEFICIARY SCHOOLS]
  `uniform_distributions` / `textbook_distributions` / `notebook_distributions`:
  Net School Requirement = Gross Demand - old_stock (School opening balance)
  Distributed Quantity   = Actual count received and handed to students
```
- **How it works**: Balances cascade downward across the 3 physical administrative tiers. Unused stock remaining at Central or Zonal depots is audited and protected from unauthorized write-downs.

#### DB Flow 9: Indent Formulation & Net Sanction Engine (Dynamic Stock on Hand)
```
  [1. Gross Demand]        = SUM(Enrolled Students × Quota Multipliers)
                                   │
                                   ▼
  [2. Query Stock on Hand] = SELECT (opening_stock + received_stock) 
                             FROM warehouse_stock_entries 
                             WHERE academic_year_id = ? AND item_id = ?
                             (If NULL or empty ──► Falls back dynamically to 0)
                                   │
                                   ▼
  [3. Net Requirement]     = MAX(0, Gross Demand - Stock on Hand)
                                   │
                                   ▼
  [4. Buffer Contingency]  = Net Requirement × Buffer% (3.0% or 5.0%)
                             (If item is in Buffer Exclusion List ──► Buffer = 0)
                                   │
                                   ▼
  [5. Final Sanction]      = Net Requirement + Buffer Contingency
                                   │
                                   ▼
  [6. Financial Outlay]    = Final Sanction Copies × Rate × (1.0 - Discount%)
```
- **Dynamic Stock Handling**: If a warehouse has zero or unrecorded stock, the SQL query uses `COALESCE(opening_stock + received_stock, 0)` and the UI / Excel formatters output `'0'` dynamically (never empty string), preventing corrupted indent formulas.

#### DB Flow 10: Multi-Tab Report Generation (School-Wise Pieces with Zone-Region Abstract)
```
[School-Wise Pieces Report Triggered]
                 │
                 ▼
  Step 1: Query all schools joined with student counts & catalog quotas.
  Step 2: Build Tab 1 ("School_Wise_Pieces_Requirement") in Excel workbook.
                 │
                 ▼
  Step 3: Group school data by zone_id:
          Zone Subtotal = SUM(school pieces in that zone)
  Step 4: Group zone data by region_id:
          Regional Subtotal = SUM(zone totals in that region)
  Step 5: Compute State Grand Total across all 4 regions.
                 │
                 ▼
  Step 6: Build Tab 2 ("Zone_Region_Abstract") with 3-tier headers, 
          zone breakdown, regional summaries, state recap, and signature blocks.
```
- **How it works**: A single click on **Export Excel (.xlsx)** generates a complete two-tab official dossier ready for Directorate and Secretariat submission.

#### DB Flow 11: Financial Governance, Overrides & Statutory Sanction Abstracts
```
`global_budgets` (Annual Ceilings)
       │
       ▼ Compared against:
Total Scheme Outlays:
  - Total Fabric Expenditure = SUM(Sanction Meters × Rate)
  - Total Tailoring Subsidy  = SUM(Eligible Students × Rate × 2)
  - Total Textbook Cost      = SUM(Sanction Copies × Rate × (1 - Discount))
  - Total Notebook Cost      = SUM(Sanction Books × Rate)
       │
       ▼
`procurement_budget_allocations`:
  Records fund allocations per community (SC vs. OEBC) and region.
  Allows Directorate to log expost-facto clearances and statutory budget overrides.
```
- **How it works**: When preparing Cabinet financial files, the system validates that total scheme commitments remain within `global_budgets` spending authorizations.

#### DB Flow 12: Year-End Closure, Surplus Rollover & Snapshot Integrity
```
[Admin Closes Session: '2026-2027']
                 │
                 ▼
  Step 1: Check `actual_year_closures` and set status = 'FINALIZED'.
  Step 2: Calculate Closing Stock for each item:
          Closing Stock = (Central Inward + Rollover) - SUM(Issued to Zones)
  Step 3: For each item with Closing Stock > 0:
          INSERT INTO warehouse_stock_entries (
            academic_year_id = (Next Year '2027-2028'),
            scheme_type      = item.scheme_type,
            item_id          = item.id,
            opening_stock    = Closing Stock,
            source_academic_year_id = '2026-2027'
          );
  Step 4: Record audit record in `actual_stock_transactions`.
```
- **How it works**: Prevents manual recalculation of opening stock for the new academic year. Physical inventory carries forward with complete transactional lineage.

---

## 4. End-to-End Operational Flow

### Lifecycle Flowchart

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

### Phase-by-Phase Operational Narrative

- **Phase 1: Academic Year & Master Hierarchy Setup**: Establishes the workspace boundary. Queries isolate data by `academic_year_id`. Defines the 4 regions, inspectorate zones, and schools. Each school has toggles indicating which welfare materials its students are entitled to receive.
- **Phase 2: Student Census & Demographics Aggregation**: Records headcounts by 16 standard levels (LKG to XII) and caste groups (SC, OEBC, General). *Estimation Mode* forecasts procurement indents; *Actual Mode* audits post-admission issuance.
- **Phase 3: Welfare Scheme Specification & Quota Rules**: Calibrates statutory multipliers (2 sets of uniforms), stitching subsidies, textbook language assignments, and standard-specific notebook quotas.
- **Phase 4: 3-Tier Inventory & Warehouse Logistics**: Tracks inventory flow from Central State Depots to Zonal inspectorates, down to schools.
- **Phase 5: Dynamic Indent & Procurement Calculation**: Subtracts Central Stock On Hand from Gross Demand, adds contingency buffer margins, and calculates total net purchase obligations.
- **Phase 6: Statutory Sanction Statements & Official Reporting**: Produces official Excel reports (including the multi-tab Zone & Region Abstract) and 8-row Cabinet Financial Sanction statements.
- **Phase 7: Academic Year Closure & Stock Rollover**: Locks the completed session, reconciles surplus items, and carries them into opening stock for the next academic year.

---

## 5. Step-by-Step User Guide (How to Use the Application)

### 5.1 Launching the App & App Lock Authentication
1. Launch `dse_procurement.exe` on Windows.
2. If **App Lock** is enabled, enter the **6-digit Master PIN** using the on-screen numeric keypad or physical keyboard.
3. *Tip:* Manage or change the PIN under **Settings $\rightarrow$ App Security**. Click **Lock Application** in the top navigation bar whenever stepping away.

### 5.2 Switching Academic Sessions & Data Modes
1. **Academic Session**: Click the session selector in the top bar (e.g., `Session: 2027-2028`). All database queries dynamically bind to the selected year.
2. **Data Mode Switcher**: In the header bar, toggle between:
   - **ESTIMATION**: For tender planning, forecasting, and supplier indents.
   - **ACTUAL**: For post-admission verification, actual distributions, and financial audits.

### 5.3 Configuring Schools & Enabling Welfare Schemes
1. Navigate to **Administration $\rightarrow$ Schools Directory**.
2. Select a Region and Zone to view affiliated institutions.
3. Click any school row to open **School Benefit Settings**:
   - Enable/disable: `NCERT Textbooks`, `Samacheer Textbooks`, `Exercise Notebooks`, `Cursive Notebooks`, `Uniforms`, `Shoes & Bags`.
   - Specify standard ranges (e.g., Class 1 to 5).
4. Click **Save Settings**. Reports will reflect changes immediately.

### 5.4 Managing Student Census (Data Matrix & Excel Bulk Upload)
1. Navigate to **Students $\rightarrow$ Student Demographics**.
2. Select a school to open the 16-standard headcount matrix.
3. **Manual Entry**: Enter Boys and Girls counts for **SC**, **OEBC**, and **General** categories.
4. **Excel Bulk Import**:
   - Click **Export Census Template** to download an Excel sheet with UDISE codes.
   - Populate headcounts.
   - Click **Import Census Excel** to ingest school data in bulk with instant format validation.

### 5.5 Setting Up Scheme Catalogs, Rates & Entitlement Quotas
- **Uniforms**: Open **Uniforms $\rightarrow$ Uniform Items** to define fabric types (Shirting, Suiting) and rates. In **Tailoring Cost Config**, set subsidy rates per caste group.
- **Textbooks**: Open **Textbooks $\rightarrow$ NCERT Catalog** or **Samacheer Catalog** to manage title codes, classes, mediums, and unit rates.
- **Notebooks**: Open **Notebooks $\rightarrow$ Notebook Catalog** to configure notebook codes (e.g. `E_COMPO6`, `C_CURSIVE12`), rulings, page counts, and stream specifications. Under **Allocation Rules**, define standard-specific student quotas.

### 5.6 Operating Central Warehouse Stock on Hand & Zonal Depots
1. Navigate to **Administration $\rightarrow$ Warehouse Stock** or the stock tab in any scheme module.
2. Select the Scheme: *Uniforms*, *NCERT*, *Samacheer*, or *Notebooks*.
3. Enter:
   - **Opening Stock**: Carried forward from previous year or physical count.
   - **Stock Received**: Inward deliveries from mills and presses.
4. **Stock On Hand** is calculated as $\text{Opening Stock} + \text{Received Stock}$.
5. To allocate stock to inspectorates, open **Zone Head Stock** and dispatch quotas to specific zones.

### 5.7 Generating & Exporting Official Indents & Reports
1. Navigate to **Reports & Annexures $\rightarrow$ Statutory Indent Statement**.
2. Set filter controls:
   - **Community**: `SC Students`, `OEBC Students`, or `All Communities`.
   - **Buffer %**: Adjust contingency buffer (e.g., 3.0% or 5.0%).
   - **Buffer Exclusions**: Exclude non-buffer items using the "Except" selector.
3. Review tabs:
   - **All 4 Regions (Combined Sum)**: Territory-wide summary showing *Actual Req*, *Stock On Hand* (dynamically falls back to 0), *Net Req*, *Buffer*, and *Final Sanction Copies*.
   - **All 4 Regions (Consolidated)**: Side-by-side regional comparison.
   - **Puducherry / Karaikal / Mahe / Yanam**: Individual regional breakdowns.
   - **Finance Abstract**: Budget ceiling vs. actual financial commitment.
4. **Exporting Excel (.xlsx)**:
   - Click **Export Excel (.xlsx)**.
   - In the **School-Wise Pieces Requirement** report, the exported Excel workbook includes two worksheets:
     - **Sheet 1 (`School_Wise_Pieces_Requirement`)**: Item-by-item school demand.
     - **Sheet 2 (`Zone_Region_Abstract`)**: Complete 3-tier summary containing Zone Totals, Regional Totals, State Abstract Recap, and official signature blocks.

### 5.8 Printing Statutory Sanction Orders & Directorate Annexures
1. Navigate to **Reports $\rightarrow$ Sanction Reports**.
2. Select the desired statement:
   - *Statement 1*: Classes I to VIII (Elementary).
   - *Statement 2*: LKG/UKG and Classes IX to XII (Secondary).
   - *8-Row Composite Sanction Statement*: Cabinet financial layout.
3. Click **Print Official Statement** to preview and print high-resolution vector documents formatted for official DSE and Finance Department signatures.

### 5.9 System Administration, Backup, Restore & Test Seeding
1. Open **Settings & Security**:
   - **Create Backup**: Generates an encrypted database snapshot in `C:\Users\<User>\AppData\Roaming\com.example\dse_procurement\DSEProcurement\backups\`.
   - **Restore Backup**: Restores an earlier snapshot in seconds.
   - **Test Data Tools (Wipe & Seed)**: For demonstration and audit validation, click **Wipe & Seed Single School Test Data** to reset the database and seed a sample school with all 14 classes, 280 students, and active notebook schemes.

---

## 6. Setup & Installation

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

## 7. Running Automated Tests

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

## 8. Git Repository Synchronization & Push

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

## 9. Copyright & Ownership

All rights reserved to **1103TECHSTUDIOS**.
