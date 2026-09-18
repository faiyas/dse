from rest_framework import viewsets, permissions
from rest_framework.views import APIView
from django.contrib.auth.models import User
from rest_framework.response import Response
from rest_framework import status
import pandas as pd
from pathlib import Path
from django.db import models
from .models import (
    ClassLevel, Gender, Status, Region, Zone, School, CasteCategory, UniformItem, 
    UniformConfiguration, TailoringCost, StudentCount, Textbook, TextbookDistribution,
    AcademicYear, UniformDistribution, ClothStock, Tailor, TailoringAssignment,
    UserRole, UniformRequirement, TextbookRequirement,
    SchoolCurriculum, NotebookItem, NotebookConfiguration, NotebookConfigurationItem,
    NotebookDistribution, NotebookRequirement, SchoolBenefitSettings, BenefitClassConfiguration,
    GlobalBudget
)
from .excel_calculator import calculate_dynamic_sheet
from .serializers import (
    ClassLevelSerializer, GenderSerializer, StatusSerializer, RegionSerializer, 
    ZoneSerializer, SchoolSerializer, CasteCategorySerializer, UniformItemSerializer, 
    UniformConfigurationSerializer, TailoringCostSerializer, StudentCountSerializer,
    TextbookSerializer, TextbookDistributionSerializer,
    AcademicYearSerializer, UniformDistributionSerializer, ClothStockSerializer,
    TailorSerializer, TailoringAssignmentSerializer, UserRoleSerializer,
    UniformRequirementSerializer, TextbookRequirementSerializer,
    SchoolCurriculumSerializer, NotebookItemSerializer, NotebookConfigurationSerializer,
    NotebookConfigurationItemSerializer, NotebookDistributionSerializer, NotebookRequirementSerializer,
    SchoolBenefitSettingsSerializer, BenefitClassConfigurationSerializer, GlobalBudgetSerializer,
    UserSerializer
)

class UserViewSet(viewsets.ModelViewSet):
    queryset = User.objects.all().order_by('-date_joined')
    serializer_class = UserSerializer
    permission_classes = [permissions.IsAdminUser]

