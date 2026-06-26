# Bug Report and Improvement Recommendations

**Project:** DSE Government Education Management System  
**Date:** June 20, 2026  
**Report Type:** Comprehensive Code Review and Bug Analysis

---

## Critical Bugs

### BUG-001: Missing Excel Import/Export Functionality ⚠️ HIGH
**Module:** All data modules  
**Severity:** High  
**Impact:** Users must manually enter hundreds/thousands of records  

**Description:**  
No bulk upload or template download functionality exists for any module (Students, Books, Schools, Regions, Zones).

**Expected Behavior:**  
Each module should provide:
- Download Excel Template button with pre-defined columns
- Upload Excel file option with validation
- Preview imported data before saving
- Bulk create/update capability

**Recommendation:**  
Implement Phase 3 of enhancement plan - complete Excel import/export infrastructure.

---

### BUG-002: Books Menu Navigation Flow Issue ⚠️ MEDIUM
**Module:** Textbooks  
**Location:** `src/App.jsx` route `/textbooks`  
**Severity:** Medium  

**Current Behavior:**  
```javascript
<Route path="/textbooks" element={
  <AdminLayout title="Textbook Database" section="textbooks">
    <TextbookHome />
  </AdminLayout>
} />
```
Clicking "Books" menu directly opens TextbookHome without syllabus selection.

**Expected Behavior:**  
Should display a selection page with two options:
- NCERT Dashboard
- Samacheer Dashboard

**Root Cause:**  
Missing dashboard selection logic in TextbookHome component or routing.

**Fix Location:** `src/pages/TextbookHome.jsx`

**Recommended Solution:**
```javascript
// Update TextbookHome.jsx to show selection cards
import { useNavigate } from 'react-router-dom';

function TextbookHome() {
  const navigate = useNavigate();
  
  return (
    <div className="dashboard-selection">
      <h1>Select Textbook Dashboard</h1>
      <div className="selection-cards">
        <div className="selection-card" onClick={() => navigate('/textbooks/ncert/dashboard')}>
          <h2>NCERT Dashboard</h2>
          <p>Manage NCERT textbooks, distribution, and reports</p>
        </div>
        <div className="selection-card" onClick={() => navigate('/textbooks/samacheer/dashboard')}>
          <h2>Samacheer Dashboard</h2>
          <p>Manage Samacheer textbooks, distribution, and reports</p>
        </div>
      </div>
    </div>
  );
}
```

---

## Data Integrity Issues

### ISSUE-001: Cascade Delete Risk ⚠️ HIGH
**Module:** Database Models  
**Location:** `backend/dms_api/models.py`  
**Severity:** High - Data Loss Risk  

**Problem:**  
```python
class Zone(models.Model):
    region = models.ForeignKey(Region, on_delete=models.CASCADE, ...)

class School(models.Model):
    zone = models.ForeignKey(Zone, on_delete=models.CASCADE, ...)
```

**Risk:**  
Deleting a Region will cascade delete all Zones and Schools under it, causing massive data loss.

**Recommended Fix:**
```python
class Zone(models.Model):
    region = models.ForeignKey(Region, on_delete=models.PROTECT, ...)

class School(models.Model):
    zone = models.ForeignKey(Zone, on_delete=models.PROTECT, ...)
```

**Migration Required:** Yes  
**Breaking Change:** No (only prevents accidental deletes)

---

### ISSUE-002: No Subject Standardization ⚠️ MEDIUM
**Module:** Textbook Model  
**Location:** `backend/dms_api/models.py` line ~184  
**Severity:** Medium  

**Current Implementation:**
```python
class Textbook(models.Model):
    subject = models.CharField(max_length=100)  # Plain text field
```

**Problems:**
- Typos possible (e.g., "Maths" vs "Mathematics" vs "Math")
- No subject-level reporting
- Cannot enforce subject standardization
- No support for multi-subject books

**Recommended Solution:**  
Create a Subject model with Many-to-Many relationship:

