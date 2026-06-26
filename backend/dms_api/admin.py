from django.contrib import admin
from .models import (
    ClassLevel, Gender, Status, Region, Zone, School, CasteCategory,
    UniformItem, UniformConfiguration, UniformConfigurationItem, TailoringCost,
    StudentCount, CasteStudentCount, Textbook, TextbookDistribution,
    NcertTextbook, SamacheerTextbook, NcertTextbookDistribution, SamacheerTextbookDistribution,
    AcademicYear, UniformRequirement, TextbookRequirement, ClothStock, Tailor, TailoringAssignment, UserRole,
    SchoolCurriculum, NotebookItem, NotebookConfiguration, NotebookConfigurationItem, NotebookDistribution, NotebookRequirement, SchoolBenefitSettings, BenefitClassConfiguration
)

# ── 1. CUSTOM ADMIN SITES ─────────────────────────────────────────────────────

class UniformAdminSite(admin.AdminSite):
    site_header = 'Uniform Logistics Administration'
    site_title = 'Uniform Admin'
    index_title = 'Uniform & Student Count Management'

uniform_admin_site = UniformAdminSite(name='uniform_admin')


class TextbookAdminSite(admin.AdminSite):
    site_header = 'Textbook Ledger Administration'
    site_title = 'Textbook Admin'
    index_title = 'Textbook & Distribution Management'

textbook_admin_site = TextbookAdminSite(name='textbook_admin')


# ── 2. MODEL ADMIN CLASSES ────────────────────────────────────────────────────

@admin.register(ClassLevel)
class ClassLevelAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'order')
    search_fields = ('name', 'code')
    ordering = ('order',)


@admin.register(Gender)
class GenderAdmin(admin.ModelAdmin):
    list_display = ('name',)
    search_fields = ('name',)


@admin.register(Status)
class StatusAdmin(admin.ModelAdmin):
    list_display = ('name',)
    search_fields = ('name',)


@admin.register(Region)
class RegionAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'status')
    list_filter = ('status',)
    search_fields = ('name', 'code')


@admin.register(Zone)
class ZoneAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'region', 'head_name', 'mobile_number')
    list_filter = ('region',)
    search_fields = ('name', 'code', 'head_name')


@admin.register(School)
class SchoolAdmin(admin.ModelAdmin):
    list_display = ('name', 'udise_code', 'zone', 'village', 'district', 'contact_person')
    list_filter = ('zone__region', 'zone')
    search_fields = ('name', 'udise_code', 'village', 'district', 'contact_person')


@admin.register(CasteCategory)
class CasteCategoryAdmin(admin.ModelAdmin):
    list_display = ('name',)
    search_fields = ('name',)


# ── UNIFORM WORKSPACE ADMINS ──────────────────────────────────────────────────

@admin.register(UniformItem)
class UniformItemAdmin(admin.ModelAdmin):
    list_display = ('name', 'gender_type', 'status')
    list_filter = ('gender_type', 'status')
    search_fields = ('name',)


class UniformConfigurationItemInline(admin.TabularInline):
    model = UniformConfigurationItem
    extra = 1


@admin.register(UniformConfiguration)
class UniformConfigurationAdmin(admin.ModelAdmin):
    list_display = ('class_level', 'gender')
    list_filter = ('class_level', 'gender')
    inlines = [UniformConfigurationItemInline]


@admin.register(TailoringCost)
class TailoringCostAdmin(admin.ModelAdmin):
    list_display = ('class_level', 'gender', 'item', 'academic_year', 'cost')
    list_filter = ('class_level', 'gender', 'item', 'academic_year')
    search_fields = ('item__name',)


# ── STUDENT WORKSPACE ADMINS ──────────────────────────────────────────────────

class CasteStudentCountInline(admin.TabularInline):
    model = CasteStudentCount
    extra = 1


@admin.register(StudentCount)
class StudentCountAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'academic_year', 'boys_count', 'girls_count')
    list_filter = ('class_level', 'school__zone__region', 'school__zone', 'academic_year')
    search_fields = ('school__name', 'school__udise_code')
    inlines = [CasteStudentCountInline]


# ── TEXTBOOK WORKSPACE ADMINS (PROXY SEPARATION) ──────────────────────────────

@admin.register(NcertTextbook)
class NcertTextbookAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'class_level', 'subject', 'medium', 'total_stock', 'rate')
    list_filter = ('class_level', 'subject')
    search_fields = ('name', 'code', 'subject')

    def get_queryset(self, request):
        return super().get_queryset(request).filter(curriculum__iexact='NCERT')

    def save_model(self, request, obj, form, change):
        obj.curriculum = 'NCERT'
        super().save_model(request, obj, form, change)


