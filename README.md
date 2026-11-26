# DSE Procurement & Distribution Management System

[![Flutter Desktop](https://img.shields.io/badge/Flutter-Desktop%20(Windows)-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart)](https://dart.dev)
[![Database](https://img.shields.io/badge/Database-SQLite%20(FFI)-003B57?logo=sqlite)](https://sqlite.org)
[![Tests](https://img.shields.io/badge/Tests-88%20Passed-44CC11)](file:///d:/project/dse/flutter/test)
[![License](https://img.shields.io/badge/Government-Directorate%20of%20School%20Education%2C%20Puducherry-002147)](https://schooledn.py.gov.in)

> **Official Software Platform for the Directorate of School Education (DSE), Government of Puducherry.**
> An end-to-end multi-tier procurement, student census aggregation, inventory control, and statutory government sanction automation system for Uniforms, Textbooks, Notebooks, and Stitching Subsidies.

---

## Table of Contents
- [1. Executive Summary](#1-executive-summary)
- [2. System Architecture](#2-system-architecture)
- [3. Core Modules & Features](#3-core-modules--features)
  - [Administration & Hierarchy Master](#administration--hierarchy-master)
  - [Student Census & Demographics (Estimation vs. Actual)](#student-census--demographics-estimation-vs-actual)
  - [Uniform Fabric & Tailoring Cost Engine](#uniform-fabric--tailoring-cost-engine)
  - [Textbook Allocation Engine (NCERT & Samacheer)](#textbook-allocation-engine-ncert--samacheer)
  - [Notebook Configuration Scheme](#notebook-configuration-scheme)
  - [3-Tier Warehouse & Zonal Stock Engine](#3-tier-warehouse--zonal-stock-engine)
  - [Statutory Sanctions, Indents & Official Annexures](#statutory-sanctions-indents--official-annexures)
  - [Security, App Lock & Database Backup](#security-app-lock--database-backup)
- [4. Operational Workflow (Step-by-Step Guide)](#4-operational-workflow-step-by-step-guide)
- [5. Project Directory Structure](#5-project-directory-structure)
- [6. Database Schema & Data Dictionary](#6-database-schema--data-dictionary)
- [7. Setup & Installation](#7-setup--installation)
- [8. Running Tests & Quality Verification](#8-running-tests--quality-verification)

---

## 1. Executive Summary

Every academic year, the Directorate of School Education (DSE), Puducherry procures and distributes educational welfare materials to over a hundred thousand students across 4 geographically dispersed regions: **Puducherry**, **Karaikal**, **Mahe**, and **Yanam**.

This enterprise desktop application replaces paper-intensive workflows with an automated, transparent, and audit-compliant platform that manages:
1. **Student Census Collection** across 16 class levels and caste categories (**SC**, **OEBC**, **General**).
2. **Formula-driven Procurement Indents** with statutory fabric multipliers (2 sets per year) and book buffer margins.
3. **Multi-Tier Stock Logistics** tracking supplies from central textile mills and presses down to zonal depots and individual schools.
4. **Statutory Financial Sanction Orders** for SC and OEBC welfare schemes ready for Directorate and Treasury sign-off.

---

## 2. System Architecture

The application is engineered as a high-performance offline-first desktop application utilizing:
- **Presentation Layer**: Flutter Desktop (Windows target) styled with Material 3 and state governance via `Provider`.
- **Database Engine**: Embedded SQLite managed through `sqflite_common_ffi` with schema auto-migration and academic year isolation.
- **Data Exchange**: High-speed Excel generation and ingestion (`excel` package) for bulk school distributions.
- **Document Services**: Government formatted PDF print drivers and custom report layouts.

```
+------------------------------------------------------------------------+
|                        FLUTTER PRESENTATION LAYER                      |
|  [Desktop Shell] [Tab Navigation] [Data Tables] [Visual Analytics]     |
+------------------------------------------------------------------------+
                                    |
+------------------------------------------------------------------------+
|                         APPLICATION SERVICES LAYER                     |
|  [Uniform Calc Engine] [Textbook Rules] [Sanction Services] [Excel IO] |
+------------------------------------------------------------------------+
                                    |
+------------------------------------------------------------------------+
|                         REPOSITORIES & DAO LAYER                       |
|  [AcademicYear] [School] [Student] [WarehouseStock] [ZoneHeadStock]    |
+------------------------------------------------------------------------+
                                    |
+------------------------------------------------------------------------+
|                       LOCAL PERSISTENCE (SQLite FFI)                   |
|  [warehouse_stock_entries] [zone_head_stock_entries] [distributions]   |
+------------------------------------------------------------------------+
```

---

## 3. Core Modules & Features

### Administration & Hierarchy Master
- **Academic Sessions**: Complete workspace isolation per academic year. Switching academic sessions dynamically re-binds all database queries.
- **Four-Region Hierarchy**: Full support for all 4 Union Territory regions: *Puducherry, Karaikal, Mahe, and Yanam*.
- **Zone Head Master**: Educational inspectorates with Zone Head officer profiles, contact records, and school assignments.
- **Schools & Entitlements Directory**: Categorizes schools (*Government, Govt-Aided*) with granular toggles per welfare scheme.
- **Global Budget Management**: Establishes government financial expenditure ceilings across Uniforms, Textbooks, Notebooks, and Tailoring Subsidies.

### Student Census & Demographics (Estimation vs. Actual)
- **16 Grade Levels Supported**:
  - Pre-Primary: `LKG`, `UKG`
  - Primary & High School: `Class 1` through `Class 10`
  - Higher Secondary Streams: `Class 11`, `Class 11 (Acc)`, `Class 12`, `Class 12 (Acc)`
- **Demographic Classification**: Tracks Boys and Girls across **SC**, **OEBC**, and **General** categories.
- **Dual Working Modes**:
  - **Estimation Mode**: Used in the planning phase for state procurement tenders and textile mill indents.
  - **Actual Mode**: Ground verification post-admissions for distribution tracking and financial audits.
  - **Variance Analysis**: Automated variance reports highlighting enrollment growth or dropouts per school.

### Uniform Fabric & Tailoring Cost Engine
- **Statutory 2-Set Multiplier**: Automatically doubles single-uniform material requirements for the full academic cycle.
- **Fabric Specification Rules**: Precise meter calculations per garment:
  - Boys: Shirt Cloth (Shirting), Short/Pant Cloth (Suiting).
  - Girls: Shirt Cloth, Skirt Cloth, Salwar / Kameez / Churidar Cloth.
- **Tailoring & Stitching Charges**: Caste-specific statutory tailoring subsidies (e.g., higher subsidies for SC students as per circulars).
- **Accessories**: Footwear (Shoes in Pairs) and School Bags (Pieces) allocation rules by grade.

### Textbook Allocation Engine (NCERT & Samacheer)
- **NCERT Syllabus**: Textbooks across English, Mathematics, Science, Social Sciences, etc.
- **Samacheer Kalvi Syllabus**: Term 1, Term 2, Term 3, and Full Year state-curriculum books.
- **Cross-Syllabus Rules**: Automatically indents Samacheer regional/language books (e.g., Tamil, French) for NCERT schools.
- **Elective Subject Tracking**: Independent student enrollment matrices for specialized electives (Computer Science, Accountancy, Sanskrit, etc.).

### Notebook Configuration Scheme
- **Exercise & Cursive Notebooks**: 80-page and 192-page variants (2-Line, 4-Line, Ruled, Unruled, Broad Rule, Graph).
- **Class-Level Quota Maps**: Configures exact quantity and book type issued per student in each standard.
- **Regional Notebook Electives**: Flexible regional customization for Mahe (Malayalam medium) and Yanam (Telugu medium).

### 3-Tier Warehouse & Zonal Stock Engine
```
+------------------------------------------------------------------------+
| TIER 1: CENTRAL WAREHOUSE (State Level)                                |
| Opening Stock (Rollover) + Received Stock (Supplier) = Total Available |
| Remaining Central Stock = Total Available - Sum(Allocated to Zones)    |
+------------------------------------------------------------------------+
                                    |
                                    v
+------------------------------------------------------------------------+
| TIER 2: ZONE HEAD DEPOTS (Zonal Level)                                 |
| Zone Available = Zone Opening Stock + Central Inward Allocation        |
| Zone Balance = Zone Available - Sum(Distributed to Zone Schools)       |
+------------------------------------------------------------------------+
                                    |
                                    v
+------------------------------------------------------------------------+
| TIER 3: SCHOOL ALLOCATIONS (Beneficiary Level)                         |
| Net Requirement = Gross Demand - School Old Stock                      |
| Status: Fully Given | Partly Given | Not Given                         |
+------------------------------------------------------------------------+
```
- **Automated Rollover**: Unallocated balances at Central and Zonal levels carry forward into the next academic session automatically.
- **Excel Synchronization**: Bulk template generation (`exportSchoolStockAllocationToExcel`) and fault-tolerant ingestion (`importSchoolStockAllocationFromExcel`) with UDISE code validation.

### Statutory Sanctions, Indents & Official Annexures
- **Official Sanction Orders**:
  - **Statement 1**: Classes I to VIII (SC & OEBC breakdown).
  - **Statement 2**: LKG/UKG and Classes IX to XII (SC & OEBC breakdown).
  - **Composite 8-Row Statement**: Aggregated financial statement formatted for DSE Director sign-off.
- **Configurable Buffer Margins**: Configurable buffer percentage (e.g., 3.0% or 5.0%) with title-level exclusions ("Except" feature) for non-buffer books.
- **Publisher Discounts**: Custom percentage discount deductions on textbook bills.

### Security, App Lock & Database Backup
- **Application Security PIN**: Master PIN lock protecting sensitive financial ceilings and sanction exports.
- **Database Backup & Restore**: One-click encrypted snapshot creation and instant restoration.

---

## 4. Operational Workflow (Step-by-Step Guide)

```
[Step 1: Set Active Year] ──> [Step 2: Verify Regions/Zones] ──> [Step 3: School Benefits]
                                                                        │
                                                                        ▼
[Step 6: Configure Rules] <── [Step 5: Input Census]         <── [Step 4: Set Budgets]
         │
         ▼
[Step 7: Central Inward Stock] ──> [Step 8: Allocate to Zones] ──> [Step 9: Issue to Schools]
                                                                          │
                                                                          ▼
[Step 12: System Backup]       <── [Step 11: Sanction Orders]  <── [Step 10: Compare Actuals]
```

1. **Academic Session Initialization**: Set current academic year in **Administration $\rightarrow$ Academic Sessions**.
2. **Master Verification**: Confirm inspectorate boundaries in **Regions Master** & **Zones Master**.
3. **School Entitlements**: Activate relevant welfare schemes under **Schools & Benefits**.
4. **Budget Ceilings**: Set annual financial spending limits under **Budget & Allocations**.
5. **Student Census Ingestion**: Input or import student enrollment numbers by class, gender, and caste.
6. **Rule Calibration**: Set fabric meter multipliers, tailoring charges, and book quotas.
7. **Central Warehouse Receipt**: Record inward shipments received from textile mills and printing presses.
8. **Zonal Quota Dispatch**: Allocate stock portions to Zone Heads.
9. **School Stock Distribution**: Issue quantities to schools manually or via Excel template import.
10. **Mid-Year Actual Review**: Switch to **Actual Mode** after admissions close to identify surpluses or shortages.
11. **Sanction Order Generation**: Export **SC & OEBC Sanction Statements** and official indents with buffer margins.
12. **Database Backup**: Create an encrypted database snapshot in **Settings $\rightarrow$ Backup & Restore**.

---

## 5. Project Directory Structure

```
dse_procurement/
├── lib/
│   ├── core/                        # Global themes, constants, color tokens
│   │   └── app_theme.dart
│   ├── database/                    # SQLite database helper, schema & migration definitions
│   │   └── database_helper.dart
│   ├── models/                      # Domain entities, sanction reports & stock models
│   │   ├── sanction_report_model.dart
│   │   └── student_model.dart
│   ├── providers/                   # State management (Navigation, Academic Year, Auth)
│   │   ├── academic_year_provider.dart
│   │   └── navigation_provider.dart
│   ├── repositories/                # Data access objects (CRUD, queries, aggregations)
│   │   ├── academic_year_repository.dart
│   │   ├── budget_repository.dart
│   │   ├── notebook_repository.dart
│   │   ├── region_repository.dart
│   │   ├── school_repository.dart
│   │   ├── student_repository.dart
│   │   ├── textbook_repository.dart
│   │   ├── uniform_repository.dart
│   │   ├── warehouse_stock_repository.dart
│   │   ├── zone_head_stock_repository.dart
│   │   └── zone_repository.dart
│   ├── screens/                     # UI Views organized by functional module
│   │   ├── actual/                  # Actual data collection & variance screens
│   │   ├── admin/                   # Master data & warehouse stock screens
│   │   ├── dashboard/               # High-level KPIs & visual analytics
│   │   ├── lock/                    # PIN authentication & screen locks
│   │   ├── notebooks/               # Notebook catalogs, configs, stock & distribution
│   │   ├── reports/                 # Sanction orders, annexures & official indents
│   │   ├── shell/                   # Desktop sidebar and top navigation wrapper
│   │   ├── students/                # Student census matrix & analytics
│   │   ├── textbooks/               # NCERT & Samacheer Kalvi screens
│   │   └── uniforms/                # Cloth configs, tailoring, stock & distributions
│   ├── services/                    # Business calculation & file processing engines
│   │   ├── actual_import_service.dart
│   │   ├── backup_service.dart
│   │   ├── excel_service.dart
│   │   ├── procurement_budget_service.dart
│   │   ├── report_service.dart
│   │   ├── sanction_report_service.dart
│   │   ├── statistics_print_service.dart
│   │   └── uniform_calculation_service.dart
│   └── widgets/                     # Reusable UI components (Tables, Charts, Toolbars)
├── test/                            # Comprehensive unit & integration test suites (88 suites)
│   ├── academic_year_isolation_test.dart
│   ├── actual_data_test.dart
│   ├── sanction_report_test.dart
│   ├── uniform_test.dart
│   ├── warehouse_stock_rollover_test.dart
│   └── zone_head_stock_test.dart
├── pubspec.yaml                     # Project metadata & package dependencies
└── README.md                        # Project documentation
```

---

## 6. Database Schema & Data Dictionary

The application utilizes an ACID-compliant SQLite schema with dedicated tables:

| Table Name | Primary Keys / Indexes | Description |
| :--- | :--- | :--- |
| `academic_years` | `id` (PK) | Academic session records with `is_active` flag |
| `regions` | `id` (PK), `code` (Unique) | Territorial divisions (Puducherry, Karaikal, Mahe, Yanam) |
| `zones` | `id` (PK), `region_id` (FK) | Inspectorate zones with Zone Head credentials |
| `schools` | `id` (PK), `zone_id` (FK), `udise_code` | School master with management type & contact details |
| `school_benefit_settings` | `school_id` (FK) | Granular scheme entitlement toggles per school |
| `student_counts` | `id` (PK), `school_id`, `academic_year_id`, `class_level_id` | Overall student census headcounts |
| `caste_student_counts` | `id` (PK), `student_count_id`, `caste_category_id` | Caste-specific student census counts (SC, OEBC) |
| `uniform_items` | `id` (PK), `code` (Unique) | Uniform fabric catalog (Shirting, Suiting, Churidar) |
| `textbooks` | `id` (PK), `code` (Unique) | NCERT and Samacheer Kalvi title catalog |
| `notebook_items` | `id` (PK), `code` (Unique) | Cursive and exercise notebook specifications |
| `warehouse_stock_entries` | `academic_year_id`, `scheme_type`, `item_id` | Central Warehouse inward and opening stock entries |
| `zone_head_stock_entries` | `academic_year_id`, `scheme_type`, `zone_id`, `item_id` | Zonal depot quota allocations from Central Warehouse |
| `uniform_distributions` | `academic_year_id`, `school_id`, `uniform_item_id` | School-level uniform distribution registry |
| `textbook_distributions` | `academic_year_id`, `school_id`, `textbook_id` | School-level textbook distribution registry |
| `notebook_distributions` | `academic_year_id`, `school_id`, `notebook_item_id` | School-level notebook distribution registry |

---

## 7. Setup & Installation

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (Version 3.22.0 or newer).
- [Dart SDK](https://dart.dev/get-dart) (Version 3.4.0 or newer).
- Visual Studio 2022 with **Desktop development with C++** workload installed.
- Git.

### Clone and Install
```bash
# 1. Clone the repository
git clone https://github.com/dse-puducherry/dse-procurement.git
cd dse-procurement/flutter

# 2. Fetch dependencies
flutter pub get

# 3. Verify Flutter desktop support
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
# Create an optimized release build for distribution
flutter build windows --release
```
The compiled standalone executable and asset bundle will be located at:
`build/windows/x64/runner/Release/`

---

## 8. Running Tests & Quality Verification

The repository includes a comprehensive automated test suite verifying database migrations, calculation formulas, Excel parsing, and statutory report formatting.

```bash
# Run the complete test suite across all 88 test suites
flutter test

# Run code analysis and verify lint compliance
dart analyze lib test
```

### Test Coverage Highlights
- **Academic Year Isolation**: Verifies complete transactional data isolation across sessions.
- **Sanction Statements**: Asserts 100% mathematical accuracy on statutory 8-row SC & OEBC sanction orders.
- **Fabric Calculation Engine**: Validates 2-set multiplier, gender fabric allocation, and tailoring reimbursements.
- **Cross-Syllabus Allocation**: Confirms proper issuance of Samacheer language books to NCERT schools.
- **Stock Rollover**: Confirms closing balance calculations roll over to subsequent academic sessions with zero data loss.

---

## Contact & Directorate Information

**Directorate of School Education (DSE)**  
Government of Puducherry  
Perunthalaivar Kamarajar Centenary Educational Complex,  
Anna Nagar, Puducherry - 605 005.  
Website: [https://schooledn.py.gov.in](https://schooledn.py.gov.in)
