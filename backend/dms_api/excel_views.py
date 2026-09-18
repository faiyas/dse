"""
Excel Import/Export Views for Bulk Operations
"""
from collections import defaultdict
from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework.parsers import MultiPartParser, FormParser
from django.db import transaction
from .excel_utils import (
    ExcelTemplateGenerator, ExcelParser,
    validate_required, validate_phone,
    validate_positive_integer, validate_decimal
)
from .models import (
    Region, Zone, School, ClassLevel, Textbook, StudentCount,
    Status, Gender, UniformItem, UniformConfiguration,
    UniformConfigurationItem, TailoringCost, SchoolBenefitSettings,
    NotebookItem, NotebookConfiguration, NotebookConfigurationItem
)


# ── REGION ────────────────────────────────────────────────────────────────────

class RegionTemplateDownloadView(APIView):
    def get(self, request):
        statuses_list = ', '.join(Status.objects.values_list('name', flat=True))
        columns = ['Region Name*', 'Region Code*', 'Description', 'Status*']
        instructions = [
            f"Status: Must be one of: {statuses_list}",
            "Region Code: Must be unique.",
        ]
        data_rows = []
        for r in Region.objects.all():
            data_rows.append([r.name, r.code, r.description, r.status.name if r.status else 'Active'])
        buf = ExcelTemplateGenerator.create_template('Regions', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'region_template')


class RegionBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Region Name*', 'Region Code*', 'Description', 'Status*']
        )
        if err:
            return Response({'error': err}, status=400)

        existing_codes = set(Region.objects.values_list('code', flat=True))
        status_map = {s.name: s for s in Status.objects.all()}

        rules = {
            'Region Name*': validate_required('Region Name'),
            'Region Code*': validate_required('Region Code'),
            'Status*': validate_required('Status'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            code = str(row['Region Code*']).strip()
            st = str(row['Status*']).strip()
            if code:
                if code in existing_codes or code in seen:
                    errors.append({'row': rn, 'field': 'Region Code*', 'value': code,
                                   'message': f"Code '{code}' already exists"})
                seen.add(code)
            if st and st not in status_map:
                errors.append({'row': rn, 'field': 'Status*', 'value': st,
                               'message': f"Status '{st}' not found. Valid: {list(status_map)}"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    Region.objects.create(
                        name=str(row['Region Name*']).strip(),
                        code=str(row['Region Code*']).strip(),
                        description=str(row['Description']).strip() if row['Description'] else '',
                        status=status_map[str(row['Status*']).strip()]
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── ZONE ──────────────────────────────────────────────────────────────────────

class ZoneTemplateDownloadView(APIView):
    def get(self, request):
        region_codes = ', '.join(Region.objects.values_list('code', flat=True))
        columns = ['Zone Name*', 'Zone Code*', 'Region Code*', 'Head Name', 'Head Position', 'Mobile Number']
        instructions = [
            f"Region Code: Must be one of: {region_codes}",
            "Zone Code: Must be unique.",
            "Mobile Number: 10-15 digits.",
        ]
        data_rows = []
        for z in Zone.objects.select_related('region').all():
            data_rows.append([
                z.name, z.code, z.region.code if z.region else '', 
                z.head_name, z.head_position, z.mobile_number
            ])
        buf = ExcelTemplateGenerator.create_template('Zones', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'zone_template')


class ZoneBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Zone Name*', 'Zone Code*', 'Region Code*', 'Head Name', 'Head Position', 'Mobile Number']
        )
        if err:
            return Response({'error': err}, status=400)

        existing_codes = set(Zone.objects.values_list('code', flat=True))
        region_map = {r.code: r for r in Region.objects.all()}

        rules = {
            'Zone Name*': validate_required('Zone Name'),
            'Zone Code*': validate_required('Zone Code'),
            'Region Code*': validate_required('Region Code'),
            'Mobile Number': validate_phone,
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            code = str(row['Zone Code*']).strip()
            rc = str(row['Region Code*']).strip()
            if code:
                if code in existing_codes or code in seen:
                    errors.append({'row': rn, 'field': 'Zone Code*', 'value': code,
                                   'message': f"Code '{code}' already exists"})
                seen.add(code)
            if rc and rc not in region_map:
                errors.append({'row': rn, 'field': 'Region Code*', 'value': rc,
                               'message': f"Region '{rc}' not found. Valid: {list(region_map)}"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    Zone.objects.create(
                        name=str(row['Zone Name*']).strip(),
                        code=str(row['Zone Code*']).strip(),
                        region=region_map[str(row['Region Code*']).strip()],
                        head_name=str(row['Head Name']).strip() if row['Head Name'] else '',
                        head_position=str(row['Head Position']).strip() if row['Head Position'] else '',
                        mobile_number=str(row['Mobile Number']).strip() if row['Mobile Number'] else '',
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── SCHOOL ────────────────────────────────────────────────────────────────────

class SchoolTemplateDownloadView(APIView):
    def get(self, request):
        zone_codes = ', '.join(Zone.objects.values_list('code', flat=True)[:20])
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        columns = [
            'School Name*', 'School Code*', 'Zone Code*', 'School Type*',
            'NCERT Textbooks Enabled*', 'NCERT Start Class', 'NCERT End Class',
            'Samacheer Textbooks Enabled*', 'Samacheer Start Class', 'Samacheer End Class',
            'Uniform Enabled*', 'Uniform Start Class', 'Uniform End Class',
            'Notebook Enabled*', 'Notebook Start Class', 'Notebook End Class',
            'Address', 'Village', 'District', 'Contact Person', 'Mobile Number'
        ]
        instructions = [
            f"Zone Code examples: {zone_codes}",
            "School Code: Must be unique.",
            "School Type: 'Government' or 'Government Aided'",
            "NCERT/Samacheer/Uniform/Notebook Enabled: 'Yes' or 'No'",
            f"Start/End Class names: one of — {class_levels}",
            "Mobile Number: 10-15 digits.",
        ]
        data_rows = []
        for s in School.objects.select_related('zone').all():
            bs = getattr(s, 'benefit_settings', None)
            data_rows.append([
                s.name, s.udise_code, s.zone.code if s.zone else '', s.school_type,
                'Yes' if bs and bs.textbook_enabled and bs.ncert_enabled else 'No',
                bs.ncert_start_class.name if bs and bs.ncert_start_class else '',
                bs.ncert_end_class.name if bs and bs.ncert_end_class else '',
                'Yes' if bs and bs.textbook_enabled and bs.samacheer_enabled else 'No',
                bs.samacheer_start_class.name if bs and bs.samacheer_start_class else '',
                bs.samacheer_end_class.name if bs and bs.samacheer_end_class else '',
                'Yes' if bs and bs.uniform_enabled else 'No',
                bs.uniform_start_class.name if bs and bs.uniform_start_class else '',
                bs.uniform_end_class.name if bs and bs.uniform_end_class else '',
                'Yes' if bs and bs.notebook_enabled else 'No',
                bs.notebook_start_class.name if bs and bs.notebook_start_class else '',
                bs.notebook_end_class.name if bs and bs.notebook_end_class else '',
                s.address, s.village, s.district, s.contact_person, s.mobile_number
            ])
        buf = ExcelTemplateGenerator.create_template('Schools', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'school_template')


class SchoolBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        
        columns = [
            'School Name*', 'School Code*', 'Zone Code*', 'School Type*',
            'NCERT Textbooks Enabled*', 'NCERT Start Class', 'NCERT End Class',
            'Samacheer Textbooks Enabled*', 'Samacheer Start Class', 'Samacheer End Class',
            'Uniform Enabled*', 'Uniform Start Class', 'Uniform End Class',
            'Notebook Enabled*', 'Notebook Start Class', 'Notebook End Class',
            'Address', 'Village', 'District', 'Contact Person', 'Mobile Number'
        ]
        
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            columns
        )
        if err:
            return Response({'error': err}, status=400)

        existing_codes = set(School.objects.values_list('udise_code', flat=True))
        zone_map = {z.code: z for z in Zone.objects.all()}
        class_map = {c.name.strip().upper(): c for c in ClassLevel.objects.all()}

        rules = {
            'School Name*': validate_required('School Name'),
            'School Code*': validate_required('School Code'),
            'Zone Code*': validate_required('Zone Code'),
            'School Type*': validate_required('School Type'),
            'NCERT Textbooks Enabled*': validate_required('NCERT Textbooks Enabled'),
            'Samacheer Textbooks Enabled*': validate_required('Samacheer Textbooks Enabled'),
            'Uniform Enabled*': validate_required('Uniform Enabled'),
            'Notebook Enabled*': validate_required('Notebook Enabled'),
            'Mobile Number': validate_phone,
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            code = str(row['School Code*']).strip()
            zc = str(row['Zone Code*']).strip()
            s_type = str(row['School Type*']).strip().upper()
            
            if code:
                if code in existing_codes or code in seen:
                    errors.append({'row': rn, 'field': 'School Code*', 'value': code,
                                   'message': f"Code '{code}' already exists"})
                seen.add(code)
            if zc and zc not in zone_map:
                errors.append({'row': rn, 'field': 'Zone Code*', 'value': zc,
                               'message': f"Zone '{zc}' not found. Valid: {list(zone_map)}"})
            
            if s_type and s_type not in ('GOVERNMENT', 'GOVERNMENT AIDED', 'GOVT', 'AIDED'):
                errors.append({'row': rn, 'field': 'School Type*', 'value': s_type,
                               'message': "School Type must be 'Government' or 'Government Aided'"})
            
            # Class level checks
            for class_field in ('NCERT Start Class', 'NCERT End Class', 'Samacheer Start Class', 'Samacheer End Class', 'Uniform Start Class', 'Uniform End Class', 'Notebook Start Class', 'Notebook End Class'):
                val = row[class_field]
                if val and str(val).strip() and str(val).strip().upper() not in class_map:
                    errors.append({'row': rn, 'field': class_field, 'value': val,
                                   'message': f"Class '{val}' is not a valid class level."})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    s_type = str(row['School Type*']).strip().upper()
                    school_type = 'AIDED' if 'AIDED' in s_type else 'GOVT'
                    
                    school = School.objects.create(
                        name=str(row['School Name*']).strip(),
                        udise_code=str(row['School Code*']).strip(),
                        zone=zone_map[str(row['Zone Code*']).strip()],
                        school_type=school_type,
                        address=str(row['Address']).strip() if row['Address'] else '',
                        village=str(row['Village']).strip() if row['Village'] else '',
                        district=str(row['District']).strip() if row['District'] else '',
                        contact_person=str(row['Contact Person']).strip() if row['Contact Person'] else '',
                        mobile_number=str(row['Mobile Number']).strip() if row['Mobile Number'] else '',
                    )
                    
                    def parse_bool(val):
                        if val is None or str(val).strip() == '': return True
                        s_val = str(val).strip().lower()
                        return s_val in ('yes', 'true', 'y', '1')
                        
                    def parse_class(val):
                        if val is None or str(val).strip() == '': return None
                        return class_map.get(str(val).strip().upper())

                    ncert_enabled = parse_bool(row['NCERT Textbooks Enabled*'])
                    samacheer_enabled = parse_bool(row['Samacheer Textbooks Enabled*'])
                    samacheer_start_class = parse_class(row['Samacheer Start Class'])
                    samacheer_end_class = parse_class(row['Samacheer End Class'])

                    SchoolBenefitSettings.objects.create(
                        school=school,
                        uniform_enabled=parse_bool(row['Uniform Enabled*']),
                        textbook_enabled=True,
                        notebook_enabled=parse_bool(row['Notebook Enabled*']),
                        notebook_start_class=parse_class(row['Notebook Start Class']),
                        notebook_end_class=parse_class(row['Notebook End Class']),
                        ncert_enabled=ncert_enabled,
                        ncert_start_class=parse_class(row['NCERT Start Class']),
                        ncert_end_class=parse_class(row['NCERT End Class']),
                        samacheer_enabled=samacheer_enabled,
                        samacheer_start_class=samacheer_start_class,
                        samacheer_end_class=samacheer_end_class,
                        uniform_start_class=parse_class(row['Uniform Start Class']),
                        uniform_end_class=parse_class(row['Uniform End Class']),
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── TEXTBOOK ──────────────────────────────────────────────────────────────────

class TextbookTemplateDownloadView(APIView):
    def get(self, request):
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        statuses_list = ', '.join(Status.objects.values_list('name', flat=True))
        columns = ['Book Name*', 'Book Code*', 'Class Level*', 'Subject*',
                   'Medium*', 'Syllabus*', 'Status*', 'Total Stock', 'Rate']
        instructions = [
            f"Class Level: one of — {class_levels}",
            "Syllabus: NCERT  or  Samacheer",
            "Medium: e.g. English, Tamil, Hindi",
            f"Status: one of — {statuses_list}",
            "Book Code: Must be unique.",
            "Total Stock / Rate: numeric, optional (default 0).",
        ]
        data_rows = []
        for t in Textbook.objects.select_related('class_level', 'status').all():
            data_rows.append([
                t.name, t.code, t.class_level.name if t.class_level else '',
                t.subject, t.medium, t.curriculum, t.status.name if t.status else 'Active',
                t.total_stock, t.rate
            ])
        buf = ExcelTemplateGenerator.create_template('Textbooks', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'textbook_template')


class TextbookBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Book Name*', 'Book Code*', 'Class Level*', 'Subject*',
             'Medium*', 'Syllabus*', 'Status*', 'Total Stock', 'Rate']
        )
        if err:
            return Response({'error': err}, status=400)

        existing_codes = set(Textbook.objects.values_list('code', flat=True))
        class_map = {c.name: c for c in ClassLevel.objects.all()}
        status_map = {s.name: s for s in Status.objects.all()}
        valid_syllabi = {'NCERT', 'Samacheer'}

        rules = {
            'Book Name*': validate_required('Book Name'),
            'Book Code*': validate_required('Book Code'),
            'Class Level*': validate_required('Class Level'),
            'Subject*': validate_required('Subject'),
            'Medium*': validate_required('Medium'),
            'Syllabus*': validate_required('Syllabus'),
            'Status*': validate_required('Status'),
            'Total Stock': validate_positive_integer('Total Stock'),
            'Rate': validate_decimal('Rate'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            code = str(row['Book Code*']).strip()
            cl = str(row['Class Level*']).strip()
            syl = str(row['Syllabus*']).strip()
            st = str(row['Status*']).strip()
            if code:
                if code in existing_codes or code in seen:
                    errors.append({'row': rn, 'field': 'Book Code*', 'value': code,
                                   'message': f"Code '{code}' already exists"})
                seen.add(code)
            if cl and cl not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl,
                               'message': f"Class level '{cl}' not found"})
            if syl and syl not in valid_syllabi:
                errors.append({'row': rn, 'field': 'Syllabus*', 'value': syl,
                               'message': "Must be 'NCERT' or 'Samacheer'"})
            if st and st not in status_map:
                errors.append({'row': rn, 'field': 'Status*', 'value': st,
                               'message': f"Status '{st}' not found"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    ts = str(row['Total Stock']).strip()
                    rt = str(row['Rate']).strip()
                    Textbook.objects.create(
                        name=str(row['Book Name*']).strip(),
                        code=str(row['Book Code*']).strip(),
                        class_level=class_map[str(row['Class Level*']).strip()],
                        subject=str(row['Subject*']).strip(),
                        medium=str(row['Medium*']).strip(),
                        curriculum=str(row['Syllabus*']).strip(),
                        status=status_map[str(row['Status*']).strip()],
                        total_stock=int(ts) if ts not in ('', 'nan') else 0,
                        rate=float(rt) if rt not in ('', 'nan') else 0.0,
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── STUDENT COUNT ─────────────────────────────────────────────────────────────

class StudentCountTemplateDownloadView(APIView):
    def get(self, request):
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        school_codes = ', '.join(School.objects.values_list('udise_code', flat=True)[:10])
        
        caste_cats = list(CasteCategory.objects.all())
        columns = ['School Code*', 'Class Level*', 'Boys Count*', 'Girls Count*']
        for c in caste_cats:
            columns.append(f"{c.name} Boys")
            columns.append(f"{c.name} Girls")
            
        instructions = [
            f"School Code examples: {school_codes}",
            f"Class Level: one of — {class_levels}",
            "Counts: non-negative integers.",
            "Existing records for the same School + Class will be updated.",
        ]
        
        data_rows = []
        active_year = AcademicYear.objects.filter(is_active=True).first()
        if active_year:
            counts = StudentCount.objects.filter(academic_year=active_year).select_related('school', 'class_level')
            for c in counts:
                row = [c.school.udise_code if c.school else '', c.class_level.name if c.class_level else '', c.boys_count, c.girls_count]
                caste_counts = {cc.caste_category_id: cc for cc in CasteStudentCount.objects.filter(student_count=c)}
                for cat in caste_cats:
                    if cat.id in caste_counts:
                        row.append(caste_counts[cat.id].boys_count)
                        row.append(caste_counts[cat.id].girls_count)
                    else:
                        row.append(0)
                        row.append(0)
                data_rows.append(row)
                
        buf = ExcelTemplateGenerator.create_template('Student Counts', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'student_count_template')



class StudentCountBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)
        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['School Code*', 'Class Level*', 'Boys Count*', 'Girls Count*']
        )
        if err:
            return Response({'error': err}, status=400)

        school_map = {s.udise_code: s for s in School.objects.all()}
        class_map = {c.name: c for c in ClassLevel.objects.all()}

        rules = {
            'School Code*': validate_required('School Code'),
            'Class Level*': validate_required('Class Level'),
            'Boys Count*': validate_positive_integer('Boys Count'),
            'Girls Count*': validate_positive_integer('Girls Count'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        for idx, row in df.iterrows():
            rn = idx + 2
            sc = str(row['School Code*']).strip()
            cl = str(row['Class Level*']).strip()
            if sc and sc not in school_map:
                errors.append({'row': rn, 'field': 'School Code*', 'value': sc,
                               'message': f"School '{sc}' not found"})
            if cl and cl not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl,
                               'message': f"Class level '{cl}' not found"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = updated = 0
        try:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if not active_year:
                active_year, _ = AcademicYear.objects.get_or_create(
                    name='2026-27',
                    defaults={'start_date': '2026-06-01', 'end_date': '2027-05-31', 'is_active': True}
                )
            with transaction.atomic():
                for _, row in df.iterrows():
                    boys = str(row['Boys Count*']).strip()
                    girls = str(row['Girls Count*']).strip()
                    obj, is_new = StudentCount.objects.update_or_create(
                        school=school_map[str(row['School Code*']).strip()],
                        class_level=class_map[str(row['Class Level*']).strip()],
                        academic_year=active_year,
                        defaults={
                            'boys_count': int(boys) if boys not in ('', 'nan') else 0,
                            'girls_count': int(girls) if girls not in ('', 'nan') else 0,
                        }
                    )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': updated}, status=201)


# ── UNIFORM ITEM MASTER ───────────────────────────────────────────────────────

class UniformItemTemplateDownloadView(APIView):
    def get(self, request):
        genders_list = ', '.join(Gender.objects.values_list('name', flat=True))
        statuses_list = ', '.join(Status.objects.values_list('name', flat=True))
        columns = ['Item Name*', 'Gender Type*', 'Status*']
        instructions = [
            f"Gender Type: Must be one of — {genders_list}",
            f"Status: Must be one of — {statuses_list}",
            "Item Name: Must be unique.",
        ]
        data_rows = []
        for u in UniformItem.objects.select_related('gender', 'status').all():
            data_rows.append([
                u.name, u.gender.name if u.gender else '', u.status.name if u.status else 'Active'
            ])
        buf = ExcelTemplateGenerator.create_template('Uniform Items', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'uniform_item_template')


class UniformItemBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)

        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Item Name*', 'Gender Type*', 'Status*']
        )
        if err:
            return Response({'error': err}, status=400)

        existing_names = set(n.lower() for n in UniformItem.objects.values_list('name', flat=True))
        gender_map = {g.name: g for g in Gender.objects.all()}
        status_map = {s.name: s for s in Status.objects.all()}

        rules = {
            'Item Name*': validate_required('Item Name'),
            'Gender Type*': validate_required('Gender Type'),
            'Status*': validate_required('Status'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            name = str(row['Item Name*']).strip()
            gt = str(row['Gender Type*']).strip()
            st = str(row['Status*']).strip()
            if name:
                if name.lower() in existing_names or name.lower() in seen:
                    errors.append({'row': rn, 'field': 'Item Name*', 'value': name,
                                   'message': f"Item '{name}' already exists"})
                seen.add(name.lower())
            if gt and gt not in gender_map:
                errors.append({'row': rn, 'field': 'Gender Type*', 'value': gt,
                               'message': f"Gender '{gt}' not found. Valid: {list(gender_map)}"})
            if st and st not in status_map:
                errors.append({'row': rn, 'field': 'Status*', 'value': st,
                               'message': f"Status '{st}' not found. Valid: {list(status_map)}"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    UniformItem.objects.create(
                        name=str(row['Item Name*']).strip(),
                        gender_type=gender_map[str(row['Gender Type*']).strip()],
                        status=status_map[str(row['Status*']).strip()],
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── UNIFORM CONFIGURATION ─────────────────────────────────────────────────────

class UniformConfigTemplateDownloadView(APIView):
    def get(self, request):
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        genders = ', '.join(Gender.objects.exclude(name='Both').values_list('name', flat=True))
        items = ', '.join(UniformItem.objects.filter(status__name='Active').values_list('name', flat=True))
        columns = ['Class Level*', 'Gender*', 'Item Name*', 'Meter*']
        instructions = [
            f"Class Level: one of — {class_levels}",
            f"Gender: one of — {genders}",
            f"Item Name (Active items): {items}",
            "Meter: positive decimal e.g. 1.5",
            "Each row = one item line in a configuration.",
            "Multiple rows with same Class Level + Gender are grouped together.",
            "Existing config for that Class + Gender will be REPLACED.",
        ]
        data_rows = []
        active_year = AcademicYear.objects.filter(is_active=True).first()
        if active_year:
            configs = UniformConfigurationItem.objects.filter(configuration__academic_year=active_year).select_related('configuration__class_level', 'configuration__gender', 'uniform_item')
            for c in configs:
                data_rows.append([
                    c.configuration.class_level.name if c.configuration and c.configuration.class_level else '',
                    c.configuration.gender.name if c.configuration and c.configuration.gender else '',
                    c.uniform_item.name if c.uniform_item else '',
                    c.allowed_quantity
                ])
        buf = ExcelTemplateGenerator.create_template('Uniform Configurations', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'uniform_config_template')


class UniformConfigBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)

        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Class Level*', 'Gender*', 'Item Name*', 'Meter*']
        )
        if err:
            return Response({'error': err}, status=400)

        class_map = {c.name: c for c in ClassLevel.objects.all()}
        gender_map = {g.name: g for g in Gender.objects.exclude(name='Both')}
        item_map = {i.name: i for i in UniformItem.objects.filter(status__name='Active')}

        rules = {
            'Class Level*': validate_required('Class Level'),
            'Gender*': validate_required('Gender'),
            'Item Name*': validate_required('Item Name'),
            'Meter*': validate_decimal('Meter', min_val=0.01),
        }
        errors = ExcelParser.validate_rows(df, rules)
        for idx, row in df.iterrows():
            rn = idx + 2
            cl = str(row['Class Level*']).strip()
            gn = str(row['Gender*']).strip()
            it = str(row['Item Name*']).strip()
            if cl and cl not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl,
                               'message': f"Class level '{cl}' not found"})
            if gn and gn not in gender_map:
                errors.append({'row': rn, 'field': 'Gender*', 'value': gn,
                               'message': f"Gender '{gn}' not found. Valid: {list(gender_map)}"})
            if it and it not in item_map:
                errors.append({'row': rn, 'field': 'Item Name*', 'value': it,
                               'message': f"Item '{it}' not found in active items"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        # Group rows by (class_level, gender) then replace configs
        grouped = defaultdict(list)
        for _, row in df.iterrows():
            key = (str(row['Class Level*']).strip(), str(row['Gender*']).strip())
            grouped[key].append({
                'item': item_map[str(row['Item Name*']).strip()],
                'meter': float(row['Meter*'])
            })

        created = updated = 0
        try:
            with transaction.atomic():
                for (class_name, gender_name), items in grouped.items():
                    config, is_new = UniformConfiguration.objects.update_or_create(
                        class_level=class_map[class_name],
                        gender=gender_map[gender_name]
                    )
                    UniformConfigurationItem.objects.filter(configuration=config).delete()
                    for entry in items:
                        UniformConfigurationItem.objects.create(
                            configuration=config,
                            item=entry['item'],
                            meter=entry['meter']
                        )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': updated}, status=201)


# ── TAILORING COST ────────────────────────────────────────────────────────────

class TailoringCostTemplateDownloadView(APIView):
    def get(self, request):
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        genders = ', '.join(Gender.objects.exclude(name='Both').values_list('name', flat=True))
        items = ', '.join(UniformItem.objects.values_list('name', flat=True))
        columns = ['Class Level*', 'Gender*', 'Item Name*', 'Cost (Rs)*']
        instructions = [
            f"Class Level: one of — {class_levels}",
            f"Gender: one of — {genders}",
            f"Item Name: one of — {items}",
            "Cost: non-negative decimal e.g. 250.00",
            "Existing costs for the same Class + Gender + Item will be UPDATED.",
        ]
        data_rows = []
        active_year = AcademicYear.objects.filter(is_active=True).first()
        if active_year:
            configs = BenefitClassConfiguration.objects.filter(academic_year=active_year).select_related('class_level', 'gender', 'uniform_item')
            for c in configs:
                data_rows.append([
                    c.class_level.name if c.class_level else '',
                    c.gender.name if c.gender else '',
                    c.uniform_item.name if c.uniform_item else '',
                    c.stitching_fee
                ])
        buf = ExcelTemplateGenerator.create_template('Tailoring Costs', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'tailoring_cost_template')


class TailoringCostBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)

        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Class Level*', 'Gender*', 'Item Name*', 'Cost (Rs)*']
        )
        if err:
            return Response({'error': err}, status=400)

        class_map = {c.name: c for c in ClassLevel.objects.all()}
        gender_map = {g.name: g for g in Gender.objects.exclude(name='Both')}
        item_map = {i.name: i for i in UniformItem.objects.all()}

        rules = {
            'Class Level*': validate_required('Class Level'),
            'Gender*': validate_required('Gender'),
            'Item Name*': validate_required('Item Name'),
            'Cost (Rs)*': validate_decimal('Cost', min_val=0),
        }
        errors = ExcelParser.validate_rows(df, rules)
        for idx, row in df.iterrows():
            rn = idx + 2
            cl = str(row['Class Level*']).strip()
            gn = str(row['Gender*']).strip()
            it = str(row['Item Name*']).strip()
            if cl and cl not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl,
                               'message': f"Class level '{cl}' not found"})
            if gn and gn not in gender_map:
                errors.append({'row': rn, 'field': 'Gender*', 'value': gn,
                               'message': f"Gender '{gn}' not found. Valid: {list(gender_map)}"})
            if it and it not in item_map:
                errors.append({'row': rn, 'field': 'Item Name*', 'value': it,
                               'message': f"Item '{it}' not found. Valid: {list(item_map)}"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = updated = 0
        try:
            active_year = AcademicYear.objects.filter(is_active=True).first()
            if not active_year:
                active_year, _ = AcademicYear.objects.get_or_create(
                    name='2026-27',
                    defaults={'start_date': '2026-06-01', 'end_date': '2027-05-31', 'is_active': True}
                )
            with transaction.atomic():
                for _, row in df.iterrows():
                    cost_val = str(row['Cost (Rs)*']).strip()
                    _, is_new = TailoringCost.objects.update_or_create(
                        class_level=class_map[str(row['Class Level*']).strip()],
                        gender=gender_map[str(row['Gender*']).strip()],
                        item=item_map[str(row['Item Name*']).strip()],
                        academic_year=active_year,
                        defaults={'cost': float(cost_val) if cost_val not in ('', 'nan') else 0.0}
                    )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': updated}, status=201)


# ── NOTEBOOK ITEM MASTER ──────────────────────────────────────────────────────

class NotebookItemTemplateDownloadView(APIView):
    def get(self, request):
        statuses_list = ', '.join(Status.objects.values_list('name', flat=True))
        columns = ['Notebook Name*', 'Cost*', 'Old Stock', 'Status*']
        instructions = [
            f"Status: Must be one of — {statuses_list}",
            "Notebook Name: Must be unique.",
            "Cost: Positive decimal (e.g. 25.50)",
            "Old Stock: Integer (default 0)"
        ]
        data_rows = []
        for n in NotebookItem.objects.select_related('status').all():
            data_rows.append([
                n.name, n.cost, n.old_stock, n.status.name if n.status else 'Active'
            ])
        buf = ExcelTemplateGenerator.create_template('Notebook Items', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'notebook_item_template')


class NotebookItemBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)

        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Notebook Name*', 'Cost*', 'Old Stock', 'Status*']
        )
        if err:
            return Response({'error': err}, status=400)

        existing_names = set(n.lower() for n in NotebookItem.objects.values_list('name', flat=True))
        status_map = {s.name: s for s in Status.objects.all()}

        rules = {
            'Notebook Name*': validate_required('Notebook Name'),
            'Cost*': validate_decimal('Cost', min_val=0),
            'Status*': validate_required('Status'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        seen = set()
        for idx, row in df.iterrows():
            rn = idx + 2
            name = str(row['Notebook Name*']).strip()
            st = str(row['Status*']).strip()
            if name:
                if name.lower() in existing_names or name.lower() in seen:
                    errors.append({'row': rn, 'field': 'Notebook Name*', 'value': name,
                                   'message': f"Item '{name}' already exists"})
                seen.add(name.lower())
            if st and st not in status_map:
                errors.append({'row': rn, 'field': 'Status*', 'value': st,
                               'message': f"Status '{st}' not found. Valid: {list(status_map)}"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        created = 0
        try:
            with transaction.atomic():
                for _, row in df.iterrows():
                    os = str(row['Old Stock']).strip()
                    NotebookItem.objects.create(
                        name=str(row['Notebook Name*']).strip(),
                        cost=float(row['Cost*']),
                        old_stock=int(os) if os and os.lower() != 'nan' else 0,
                        status=status_map[str(row['Status*']).strip()],
                    )
                    created += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': 0}, status=201)


# ── NOTEBOOK CONFIGURATION ────────────────────────────────────────────────────

class NotebookConfigTemplateDownloadView(APIView):
    def get(self, request):
        class_levels = ', '.join(ClassLevel.objects.order_by('order').values_list('name', flat=True))
        genders = ', '.join(Gender.objects.exclude(name='Both').values_list('name', flat=True))
        items = ', '.join(NotebookItem.objects.filter(status__name='Active').values_list('name', flat=True))
        columns = ['Curriculum*', 'Class Level*', 'Gender*', 'Notebook Name*', 'Quantity*']
        instructions = [
            "Curriculum: NCERT or SAMACHEER",
            f"Class Level: one of — {class_levels}",
            f"Gender: one of — {genders}",
            f"Notebook Name (Active): {items}",
            "Quantity: integer >= 1",
            "Each row = one notebook type in a configuration.",
            "Multiple rows with same Curriculum + Class + Gender are grouped.",
            "Existing config for that Curriculum + Class + Gender will be REPLACED."
        ]
        data_rows = []
        active_year = AcademicYear.objects.filter(is_active=True).first()
        if active_year:
            configs = NotebookConfigurationItem.objects.filter(configuration__academic_year=active_year).select_related('configuration__class_level', 'configuration__gender', 'notebook_item')
            for c in configs:
                data_rows.append([
                    c.configuration.curriculum if c.configuration else '',
                    c.configuration.class_level.name if c.configuration and c.configuration.class_level else '',
                    c.configuration.gender.name if c.configuration and c.configuration.gender else '',
                    c.notebook_item.name if c.notebook_item else '',
                    c.quantity
                ])
        buf = ExcelTemplateGenerator.create_template('Notebook Configurations', columns, instructions, data_rows=data_rows)
        return ExcelTemplateGenerator.generate_http_response(buf, 'notebook_config_template')


class NotebookConfigBulkUploadView(APIView):
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        if 'file' not in request.FILES:
            return Response({'error': 'No file uploaded.'}, status=400)

        df, err = ExcelParser.parse_file(
            request.FILES['file'],
            ['Curriculum*', 'Class Level*', 'Gender*', 'Notebook Name*', 'Quantity*']
        )
        if err:
            return Response({'error': err}, status=400)

        class_map = {c.name: c for c in ClassLevel.objects.all()}
        gender_map = {g.name: g for g in Gender.objects.exclude(name='Both')}
        item_map = {i.name: i for i in NotebookItem.objects.filter(status__name='Active')}

        rules = {
            'Curriculum*': validate_required('Curriculum'),
            'Class Level*': validate_required('Class Level'),
            'Gender*': validate_required('Gender'),
            'Notebook Name*': validate_required('Notebook Name'),
            'Quantity*': validate_positive_integer('Quantity'),
        }
        errors = ExcelParser.validate_rows(df, rules)
        for idx, row in df.iterrows():
            rn = idx + 2
            cu = str(row['Curriculum*']).strip().upper()
            cl = str(row['Class Level*']).strip()
            gn = str(row['Gender*']).strip()
            it = str(row['Notebook Name*']).strip()
            
            if cu and cu not in ('NCERT', 'SAMACHEER'):
                errors.append({'row': rn, 'field': 'Curriculum*', 'value': cu,
                               'message': "Must be 'NCERT' or 'SAMACHEER'"})
            if cl and cl not in class_map:
                errors.append({'row': rn, 'field': 'Class Level*', 'value': cl,
                               'message': f"Class level '{cl}' not found"})
            if gn and gn not in gender_map:
                errors.append({'row': rn, 'field': 'Gender*', 'value': gn,
                               'message': f"Gender '{gn}' not found. Valid: {list(gender_map)}"})
            if it and it not in item_map:
                errors.append({'row': rn, 'field': 'Notebook Name*', 'value': it,
                               'message': f"Item '{it}' not found in active notebook items"})

        if errors:
            return Response({'status': 'validation_failed', 'total_rows': len(df),
                             'error_count': len(errors), 'errors': errors}, status=400)

        grouped = defaultdict(list)
        for _, row in df.iterrows():
            key = (str(row['Curriculum*']).strip().upper(), str(row['Class Level*']).strip(), str(row['Gender*']).strip())
            grouped[key].append({
                'item': item_map[str(row['Notebook Name*']).strip()],
                'quantity': int(row['Quantity*'])
            })

        created = updated = 0
        try:
            with transaction.atomic():
                for (curriculum, class_name, gender_name), items in grouped.items():
                    config, is_new = NotebookConfiguration.objects.update_or_create(
                        curriculum=curriculum,
                        class_level=class_map[class_name],
                        gender=gender_map[gender_name]
                    )
                    NotebookConfigurationItem.objects.filter(configuration=config).delete()
                    for entry in items:
                        NotebookConfigurationItem.objects.create(
                            configuration=config,
                            notebook_item=entry['item'],
                            quantity=entry['quantity']
                        )
                    if is_new:
                        created += 1
                    else:
                        updated += 1
        except Exception as e:
            return Response({'status': 'import_failed', 'error': str(e)}, status=500)

        return Response({'status': 'success', 'total_rows': len(df),
                         'created': created, 'updated': updated}, status=201)