@admin.register(SamacheerTextbook)
class SamacheerTextbookAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'class_level', 'subject', 'medium', 'total_stock', 'rate')
    list_filter = ('class_level', 'subject')
    search_fields = ('name', 'code', 'subject')

    def get_queryset(self, request):
        return super().get_queryset(request).filter(curriculum__iexact='Samacheer')

    def save_model(self, request, obj, form, change):
        obj.curriculum = 'Samacheer'
        super().save_model(request, obj, form, change)


@admin.register(NcertTextbookDistribution)
class NcertTextbookDistributionAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'textbook', 'academic_year', 'old_stock', 'boys_count', 'girls_count')
    list_filter = ('class_level', 'school__zone__region', 'school__zone', 'academic_year')
    search_fields = ('school__name', 'textbook__name')

    def get_queryset(self, request):
        return super().get_queryset(request).filter(textbook__curriculum__iexact='NCERT')

    def formfield_for_foreignkey(self, db_field, request, **kwargs):
        if db_field.name == "textbook":
            kwargs["queryset"] = Textbook.objects.filter(curriculum__iexact='NCERT')
        return super().formfield_for_foreignkey(db_field, request, **kwargs)


@admin.register(SamacheerTextbookDistribution)
class SamacheerTextbookDistributionAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'textbook', 'academic_year', 'old_stock', 'boys_count', 'girls_count')
    list_filter = ('class_level', 'school__zone__region', 'school__zone', 'academic_year')
    search_fields = ('school__name', 'textbook__name')

    def get_queryset(self, request):
        return super().get_queryset(request).filter(textbook__curriculum__iexact='Samacheer')

    def formfield_for_foreignkey(self, db_field, request, **kwargs):
        if db_field.name == "textbook":
            kwargs["queryset"] = Textbook.objects.filter(curriculum__iexact='Samacheer')
        return super().formfield_for_foreignkey(db_field, request, **kwargs)


# Also register the default Textbook models in the main admin site
@admin.register(Textbook)
class TextbookAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'class_level', 'subject', 'curriculum', 'total_stock', 'rate')
    list_filter = ('curriculum', 'class_level', 'subject')
    search_fields = ('name', 'code', 'subject')


@admin.register(TextbookDistribution)
class TextbookDistributionAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'textbook', 'academic_year', 'old_stock', 'boys_count', 'girls_count')
    list_filter = ('class_level', 'school__zone__region', 'academic_year')
    search_fields = ('school__name', 'textbook__name')


# New Operational Models Registrations
@admin.register(AcademicYear)
class AcademicYearAdmin(admin.ModelAdmin):
    list_display = ('name', 'start_date', 'end_date', 'is_active')
    search_fields = ('name',)

@admin.register(UniformRequirement)
class UniformRequirementAdmin(admin.ModelAdmin):
    list_display = ('school', 'item', 'academic_year', 'required_meter', 'tailoring_cost')
    list_filter = ('academic_year', 'item')

@admin.register(TextbookRequirement)
class TextbookRequirementAdmin(admin.ModelAdmin):
    list_display = ('school', 'textbook', 'academic_year', 'required_quantity', 'distributed_quantity', 'cost')
    list_filter = ('academic_year',)

@admin.register(ClothStock)
class ClothStockAdmin(admin.ModelAdmin):
    list_display = ('item', 'available_meter', 'received_date')
    list_filter = ('item',)

@admin.register(Tailor)
class TailorAdmin(admin.ModelAdmin):
    list_display = ('name', 'mobile', 'address')
    search_fields = ('name',)

@admin.register(TailoringAssignment)
class TailoringAssignmentAdmin(admin.ModelAdmin):
    list_display = ('tailor', 'school', 'item', 'academic_year', 'assigned_quantity')
    list_filter = ('academic_year', 'tailor')

@admin.register(UserRole)
class UserRoleAdmin(admin.ModelAdmin):
    list_display = ('user', 'role', 'region', 'zone', 'school')
    list_filter = ('role',)


# --- Curriculum & Notebook Admin Registrations ---

@admin.register(SchoolCurriculum)
class SchoolCurriculumAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'curriculum')
    list_filter = ('curriculum', 'class_level')
    search_fields = ('school__name', 'school__udise_code')

@admin.register(NotebookItem)
class NotebookItemAdmin(admin.ModelAdmin):
    list_display = ('name', 'status')
    list_filter = ('status',)
    search_fields = ('name',)

