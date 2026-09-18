from django.db import models
from django.core.exceptions import ValidationError
from django.db.models import Sum

class BaseModel(models.Model):
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        abstract = True


# --- Dynamic Core Models ---

class ClassLevel(models.Model):
    name = models.CharField(max_length=50, unique=True, help_text="e.g. Class 1, LKG")
    code = models.CharField(max_length=50, unique=True, help_text="e.g. CLASS-1, LKG")
    order = models.IntegerField(default=0, help_text="Sorting order index")

    class Meta:
        indexes = [
            models.Index(fields=['code']),
        ]

    def __str__(self):
        return self.name


class Gender(models.Model):
    name = models.CharField(max_length=50, unique=True, help_text="e.g. Boys, Girls, Both")

    def __str__(self):
        return self.name


class Status(models.Model):
    name = models.CharField(max_length=50, unique=True, help_text="e.g. Active, Inactive")

    class Meta:
        verbose_name_plural = "Statuses"

    def __str__(self):
        return self.name


# --- Academic Year Model ---

class AcademicYear(BaseModel):
    name = models.CharField(max_length=20, unique=True)
    start_date = models.DateField()
    end_date = models.DateField()
    is_active = models.BooleanField(default=True)

    class Meta:
        indexes = [
            models.Index(fields=['is_active']),
        ]

    def save(self, *args, **kwargs):
        if self.is_active:
            # Set all other academic years to inactive
            AcademicYear.objects.filter(is_active=True).exclude(pk=self.pk).update(is_active=False)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


# --- Operations Models ---

class Region(BaseModel):
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=50, unique=True)
    description = models.TextField(blank=True, null=True)
    status = models.ForeignKey(Status, on_delete=models.PROTECT, related_name='regions')
    is_deleted = models.BooleanField(default=False)
    head_name = models.CharField(max_length=150, blank=True, null=True)
    head_position = models.CharField(max_length=100, blank=True, null=True)
    mobile_number = models.CharField(max_length=20, blank=True, null=True)

    class Meta:
        indexes = [
            models.Index(fields=['code']),
        ]

    def __str__(self):
        return f"{self.name} ({self.code})"


class Zone(BaseModel):
    region = models.ForeignKey(Region, on_delete=models.PROTECT, related_name='zones')
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=50, unique=True)
    head_name = models.CharField(max_length=150, blank=True, null=True)
    head_position = models.CharField(max_length=100, blank=True, null=True)
    mobile_number = models.CharField(max_length=20, blank=True, null=True)
    is_deleted = models.BooleanField(default=False)

    class Meta:
        indexes = [
            models.Index(fields=['code']),
        ]

    def __str__(self):
        return f"{self.name} ({self.code})"


class School(BaseModel):
    SCHOOL_TYPES = (
        ('GOVT', 'Government'),
        ('AIDED', 'Government Aided'),
    )
    zone = models.ForeignKey(Zone, on_delete=models.PROTECT, related_name='schools')
    name = models.CharField(max_length=200)
    udise_code = models.CharField(max_length=20, unique=True)
    school_type = models.CharField(max_length=20, choices=SCHOOL_TYPES, default='GOVT')
    address = models.CharField(max_length=255, blank=True, null=True)
    village = models.CharField(max_length=100, blank=True, null=True)
    district = models.CharField(max_length=100, blank=True, null=True)
    contact_person = models.CharField(max_length=150, blank=True, null=True)
    mobile_number = models.CharField(max_length=20, blank=True, null=True)
    is_deleted = models.BooleanField(default=False)

    class Meta:
        indexes = [
            models.Index(fields=['udise_code']),
            models.Index(fields=['school_type']),
        ]

    def __str__(self):
        return f"{self.name} ({self.udise_code})"


class CasteCategory(BaseModel):
    name = models.CharField(max_length=50, unique=True)

    class Meta:
        verbose_name_plural = "Caste Categories"

    def __str__(self):
        return self.name


class UniformItem(BaseModel):
    name = models.CharField(max_length=100, unique=True)
    gender_type = models.ForeignKey(Gender, on_delete=models.PROTECT, related_name='items')
    status = models.ForeignKey(Status, on_delete=models.PROTECT, related_name='items')

    def __str__(self):
        return self.name