```python
class Subject(models.Model):
    name = models.CharField(max_length=100, unique=True)
    code = models.CharField(max_length=20, unique=True)
    description = models.TextField(blank=True, null=True)
    
    def __str__(self):
        return self.name

class Textbook(models.Model):
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=50, unique=True)
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='textbooks')
    subjects = models.ManyToManyField(Subject, related_name='textbooks')  # NEW
    # subject = models.CharField(max_length=100)  # REMOVE after migration
    medium = models.CharField(max_length=50, default='English')
    syllabus = models.CharField(max_length=100, default='NCERT')
    status = models.ForeignKey(Status, on_delete=models.PROTECT, related_name='textbooks')
    total_stock = models.PositiveIntegerField(default=0)
    rate = models.DecimalField(max_digits=7, decimal_places=2, default=0.00)
```

**Migration Strategy:**
1. Create Subject model
2. Populate subjects from existing textbook.subject values (deduplicate)
3. Create junction table entries
4. Remove old subject field
5. Update serializers and views

---

### ISSUE-003: Missing Field Validations ⚠️ MEDIUM
**Module:** Models and Serializers  
**Severity:** Medium  

**Problems:**

**1. Mobile Number Validation:**
```python
# Current (no validation)
mobile_number = models.CharField(max_length=20, blank=True, null=True)

# Recommended
from django.core.validators import RegexValidator

phone_validator = RegexValidator(
    regex=r'^\+?1?\d{9,15}$',
    message="Phone number must be entered in the format: '+999999999'. Up to 15 digits allowed."
)

mobile_number = models.CharField(
    validators=[phone_validator],
    max_length=20,
    blank=True,
    null=True
)
```

**2. Code Format Validation:**
No pattern enforcement for region codes, zone codes, school codes.

**3. Status Filtering:**
Inactive records not filtered in default querysets.

**Recommended:**
```python
# In ViewSets
class SchoolViewSet(viewsets.ModelViewSet):
    def get_queryset(self):
        queryset = School.objects.all()
        # Filter by status if needed
        active_only = self.request.query_params.get('active_only', 'false')
        if active_only.lower() == 'true':
            queryset = queryset.filter(zone__region__status__name='Active')
        return queryset
```

---

### ISSUE-004: No Unique Constraints on Business Keys ⚠️ MEDIUM
**Module:** Models  
**Severity:** Medium  

**Missing Constraints:**

**School Model:**
```python
# Current
code = models.CharField(max_length=50, unique=True)  # Good

# Missing: Unique together constraints for business logic
class Meta:
    unique_together = [
        ('name', 'zone'),  # Same school name in different zones is OK
    ]
```

**StudentCount Model:**
```python
# Already has
class Meta:
    unique_together = ('school', 'class_level')  # Good
```

**TextbookDistribution Model:**
```python
# Already has
class Meta:
    unique_together = ('school', 'class_level', 'textbook')  # Good
```

**Recommendation:** Review and add appropriate unique_together constraints for data integrity.

---

## API Issues

### ISSUE-005: No Pagination ⚠️ MEDIUM
**Module:** All ViewSets  
**Location:** `backend/dms_api/views.py`  
**Severity:** Medium (Performance)  

**Problem:**  
All list endpoints return complete datasets. With thousands of schools/books, this causes performance issues.

**Current:**
```python
class SchoolViewSet(viewsets.ModelViewSet):
    queryset = School.objects.all()  # Returns ALL schools
    serializer_class = SchoolSerializer
```

**Recommended Fix:**
```python
# In settings.py
REST_FRAMEWORK = {
    'DEFAULT_PAGINATION_CLASS': 'rest_framework.pagination.PageNumberPagination',
    'PAGE_SIZE': 50
}

# OR per-viewset
from rest_framework.pagination import PageNumberPagination

class StandardResultsSetPagination(PageNumberPagination):
    page_size = 50
    page_size_query_param = 'page_size'
    max_page_size = 1000

class SchoolViewSet(viewsets.ModelViewSet):
    queryset = School.objects.all()
    serializer_class = SchoolSerializer
    pagination_class = StandardResultsSetPagination
```

---

### ISSUE-006: No API Authentication ⚠️ HIGH (Security)
**Module:** Backend API  
**Location:** `backend/backend/settings.py`  
**Severity:** High  

**Problem:**  
No authentication or authorization on API endpoints. Anyone can access/modify data.

**Recommended Solution:**
```python
# settings.py
REST_FRAMEWORK = {
    'DEFAULT_AUTHENTICATION_CLASSES': [
        'rest_framework.authentication.TokenAuthentication',
        'rest_framework.authentication.SessionAuthentication',
    ],
    'DEFAULT_PERMISSION_CLASSES': [
        'rest_framework.permissions.IsAuthenticated',
    ],
}

# For token-based auth
INSTALLED_APPS = [
    # ...
    'rest_framework.authtoken',
]

# Then run: python manage.py migrate
```

