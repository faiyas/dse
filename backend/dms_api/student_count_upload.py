import re
import pandas as pd
from dms_api.models import (
    Status, CasteCategory, ClassLevel, Region, Zone, School, StudentCount, CasteStudentCount, AcademicYear
)

def parse_and_save_student_counts(file_obj_or_path):
    active_status, _ = Status.objects.get_or_create(name='Active')
    
    # Get active academic year
    active_year = AcademicYear.objects.filter(is_active=True).first()
    if not active_year:
        active_year, _ = AcademicYear.objects.get_or_create(
            name='2026-27',
            defaults={'start_date': '2026-06-01', 'end_date': '2027-05-31', 'is_active': True}
        )

    # 1. Wipe existing student count data (but keep School records to protect TextbookDistribution links)
    CasteStudentCount.objects.all().delete()
    StudentCount.objects.all().delete()

    xl = pd.ExcelFile(file_obj_or_path)

    sheets_to_process = [
        ('Govt. Schools_PDY', 'Puducherry', 'Govt'),
        ('Govt. Aided Schools_PDY', 'Puducherry', 'Aided'),
        ('kkl- Students Strengt', 'Karaikal', 'Govt'),
        ('kkl-Govt.Aided', 'Karaikal', 'Aided'),
        ('Mahe- Students StrengT', 'Mahe', 'Govt'),
        ('Particulars of Students Str (2)', 'Yanam', 'Govt')
    ]

    sc_caste, _ = CasteCategory.objects.get_or_create(name='SC')
    obc_caste, _ = CasteCategory.objects.get_or_create(name='OBC')

    class_map = {c.name: c for c in ClassLevel.objects.all()}

    excel_classes = [
        'LKG', 'UKG', 'Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5',
        'Class 6', 'Class 7', 'Class 8', 'Class 9', 'Class 10', 'Class 11', 'Class 12'
    ]

    # Pre-map regions
    regions_map = {}
    for r_name, r_code in [('Puducherry', 'PDY'), ('Karaikal', 'KKL'), ('Mahe', 'MAHE'), ('Yanam', 'YANAM')]:
        reg, _ = Region.objects.get_or_create(
            code=r_code,
            defaults={'name': r_name, 'status': active_status}
        )
        regions_map[r_name.lower()] = reg

    schools_count = 0
    student_rows_count = 0

    for sheet_name, r_name, mgmt_type in sheets_to_process:
        if sheet_name not in xl.sheet_names:
            continue

        df = xl.parse(sheet_name)
        region = regions_map[r_name.lower()]
        sheet_slug = re.sub(r'[^A-Z0-9]+', '-', sheet_name.upper()).strip('-')

        for idx, row in df.iterrows():
            if idx < 9:
                continue

            sl_no = row.iloc[0]
            school_name_raw = row.iloc[1]

            if pd.isna(school_name_raw) or str(school_name_raw).strip() == '':
                continue
            if str(school_name_raw).strip().upper().startswith('TOTAL') or str(sl_no).strip().upper().startswith('TOTAL'):
                break

            school_name = str(school_name_raw).strip()
            io_val = str(row.iloc[2]).strip() if pd.notna(row.iloc[2]) else ''

            if not io_val or io_val.lower() == 'nan':
                if r_name == 'Mahe':
                    io_val = 'CEO, Mahe'
                elif r_name == 'Yanam':
                    io_val = 'DDSE, Yanam'
                else:
                    io_val = 'Default Zone'

            zone_code_slug = re.sub(r'[^A-Z0-9]+', '-', io_val.upper()).strip('-')
            zone_code = f"{region.code}-{zone_code_slug}"
            zone, _ = Zone.objects.get_or_create(
                code=zone_code,
                defaults={'name': io_val, 'region': region}
            )

            head_name = str(row.iloc[3]).strip() if pd.notna(row.iloc[3]) else None
            designation = str(row.iloc[4]).strip() if pd.notna(row.iloc[4]) else None
            contact_val = row.iloc[5]
            mobile = None
            if pd.notna(contact_val):
                try:
                    mobile = str(int(float(contact_val)))
                except ValueError:
                    mobile = str(contact_val).strip()

            try:
                sl_num = int(float(sl_no))
            except ValueError:
                sl_num = idx
            school_code = f"SCH-{sheet_slug}-{sl_num}"

            # Get or update school (this retains the ID so that TextbookDistribution log references do not break)
            stype = 'AIDED' if mgmt_type == 'Aided' else 'GOVT'
            school, was_created = School.objects.get_or_create(
                udise_code=school_code,
                defaults={
                    'name': school_name,
                    'zone': zone,
                    'school_type': stype,
                    'contact_person': head_name,
                    'mobile_number': mobile
                }
            )
            if not was_created:
                school.name = school_name
                school.zone = zone
                school.school_type = stype
                school.contact_person = head_name
                school.mobile_number = mobile
                school.save()

            from dms_api.models import SchoolBenefitSettings, SchoolCurriculum
            lkg = ClassLevel.objects.filter(name='LKG').first()
            c12 = ClassLevel.objects.filter(name='Class 12').first()
            is_govt = school.school_type == 'GOVT'
            SchoolBenefitSettings.objects.get_or_create(
                school=school,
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

            schools_count += 1

            classes_start = 6
            for c_idx, class_name in enumerate(excel_classes):
                class_lvl = class_map.get(class_name)
                if not class_lvl:
                    continue

                start_col = classes_start + c_idx * 4
                if start_col + 3 >= len(row):
                    continue

                boys_oebc_raw = row.iloc[start_col]
                boys_sc_raw = row.iloc[start_col + 1]
                girls_oebc_raw = row.iloc[start_col + 2]
                girls_sc_raw = row.iloc[start_col + 3]

                def to_int(val):
                    try:
                        if pd.isna(val) or str(val).strip() == '' or str(val).strip().lower() == 'nan':
                            return 0
                        return int(float(val))
                    except ValueError:
                        return 0

                boys_oebc = to_int(boys_oebc_raw)
                boys_sc = to_int(boys_sc_raw)
                girls_oebc = to_int(girls_oebc_raw)
                girls_sc = to_int(girls_sc_raw)

                boys_count = boys_oebc + boys_sc
                girls_count = girls_oebc + girls_sc

                if boys_count > 0 or girls_count > 0:
                    student_count, _ = StudentCount.objects.get_or_create(
                        school=school,
                        class_level=class_lvl,
                        academic_year=active_year,
                        defaults={
                            'boys_count': boys_count,
                            'girls_count': girls_count
                        }
                    )
                    SchoolCurriculum.objects.get_or_create(
                        school=school,
                        class_level=class_lvl,
                        defaults={'curriculum': 'NCERT' if school.school_type == 'GOVT' else 'SAMACHEER'}
                    )

                    if boys_oebc > 0 or girls_oebc > 0:
                        CasteStudentCount.objects.create(
                            student_count=student_count,
                            caste_category=obc_caste,
                            boys_count=boys_oebc,
                            girls_count=girls_oebc
                        )

                    if boys_sc > 0 or girls_sc > 0:
                        CasteStudentCount.objects.create(
                            student_count=student_count,
                            caste_category=sc_caste,
                            boys_count=boys_sc,
                            girls_count=girls_sc
                        )

                    student_rows_count += 1

    return {
        "schools_count": schools_count,
        "student_counts_count": student_rows_count
    }
