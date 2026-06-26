# DSE - Government Education Management System

A comprehensive web application for managing government educational data including students, textbooks, schools, regions, and zones across multiple curricula (NCERT and Samacheer).

## 🎯 Project Overview

The Director of School Education (DSE) Management System is a full-stack application designed to:
- Manage educational institutions (Regions, Zones, Schools)
- Track student enrollment and demographics
- Manage textbook inventory and distribution (NCERT & Samacheer curricula)
- Handle uniform requirements and costing
- Generate reports and analytics from government resource files

## 🏗️ Architecture

### Backend
- **Framework:** Django 5.2.15 with Django REST Framework
- **Database:** SQLite3 (development) / PostgreSQL (production recommended)
- **API:** RESTful API with ViewSets and Routers
- **Key Features:**
  - 15 interconnected database models
  - Dynamic choice fields (ClassLevel, Gender, Status)
  - Geographic hierarchy (Region → Zone → School)
  - Excel report generation from resource files

### Frontend
- **Framework:** React 19.2.6 with Vite 8.0.12
- **Routing:** React Router DOM 7.18.0
- **State Management:** React Context API
- **UI Components:** Custom components with Lucide React icons

## 📁 Project Structure

```
dse/
├── backend/                    # Django backend
│   ├── backend/               # Django project settings
│   ├── dms_api/               # Main API application
│   │   ├── models.py         # Database models (15 models)
│   │   ├── serializers.py    # REST serializers
│   │   ├── views.py          # API ViewSets
│   │   ├── urls.py           # URL routing
│   │   ├── excel_calculator.py
│   │   └── management/       # Django commands
│   ├── resource_validator.py # Data validation script
│   └── db.sqlite3            # Development database
├── src/                       # React frontend
│   ├── pages/                # Page components
│   ├── layouts/              # Layout components
│   ├── context/              # Global state (AppContext)
│   ├── services/             # API endpoints
│   └── utils/                # Utility functions
├── resource/                  # Government resource files
│   ├── NCERT_REquirment_2026-27sanction_FINAL (7).xlsx
│   └── Calculation for Uniform and Stitching charge- 26.03.2026.xlsx
├── docs/                      # Project documentation
│   ├── PROJECT_ANALYSIS_AND_ENHANCEMENT_PLAN.md
│   ├── BUG_REPORT_AND_RECOMMENDATIONS.md
│   ├── EXECUTIVE_SUMMARY.md
│   └── QUICK_START_GUIDE.md
└── README.md                  # This file
```

## 🚀 Quick Start

### Prerequisites
- Python 3.9+
- Node.js 18+
- pip (Python package manager)
- npm (Node package manager)

### Backend Setup

```bash
# Navigate to backend directory
cd backend

# Create virtual environment (recommended)
python -m venv venv

# Activate virtual environment
# Windows:
venv\Scripts\activate
# Linux/Mac:
source venv/bin/activate

# Install dependencies
pip install django djangorestframework django-cors-headers pandas openpyxl

# Run migrations
python manage.py migrate

# Seed database (optional)
python manage.py seed_db

# Start development server
python manage.py runserver
```

Backend will run at: http://127.0.0.1:8000

### Frontend Setup

```bash
# From project root
cd dse

# Install dependencies
npm install

# Start development server
npm run dev
```

Frontend will run at: http://localhost:5173

## 📊 Data Models

### Core Models
- **ClassLevel** - Educational levels (LKG, UKG, Class 1-12)
- **Gender** - Gender types (Boys, Girls, Both)
- **Status** - Record status (Active, Inactive)

### Geographic Models
- **Region** - Top-level geographic division
- **Zone** - Second-level (belongs to Region)
- **School** - Educational institutions (belongs to Zone)

### Student Management
- **StudentCount** - Aggregate student counts per school and class
- **CasteStudentCount** - Caste-wise student breakdown
- **CasteCategory** - Caste categories

### Uniform Management
- **UniformItem** - Uniform items (Shirt, Pant, etc.)
- **UniformConfiguration** - Class + Gender → Items mapping (with quantities)
- **TailoringCost** - Tailoring costs per class, gender, and item

### Textbook Management
- **Textbook** - Textbook master with syllabus (NCERT/Samacheer)
- **TextbookDistribution** - Distribution tracking per school

## 🔌 API Endpoints

Base URL: `http://127.0.0.1:8000/api/`

### Core Reference APIs
- `GET /api/class-levels/` - List class levels
- `GET /api/genders/` - List gender types
- `GET /api/statuses/` - List statuses

### Geographic APIs
- `GET/POST/PUT/DELETE /api/regions/` - Region CRUD
- `GET/POST/PUT/DELETE /api/zones/` - Zone CRUD
- `GET/POST/PUT/DELETE /api/schools/` - School CRUD