class UniformConfiguration(BaseModel):
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='configurations')
    gender = models.ForeignKey(Gender, on_delete=models.CASCADE, related_name='configurations')
    items = models.ManyToManyField(UniformItem, through='UniformConfigurationItem', related_name='configurations')

    class Meta:
        unique_together = ('class_level', 'gender')

    def __str__(self):
        return f"{self.class_level.name} - {self.gender.name}"


class UniformConfigurationItem(BaseModel):
    configuration = models.ForeignKey(UniformConfiguration, on_delete=models.CASCADE)
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE)
    meter = models.DecimalField(max_digits=5, decimal_places=2)

    class Meta:
        unique_together = ('configuration', 'item')

    def __str__(self):
        return f"{self.configuration} - {self.item.name}: {self.meter}m"


class TailoringCost(BaseModel):
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='tailoring_costs')
    gender = models.ForeignKey(Gender, on_delete=models.CASCADE, related_name='tailoring_costs')
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE, related_name='tailoring_costs')
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='tailoring_costs')
    cost = models.DecimalField(max_digits=7, decimal_places=2, default=0.00)

    class Meta:
        unique_together = ('class_level', 'gender', 'item', 'academic_year')

    def __str__(self):
        return f"{self.class_level.name} - {self.gender.name} - {self.item.name} ({self.academic_year.name}): {self.cost}"


class StudentCount(BaseModel):
    school = models.ForeignKey(School, on_delete=models.DO_NOTHING, related_name='student_counts', db_constraint=False)
    class_level = models.ForeignKey(ClassLevel, on_delete=models.DO_NOTHING, related_name='student_counts', db_constraint=False)
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.DO_NOTHING, related_name='student_counts', db_constraint=False)
    boys_count = models.PositiveIntegerField(default=0)
    girls_count = models.PositiveIntegerField(default=0)
    is_deleted = models.BooleanField(default=False)

    class Meta:
        unique_together = ('school', 'class_level', 'academic_year')
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['class_level']),
            models.Index(fields=['academic_year']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.class_level.name} ({self.academic_year.name})"


class CasteStudentCount(BaseModel):
    student_count = models.ForeignKey(StudentCount, on_delete=models.CASCADE, related_name='caste_counts')
    caste_category = models.ForeignKey(CasteCategory, on_delete=models.CASCADE)
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.DO_NOTHING, related_name='caste_student_counts', db_constraint=False, null=True, blank=True)
    boys_count = models.PositiveIntegerField(default=0)
    girls_count = models.PositiveIntegerField(default=0)

    class Meta:
        unique_together = ('student_count', 'caste_category')
        indexes = [
            models.Index(fields=['academic_year']),
        ]

    def clean(self):
        if not self.student_count_id:
            return
        
        # Check boys
        total_boys = (
            CasteStudentCount.objects.filter(student_count=self.student_count)
            .exclude(pk=self.pk)
            .aggregate(total=Sum('boys_count'))['total'] or 0
        )
        total_boys += self.boys_count
        if total_boys > self.student_count.boys_count:
            raise ValidationError("Total caste boys exceeds class boys count.")

        # Check girls
        total_girls = (
            CasteStudentCount.objects.filter(student_count=self.student_count)
            .exclude(pk=self.pk)
            .aggregate(total=Sum('girls_count'))['total'] or 0
        )
        total_girls += self.girls_count
        if total_girls > self.student_count.girls_count:
            raise ValidationError("Total caste girls exceeds class girls count.")

    def save(self, *args, **kwargs):
        # Auto-propagate academic_year from parent student_count
        if self.student_count_id and not self.academic_year_id:
            self.academic_year = self.student_count.academic_year
        self.full_clean()
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.student_count} - {self.caste_category.name}"


class Textbook(BaseModel):
    name = models.CharField(max_length=150)
    code = models.CharField(max_length=50, unique=True)
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='textbooks')
    subject = models.CharField(max_length=100)
    medium = models.CharField(max_length=50, default='English') # e.g. English, Hindi
    curriculum = models.CharField(max_length=20, default='NCERT') # e.g. NCERT, Samacheer
    status = models.ForeignKey(Status, on_delete=models.PROTECT, related_name='textbooks')
    total_stock = models.PositiveIntegerField(default=0)
    old_stock = models.PositiveIntegerField(default=0)
    rate = models.DecimalField(max_digits=7, decimal_places=2, default=0.00)

    class Meta:
        indexes = [
            models.Index(fields=['curriculum']),
            models.Index(fields=['class_level']),
        ]

    def __str__(self):
        return f"{self.name} ({self.code})"