class NotebookConfigurationItemInline(admin.TabularInline):
    model = NotebookConfigurationItem
    extra = 1

@admin.register(NotebookConfiguration)
class NotebookConfigurationAdmin(admin.ModelAdmin):
    list_display = ('curriculum', 'class_level', 'gender')
    list_filter = ('curriculum', 'class_level', 'gender')
    inlines = [NotebookConfigurationItemInline]

@admin.register(NotebookDistribution)
class NotebookDistributionAdmin(admin.ModelAdmin):
    list_display = ('school', 'class_level', 'notebook_item', 'academic_year', 'boys_count', 'girls_count', 'distributed_quantity', 'distribution_date')
    list_filter = ('class_level', 'school__zone__region', 'academic_year')
    search_fields = ('school__name', 'notebook_item__name')

@admin.register(NotebookRequirement)
class NotebookRequirementAdmin(admin.ModelAdmin):
    list_display = ('school', 'notebook_item', 'academic_year', 'required_quantity', 'distributed_quantity')
    list_filter = ('academic_year', 'notebook_item')
    search_fields = ('school__name', 'notebook_item__name')

@admin.register(SchoolBenefitSettings)
class SchoolBenefitSettingsAdmin(admin.ModelAdmin):
    list_display = ('school', 'uniform_enabled', 'textbook_enabled', 'notebook_enabled')
    search_fields = ('school__name', 'school__udise_code')

@admin.register(BenefitClassConfiguration)
class BenefitClassConfigurationAdmin(admin.ModelAdmin):
    list_display = ('academic_year', 'benefit_type', 'class_level', 'enabled')
    list_filter = ('academic_year', 'benefit_type', 'class_level', 'enabled')


# ── 3. REGISTRATIONS ON CUSTOM SITES ──────────────────────────────────────────

# Uniform Site Registrations
uniform_admin_site.register(ClassLevel, ClassLevelAdmin)
uniform_admin_site.register(Gender, GenderAdmin)
uniform_admin_site.register(Status, StatusAdmin)
uniform_admin_site.register(Region, RegionAdmin)
uniform_admin_site.register(Zone, ZoneAdmin)
uniform_admin_site.register(School, SchoolAdmin)
uniform_admin_site.register(CasteCategory, CasteCategoryAdmin)
uniform_admin_site.register(UniformItem, UniformItemAdmin)
uniform_admin_site.register(UniformConfiguration, UniformConfigurationAdmin)
uniform_admin_site.register(TailoringCost, TailoringCostAdmin)
uniform_admin_site.register(StudentCount, StudentCountAdmin)
uniform_admin_site.register(AcademicYear, AcademicYearAdmin)
uniform_admin_site.register(UniformRequirement, UniformRequirementAdmin)
uniform_admin_site.register(ClothStock, ClothStockAdmin)
uniform_admin_site.register(Tailor, TailorAdmin)
uniform_admin_site.register(TailoringAssignment, TailoringAssignmentAdmin)
uniform_admin_site.register(UserRole, UserRoleAdmin)
uniform_admin_site.register(SchoolBenefitSettings, SchoolBenefitSettingsAdmin)
uniform_admin_site.register(BenefitClassConfiguration, BenefitClassConfigurationAdmin)

# Textbook Site Registrations
textbook_admin_site.register(ClassLevel, ClassLevelAdmin)
textbook_admin_site.register(Region, RegionAdmin)
textbook_admin_site.register(Zone, ZoneAdmin)
textbook_admin_site.register(School, SchoolAdmin)
textbook_admin_site.register(NcertTextbook, NcertTextbookAdmin)
textbook_admin_site.register(SamacheerTextbook, SamacheerTextbookAdmin)
textbook_admin_site.register(NcertTextbookDistribution, NcertTextbookDistributionAdmin)
textbook_admin_site.register(SamacheerTextbookDistribution, SamacheerTextbookDistributionAdmin)
textbook_admin_site.register(AcademicYear, AcademicYearAdmin)
textbook_admin_site.register(TextbookRequirement, TextbookRequirementAdmin)
textbook_admin_site.register(SchoolCurriculum, SchoolCurriculumAdmin)
textbook_admin_site.register(NotebookItem, NotebookItemAdmin)
textbook_admin_site.register(NotebookConfiguration, NotebookConfigurationAdmin)
textbook_admin_site.register(NotebookDistribution, NotebookDistributionAdmin)
textbook_admin_site.register(NotebookRequirement, NotebookRequirementAdmin)