class CreateAdminView(APIView):
    permission_classes = [permissions.IsAdminUser]
    
    def post(self, request):
        serializer = UserSerializer(data=request.data)
        if serializer.is_valid():
            user = serializer.save(is_staff=True, is_superuser=True)
            return Response(UserSerializer(user).data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

class CreateUserView(APIView):
    permission_classes = [permissions.IsAdminUser]
    
    def post(self, request):
        serializer = UserSerializer(data=request.data)
        if serializer.is_valid():
            user = serializer.save(is_staff=False, is_superuser=False)
            return Response(UserSerializer(user).data, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

class ClassLevelViewSet(viewsets.ModelViewSet):
    queryset = ClassLevel.objects.all().order_by('order')
    serializer_class = ClassLevelSerializer


class GenderViewSet(viewsets.ModelViewSet):
    queryset = Gender.objects.all()
    serializer_class = GenderSerializer


class StatusViewSet(viewsets.ModelViewSet):
    queryset = Status.objects.all()
    serializer_class = StatusSerializer


class RegionViewSet(viewsets.ModelViewSet):
    serializer_class = RegionSerializer

    def get_queryset(self):
        return Region.objects.select_related('status').filter(is_deleted=False).order_by('id')

    def perform_destroy(self, instance):
        instance.is_deleted = True
        instance.save()


class ZoneViewSet(viewsets.ModelViewSet):
    serializer_class = ZoneSerializer

    def get_queryset(self):
        return Zone.objects.select_related('region').filter(is_deleted=False).order_by('id')

    def perform_destroy(self, instance):
        instance.is_deleted = True
        instance.save()


class SchoolViewSet(viewsets.ModelViewSet):
    serializer_class = SchoolSerializer

    def get_queryset(self):
        return School.objects.select_related('zone').filter(is_deleted=False).order_by('id')

    def perform_destroy(self, instance):
        instance.is_deleted = True
        instance.save()


class CasteCategoryViewSet(viewsets.ModelViewSet):
    queryset = CasteCategory.objects.all()
    serializer_class = CasteCategorySerializer


class UniformItemViewSet(viewsets.ModelViewSet):
    queryset = UniformItem.objects.select_related('gender_type', 'status').all()
    serializer_class = UniformItemSerializer


class UniformConfigurationViewSet(viewsets.ModelViewSet):
    queryset = UniformConfiguration.objects.select_related('class_level', 'gender').prefetch_related('uniformconfigurationitem_set__item').all()
    serializer_class = UniformConfigurationSerializer


class TailoringCostViewSet(viewsets.ModelViewSet):
    serializer_class = TailoringCostSerializer

    def get_queryset(self):
        qs = TailoringCost.objects.select_related('class_level', 'gender', 'item')
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
        return qs


class AcademicYearViewSet(viewsets.ModelViewSet):
    queryset = AcademicYear.objects.all().order_by('name')
    serializer_class = AcademicYearSerializer


class StudentCountViewSet(viewsets.ModelViewSet):
    serializer_class = StudentCountSerializer

    def get_queryset(self):
        qs = StudentCount.objects.prefetch_related('school', 'class_level', 'caste_counts').filter(is_deleted=False).order_by('id')
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
        return qs

    def perform_destroy(self, instance):
        instance.is_deleted = True
        instance.save()


class TextbookViewSet(viewsets.ModelViewSet):
    serializer_class = TextbookSerializer

    def get_queryset(self):
        queryset = Textbook.objects.select_related('class_level', 'status').all()
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            queryset = queryset.filter(curriculum__iexact=curriculum)
        else:
            syllabus = self.request.query_params.get('syllabus')
            if syllabus:
                queryset = queryset.filter(curriculum__iexact=syllabus)
        return queryset.order_by('curriculum', 'class_level__order', 'subject', 'name')


class TextbookDistributionViewSet(viewsets.ModelViewSet):
    serializer_class = TextbookDistributionSerializer

    def get_queryset(self):
        qs = TextbookDistribution.objects.select_related('textbook', 'school', 'class_level').filter(is_deleted=False)
        
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
            
        class_level_id = self.request.query_params.get('class_level_id')
        if class_level_id:
            qs = qs.filter(class_level_id=class_level_id)
            
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(textbook__curriculum__iexact=curriculum)
        else:
            syllabus = self.request.query_params.get('syllabus')
            if syllabus:
                qs = qs.filter(textbook__curriculum__iexact=syllabus)
                
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
                
        # Enforce benefits and curriculum range settings
        from django.db.models import Q, F
        ncert_q = Q(
            textbook__curriculum='NCERT',
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        ncert_exclude_q = Q(school__benefit_settings__ncert_enabled=False) | (
            Q(school__benefit_settings__ncert_start_class__isnull=False) &
            Q(class_level__order__lt=F('school__benefit_settings__ncert_start_class__order'))
        ) | (
            Q(school__benefit_settings__ncert_end_class__isnull=False) &
            Q(class_level__order__gt=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            textbook__curriculum__iexact='SAMACHEER',
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        ) & ncert_exclude_q

        qs = qs.filter(
            school__benefit_settings__textbook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        )
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='TEXTBOOK', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(class_level_id__in=disabled_classes)
                
        return qs.order_by('textbook__curriculum', 'class_level__order', 'textbook__name')

    def perform_destroy(self, instance):
        instance.is_deleted = True
        instance.save()


# --- New Model ViewSets ---

class UniformDistributionViewSet(viewsets.ModelViewSet):
    serializer_class = UniformDistributionSerializer

    def get_queryset(self):
        qs = UniformDistribution.objects.select_related('school', 'class_level', 'item', 'academic_year')
        
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
            
        class_level_id = self.request.query_params.get('class_level_id')
        if class_level_id:
            qs = qs.filter(class_level_id=class_level_id)
            
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
                
        # Enforce benefits and class range settings
        from django.db.models import Q, F
        qs = qs.filter(
            school__benefit_settings__uniform_enabled=True
        ).filter(
            Q(school__benefit_settings__uniform_start_class__isnull=True) | 
            Q(class_level__order__gte=F('school__benefit_settings__uniform_start_class__order'))
        ).filter(
            Q(school__benefit_settings__uniform_end_class__isnull=True) | 
            Q(class_level__order__lte=F('school__benefit_settings__uniform_end_class__order'))
        )
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='UNIFORM', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(class_level_id__in=disabled_classes)
                
        return qs.order_by('id')


class ClothStockViewSet(viewsets.ModelViewSet):
    queryset = ClothStock.objects.select_related('item').all().order_by('-received_date')
    serializer_class = ClothStockSerializer


class TailorViewSet(viewsets.ModelViewSet):
    queryset = Tailor.objects.all().order_by('name')
    serializer_class = TailorSerializer


class TailoringAssignmentViewSet(viewsets.ModelViewSet):
    serializer_class = TailoringAssignmentSerializer

    def get_queryset(self):
        qs = TailoringAssignment.objects.select_related('tailor', 'school', 'item', 'academic_year')
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
        return qs.order_by('id')


class UserRoleViewSet(viewsets.ModelViewSet):
    queryset = UserRole.objects.select_related('user', 'region', 'zone', 'school').all()
    serializer_class = UserRoleSerializer


class UniformRequirementViewSet(viewsets.ModelViewSet):
    serializer_class = UniformRequirementSerializer

    def get_queryset(self):
        qs = UniformRequirement.objects.select_related('school', 'item', 'academic_year')
        
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
            
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
                
        # Enforce benefits and range settings
        from django.db.models import Q, F
        qs = qs.filter(
            school__benefit_settings__uniform_enabled=True
        ).filter(
            Q(school__benefit_settings__uniform_start_class__isnull=True) | 
            Q(item__configurations__class_level__order__gte=F('school__benefit_settings__uniform_start_class__order'))
        ).filter(
            Q(school__benefit_settings__uniform_end_class__isnull=True) | 
            Q(item__configurations__class_level__order__lte=F('school__benefit_settings__uniform_end_class__order'))
        ).distinct()
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='UNIFORM', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(item__configurations__class_level__in=disabled_classes).distinct()
                
        return qs.order_by('id')


class TextbookRequirementViewSet(viewsets.ModelViewSet):
    serializer_class = TextbookRequirementSerializer

    def get_queryset(self):
        qs = TextbookRequirement.objects.select_related('school', 'textbook', 'academic_year')
        
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
            
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(textbook__curriculum__iexact=curriculum)
            
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
                
        # Enforce benefits and curriculum range settings
        from django.db.models import Q, F
        ncert_q = Q(
            textbook__curriculum='NCERT',
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(textbook__class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(textbook__class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        ncert_exclude_q = Q(school__benefit_settings__ncert_enabled=False) | (
            Q(school__benefit_settings__ncert_start_class__isnull=False) &
            Q(textbook__class_level__order__lt=F('school__benefit_settings__ncert_start_class__order'))
        ) | (
            Q(school__benefit_settings__ncert_end_class__isnull=False) &
            Q(textbook__class_level__order__gt=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            textbook__curriculum__iexact='SAMACHEER',
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(textbook__class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(textbook__class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        ) & ncert_exclude_q

        qs = qs.filter(
            school__benefit_settings__textbook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        )
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='TEXTBOOK', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(textbook__class_level_id__in=disabled_classes)
                
        return qs.order_by('id')


class SchoolCurriculumViewSet(viewsets.ModelViewSet):
    serializer_class = SchoolCurriculumSerializer

    def get_queryset(self):
        qs = SchoolCurriculum.objects.select_related('school', 'class_level').all()
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
        class_level_id = self.request.query_params.get('class_level_id')
        if class_level_id:
            qs = qs.filter(class_level_id=class_level_id)
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(curriculum__iexact=curriculum)
        return qs.order_by('id')


class NotebookItemViewSet(viewsets.ModelViewSet):
    queryset = NotebookItem.objects.select_related('status').all().order_by('name')
    serializer_class = NotebookItemSerializer


class NotebookConfigurationViewSet(viewsets.ModelViewSet):
    queryset = NotebookConfiguration.objects.select_related('class_level').prefetch_related('items__notebook_item').all()
    serializer_class = NotebookConfigurationSerializer

    def get_queryset(self):
        qs = super().get_queryset()
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(curriculum__iexact=curriculum)
        class_level_id = self.request.query_params.get('class_level_id')
        if class_level_id:
            qs = qs.filter(class_level_id=class_level_id)
        return qs.order_by('id')


class NotebookDistributionViewSet(viewsets.ModelViewSet):
    serializer_class = NotebookDistributionSerializer

    def get_queryset(self):
        qs = NotebookDistribution.objects.select_related('school', 'class_level', 'notebook_item', 'academic_year')
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
        class_level_id = self.request.query_params.get('class_level_id')
        if class_level_id:
            qs = qs.filter(class_level_id=class_level_id)
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(
                school__curriculums__curriculum=curriculum,
                school__curriculums__class_level=models.F('class_level')
            )
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)

        # Enforce benefits and curriculum range settings
        from django.db.models import Q, F
        ncert_q = Q(
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        )

        qs = qs.filter(
            school__benefit_settings__notebook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        )
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='NOTEBOOK', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(class_level_id__in=disabled_classes)

        return qs.order_by('id')


class NotebookRequirementViewSet(viewsets.ModelViewSet):
    serializer_class = NotebookRequirementSerializer

    def get_queryset(self):
        qs = NotebookRequirement.objects.select_related('school', 'notebook_item', 'academic_year')
        school_type = self.request.query_params.get('school_type')
        if school_type:
            qs = qs.filter(school__school_type=school_type)
        curriculum = self.request.query_params.get('curriculum')
        if curriculum:
            qs = qs.filter(
                notebook_item__configuration_items__configuration__curriculum=curriculum
            ).distinct()
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        active_year = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
            active_year = AcademicYear.objects.filter(id=academic_year_id).first()
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)

        # Enforce benefits and curriculum range settings
        from django.db.models import Q, F
        ncert_q = Q(
            notebook_item__configuration_items__configuration__curriculum='NCERT',
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(notebook_item__configuration_items__configuration__class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(notebook_item__configuration_items__configuration__class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        ncert_exclude_q = Q(school__benefit_settings__ncert_enabled=False) | (
            Q(school__benefit_settings__ncert_start_class__isnull=False) &
            Q(notebook_item__configuration_items__configuration__class_level__order__lt=F('school__benefit_settings__ncert_start_class__order'))
        ) | (
            Q(school__benefit_settings__ncert_end_class__isnull=False) &
            Q(notebook_item__configuration_items__configuration__class_level__order__gt=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            notebook_item__configuration_items__configuration__curriculum='SAMACHEER',
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(notebook_item__configuration_items__configuration__class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(notebook_item__configuration_items__configuration__class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        ) & ncert_exclude_q

        qs = qs.filter(
            school__benefit_settings__notebook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        ).distinct()
        if active_year:
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type='NOTEBOOK', enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes.exists():
                qs = qs.exclude(
                    notebook_item__configuration_items__configuration__class_level__in=disabled_classes
                ).distinct()

        return qs.order_by('id')


class SchoolBenefitSettingsViewSet(viewsets.ModelViewSet):
    queryset = SchoolBenefitSettings.objects.select_related('school').all()
    serializer_class = SchoolBenefitSettingsSerializer


class BenefitClassConfigurationViewSet(viewsets.ModelViewSet):
    serializer_class = BenefitClassConfigurationSerializer

    def get_queryset(self):
        qs = BenefitClassConfiguration.objects.select_related('academic_year', 'class_level').all()
        benefit_type = self.request.query_params.get('benefit_type')
        if benefit_type:
            qs = qs.filter(benefit_type=benefit_type)
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
        return qs.order_by('id')


class GlobalBudgetViewSet(viewsets.ModelViewSet):
    serializer_class = GlobalBudgetSerializer

    def get_queryset(self):
        qs = GlobalBudget.objects.select_related('academic_year').all()
        academic_year_id = self.request.query_params.get('academic_year_id')
        if academic_year_id in ('undefined', 'null', ''):
            academic_year_id = None
        if academic_year_id:
            qs = qs.filter(academic_year_id=academic_year_id)
        else:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                qs = qs.filter(academic_year=active_year)
        return qs.order_by('id')

    def create(self, request, *args, **kwargs):
        academic_year_id = request.data.get('academicYearId')
        academic_year = AcademicYear.objects.filter(id=academic_year_id).first()
        if not academic_year:
            return Response({"error": "Academic year not found"}, status=status.HTTP_404_NOT_FOUND)

        budget, created = GlobalBudget.objects.update_or_create(
            academic_year=academic_year,
            defaults={
                'cloth_budget': request.data.get('cloth_budget', 0),
                'stitching_budget': request.data.get('stitching_budget', 0),
                'ncert_books_budget': request.data.get('ncert_books_budget', 0),
                'samacheer_books_budget': request.data.get('samacheer_books_budget', 0),
                'ncert_notes_budget': request.data.get('ncert_notes_budget', 0),
                'samacheer_notes_budget': request.data.get('samacheer_notes_budget', 0)
            }
        )
        serializer = self.get_serializer(budget)
        return Response(serializer.data, status=status.HTTP_201_CREATED)


# --- API Actions ---

class ExcelReplicationView(APIView):
    def get(self, request):
        sheet_param = request.query_params.get('sheet')
        
        sheet_mapping = {
            # Uniform sheets
            'stitching_charge': 'Stitching charge',
            'uniform_sanction_oebc': 'Uniform sanction',
            'uniform_sanction_sc': 'Sanction new',
            'total_students': 'TOTAL STUDENTS',
            'total_schools': 'TOTAL SCHOOLS',
            # NCERT sheets
            'ncert_subject_wise': 'Subject wise requirement',
            'ncert_xi_xii': 'XI & XII',
            'ncert_abstract': 'abstract',
            'ncert_final_req': 'final requirement',
            'ncert_fss_strength': 'FSS Strength ',
            'ncert_requirement': 'REquirement',
            'ncert_vocational': 'Vocational',
            'ncert_stdwise': 'STDWISE BOOKS',
        }
        
        if not sheet_param or sheet_param not in sheet_mapping:
            return Response(
                {"error": f"Invalid or missing 'sheet' parameter. Must be one of: {list(sheet_mapping.keys())}"},
                status=status.HTTP_400_BAD_REQUEST
            )
            
        sheet_name = sheet_mapping[sheet_param]
        
        if sheet_param.startswith('ncert_'):
            resource_file = Path(__file__).resolve().parent.parent.parent / 'resource' / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
        else:
            resource_file = Path(__file__).resolve().parent.parent.parent / 'resource' / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx'
        
        if not resource_file.exists():
            return Response(
                {"error": f"Resource workbook not found at {resource_file}."},
                status=status.HTTP_404_NOT_FOUND
            )
            
        try:
            df = pd.read_excel(resource_file, sheet_name=sheet_name, header=None)
            
            # Clean values: replace nan with None and convert columns to serializable types
            rows = []
            for _, row in df.iterrows():
                row_vals = []
                for x in row:
                    if pd.isna(x):
                        row_vals.append(None)
                    elif isinstance(x, (int, float)):
                        if isinstance(x, float) and x.is_integer():
                            row_vals.append(int(x))
                        else:
                            row_vals.append(x)
                    else:
                        row_vals.append(str(x).strip())
                # Only keep rows that have at least one non-empty value
                if any(v is not None for v in row_vals):
                    rows.append(row_vals)
            
            # Calculate values dynamically using live database data
            rows = calculate_dynamic_sheet(sheet_param, rows)
                    
            return Response({"sheet": sheet_name, "rows": rows}, status=status.HTTP_200_OK)
        except Exception as e:
            import traceback
            traceback.print_exc()
            return Response(
                {"error": f"Failed to parse sheet: {str(e)}"},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )



class DownloadExcelReplicationView(APIView):
    def get(self, request):
        workbook_param = request.query_params.get('workbook', 'uniform')
        
        if workbook_param == 'ncert':
            resource_file = Path(__file__).resolve().parent.parent.parent / 'resource' / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
            filename = 'NCERT_Requirement_Compiled.xlsx'
            sheet_mapping = {
                'Subject wise requirement': 'ncert_subject_wise',
                'XI & XII': 'ncert_xi_xii',
                'abstract': 'ncert_abstract',
                'final requirement': 'ncert_final_req',
                'FSS Strength ': 'ncert_fss_strength',
                'REquirement': 'ncert_requirement',
                'Vocational': 'ncert_vocational',
                'STDWISE BOOKS': 'ncert_stdwise'
            }
        else:
            resource_file = Path(__file__).resolve().parent.parent.parent / 'resource' / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx'
            filename = 'Calculation_Uniform_and_Stitching_Compiled.xlsx'
            sheet_mapping = {
                'Stitching charge': 'stitching_charge',
                'Uniform sanction': 'uniform_sanction_oebc',
                'Sanction new': 'uniform_sanction_sc',
                'TOTAL STUDENTS': 'total_students',
                'TOTAL SCHOOLS': 'total_schools'
            }
            
        if not resource_file.exists():
            return Response({"error": f"Template workbook not found"}, status=status.HTTP_404_NOT_FOUND)
            
        try:
            import openpyxl
            import io
            from django.http import HttpResponse
            
            # Load workbook
            wb = openpyxl.load_workbook(resource_file, data_only=False)
            
            for sheet_name in wb.sheetnames:
                if sheet_name in sheet_mapping:
                    sheet_param = sheet_mapping[sheet_name]
                    ws = wb[sheet_name]
                    
                    # 1. Read existing rows
                    rows_data = []
                    for r in range(1, ws.max_row + 1):
                        row_vals = []
                        for c in range(1, ws.max_column + 1):
                            row_vals.append(ws.cell(row=r, column=c).value)
                        rows_data.append(row_vals)
                        
                    # 2. Compute dynamic values
                    new_rows = calculate_dynamic_sheet(sheet_param, rows_data)
                    
                    # 3. Write back modified values
                    for r_idx, new_row in enumerate(new_rows):
                        for c_idx, new_val in enumerate(new_row):
                            cell = ws.cell(row=r_idx + 1, column=c_idx + 1)
                            if cell.value != new_val:
                                cell.value = new_val
                                
            # Save to in-memory stream
            output = io.BytesIO()
            wb.save(output)
            output.seek(0)
            
            response = HttpResponse(
                output.getvalue(),
                content_type='application/vnd.openpyxlformats-officedocument.spreadsheetml.sheet'
            )
            response['Content-Disposition'] = f'attachment; filename="{filename}"'
            return response
            
        except Exception as e:
            import traceback
            traceback.print_exc()
            return Response({"error": f"Failed to generate spreadsheet: {str(e)}"}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)


class DatabaseStatusView(APIView):
    def get(self, request):
        from dms_api.models import Region, Zone, School, StudentCount, Textbook
        
        schools_count = School.objects.filter(is_deleted=False).count()
        student_counts_count = StudentCount.objects.filter(is_deleted=False).count()
        textbooks_count = Textbook.objects.count()
        regions_count = Region.objects.filter(is_deleted=False).count()
        zones_count = Zone.objects.filter(is_deleted=False).count()
        
        is_seeded = schools_count > 10 and student_counts_count > 100
        
        return Response({
            "is_seeded": is_seeded,
            "counts": {
                "regions": regions_count,
                "zones": zones_count,
                "schools": schools_count,
                "student_counts": student_counts_count,
                "textbooks": textbooks_count
            }
        }, status=status.HTTP_200_OK)


class SeedDatabaseView(APIView):
    def post(self, request):
        try:
            from django.core.management import call_command
            import io
            out = io.StringIO()
            call_command('seed_db', stdout=out)
            log_output = out.getvalue()
            return Response({
                "status": "success",
                "message": "Database seeded successfully from resource spreadsheets!",
                "log": log_output
            }, status=status.HTTP_200_OK)
        except Exception as e:
            import traceback
            traceback.print_exc()
            return Response({
                "status": "error",
                "message": f"Failed to run seeding script: {str(e)}"
            }, status=status.HTTP_500_INTERNAL_SERVER_ERROR)