class TextbookDistribution(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='textbook_distributions')
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE)
    textbook = models.ForeignKey(Textbook, on_delete=models.CASCADE)
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='textbook_distributions')
    old_stock = models.PositiveIntegerField(default=0)
    sc_count = models.PositiveIntegerField(default=0)
    oebc_count = models.PositiveIntegerField(default=0)
    is_deleted = models.BooleanField(default=False)

    class Meta:
        unique_together = ('school', 'class_level', 'textbook', 'academic_year')
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['class_level']),
            models.Index(fields=['academic_year']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.textbook.name} ({self.academic_year.name})"


# --- Curriculum and Notebooks Modules ---

class SchoolCurriculum(BaseModel):
    CURRICULUM_CHOICES = (
        ('NCERT', 'NCERT'),
        ('SAMACHEER', 'Samacheer')
    )
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='curriculums')
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='school_curriculums')
    curriculum = models.CharField(max_length=20, choices=CURRICULUM_CHOICES)

    class Meta:
        unique_together = ('school', 'class_level')
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['class_level']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.class_level.name}: {self.curriculum}"


class NotebookItem(BaseModel):
    name = models.CharField(max_length=100)
    cost = models.DecimalField(max_digits=10, decimal_places=2, default=0.00)
    old_stock = models.PositiveIntegerField(default=0)
    status = models.ForeignKey(Status, on_delete=models.PROTECT, related_name='notebook_items')

    def __str__(self):
        return self.name


class NotebookConfiguration(BaseModel):
    curriculum = models.CharField(max_length=20, choices=(('NCERT', 'NCERT'), ('SAMACHEER', 'SAMACHEER')))
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='notebook_configurations')

    class Meta:
        unique_together = ('curriculum', 'class_level')
        indexes = [
            models.Index(fields=['curriculum']),
            models.Index(fields=['class_level']),
        ]

    def __str__(self):
        return f"{self.curriculum} - {self.class_level.name} - {self.gender.name}"


class NotebookConfigurationItem(BaseModel):
    configuration = models.ForeignKey(NotebookConfiguration, on_delete=models.CASCADE, related_name='items')
    notebook_item = models.ForeignKey(NotebookItem, on_delete=models.CASCADE, related_name='configuration_items')
    quantity = models.PositiveIntegerField()

    class Meta:
        unique_together = ('configuration', 'notebook_item')

    def __str__(self):
        return f"{self.configuration} - {self.notebook_item.name}: {self.quantity}"


class NotebookDistribution(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='notebook_distributions')
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE)
    notebook_item = models.ForeignKey(NotebookItem, on_delete=models.CASCADE)
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='notebook_distributions')
    sc_count = models.PositiveIntegerField(default=0)
    oebc_count = models.PositiveIntegerField(default=0)
    distributed_quantity = models.PositiveIntegerField(default=0)
    old_stock = models.PositiveIntegerField(default=0)
    distribution_date = models.DateField()

    class Meta:
        unique_together = ('school', 'class_level', 'notebook_item', 'academic_year')
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['class_level']),
            models.Index(fields=['academic_year']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.notebook_item.name} ({self.academic_year.name})"


class NotebookRequirement(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='notebook_requirements')
    notebook_item = models.ForeignKey(NotebookItem, on_delete=models.CASCADE, related_name='notebook_requirements')
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='notebook_requirements')
    required_quantity = models.PositiveIntegerField()
    distributed_quantity = models.PositiveIntegerField(default=0)

    class Meta:
        unique_together = ('school', 'notebook_item', 'academic_year')
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['academic_year']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.notebook_item.name} ({self.academic_year.name})"


