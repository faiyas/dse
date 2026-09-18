from rest_framework import serializers
from django.contrib.auth.models import User
from .models import (
    ClassLevel, Gender, Status, Region, Zone, School, CasteCategory, UniformItem, 
    UniformConfiguration, UniformConfigurationItem, TailoringCost, 
    StudentCount, CasteStudentCount, Textbook, TextbookDistribution,
    AcademicYear, UniformDistribution, ClothStock, Tailor, TailoringAssignment,
    UserRole, UniformRequirement, TextbookRequirement,
    SchoolCurriculum, NotebookItem, NotebookConfiguration, NotebookConfigurationItem,
    NotebookDistribution, NotebookRequirement, SchoolBenefitSettings, BenefitClassConfiguration,
    GlobalBudget
)

# Core Dynamic Models Serializers
class UserSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True)

    class Meta:
        model = User
        fields = ('id', 'username', 'password', 'email', 'is_staff', 'is_superuser', 'date_joined')
        read_only_fields = ('date_joined',)

    def create(self, validated_data):
        user = User(
            username=validated_data['username'],
            email=validated_data.get('email', ''),
            is_staff=validated_data.get('is_staff', False),
            is_superuser=validated_data.get('is_superuser', False),
        )
        user.set_password(validated_data['password'])
        user.save()
        return user

    def update(self, instance, validated_data):
        if 'password' in validated_data:
            instance.set_password(validated_data.pop('password'))
        return super().update(instance, validated_data)

class ClassLevelSerializer(serializers.ModelSerializer):
    class Meta:
        model = ClassLevel
        fields = '__all__'


class GenderSerializer(serializers.ModelSerializer):
    class Meta:
        model = Gender
        fields = '__all__'


class StatusSerializer(serializers.ModelSerializer):
    class Meta:
        model = Status
        fields = '__all__'


# Operations Serializers
class RegionSerializer(serializers.ModelSerializer):
    status = serializers.SlugRelatedField(slug_field='name', queryset=Status.objects.all())

    class Meta:
        model = Region
        fields = '__all__'


class ZoneSerializer(serializers.ModelSerializer):
    regionId = serializers.PrimaryKeyRelatedField(source='region', queryset=Region.objects.all())
    headName = serializers.CharField(source='head_name', required=False, allow_blank=True, allow_null=True)
    headPosition = serializers.CharField(source='head_position', required=False, allow_blank=True, allow_null=True)
    mobileNumber = serializers.CharField(source='mobile_number', required=False, allow_blank=True, allow_null=True)

    class Meta:
        model = Zone
        fields = ['id', 'name', 'code', 'regionId', 'headName', 'headPosition', 'mobileNumber']


class SchoolSerializer(serializers.ModelSerializer):
    zoneId = serializers.PrimaryKeyRelatedField(source='zone', queryset=Zone.objects.all())
    code = serializers.CharField(source='udise_code')
    schoolType = serializers.CharField(source='school_type', required=False, default='GOVT')

    class Meta:
        model = School
        fields = ['id', 'name', 'code', 'schoolType', 'address', 'village', 'district', 'contact_person', 'mobile_number', 'zoneId']


class CasteCategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = CasteCategory
        fields = '__all__'


class UniformItemSerializer(serializers.ModelSerializer):
    genderType = serializers.SlugRelatedField(source='gender_type', slug_field='name', queryset=Gender.objects.all())
    status = serializers.SlugRelatedField(slug_field='name', queryset=Status.objects.all())

    class Meta:
        model = UniformItem
        fields = ['id', 'name', 'genderType', 'status']


# Configurations Serializers with Custom Nested Handlers
class UniformConfigurationItemSerializer(serializers.ModelSerializer):
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())

    class Meta:
        model = UniformConfigurationItem
        fields = ['itemId', 'meter']


