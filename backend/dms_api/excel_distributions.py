from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework.parsers import MultiPartParser, FormParser
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from .excel_utils import (
    ExcelTemplateGenerator, ExcelParser,
    validate_required, validate_positive_integer
)
from .models import (
    School, ClassLevel, Textbook, NotebookItem, AcademicYear,
    TextbookDistribution, NotebookDistribution, UniformItem, UniformDistribution, SchoolBenefitSettings
)











class TextbookDistributionTemplateDownloadView(APIView):
    def get(self, request):
        school_codes = ', '.join([str(x) for x in School.objects.values_list('udise_code', flat=True)[:20] if x])
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        columns = ['School Code*', 'Class Level*', 'Book Code*', 'SC Count*', 'OEBC Count*', 'Old Stock']
        instructions = [
            f"School Code examples: {school_codes}",
            f"Class Level: one of — {class_levels}",
            "Book Code: Must match exact textbook code in system.",
            "SC Count / OEBC Count / Old Stock: Must be valid positive integers.",
        ]
        
        region_id = request.GET.get('region')
        zone_id = request.GET.get('zone')
        search = request.GET.get('search')
        
        schools = School.objects.all()
        if zone_id:
            schools = schools.filter(zone_id=zone_id)
        elif region_id:
            schools = schools.filter(zone__region_id=region_id)
            
        if search:
            schools = schools.filter(Q(name__icontains=search) | Q(udise_code__icontains=search))
            
        data_rows = []
        if True:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                # Pre-fetch text books to avoid N+1 queries
                all_textbooks = list(Textbook.objects.filter(status__name='Active').select_related('class_level'))
                all_classes = list(ClassLevel.objects.order_by('order'))
                
                for school in schools:
                    try:
                        benefit = school.benefit_settings
                        if not benefit.textbook_enabled:
                            continue
                    except:
                        continue
                    
                    # Determine valid class range
                    valid_classes = set()
                    
                    if benefit.ncert_enabled and benefit.ncert_start_class and benefit.ncert_end_class:
                        start_order = benefit.ncert_start_class.order
                        end_order = benefit.ncert_end_class.order
                        for c in all_classes:
                            if start_order <= c.order <= end_order:
                                valid_classes.add(c)
                                
                    if benefit.samacheer_enabled and benefit.samacheer_start_class and benefit.samacheer_end_class:
                        start_order = benefit.samacheer_start_class.order
                        end_order = benefit.samacheer_end_class.order
                        for c in all_classes:
                            if start_order <= c.order <= end_order:
                                valid_classes.add(c)

                    # Fetch existing distributions for this school
                    existing_dists = TextbookDistribution.objects.filter(school=school, academic_year=active_year)
                    dist_map = { (d.class_level_id, d.textbook_id): d for d in existing_dists }

                    # Now output rows for each valid class and its textbooks
                    for cls in valid_classes:
                        # Which syllabus? 
                        # We just include all textbooks for this class that belong to a syllabus the school has enabled.
                        for tb in all_textbooks:
                            if tb.class_level_id == cls.id:
                                # Check curriculum
                                if tb.curriculum == 'NCERT' and not benefit.ncert_enabled:
                                    continue
                                if tb.curriculum == 'Samacheer' and not benefit.samacheer_enabled:
                                    continue
                                
                                # Do we have a dist?
                                dist = dist_map.get((cls.id, tb.id))
                                if dist:
                                    sc_count = dist.sc_count
                                    oebc_count = dist.oebc_count
                                    old_stock = dist.old_stock
                                else:
                                    sc_count = ''
                                    oebc_count = ''
                                    old_stock = ''
                                    
                                data_rows.append([
                                    school.udise_code,
                                    cls.name,
                                    tb.code,
                                    sc_count,
                                    oebc_count,
                                    old_stock
                                ])
                        
        buf = ExcelTemplateGenerator.create_template('Textbook Distributions', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'textbook_distribution_template')