class SchoolBenefitSettings(BaseModel):
    school = models.OneToOneField(School, on_delete=models.CASCADE, related_name='benefit_settings')
    uniform_enabled = models.BooleanField(default=True)
    textbook_enabled = models.BooleanField(default=True)
    notebook_enabled = models.BooleanField(default=True)
    
    ncert_enabled = models.BooleanField(default=True)
    ncert_start_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='ncert_start_settings')
    ncert_end_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='ncert_end_settings')
    
    samacheer_enabled = models.BooleanField(default=True)
    samacheer_start_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='samacheer_start_settings')
    samacheer_end_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='samacheer_end_settings')
    
    uniform_start_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='uniform_start_settings')
    uniform_end_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='uniform_end_settings')

    notebook_start_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='notebook_start_settings')
    notebook_end_class = models.ForeignKey(ClassLevel, on_delete=models.SET_NULL, null=True, blank=True, related_name='notebook_end_settings')

    def is_uniform_enabled_for_class(self, class_level):
        if not self.uniform_enabled:
            return False
        start_order = self.uniform_start_class.order if self.uniform_start_class else 1
        end_order = self.uniform_end_class.order if self.uniform_end_class else 14
        return start_order <= class_level.order <= end_order

    def is_ncert_enabled_for_class(self, class_level):
        if not self.textbook_enabled or not self.ncert_enabled:
            return False
        start_order = self.ncert_start_class.order if self.ncert_start_class else 1
        end_order = self.ncert_end_class.order if self.ncert_end_class else 14
        return start_order <= class_level.order <= end_order

    def is_notebook_enabled_for_class(self, class_level):
        if not self.notebook_enabled:
            return False
        start_order = self.notebook_start_class.order if self.notebook_start_class else 1
        end_order = self.notebook_end_class.order if self.notebook_end_class else 14
        return start_order <= class_level.order <= end_order

    def is_samacheer_enabled_for_class(self, class_level):
        if not self.textbook_enabled or not self.samacheer_enabled:
            return False
        if self.is_ncert_enabled_for_class(class_level):
            return False
        start_order = self.samacheer_start_class.order if self.samacheer_start_class else 1
        end_order = self.samacheer_end_class.order if self.samacheer_end_class else 14
        return start_order <= class_level.order <= end_order

    def __str__(self):
        return f"Benefits for {self.school.name}"


class BenefitClassConfiguration(BaseModel):
    BENEFIT_TYPES = (
        ('UNIFORM', 'Uniform'),
        ('TEXTBOOK', 'Textbook'),
        ('NOTEBOOK', 'Notebook')
    )
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.CASCADE, related_name='class_configurations')
    benefit_type = models.CharField(max_length=20, choices=BENEFIT_TYPES)
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE, related_name='benefit_configurations')
    enabled = models.BooleanField(default=True)

    class Meta:
        unique_together = ('academic_year', 'benefit_type', 'class_level')
        indexes = [
            models.Index(fields=['academic_year']),
            models.Index(fields=['class_level']),
        ]

    def __str__(self):
        return f"{self.academic_year.name} - {self.benefit_type} - {self.class_level.name}: {self.enabled}"


# --- Uniform and Stitching Operation Models ---

class UniformDistribution(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='uniform_distributions')
    class_level = models.ForeignKey(ClassLevel, on_delete=models.CASCADE)
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE)
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='uniform_distributions')

    boys_count = models.PositiveIntegerField(default=0)
    girls_count = models.PositiveIntegerField(default=0)

    distributed_quantity = models.PositiveIntegerField(default=0)
    distribution_date = models.DateField()

    class Meta:
        indexes = [
            models.Index(fields=['school']),
            models.Index(fields=['class_level']),
            models.Index(fields=['academic_year']),
        ]

    def __str__(self):
        return f"{self.school.name} - {self.item.name} ({self.academic_year.name})"


class ClothStock(BaseModel):
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE, related_name='cloth_stocks')
    available_meter = models.DecimalField(max_digits=10, decimal_places=2)
    received_date = models.DateField()

    def __str__(self):
        return f"{self.item.name} - {self.available_meter}m"


class Tailor(BaseModel):
    name = models.CharField(max_length=150)
    mobile = models.CharField(max_length=20)
    address = models.TextField(blank=True)

    def __str__(self):
        return self.name


class TailoringAssignment(BaseModel):
    tailor = models.ForeignKey(Tailor, on_delete=models.CASCADE, related_name='assignments')
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='tailoring_assignments')
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE, related_name='tailoring_assignments')
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='tailoring_assignments')
    assigned_quantity = models.PositiveIntegerField()

    def __str__(self):
        return f"{self.tailor.name} -> {self.school.name} ({self.item.name})"