**Impact:** Breaking change - frontend needs to send auth tokens.

---

### ISSUE-007: Limited Error Responses ⚠️ LOW
**Module:** API Views  
**Severity:** Low  

**Problem:**  
Generic error messages, no structured error responses.

**Example Current Error:**
```json
{
  "detail": "Not found."
}
```

**Recommended Error Format:**
```json
{
  "error": {
    "code": "SCHOOL_NOT_FOUND",
    "message": "School with code 'ABC123' does not exist.",
    "field": "code",
    "value": "ABC123"
  }
}
```

**Implementation:** Create custom exception handler.

---

## Frontend Issues

### ISSUE-008: No Loading States ⚠️ MEDIUM
**Module:** Frontend Components  
**Severity:** Medium (UX)  

**Problem:**  
Limited loading indicators during API calls.

**Current in AppContext:**
```javascript
const [loading, setLoading] = useState(true);
```
Only used during initial load, not for individual operations.

**Recommendation:**  
Add operation-specific loading states:
```javascript
const [operations, setOperations] = useState({
  savingSchool: false,
  deletingRegion: false,
  loadingReports: false,
  uploadingExcel: false
});
```

---

### ISSUE-009: No Error Handling UI ⚠️ MEDIUM
**Module:** Frontend Components  
**Severity:** Medium (UX)  

**Problem:**  
API errors logged to console but not shown to users.

**Current:**
```javascript
catch (e) {
  console.error("API error adding region:", e);
}
```

**Recommendation:**  
Implement toast notifications or error modal:
```javascript
// Add to AppContext
const [error, setError] = useState(null);

const addRegion = async (region) => {
  try {
    await api.createRegion(region);
    await refreshData();
    setError(null);
  } catch (e) {
    setError({
      operation: 'Add Region',
      message: e.message || 'Failed to add region'
    });
  }
};

// In UI
{error && (
  <ErrorToast 
    message={error.message} 
    onClose={() => setError(null)} 
  />
)}
```

---

### ISSUE-010: Form Validation Missing ⚠️ MEDIUM
**Module:** All form pages  
**Severity:** Medium  

**Problem:**  
No client-side validation before API calls.

**Current:** Forms submit directly to API, validation happens on backend.

**Recommendation:**  
Add client-side validation:
```javascript
const validateSchool = (school) => {
  const errors = {};
  
  if (!school.name?.trim()) {
    errors.name = 'School name is required';
  }
  
  if (!school.code?.trim()) {
    errors.code = 'School code is required';
  } else if (!/^[A-Z0-9-]+$/.test(school.code)) {
    errors.code = 'School code must contain only uppercase letters, numbers, and hyphens';
  }
  
  if (!school.zoneId) {
    errors.zoneId = 'Zone is required';
  }
  
  if (school.mobile_number && !/^\+?\d{9,15}$/.test(school.mobile_number)) {
    errors.mobile_number = 'Invalid mobile number format';
  }
  
  return errors;
};
```

---

## Security Issues

### ISSUE-011: Exposed Secret Key ⚠️ CRITICAL
**Module:** Backend Settings  
**Location:** `backend/backend/settings.py` line ~22  
**Severity:** Critical  

**Problem:**
```python
SECRET_KEY = 'django-insecure-$atk9go20rl%bvja8j@jpx+ezxsrtpedh$!*9dj9ps-5$tlm@%'
```
Secret key is hardcoded and committed to repository.

**Recommended Fix:**
```python
# settings.py
import os
from decouple import config  # pip install python-decouple

SECRET_KEY = config('SECRET_KEY', default='insecure-default-for-dev-only')
DEBUG = config('DEBUG', default=False, cast=bool)
```

```python
# Create .env file (add to .gitignore)
SECRET_KEY=your-secret-key-here
DEBUG=True
```

---

### ISSUE-012: Debug Mode in Production ⚠️ CRITICAL
**Module:** Backend Settings  
**Location:** `backend/backend/settings.py` line ~25  
**Severity:** Critical  

**Problem:**
```python
DEBUG = True
ALLOWED_HOSTS = ['*']
```

