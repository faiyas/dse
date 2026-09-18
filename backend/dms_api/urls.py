from django.urls import path, include
from rest_framework.routers import DefaultRouter
from rest_framework.authtoken import views as auth_views
from .views import (
    ClassLevelViewSet, GenderViewSet, StatusViewSet,
    RegionViewSet, ZoneViewSet, SchoolViewSet, CasteCategoryViewSet,
    UniformItemViewSet, UniformConfigurationViewSet, TailoringCostViewSet,
    StudentCountViewSet, TextbookViewSet, TextbookDistributionViewSet,
    ExcelReplicationView, DownloadExcelReplicationView,
    DatabaseStatusView, SeedDatabaseView,
    AcademicYearViewSet, UniformDistributionViewSet, ClothStockViewSet,
    TailorViewSet, TailoringAssignmentViewSet, UserRoleViewSet,
    UniformRequirementViewSet, TextbookRequirementViewSet,
    SchoolCurriculumViewSet, NotebookItemViewSet, NotebookConfigurationViewSet,
    NotebookDistributionViewSet, NotebookRequirementViewSet, SchoolBenefitSettingsViewSet,
    BenefitClassConfigurationViewSet, GlobalBudgetViewSet, UserViewSet,
    CreateAdminView, CreateUserView
)
from .excel_views import (
    SchoolTemplateDownloadView, SchoolBulkUploadView,
    RegionTemplateDownloadView, RegionBulkUploadView,
    ZoneTemplateDownloadView, ZoneBulkUploadView,
    TextbookTemplateDownloadView, TextbookBulkUploadView,
    StudentCountTemplateDownloadView, StudentCountBulkUploadView,
    UniformItemTemplateDownloadView, UniformItemBulkUploadView,
    UniformConfigTemplateDownloadView, UniformConfigBulkUploadView,
    TailoringCostTemplateDownloadView, TailoringCostBulkUploadView,
    NotebookItemTemplateDownloadView, NotebookItemBulkUploadView,
    NotebookConfigTemplateDownloadView, NotebookConfigBulkUploadView,
)
from .excel_distributions import (
    UniformDistributionTemplateDownloadView, UniformDistributionBulkUploadView,
    TextbookDistributionTemplateDownloadView, TextbookDistributionBulkUploadView,
    NotebookDistributionTemplateDownloadView, NotebookDistributionBulkUploadView,
)

router = DefaultRouter()
router.register(r'users', UserViewSet, basename='user')
router.register(r'class-levels', ClassLevelViewSet, basename='class-level')
router.register(r'genders', GenderViewSet, basename='gender')
router.register(r'statuses', StatusViewSet, basename='status')
router.register(r'regions', RegionViewSet, basename='region')
router.register(r'zones', ZoneViewSet, basename='zone')
router.register(r'schools', SchoolViewSet, basename='school')
router.register(r'castes', CasteCategoryViewSet, basename='caste')
router.register(r'items', UniformItemViewSet, basename='item')
router.register(r'configurations', UniformConfigurationViewSet, basename='configuration')
router.register(r'tailoring-costs', TailoringCostViewSet, basename='tailoring-cost')
router.register(r'student-counts', StudentCountViewSet, basename='student-count')
router.register(r'textbooks', TextbookViewSet, basename='textbook')
router.register(r'textbook-distributions', TextbookDistributionViewSet, basename='textbook-distribution')
router.register(r'academic-years', AcademicYearViewSet, basename='academic-year')
router.register(r'cloth-stocks', ClothStockViewSet, basename='cloth-stock')
router.register(r'tailors', TailorViewSet, basename='tailor')
router.register(r'tailor-assignments', TailoringAssignmentViewSet, basename='tailor-assignment')
router.register(r'user-roles', UserRoleViewSet, basename='user-role')
router.register(r'uniform-distributions', UniformDistributionViewSet, basename='uniform-distribution')
router.register(r'uniform-requirements', UniformRequirementViewSet, basename='uniform-requirement')
router.register(r'textbook-requirements', TextbookRequirementViewSet, basename='textbook-requirement')
router.register(r'school-curriculums', SchoolCurriculumViewSet, basename='school-curriculum')
router.register(r'notebook-items', NotebookItemViewSet, basename='notebook-item')
router.register(r'notebook-configs', NotebookConfigurationViewSet, basename='notebook-config')
router.register(r'notebook-distributions', NotebookDistributionViewSet, basename='notebook-distribution')
router.register(r'notebook-requirements', NotebookRequirementViewSet, basename='notebook-requirement')
router.register(r'school-benefit-settings', SchoolBenefitSettingsViewSet, basename='school-benefit-settings')
router.register(r'benefit-class-configs', BenefitClassConfigurationViewSet, basename='benefit-class-config')
router.register(r'global-budgets', GlobalBudgetViewSet, basename='global-budget')