from django.contrib.auth.models import User

class UserRole(BaseModel):
    ROLE_CHOICES = (
        ('ADMIN', 'Admin'),
        ('REGION', 'Region Head'),
        ('ZONE', 'Zone Head'),
        ('SCHOOL', 'School User')
    )

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name='role_profile')
    role = models.CharField(max_length=20, choices=ROLE_CHOICES)
    region = models.ForeignKey(Region, null=True, blank=True, on_delete=models.CASCADE)
    zone = models.ForeignKey(Zone, null=True, blank=True, on_delete=models.CASCADE)
    school = models.ForeignKey(School, null=True, blank=True, on_delete=models.CASCADE)

    def __str__(self):
        return f"{self.user.username} - {self.role}"


class UniformRequirement(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='uniform_requirements')
    item = models.ForeignKey(UniformItem, on_delete=models.CASCADE, related_name='uniform_requirements')
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='uniform_requirements')
    required_meter = models.DecimalField(max_digits=10, decimal_places=2)
    tailoring_cost = models.DecimalField(max_digits=10, decimal_places=2)

    class Meta:
        unique_together = ('school', 'item', 'academic_year')

    def __str__(self):
        return f"{self.school.name} - {self.item.name} ({self.academic_year.name})"


class TextbookRequirement(BaseModel):
    school = models.ForeignKey(School, on_delete=models.CASCADE, related_name='textbook_requirements')
    textbook = models.ForeignKey(Textbook, on_delete=models.CASCADE, related_name='textbook_requirements')
    academic_year = models.ForeignKey(AcademicYear, on_delete=models.PROTECT, related_name='textbook_requirements')
    required_quantity = models.PositiveIntegerField()
    distributed_quantity = models.PositiveIntegerField(default=0)
    cost = models.DecimalField(max_digits=12, decimal_places=2, default=0.00)

    class Meta:
        unique_together = ('school', 'textbook', 'academic_year')

    def __str__(self):
        return f"{self.school.name} - {self.textbook.name} ({self.academic_year.name})"


# --- Proxy Models for Separate Admins ---

class NcertTextbook(Textbook):
    class Meta:
        proxy = True
        verbose_name = "NCERT Textbook"
        verbose_name_plural = "NCERT Textbooks"


class SamacheerTextbook(Textbook):
    class Meta:
        proxy = True
        verbose_name = "Samacheer Textbook"
        verbose_name_plural = "Samacheer Textbooks"


class NcertTextbookDistribution(TextbookDistribution):
    class Meta:
        proxy = True
        verbose_name = "NCERT Textbook Distribution"
        verbose_name_plural = "NCERT Textbook Distributions"


class SamacheerTextbookDistribution(TextbookDistribution):
    class Meta:
        proxy = True
        verbose_name = "Samacheer Textbook Distribution"
        verbose_name_plural = "Samacheer Textbook Distributions"


from django.db.models.signals import post_save
from django.dispatch import receiver

@receiver(post_save, sender=School)
def create_school_benefit_settings(sender, instance, created, **kwargs):
    if created:
        lkg = ClassLevel.objects.filter(name='LKG').first()
        c12 = ClassLevel.objects.filter(name='Class 12').first()
        is_govt = instance.school_type == 'GOVT'
        
        SchoolBenefitSettings.objects.get_or_create(
            school=instance,
            defaults={
                'uniform_enabled': True,
                'textbook_enabled': True,
                'notebook_enabled': True,
                'ncert_enabled': is_govt,
                'samacheer_enabled': not is_govt,
                'ncert_start_class': lkg,
                'ncert_end_class': c12,
                'samacheer_start_class': lkg,
                'samacheer_end_class': c12,
                'uniform_start_class': lkg,
                'uniform_end_class': c12,
            }
        )

class GlobalBudget(BaseModel):
    academic_year = models.OneToOneField(AcademicYear, on_delete=models.CASCADE, related_name='global_budget')
    cloth_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)
    stitching_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)
    ncert_books_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)
    samacheer_books_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)
    ncert_notes_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)
    samacheer_notes_budget = models.DecimalField(max_digits=15, decimal_places=2, default=0.00)

    def __str__(self):
        return f"Budget for {self.academic_year.name}"