**Risk:**
- Exposes sensitive error pages with stack traces
- Allows any host (security risk)

**Recommended Fix:**
```python
DEBUG = config('DEBUG', default=False, cast=bool)

ALLOWED_HOSTS = config('ALLOWED_HOSTS', default='localhost,127.0.0.1').split(',')
```

---

### ISSUE-013: CORS Too Permissive ⚠️ MEDIUM
**Module:** Backend Settings  
**Location:** `backend/backend/settings.py` line ~138  
**Severity:** Medium  

**Current:**
```python
CORS_ALLOWED_ORIGINS = [
    "http://localhost:5173",
    "http://127.0.0.1:5173",
]
```

This is actually good for development. Just ensure production uses proper domain:

**Production Config:**
```python
CORS_ALLOWED_ORIGINS = config('CORS_ALLOWED_ORIGINS', default='').split(',')

# .env
CORS_ALLOWED_ORIGINS=https://yourdomain.gov.in,https://www.yourdomain.gov.in
```

---

## Performance Issues

### ISSUE-014: N+1 Query Problem ⚠️ MEDIUM
**Module:** API Views  
**Severity:** Medium  

**Problem:**  
Some ViewSets don't use `select_related` or `prefetch_related`, causing N+1 queries.

**Example:**
```python
# Current in SchoolViewSet
queryset = School.objects.all()  # Will cause N+1 when accessing school.zone.region
```

**Recommended Fix:**
```python
class SchoolViewSet(viewsets.ModelViewSet):
    queryset = School.objects.select_related('zone__region').all()
    serializer_class = SchoolSerializer

class StudentCountViewSet(viewsets.ModelViewSet):
    queryset = StudentCount.objects.select_related(
        'school', 'class_level'
    ).prefetch_related('caste_counts__caste_category').all()
    serializer_class = StudentCountSerializer
```

---

### ISSUE-015: Large Excel Files Not Streamed ⚠️ LOW
**Module:** Excel Replication View  
**Location:** `backend/dms_api/views.py`  
**Severity:** Low  

**Problem:**  
Excel files loaded entirely into memory before sending.

**Current:**
```python
df = pd.read_excel(resource_file, sheet_name=sheet_name, header=None)
# Entire file in memory
```

**Recommendation:**  
For very large files, use streaming responses or chunked reading.

---

## UI/UX Issues

### ISSUE-016: Responsive Design Gaps ⚠️ MEDIUM
**Module:** All pages  
**Severity:** Medium  

**Audit Required:** Test all pages on:
- Mobile (320px - 480px)
- Tablet (481px - 768px)
- Desktop (769px+)

**Common Issues to Fix:**
- Table horizontal overflow (needs scroll wrapper)
- Fixed-width forms too wide for mobile
- Button text wrapping
- Navigation menu on mobile
- Card grids not responsive
- Touch-friendly button sizes (<44px touch targets)

**Recommended CSS Pattern:**
```css
/* Mobile first */
.table-container {
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
}

.form-grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1rem;
}

/* Tablet */
@media (min-width: 768px) {
  .form-grid {
    grid-template-columns: repeat(2, 1fr);
  }
}

/* Desktop */
@media (min-width: 1024px) {
  .form-grid {
    grid-template-columns: repeat(3, 1fr);
  }
}
```

---

### ISSUE-017: Pricing Alignment Issues ⚠️ MEDIUM
**Module:** Reports, Dashboard, Tailoring Costs  
**Severity:** Medium  

**Problem:** Numbers and currency not properly aligned.

**Recommended CSS:**
```css
.currency-value {
  text-align: right;
  font-variant-numeric: tabular-nums;
  font-family: monospace; /* or system-ui with tabular-nums */
}

.price-table td.amount {
  text-align: right;
  padding-right: 1rem;
}

.price-input {
  text-align: right;
  font-variant-numeric: tabular-nums;
}
```

**Number Formatting:**
```javascript
// Utility function
export const formatCurrency = (amount, currency = 'INR') => {
  return new Intl.NumberFormat('en-IN', {
    style: 'currency',
    currency: currency,
    minimumFractionDigits: 2,
    maximumFractionDigits: 2
  }).format(amount);
};

// Usage
<td className="amount">{formatCurrency(tailoringCost.cost)}</td>
```