class NotebookDistributionTemplateDownloadView(APIView):
    def get(self, request):
        school_codes = ', '.join([str(x) for x in School.objects.values_list('udise_code', flat=True)[:20] if x])
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        columns = ['School Code*', 'Class Level*', 'Notebook Name*', 'SC Count*', 'OEBC Count*', 'Old Stock']
        instructions = [
            f"School Code examples: {school_codes}",
            f"Class Level: one of — {class_levels}",
            "Notebook Name: Must match exact notebook name in system.",
            "SC Count / OEBC Count / Old Stock: Must be valid positive integers.",
        ]
        
        region_id = request.GET.get('region')
        zone_id = request.GET.get('zone')
        search = request.GET.get('search')
        
        schools = School.objects.all()
        if zone_id:
            schools = schools.filter(zone_id=zone_id)
        elif region_id:
            schools = schools.filter(zone__region_id=region_id)
            
        if search:
            schools = schools.filter(Q(name__icontains=search) | Q(udise_code__icontains=search))
            
        data_rows = []
        if True:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                from .models import NotebookItem
                all_notebooks = list(NotebookItem.objects.filter(status__name='Active'))
                all_classes = list(ClassLevel.objects.order_by('order'))
                
                for school in schools:
                    try:
                        benefit = school.benefit_settings
                        if not benefit.notebook_enabled:
                            continue
                    except:
                        continue
                        
                    valid_classes = set()
                    if benefit.notebook_start_class and benefit.notebook_end_class:
                        start_order = benefit.notebook_start_class.order
                        end_order = benefit.notebook_end_class.order
                        for c in all_classes:
                            if start_order <= c.order <= end_order:
                                valid_classes.add(c)
                                
                    existing_dists = NotebookDistribution.objects.filter(school=school, academic_year=active_year)
                    dist_map = { (d.class_level_id, d.notebook_item_id): d for d in existing_dists }

                    for cls in valid_classes:
                        for nb in all_notebooks:
                            dist = dist_map.get((cls.id, nb.id))
                            if dist:
                                sc_count = dist.sc_count
                                oebc_count = dist.oebc_count
                                old_stock = dist.old_stock
                            else:
                                sc_count = ''
                                oebc_count = ''
                                old_stock = ''
                                
                            data_rows.append([
                                school.udise_code,
                                cls.name,
                                nb.name,
                                sc_count,
                                oebc_count,
                                old_stock
                            ])
                        
        buf = ExcelTemplateGenerator.create_template('Notebook Distributions', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'notebook_distribution_template')

class UniformDistributionTemplateDownloadView(APIView):
    def get(self, request):
        school_codes = ', '.join([str(x) for x in School.objects.values_list('udise_code', flat=True)[:20] if x])
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        columns = ['School Code*', 'Class Level*', 'Gender*', 'Uniform Item Name*', 'SC Count*', 'OEBC Count*', 'Old Stock']
        instructions = [
            f"School Code examples: {school_codes}",
            f"Class Level: one of — {class_levels}",
            "Gender: Boys or Girls",
            "Uniform Item Name: Must match exact uniform name in system.",
            "SC Count / OEBC Count / Old Stock: Must be valid positive integers.",
        ]
        
        region_id = request.GET.get('region')
        zone_id = request.GET.get('zone')
        search = request.GET.get('search')
        
        schools = School.objects.all()
        if zone_id:
            schools = schools.filter(zone_id=zone_id)
        elif region_id:
            schools = schools.filter(zone__region_id=region_id)
            
        if search:
            schools = schools.filter(Q(name__icontains=search) | Q(udise_code__icontains=search))
            
        data_rows = []
        if True:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if active_year:
                all_uniforms = list(UniformItem.objects.filter(status__name='Active'))
                all_classes = list(ClassLevel.objects.order_by('order'))
                from .models import Gender
                all_genders = list(Gender.objects.all())
                
                for school in schools:
                    try:
                        benefit = school.benefit_settings
                        if not benefit.uniform_enabled:
                            continue
                    except:
                        continue
                        
                    valid_classes = set()
                    if benefit.uniform_start_class and benefit.uniform_end_class:
                        start_order = benefit.uniform_start_class.order
                        end_order = benefit.uniform_end_class.order
                        for c in all_classes:
                            if start_order <= c.order <= end_order:
                                valid_classes.add(c)
                                
                    existing_dists = UniformDistribution.objects.filter(school=school, academic_year=active_year)
                    dist_map = { (d.class_level_id, getattr(d, 'gender_id', getattr(d.gender, 'id', None)), getattr(d, 'uniform_item_id', getattr(d.uniform_item, 'id', None))): d for d in existing_dists }

                    for cls in valid_classes:
                        for ui in all_uniforms:
                            # Also loop through genders because uniform distribution expects gender
                            # Wait, does it? The UI groups them?
                            # Let's generate for each gender
                            for gender in all_genders:
                                dist = dist_map.get((cls.id, gender.id, ui.id))
                                if dist:
                                    sc_count = dist.sc_count
                                    oebc_count = dist.oebc_count
                                    old_stock = dist.old_stock
                                else:
                                    sc_count = ''
                                    oebc_count = ''
                                    old_stock = ''
                                    
                                data_rows.append([
                                    school.udise_code,
                                    cls.name,
                                    gender.name,
                                    ui.name,
                                    sc_count,
                                    oebc_count,
                                    old_stock
                                ])
                        
        buf = ExcelTemplateGenerator.create_template('Uniform Distributions', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'uniform_distribution_template')

class TextbookDistributionBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['School Code*', 'Class Level*', 'Book Code*', 'SC Count*', 'OEBC Count*', 'Old Stock']
        )
        if err:
            return Response({'error': err}, status=400)

        rules = {
            'School Code*': validate_required('School Code'),
            'Class Level*': validate_required('Class Level'),
            'Book Code*': validate_required('Book Code'),
            'SC Count*': validate_positive_integer('SC Count'),
            'OEBC Count*': validate_positive_integer('OEBC Count'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        
        school_map = {s.udise_code: s for s in School.objects.all()}
        class_map = {c.name: c for c in ClassLevel.objects.all()}
        book_map = {b.code: b for b in Textbook.objects.all()}
        active_year = AcademicYear.objects.filter(is_active=True).first()
        
        if not active_year:
            return Response({'status': 'error', 'error': 'No active academic year found'}, status=400)

        for idx, row in df.iterrows():
            rn = idx + 2
            sc_code = str(row['School Code*']).strip()
            cl_name = str(row['Class Level*']).strip()
            bk_code = str(row['Book Code*']).strip()

            if sc_code and sc_code not in school_map:
                errors.append({'row': rn, 'field': 'School Code*', 'value': sc_code, 'message': 'School not found'})
            if cl_name and cl_name not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl_name, 'message': 'Class not found'})
            if bk_code and bk_code not in book_map:
                errors.append({'row': rn, 'field': 'Book Code*', 'value': bk_code, 'message': 'Book not found'})
                
        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df), 'error_count': len(errors), 'errors': errors}, status=400)

        created, updated = 0, 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    sc_count = int(row['SC Count*']) if str(row['SC Count*']).strip() else 0
                    oebc_count = int(row['OEBC Count*']) if str(row['OEBC Count*']).strip() else 0
                    old_stock = int(row.get('Old Stock', 0)) if str(row.get('Old Stock', 0)).strip() else 0
                    
                    dist, is_new = TextbookDistribution.objects.update_or_create(
                        school=school_map[str(row['School Code*']).strip()],
                        class_level=class_map[str(row['Class Level*']).strip()],
                        textbook=book_map[str(row['Book Code*']).strip()],
                        academic_year=active_year,
                        defaults={
                            'sc_count': sc_count,
                            'oebc_count': oebc_count,
                            'old_stock': old_stock
                        }
                    )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df), 'created': created, 'updated': updated}, status=201)



class NotebookDistributionBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['School Code*', 'Class Level*', 'Notebook Name*', 'SC Count*', 'OEBC Count*', 'Old Stock']
        )
        if err:
            return Response({'error': err}, status=400)

        rules = {
            'School Code*': validate_required('School Code'),
            'Class Level*': validate_required('Class Level'),
            'Notebook Name*': validate_required('Notebook Name'),
            'SC Count*': validate_positive_integer('SC Count'),
            'OEBC Count*': validate_positive_integer('OEBC Count'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        
        school_map = {s.udise_code: s for s in School.objects.all()}
        class_map = {c.name: c for c in ClassLevel.objects.all()}
        book_map = {b.name: b for b in NotebookItem.objects.all()}
        active_year = AcademicYear.objects.filter(is_active=True).first()
        
        if not active_year:
            return Response({'status': 'error', 'error': 'No active academic year found'}, status=400)

        for idx, row in df.iterrows():
            rn = idx + 2
            sc_code = str(row['School Code*']).strip()
            cl_name = str(row['Class Level*']).strip()
            bk_code = str(row['Notebook Name*']).strip()

            if sc_code and sc_code not in school_map:
                errors.append({'row': rn, 'field': 'School Code*', 'value': sc_code, 'message': 'School not found'})
            if cl_name and cl_name not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl_name, 'message': 'Class not found'})
            if bk_code and bk_code not in book_map:
                errors.append({'row': rn, 'field': 'Notebook Name*', 'value': bk_code, 'message': 'Notebook not found'})
                
        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df), 'error_count': len(errors), 'errors': errors}, status=400)

        created, updated = 0, 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    sc_count = int(row['SC Count*']) if str(row['SC Count*']).strip() else 0
                    oebc_count = int(row['OEBC Count*']) if str(row['OEBC Count*']).strip() else 0
                    old_stock = int(row.get('Old Stock', 0)) if str(row.get('Old Stock', 0)).strip() else 0
                    dist_qty = sc_count + oebc_count
                    
                    dist, is_new = NotebookDistribution.objects.update_or_create(
                        school=school_map[str(row['School Code*']).strip()],
                        class_level=class_map[str(row['Class Level*']).strip()],
                        notebook_item=book_map[str(row['Notebook Name*']).strip()],
                        academic_year=active_year,
                        defaults={
                            'sc_count': sc_count,
                            'oebc_count': oebc_count,
                            'distributed_quantity': dist_qty,
                            'old_stock': old_stock,
                            'distribution_date': timezone.now().date()
                        }
                    )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df), 'created': created, 'updated': updated}, status=201)



class UniformDistributionBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        file_obj = request.data.get('file')
        if not file_obj:
            return Response({'status': 'error', 'error': 'No file uploaded'}, status=400)
            
        try:
            df = pd.read_excel(file_obj, engine='openpyxl')
            if df.empty:
                return Response({'status': 'error', 'error': 'Excel file is empty'}, status=400)
        except Exception as e:
            return Response({'status': 'error', 'error': str(e)}, status=400)

        expected_columns = ['School Code*', 'Class Level*', 'Gender*', 'Uniform Item Name*', 'SC Count*', 'OEBC Count*']
        missing_columns = [col for col in expected_columns if col not in df.columns]
        if missing_columns:
            return Response({'status': 'error', 'error': f'Missing columns: {", ".join(missing_columns)}'}, status=400)

        df = df.dropna(subset=['School Code*', 'Class Level*', 'Gender*', 'Uniform Item Name*'])
        errors = []
        
        school_map = {s.udise_code: s for s in School.objects.all()}
        class_map = {c.name: c for c in ClassLevel.objects.all()}
        uniform_map = {b.name: b for b in UniformItem.objects.all()}
        from dms_api.models import Gender
        gender_map = {g.name: g for g in Gender.objects.all()}
        active_year = AcademicYear.objects.filter(is_active=True).first()
        
        if not active_year:
            return Response({'status': 'error', 'error': 'No active academic year found'}, status=400)

        for idx, row in df.iterrows():
            rn = idx + 2
            sc_code = str(row['School Code*']).strip()
            cl_name = str(row['Class Level*']).strip()
            gd_name = str(row['Gender*']).strip()
            ui_name = str(row['Uniform Item Name*']).strip()

            if sc_code and sc_code not in school_map:
                errors.append({'row': rn, 'field': 'School Code*', 'value': sc_code, 'message': 'School not found'})
            if cl_name and cl_name not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl_name, 'message': 'Class not found'})
            if gd_name and gd_name not in gender_map:
                errors.append({'row': rn, 'field': 'Gender*', 'value': gd_name, 'message': 'Gender not found'})
            if ui_name and ui_name not in uniform_map:
                errors.append({'row': rn, 'field': 'Uniform Item Name*', 'value': ui_name, 'message': 'Uniform Item not found'})
                
        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df), 'error_count': len(errors), 'errors': errors}, status=400)

        created, updated = 0, 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    sc_count = int(row['SC Count*']) if str(row['SC Count*']).strip() else 0
                    oebc_count = int(row['OEBC Count*']) if str(row['OEBC Count*']).strip() else 0
                    old_stock = int(row.get('Old Stock', 0)) if str(row.get('Old Stock', 0)).strip() else 0
                    dist_qty = sc_count + oebc_count
                    
                    dist, is_new = UniformDistribution.objects.update_or_create(
                        school=school_map[str(row['School Code*']).strip()],
                        class_level=class_map[str(row['Class Level*']).strip()],
                        gender=gender_map[str(row['Gender*']).strip()],
                        uniform_item=uniform_map[str(row['Uniform Item Name*']).strip()],
                        academic_year=active_year,
                        defaults={
                            'sc_count': sc_count,
                            'oebc_count': oebc_count,
                            'distributed_quantity': dist_qty,
                            'old_stock': old_stock,
                            'distribution_date': timezone.now().date()
                        }
                    )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df), 'created': created, 'updated': updated}, status=201)