# NOTE: Explicit paths MUST come before include(router.urls) so the router
# doesn't capture e.g. "textbooks/template/" as a detail action on TextbookViewSet.
urlpatterns = [
    # ── Reports ──────────────────────────────────────────────────────
    path('reports/excel-data/',     ExcelReplicationView.as_view(),        name='reports-excel-data'),
    path('reports/download-excel/', DownloadExcelReplicationView.as_view(), name='reports-download-excel'),
    path('reports/db-status/',      DatabaseStatusView.as_view(),          name='reports-db-status'),
    path('reports/seed-db/',        SeedDatabaseView.as_view(),            name='reports-seed-db'),

    # ── Excel Template Downloads ──────────────────────────────────────
    path('regions/template/',        RegionTemplateDownloadView.as_view(),       name='region-template'),
    path('zones/template/',          ZoneTemplateDownloadView.as_view(),         name='zone-template'),
    path('schools/template/',        SchoolTemplateDownloadView.as_view(),        name='school-template'),
    path('textbooks/template/',      TextbookTemplateDownloadView.as_view(),      name='textbook-template'),
    path('student-counts/template/', StudentCountTemplateDownloadView.as_view(),  name='student-count-template'),
    path('items/template/',          UniformItemTemplateDownloadView.as_view(),   name='uniform-item-template'),
    path('configurations/template/', UniformConfigTemplateDownloadView.as_view(), name='uniform-config-template'),
    path('tailoring-costs/template/', TailoringCostTemplateDownloadView.as_view(), name='tailoring-cost-template'),
    path('notebook-items/template/', NotebookItemTemplateDownloadView.as_view(), name='notebook-item-template'),
    path('notebook-configs/template/', NotebookConfigTemplateDownloadView.as_view(), name='notebook-config-template'),
    path('textbook-distributions/template/', TextbookDistributionTemplateDownloadView.as_view(), name='textbook-distribution-template'),
    path('notebook-distributions/template/', NotebookDistributionTemplateDownloadView.as_view(), name='notebook-distribution-template'),
    path('uniform-distributions/template/', UniformDistributionTemplateDownloadView.as_view(), name='uniform-distribution-template'),

    # ── Excel Bulk Uploads ────────────────────────────────────────────
    path('regions/bulk-upload/',        RegionBulkUploadView.as_view(),       name='region-bulk-upload'),
    path('zones/bulk-upload/',          ZoneBulkUploadView.as_view(),         name='zone-bulk-upload'),
    path('schools/bulk-upload/',        SchoolBulkUploadView.as_view(),        name='school-bulk-upload'),
    path('textbooks/bulk-upload/',      TextbookBulkUploadView.as_view(),      name='textbook-bulk-upload'),
    path('student-counts/bulk-upload/', StudentCountBulkUploadView.as_view(),  name='student-count-bulk-upload'),
    path('items/bulk-upload/',          UniformItemBulkUploadView.as_view(),   name='uniform-item-bulk-upload'),
    path('configurations/bulk-upload/', UniformConfigBulkUploadView.as_view(), name='uniform-config-bulk-upload'),
    path('tailoring-costs/bulk-upload/', TailoringCostBulkUploadView.as_view(), name='tailoring-cost-bulk-upload'),
    path('notebook-items/bulk-upload/', NotebookItemBulkUploadView.as_view(), name='notebook-item-bulk-upload'),
    path('notebook-configs/bulk-upload/', NotebookConfigBulkUploadView.as_view(), name='notebook-config-bulk-upload'),
    path('textbook-distributions/bulk-upload/', TextbookDistributionBulkUploadView.as_view(), name='textbook-distribution-bulk-upload'),
    path('notebook-distributions/bulk-upload/', NotebookDistributionBulkUploadView.as_view(), name='notebook-distribution-bulk-upload'),
    path('uniform-distributions/bulk-upload/', UniformDistributionBulkUploadView.as_view(), name='uniform-distribution-bulk-upload'),

    # ── Router (must be last) ─────────────────────────────────────────
    path('login/', auth_views.obtain_auth_token, name='api_token_auth'),
    path('create-admin/', CreateAdminView.as_view(), name='create-admin'),
    path('create-user/', CreateUserView.as_view(), name='create-user'),
    path('', include(router.urls)),
]