### Student APIs
- `GET/POST /api/student-counts/` - Student counts with caste breakdown

### Uniform APIs
- `GET/POST/PUT/DELETE /api/items/` - Uniform items CRUD
- `GET/POST /api/configurations/` - Uniform configurations
- `GET/POST /api/tailoring-costs/` - Tailoring costs

### Textbook APIs
- `GET /api/textbooks/?syllabus=NCERT` - Textbooks (filterable by syllabus)
- `GET /api/textbook-distributions/?syllabus=NCERT` - Distribution records

### Reports API
- `GET /api/reports/excel-data/?sheet=<name>` - Excel report generation

## 🎨 Frontend Routes

```
/                               - Portal Home
/admin/dashboard                - Admin Dashboard
/admin/regions                  - Region Management
/admin/zones                    - Zone Management
/admin/schools                  - School Management
/admin/students                 - Student Count Collection

/uniform/dashboard              - Uniform Dashboard
/uniform/items                  - Uniform Item Master
/uniform/configs                - Uniform Configuration
/uniform/costs                  - Tailoring Cost Configuration
/uniform/reports                - Uniform Reports

/textbooks                      - Textbook Selection Page
/textbooks/ncert/dashboard      - NCERT Dashboard
/textbooks/ncert/master         - NCERT Textbook Master
/textbooks/ncert/distribution   - NCERT Distribution Registry
/textbooks/ncert/reports        - NCERT Reports

/textbooks/samacheer/*          - Similar structure for Samacheer
```

## 📚 Documentation

Comprehensive documentation is available in the project:

1. **[EXECUTIVE_SUMMARY.md](./EXECUTIVE_SUMMARY.md)** - High-level overview and project status
2. **[PROJECT_ANALYSIS_AND_ENHANCEMENT_PLAN.md](./PROJECT_ANALYSIS_AND_ENHANCEMENT_PLAN.md)** - Complete 6-phase roadmap
3. **[BUG_REPORT_AND_RECOMMENDATIONS.md](./BUG_REPORT_AND_RECOMMENDATIONS.md)** - Detailed bug tracking and fixes
4. **[QUICK_START_GUIDE.md](./QUICK_START_GUIDE.md)** - Step-by-step implementation guide

## 🔧 Development Commands

### Backend
```bash
# Run development server
python manage.py runserver

# Create migrations
python manage.py makemigrations

# Apply migrations
python manage.py migrate

# Create superuser
python manage.py createsuperuser

# Run data validation
python resource_validator.py

# Access admin panel
http://127.0.0.1:8000/admin
```

### Frontend
```bash
# Development server
npm run dev

# Build for production
npm run build

# Preview production build
npm run preview

# Lint code
npm run lint
```

## 🔒 Security Notes

⚠️ **Important:** Before deploying to production:

1. Move `SECRET_KEY` to environment variables
2. Set `DEBUG=False`
3. Configure proper `ALLOWED_HOSTS`
4. Implement API authentication (Token or JWT)
5. Use PostgreSQL instead of SQLite
6. Enable HTTPS
7. Review and apply all security recommendations in documentation

## 🎯 Current Status & Roadmap

### ✅ Phase 1: Analysis (COMPLETE)
- Application flow documentation
- Bug identification (23 issues documented)
- Architecture review
- Enhancement roadmap created

### 🔄 Phase 2: Resource Data Validation (READY)
- Validation script created
- Ready to sync database with Excel files

### ⏳ Phase 3: Excel Import/Export (PLANNED - HIGH PRIORITY)
- Template download for all modules
- Bulk upload with validation
- Preview and error reporting

### ⏳ Phase 4: Dashboard Selection (PLANNED)
- Books menu navigation fix
- NCERT/Samacheer selection page

### ⏳ Phase 5: UI/UX Improvements (PLANNED)
- Responsive design audit
- Loading states and error handling
- Pricing alignment fixes

### ⏳ Phase 6: Database Enhancements (PLANNED)
- Subject model with M2M relationships
- Change CASCADE to PROTECT
- Performance optimizations

## 🤝 Contributing

1. Review documentation before making changes
2. Create feature branch for each enhancement phase
3. Follow existing code style and patterns
4. Test thoroughly before committing
5. Update documentation as needed

## 📄 License

Government Project - Internal Use

## 📞 Support

For questions or issues:
1. Review the documentation in the docs/ folder
2. Check BUG_REPORT_AND_RECOMMENDATIONS.md for known issues
3. Contact the development team

---

**Version:** 1.0  
**Last Updated:** June 20, 2026  
**Status:** Under Active Development