class UniformConfigurationSerializer(serializers.ModelSerializer):
    items = UniformConfigurationItemSerializer(source='uniformconfigurationitem_set', many=True, required=False)
    classId = serializers.SlugRelatedField(slug_field='name', queryset=ClassLevel.objects.all(), source='class_level')
    gender = serializers.SlugRelatedField(slug_field='name', queryset=Gender.objects.all())

    class Meta:
        model = UniformConfiguration
        fields = ['id', 'classId', 'gender', 'items']

    def create(self, validated_data):
        items_data = self.initial_data.get('items', [])
        class_level = validated_data['class_level']
        gender = validated_data['gender']

        config, created = UniformConfiguration.objects.update_or_create(
            class_level=class_level,
            gender=gender
        )
        
        # Clear out existing configuration lines
        UniformConfigurationItem.objects.filter(configuration=config).delete()

        # Re-create configuration lines
        for item_raw in items_data:
            try:
                item_obj = UniformItem.objects.get(id=item_raw.get('itemId'))
                UniformConfigurationItem.objects.create(
                    configuration=config,
                    item=item_obj,
                    meter=float(item_raw.get('meter', 1.0))
                )
            except UniformItem.DoesNotExist:
                pass

        return config


# Tailoring Costs Serializers
class TailoringCostSerializer(serializers.ModelSerializer):
    classId = serializers.SlugRelatedField(slug_field='name', queryset=ClassLevel.objects.all(), source='class_level')
    gender = serializers.SlugRelatedField(slug_field='name', queryset=Gender.objects.all())
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())

    class Meta:
        model = TailoringCost
        fields = ['id', 'classId', 'gender', 'itemId', 'cost', 'academicYearId']

    def create(self, validated_data):
        class_level = validated_data['class_level']
        gender = validated_data['gender']
        item = validated_data['item']
        cost = validated_data['cost']
        academic_year = validated_data['academic_year']

        cost_obj, created = TailoringCost.objects.update_or_create(
            class_level=class_level,
            gender=gender,
            item=item,
            academic_year=academic_year,
            defaults={'cost': cost}
        )
        return cost_obj


# Academic Year Serializer
class AcademicYearSerializer(serializers.ModelSerializer):
    class Meta:
        model = AcademicYear
        fields = '__all__'


# Student Counts Serializers
class StudentCountSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    classId = serializers.SlugRelatedField(slug_field='name', queryset=ClassLevel.objects.all(), source='class_level')
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    boysCount = serializers.IntegerField(source='boys_count')
    girlsCount = serializers.IntegerField(source='girls_count')
    casteCounts = serializers.SerializerMethodField()

    class Meta:
        model = StudentCount
        fields = ['id', 'schoolId', 'classId', 'academicYearId', 'boysCount', 'girlsCount', 'casteCounts']

    def get_casteCounts(self, obj):
        res = {}
        for cc in obj.caste_counts.all():
            res[cc.caste_category_id] = {
                'boysCount': cc.boys_count,
                'girlsCount': cc.girls_count
            }
        return res

    def validate(self, data):
        caste_counts_data = self.initial_data.get('casteCounts', {})
        boys_count = data.get('boys_count', 0)
        girls_count = data.get('girls_count', 0)

        total_caste_boys = 0
        total_caste_girls = 0
        for caste_id, counts in caste_counts_data.items():
            total_caste_boys += int(counts.get('boysCount', 0))
            total_caste_girls += int(counts.get('girlsCount', 0))

        if total_caste_boys > boys_count:
            raise serializers.ValidationError({"casteCounts": "Total caste boys exceeds class boys count."})
        if total_caste_girls > girls_count:
            raise serializers.ValidationError({"casteCounts": "Total caste girls exceeds class girls count."})

        return data

    def create(self, validated_data):
        caste_counts_data = self.initial_data.get('casteCounts', {})
        school = validated_data['school']
        class_level = validated_data['class_level']
        academic_year = validated_data['academic_year']
        boys_count = validated_data['boys_count']
        girls_count = validated_data['girls_count']

        student_count, created = StudentCount.objects.update_or_create(
            school=school,
            class_level=class_level,
            academic_year=academic_year,
            defaults={
                'boys_count': boys_count,
                'girls_count': girls_count
            }
        )

        # Clear existing caste categories rows for class + school + academic year
        CasteStudentCount.objects.filter(student_count=student_count).delete()

        # Insert new rows
        for caste_id, counts in caste_counts_data.items():
            try:
                caste_cat = CasteCategory.objects.get(id=caste_id)
                CasteStudentCount.objects.create(
                    student_count=student_count,
                    caste_category=caste_cat,
                    academic_year=academic_year,
                    boys_count=int(counts.get('boysCount', 0)),
                    girls_count=int(counts.get('girlsCount', 0))
                )
            except CasteCategory.DoesNotExist:
                pass

        return student_count