---

### ISSUE-018: No Confirmation Dialogs ⚠️ LOW
**Module:** All delete operations  
**Severity:** Low (UX)  

**Problem:**  
Delete operations happen without confirmation.

**Recommendation:**
```javascript
const handleDelete = (id) => {
  if (window.confirm('Are you sure you want to delete this record? This action cannot be undone.')) {
    deleteSchool(id);
  }
};

// Better: Custom modal
<ConfirmDialog
  open={deleteConfirmOpen}
  title="Delete School"
  message="Are you sure you want to delete this school? This action cannot be undone."
  onConfirm={handleConfirmDelete}
  onCancel={() => setDeleteConfirmOpen(false)}
/>
```

---

## Testing Issues

### ISSUE-019: No Tests ⚠️ MEDIUM
**Module:** Entire application  
**Severity:** Medium  

**Problem:**  
No unit tests, integration tests, or E2E tests.

**Recommended Test Coverage:**

**Backend:**
```python
# backend/dms_api/tests.py
from django.test import TestCase
from rest_framework.test import APIClient
from .models import Region, Zone, School

class SchoolAPITestCase(TestCase):
    def setUp(self):
        self.client = APIClient()
        # Create test data
        
    def test_create_school(self):
        # Test school creation
        
    def test_school_code_uniqueness(self):
        # Test unique constraint
```

**Frontend:**
```javascript
// Install: npm install -D vitest @testing-library/react
// src/pages/__tests__/SchoolManagement.test.jsx
import { render, screen, fireEvent } from '@testing-library/react';
import SchoolManagement from '../SchoolManagement';

test('renders school list', () => {
  render(<SchoolManagement />);
  expect(screen.getByText(/School Management/i)).toBeInTheDocument();
});
```

---

## Documentation Issues

### ISSUE-020: No API Documentation ⚠️ LOW
**Module:** Backend API  
**Severity:** Low  

**Recommendation:**  
Add Swagger/OpenAPI documentation:

```python
# Install: pip install drf-yasg

# settings.py
INSTALLED_APPS = [
    # ...
    'drf_yasg',
]

# urls.py
from rest_framework import permissions
from drf_yasg.views import get_schema_view
from drf_yasg import openapi

schema_view = get_schema_view(
   openapi.Info(
      title="DSE Management API",
      default_version='v1',
      description="Government Education Management System API",
   ),
   public=True,
   permission_classes=(permissions.AllowAny,),
)

urlpatterns = [
    path('swagger/', schema_view.with_ui('swagger', cache_timeout=0)),
    path('redoc/', schema_view.with_ui('redoc', cache_timeout=0)),
]
```

---

## Priority Matrix

| Priority | Issue Count | Action Required |
|----------|-------------|-----------------|
| Critical | 2 | Immediate fix required |
| High | 4 | Fix before production |
| Medium | 13 | Address in next sprint |
| Low | 4 | Nice to have |

---

## Recommended Action Plan

### Immediate (Before Production)
1. ✅ Fix ISSUE-011: Move SECRET_KEY to environment variables
2. ✅ Fix ISSUE-012: Disable DEBUG, configure ALLOWED_HOSTS
3. ✅ Fix ISSUE-006: Implement API authentication
4. ✅ Fix ISSUE-001: Protect against cascade deletes

### Sprint 1 (Excel Functionality)
1. Implement BUG-001: Excel import/export for all modules
2. Add ISSUE-003: Field validations
3. Add ISSUE-005: API pagination

### Sprint 2 (UI/UX)
1. Fix BUG-002: Books dashboard selection
2. Fix ISSUE-016: Responsive design audit
3. Fix ISSUE-017: Pricing alignment
4. Add ISSUE-009: Error handling UI
5. Add ISSUE-008: Loading states

### Sprint 3 (Data Quality)
1. Implement ISSUE-002: Subject model
2. Add ISSUE-004: Unique constraints
3. Fix ISSUE-014: N+1 queries
4. Implement ISSUE-010: Form validation

### Sprint 4 (Polish)
1. Add ISSUE-018: Confirmation dialogs
2. Add ISSUE-020: API documentation
3. Add ISSUE-019: Test coverage
4. Performance optimization

---

**Report Generated By:** Kiro AI Assistant  
**Date:** June 20, 2026  
**Version:** 1.0