class TextbookSerializer(serializers.ModelSerializer):
    classId = serializers.SlugRelatedField(source='class_level', slug_field='name', queryset=ClassLevel.objects.all())
    status = serializers.SlugRelatedField(slug_field='name', queryset=Status.objects.all())
    totalStock = serializers.IntegerField(source='total_stock', required=False, default=0)
    oldStock = serializers.IntegerField(source='old_stock', required=False, default=0)
    rate = serializers.DecimalField(max_digits=7, decimal_places=2, required=False, default=0.00)
    syllabus = serializers.CharField(source='curriculum', required=False)

    class Meta:
        model = Textbook
        fields = ['id', 'name', 'code', 'classId', 'subject', 'medium', 'curriculum', 'syllabus', 'status', 'totalStock', 'oldStock', 'rate']


class TextbookDistributionSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    classId = serializers.SlugRelatedField(source='class_level', slug_field='name', queryset=ClassLevel.objects.all())
    textbookId = serializers.PrimaryKeyRelatedField(source='textbook', queryset=Textbook.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    oldStock = serializers.IntegerField(source='old_stock', required=False, default=0)
    scCount = serializers.IntegerField(source='sc_count')
    oebcCount = serializers.IntegerField(source='oebc_count')

    class Meta:
        model = TextbookDistribution
        fields = ['id', 'schoolId', 'classId', 'textbookId', 'academicYearId', 'oldStock', 'scCount', 'oebcCount']
        validators = []

    def create(self, validated_data):
        school = validated_data['school']
        class_level = validated_data['class_level']
        textbook = validated_data['textbook']
        academic_year = validated_data['academic_year']
        old_stock = validated_data.get('old_stock', 0)
        sc_count = validated_data['sc_count']
        oebc_count = validated_data['oebc_count']

        distribution, created = TextbookDistribution.objects.update_or_create(
            school=school,
            class_level=class_level,
            textbook=textbook,
            academic_year=academic_year,
            defaults={
                'old_stock': old_stock,
                'sc_count': sc_count,
                'oebc_count': oebc_count
            }
        )
        return distribution


class ClothStockSerializer(serializers.ModelSerializer):
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())

    class Meta:
        model = ClothStock
        fields = ['id', 'itemId', 'available_meter', 'received_date']


class TailorSerializer(serializers.ModelSerializer):
    class Meta:
        model = Tailor
        fields = '__all__'


class TailoringAssignmentSerializer(serializers.ModelSerializer):
    tailorId = serializers.PrimaryKeyRelatedField(source='tailor', queryset=Tailor.objects.all())
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())

    class Meta:
        model = TailoringAssignment
        fields = ['id', 'tailorId', 'schoolId', 'itemId', 'academicYearId', 'assigned_quantity']


class UserRoleSerializer(serializers.ModelSerializer):
    userId = serializers.PrimaryKeyRelatedField(source='user', read_only=True)
    username = serializers.CharField(source='user.username', read_only=True)
    regionId = serializers.PrimaryKeyRelatedField(source='region', queryset=Region.objects.all(), required=False, allow_null=True)
    zoneId = serializers.PrimaryKeyRelatedField(source='zone', queryset=Zone.objects.all(), required=False, allow_null=True)
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all(), required=False, allow_null=True)

    class Meta:
        model = UserRole
        fields = ['id', 'userId', 'username', 'role', 'regionId', 'zoneId', 'schoolId']


class UniformDistributionSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    classId = serializers.SlugRelatedField(source='class_level', slug_field='name', queryset=ClassLevel.objects.all())
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    boysCount = serializers.IntegerField(source='boys_count', required=False, default=0)
    girlsCount = serializers.IntegerField(source='girls_count', required=False, default=0)
    distributedQuantity = serializers.IntegerField(source='distributed_quantity', required=False, default=0)
    distributionDate = serializers.DateField(source='distribution_date')

    class Meta:
        model = UniformDistribution
        fields = ['id', 'schoolId', 'classId', 'itemId', 'academicYearId', 'boysCount', 'girlsCount', 'distributedQuantity', 'distributionDate']
        validators = []

    def create(self, validated_data):
        school = validated_data['school']
        class_level = validated_data['class_level']
        item = validated_data['item']
        academic_year = validated_data['academic_year']
        boys_count = validated_data.get('boys_count', 0)
        girls_count = validated_data.get('girls_count', 0)
        distributed_quantity = boys_count + girls_count

        distribution, created = UniformDistribution.objects.update_or_create(
            school=school,
            class_level=class_level,
            item=item,
            academic_year=academic_year,
            defaults={
                'boys_count': boys_count,
                'girls_count': girls_count,
                'distributed_quantity': distributed_quantity,
                'distribution_date': validated_data['distribution_date']
            }
        )
        return distribution


class UniformRequirementSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    itemId = serializers.PrimaryKeyRelatedField(source='item', queryset=UniformItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    requiredMeter = serializers.DecimalField(source='required_meter', max_digits=10, decimal_places=2)
    tailoringCost = serializers.DecimalField(source='tailoring_cost', max_digits=10, decimal_places=2)

    class Meta:
        model = UniformRequirement
        fields = ['id', 'schoolId', 'itemId', 'academicYearId', 'requiredMeter', 'tailoringCost']


class TextbookRequirementSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    textbookId = serializers.PrimaryKeyRelatedField(source='textbook', queryset=Textbook.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    requiredQuantity = serializers.IntegerField(source='required_quantity')
    distributedQuantity = serializers.IntegerField(source='distributed_quantity')
    cost = serializers.DecimalField(max_digits=12, decimal_places=2, required=False, default=0.00)

    class Meta:
        model = TextbookRequirement
        fields = ['id', 'schoolId', 'textbookId', 'academicYearId', 'requiredQuantity', 'distributedQuantity', 'cost']


# --- New Curriculum & Notebook Serializers ---

class SchoolCurriculumSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    classId = serializers.PrimaryKeyRelatedField(source='class_level', queryset=ClassLevel.objects.all())

    class Meta:
        model = SchoolCurriculum
        fields = ['id', 'schoolId', 'classId', 'curriculum']


class NotebookItemSerializer(serializers.ModelSerializer):
    status = serializers.SlugRelatedField(slug_field='name', queryset=Status.objects.all())
    oldStock = serializers.IntegerField(source='old_stock', required=False, default=0)

    class Meta:
        model = NotebookItem
        fields = ['id', 'name', 'cost', 'oldStock', 'status']


class NotebookConfigurationItemSerializer(serializers.ModelSerializer):
    notebookItemId = serializers.PrimaryKeyRelatedField(source='notebook_item', queryset=NotebookItem.objects.all())

    class Meta:
        model = NotebookConfigurationItem
        fields = ['notebookItemId', 'quantity']


class NotebookConfigurationSerializer(serializers.ModelSerializer):
    items = NotebookConfigurationItemSerializer(many=True, required=False)
    classId = serializers.SlugRelatedField(slug_field='name', queryset=ClassLevel.objects.all(), source='class_level')

    class Meta:
        model = NotebookConfiguration
        fields = ['id', 'curriculum', 'classId', 'items']

    def create(self, validated_data):
        items_data = self.initial_data.get('items', [])
        curriculum = validated_data['curriculum']
        class_level = validated_data['class_level']

        config, created = NotebookConfiguration.objects.update_or_create(
            curriculum=curriculum,
            class_level=class_level
        )
        
        NotebookConfigurationItem.objects.filter(configuration=config).delete()

        for item_raw in items_data:
            try:
                item_obj = NotebookItem.objects.get(id=item_raw.get('notebookItemId'))
                NotebookConfigurationItem.objects.create(
                    configuration=config,
                    notebook_item=item_obj,
                    quantity=int(item_raw.get('quantity', 1))
                )
            except NotebookItem.DoesNotExist:
                pass

        return config


class NotebookDistributionSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    classId = serializers.SlugRelatedField(source='class_level', slug_field='name', queryset=ClassLevel.objects.all())
    notebookItemId = serializers.PrimaryKeyRelatedField(source='notebook_item', queryset=NotebookItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    scCount = serializers.IntegerField(source='sc_count', required=False, default=0)
    oebcCount = serializers.IntegerField(source='oebc_count', required=False, default=0)
    distributedQuantity = serializers.IntegerField(source='distributed_quantity', required=False, default=0)
    oldStock = serializers.IntegerField(source='old_stock', required=False, default=0)

    class Meta:
        model = NotebookDistribution
        fields = ['id', 'schoolId', 'classId', 'notebookItemId', 'academicYearId', 'scCount', 'oebcCount', 'distributedQuantity', 'oldStock']
        validators = []

    def create(self, validated_data):
        from django.utils import timezone
        school = validated_data['school']
        class_level = validated_data['class_level']
        notebook_item = validated_data['notebook_item']
        academic_year = validated_data['academic_year']
        old_stock = validated_data.get('old_stock', 0)
        sc_count = validated_data.get('sc_count', 0)
        oebc_count = validated_data.get('oebc_count', 0)
        distributed_quantity = sc_count + oebc_count

        distribution, created = NotebookDistribution.objects.update_or_create(
            school=school,
            class_level=class_level,
            notebook_item=notebook_item,
            academic_year=academic_year,
            defaults={
                'old_stock': old_stock,
                'sc_count': sc_count,
                'oebc_count': oebc_count,
                'distributed_quantity': distributed_quantity,
                'distribution_date': timezone.now().date()
            }
        )
        return distribution


class NotebookRequirementSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    notebookItemId = serializers.PrimaryKeyRelatedField(source='notebook_item', queryset=NotebookItem.objects.all())
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    requiredQuantity = serializers.IntegerField(source='required_quantity')
    distributedQuantity = serializers.IntegerField(source='distributed_quantity')

    class Meta:
        model = NotebookRequirement
        fields = ['id', 'schoolId', 'notebookItemId', 'academicYearId', 'requiredQuantity', 'distributedQuantity']


class SchoolBenefitSettingsSerializer(serializers.ModelSerializer):
    schoolId = serializers.PrimaryKeyRelatedField(source='school', queryset=School.objects.all())
    uniformEnabled = serializers.BooleanField(source='uniform_enabled')
    textbookEnabled = serializers.BooleanField(source='textbook_enabled')
    notebookEnabled = serializers.BooleanField(source='notebook_enabled')
    notebookStartClassId = serializers.PrimaryKeyRelatedField(source='notebook_start_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    notebookEndClassId = serializers.PrimaryKeyRelatedField(source='notebook_end_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    
    ncertEnabled = serializers.BooleanField(source='ncert_enabled')
    ncertStartClassId = serializers.PrimaryKeyRelatedField(source='ncert_start_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    ncertEndClassId = serializers.PrimaryKeyRelatedField(source='ncert_end_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    
    samacheerEnabled = serializers.BooleanField(source='samacheer_enabled')
    samacheerStartClassId = serializers.PrimaryKeyRelatedField(source='samacheer_start_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    samacheerEndClassId = serializers.PrimaryKeyRelatedField(source='samacheer_end_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    
    uniformStartClassId = serializers.PrimaryKeyRelatedField(source='uniform_start_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)
    uniformEndClassId = serializers.PrimaryKeyRelatedField(source='uniform_end_class', queryset=ClassLevel.objects.all(), required=False, allow_null=True)

    class Meta:
        model = SchoolBenefitSettings
        fields = [
            'id', 'schoolId', 'uniformEnabled', 'textbookEnabled', 'notebookEnabled',
            'notebookStartClassId', 'notebookEndClassId',
            'ncertEnabled', 'ncertStartClassId', 'ncertEndClassId',
            'samacheerEnabled', 'samacheerStartClassId', 'samacheerEndClassId',
            'uniformStartClassId', 'uniformEndClassId'
        ]


class BenefitClassConfigurationSerializer(serializers.ModelSerializer):
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())
    classId = serializers.PrimaryKeyRelatedField(source='class_level', queryset=ClassLevel.objects.all())

    class Meta:
        model = BenefitClassConfiguration
        fields = ['id', 'academicYearId', 'benefit_type', 'classId', 'enabled']


class GlobalBudgetSerializer(serializers.ModelSerializer):
    academicYearId = serializers.PrimaryKeyRelatedField(source='academic_year', queryset=AcademicYear.objects.all())

    class Meta:
        model = GlobalBudget
        fields = [
            'id', 'academicYearId', 'cloth_budget', 'stitching_budget', 'ncert_books_budget',
            'samacheer_books_budget', 'ncert_notes_budget', 'samacheer_notes_budget'
        ]
