from django.core.management.base import BaseCommand
from pathlib import Path
import re
from dms_api.models import (
    Status, Gender, ClassLevel, CasteCategory, UniformItem,
    UniformConfiguration, UniformConfigurationItem, TailoringCost,
    Textbook, TextbookDistribution, Region, Zone, School, StudentCount,
    CasteStudentCount, AcademicYear, UniformRequirement, TextbookRequirement,
    ClothStock, Tailor, TailoringAssignment, UserRole, UniformDistribution,
    SchoolCurriculum, NotebookItem, NotebookConfiguration, NotebookConfigurationItem, NotebookDistribution, NotebookRequirement, SchoolBenefitSettings, BenefitClassConfiguration
)
from django.contrib.auth.models import User
from django.db import transaction

class Command(BaseCommand):
    help = 'Seeds the database with dynamic choices and configuration defaults'

    def handle(self, *args, **options):
        self.stdout.write('Seeding database...')
        
        self.stdout.write('Clearing existing school, student count, textbook and uniform config data...')
        with transaction.atomic(using='default'):
            School.objects.all().delete()
            Zone.objects.all().delete()
            Region.objects.all().delete()
            Textbook.objects.all().delete()
            UniformItem.objects.all().delete()
            UniformConfiguration.objects.all().delete()
            TailoringCost.objects.all().delete()
            AcademicYear.objects.all().delete()
            UniformRequirement.objects.all().delete()
            TextbookRequirement.objects.all().delete()
            ClothStock.objects.all().delete()
            Tailor.objects.all().delete()
            TailoringAssignment.objects.all().delete()
            SchoolCurriculum.objects.all().delete()
            NotebookItem.objects.all().delete()
            NotebookConfiguration.objects.all().delete()
            NotebookDistribution.objects.all().delete()
            NotebookRequirement.objects.all().delete()
            SchoolBenefitSettings.objects.all().delete()
            BenefitClassConfiguration.objects.all().delete()
            UniformDistribution.objects.all().delete()

        with transaction.atomic(using='students'):
            CasteStudentCount.objects.all().delete()
            StudentCount.objects.all().delete()

        # 1. Seed Academic Years
        with transaction.atomic(using='default'):
            academic_year, _ = AcademicYear.objects.get_or_create(
                name='2026-27',
                defaults={
                    'start_date': '2026-06-01',
                    'end_date': '2027-05-31',
                    'is_active': True
                }
            )
        self.stdout.write('- Academic year seeded.')

        # 2. Seed Statuses
        with transaction.atomic(using='default'):
            active_status, _ = Status.objects.get_or_create(name='Active')
            inactive_status, _ = Status.objects.get_or_create(name='Inactive')
        self.stdout.write('- Statuses seeded.')

        # 3. Seed Genders
        with transaction.atomic(using='default'):
            boys_gender, _ = Gender.objects.get_or_create(name='Boys')
            girls_gender, _ = Gender.objects.get_or_create(name='Girls')
            both_gender, _ = Gender.objects.get_or_create(name='Both')
        self.stdout.write('- Genders seeded.')

        # 4. Seed Class Levels
        with transaction.atomic(using='default'):
            classes = [
                ('LKG', 'LKG', 1),
                ('UKG', 'UKG', 2),
                *[(f'Class {i}', f'CLASS-{i}', i + 2) for i in range(1, 13)]
            ]
            class_map = {}
            for name, code, order in classes:
                class_lvl, _ = ClassLevel.objects.get_or_create(
                    name=name,
                    defaults={'code': code, 'order': order}
                )
                class_map[name] = class_lvl
        self.stdout.write('- Class levels seeded.')

        # 5. Seed Caste Categories
        with transaction.atomic(using='students'):
            CasteCategory.objects.get_or_create(name='SC')
            CasteCategory.objects.get_or_create(name='OBC')
        self.stdout.write('- Caste categories seeded.')

        # 6. Seed Uniform Items
        with transaction.atomic(using='default'):
            items_definitions = [
                ('Shirt', both_gender),
                ('Pant', boys_gender),
                ('Skirt', girls_gender),
                ('Chudi Pant', girls_gender),
                ('Overcoat', girls_gender)
            ]
            item_map = {}
            for name, gender in items_definitions:
                item_obj, _ = UniformItem.objects.get_or_create(
                    name=name,
                    defaults={
                        'gender_type': gender,
                        'status': active_status
                    }
                )
                item_map[name] = item_obj
        self.stdout.write('- Uniform items seeded.')

        # 7. Seed Uniform Configurations and Tailoring Costs
        self.stdout.write('- Seeding default Configurations & Tailoring Costs...')
        with transaction.atomic(using='default'):
            for class_name, class_lvl in class_map.items():
                # Setup configurations
                boys_config, _ = UniformConfiguration.objects.get_or_create(class_level=class_lvl, gender=boys_gender)
                girls_config, _ = UniformConfiguration.objects.get_or_create(class_level=class_lvl, gender=girls_gender)

                # Determine specs based on Class Level
                if class_name in ['LKG', 'UKG']:
                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Shirt'], meter=1.00)
                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Pant'], meter=0.50)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Shirt'], academic_year=academic_year, cost=150.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Pant'], academic_year=academic_year, cost=150.00)

                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Shirt'], meter=1.00)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Skirt'], meter=1.10)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Shirt'], academic_year=academic_year, cost=150.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Skirt'], academic_year=academic_year, cost=150.00)

                elif class_name in ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5']:
                    if class_name == 'Class 1':
                        b_shirt_m, b_pant_m = 1.00, 0.50
                        g_shirt_m, g_skirt_m = 1.00, 1.25
                    elif class_name == 'Class 2':
                        b_shirt_m, b_pant_m = 1.25, 0.60
                        g_shirt_m, g_skirt_m = 1.25, 1.25
                    elif class_name == 'Class 3':
                        b_shirt_m, b_pant_m = 1.25, 0.60
                        g_shirt_m, g_skirt_m = 1.30, 1.25
                    elif class_name == 'Class 4':
                        b_shirt_m, b_pant_m = 1.25, 0.60
                        g_shirt_m, g_skirt_m = 1.40, 1.35
                    else: # Class 5
                        b_shirt_m, b_pant_m = 1.50, 0.60
                        g_shirt_m, g_skirt_m = 1.45, 1.35

                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Shirt'], meter=b_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Pant'], meter=b_pant_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Shirt'], academic_year=academic_year, cost=150.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Pant'], academic_year=academic_year, cost=150.00)

                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Shirt'], meter=g_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Skirt'], meter=g_skirt_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Shirt'], academic_year=academic_year, cost=150.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Skirt'], academic_year=academic_year, cost=150.00)

                elif class_name in ['Class 6', 'Class 7', 'Class 8']:
                    b_shirt_m = 1.60
                    b_pant_m = 0.80
                    g_shirt_m = 1.80
                    g_chudi_m = 1.80
                    g_over_m = 0.90

                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Shirt'], meter=b_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Pant'], meter=b_pant_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Shirt'], academic_year=academic_year, cost=200.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Pant'], academic_year=academic_year, cost=200.00)

                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Shirt'], meter=g_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Chudi Pant'], meter=g_chudi_m)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Overcoat'], meter=g_over_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Shirt'], academic_year=academic_year, cost=250.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Chudi Pant'], academic_year=academic_year, cost=250.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Overcoat'], academic_year=academic_year, cost=200.00)

                else:
                    b_shirt_m = 2.25
                    b_pant_m = 1.20
                    g_shirt_m = 2.10
                    g_chudi_m = 2.10
                    g_over_m = 1.00

                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Shirt'], meter=b_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=boys_config, item=item_map['Pant'], meter=b_pant_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Shirt'], academic_year=academic_year, cost=300.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=boys_gender, item=item_map['Pant'], academic_year=academic_year, cost=300.00)

                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Shirt'], meter=g_shirt_m)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Chudi Pant'], meter=g_chudi_m)
                    UniformConfigurationItem.objects.create(configuration=girls_config, item=item_map['Overcoat'], meter=g_over_m)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Shirt'], academic_year=academic_year, cost=250.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Chudi Pant'], academic_year=academic_year, cost=250.00)
                    TailoringCost.objects.create(class_level=class_lvl, gender=girls_gender, item=item_map['Overcoat'], academic_year=academic_year, cost=200.00)

        # 8. Seed Textbooks
        self.stdout.write('- Seeding default Textbooks...')
        with transaction.atomic(using='default'):
            ncert_seeded_from_resource = self.seed_ncert_books_from_resource(class_map, active_status)
            for name, class_lvl in class_map.items():
                if not ncert_seeded_from_resource:
                    Textbook.objects.get_or_create(
                        code=f"TB-{class_lvl.code}-ENG-NCERT",
                        defaults={
                            'name': f"{name} English Reader (NCERT)",
                            'class_level': class_lvl,
                            'subject': 'English',
                            'medium': 'English',
                            'curriculum': 'NCERT',
                            'status': active_status
                        }
                    )
                    Textbook.objects.get_or_create(
                        code=f"TB-{class_lvl.code}-MATH-NCERT",
                        defaults={
                            'name': f"{name} Mathematics (NCERT)",
                            'class_level': class_lvl,
                            'subject': 'Mathematics',
                            'medium': 'English',
                            'curriculum': 'NCERT',
                            'status': active_status
                        }
                    )
                # Samacheer Syllabus
                Textbook.objects.get_or_create(
                    code=f"TB-{class_lvl.code}-ENG-SAMA",
                    defaults={
                        'name': f"{name} English Reader (Samacheer)",
                        'class_level': class_lvl,
                        'subject': 'English',
                        'medium': 'English',
                        'curriculum': 'Samacheer',
                        'status': active_status,
                        'total_stock': 5000
                    }
                )
                Textbook.objects.get_or_create(
                    code=f"TB-{class_lvl.code}-MATH-SAMA",
                    defaults={
                        'name': f"{name} Mathematics (Samacheer)",
                        'class_level': class_lvl,
                        'subject': 'Mathematics',
                        'medium': 'English',
                        'curriculum': 'Samacheer',
                        'status': active_status,
                        'total_stock': 5000
                    }
                )

        # 8b. Seed Notebook Items and Notebook Configurations
        self.stdout.write('- Seeding default Notebooks & Configurations...')
        self.seed_notebooks_and_configurations(active_status, class_map, boys_gender, girls_gender)

        # 9. Seed Schools and Student Counts
        self.stdout.write('- Seeding schools and student counts from resource sheets...')
        self.seed_schools_and_students(active_status, academic_year)

        # 10. Seed Cloth Inventory (Default Stocks)
        self.stdout.write('- Seeding default Cloth Stocks...')
        import datetime
        with transaction.atomic(using='default'):
            for name, item_obj in item_map.items():
                ClothStock.objects.get_or_create(
                    item=item_obj,
                    defaults={
                        'available_meter': 25000.00,
                        'received_date': datetime.date(2026, 4, 1)
                    }
                )

        # 11. Seed Tailors
        self.stdout.write('- Seeding default Tailors...')
        with transaction.atomic(using='default'):
            tailor1, _ = Tailor.objects.get_or_create(
                name='Pondicherry Apex Tailoring Society',
                defaults={
                    'mobile': '9876543210',
                    'address': 'Industrial Estate, Thattanchavady, Puducherry'
                }
            )
            tailor2, _ = Tailor.objects.get_or_create(
                name='Karaikal Women Tailoring Co-op',
                defaults={
                    'mobile': '9876543211',
                    'address': 'Main Road, Karaikal'
                }
            )

        # 11b. Seed Benefit Class Configurations
        self.stdout.write('- Seeding default Benefit Class Configurations...')
        with transaction.atomic(using='default'):
            for class_lvl in class_map.values():
                for benefit_type in ['UNIFORM', 'TEXTBOOK', 'NOTEBOOK']:
                    BenefitClassConfiguration.objects.get_or_create(
                        academic_year=academic_year,
                        benefit_type=benefit_type,
                        class_level=class_lvl,
                        defaults={'enabled': True}
                    )

        # 12. Pre-calculate Requirements
        self.stdout.write('- Pre-calculating Requirements cache tables...')
        self.populate_requirements(academic_year)

        self.stdout.write(self.style.SUCCESS('Database seeding completed successfully!'))

    def seed_ncert_books_from_resource(self, class_map, active_status):
        resource_file = Path(__file__).resolve().parents[4] / 'resource' / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
        if not resource_file.exists():
            return False

        try:
            import pandas as pd
        except ImportError:
            self.stdout.write(self.style.WARNING('- pandas is unavailable; using fallback NCERT seed data.'))
            return False

        roman_to_class = {
            'I': 'Class 1',
            'II': 'Class 2',
            'III': 'Class 3',
            'IV': 'Class 4',
            'V': 'Class 5',
            'VI': 'Class 6',
            'VII': 'Class 7',
            'VIII': 'Class 8',
            'IX': 'Class 9',
            'X': 'Class 10',
            'XI': 'Class 11',
            'XII': 'Class 12',
        }

        # Parse stocks and rates from requirement sheets
        stocks_dict = {}
        try:
            xl = pd.ExcelFile(resource_file)
            
            # Parse Subject wise requirement (I to X)
            if 'Subject wise requirement' in xl.sheet_names:
                df_i_x = xl.parse('Subject wise requirement')
                current_class = None
                for idx, row in df_i_x.iterrows():
                    if idx < 3:
                        continue
                    std_val = row.iloc[0]
                    sub_val = row.iloc[1]
                    rate_val = row.iloc[2]
                    copies_val = row.iloc[19]
                    if pd.notna(std_val):
                        current_class = roman_to_class.get(str(std_val).strip().upper())
                    if not current_class or pd.isna(sub_val):
                        continue
                    book_name_key = str(sub_val).strip().lower()
                    try:
                        copies = int(float(copies_val)) if pd.notna(copies_val) else 0
                    except ValueError:
                        copies = 0
                    try:
                        rate = float(rate_val) if pd.notna(rate_val) else 0.00
                    except ValueError:
                        rate = 0.00
                    stocks_dict[(current_class, book_name_key)] = {'copies': copies, 'rate': rate}

            # Parse XI & XII
            if 'XI & XII' in xl.sheet_names:
                df_xi_xii = xl.parse('XI & XII')
                current_class = None
                for idx, row in df_xi_xii.iterrows():
                    if idx < 3:
                        continue
                    std_val = row.iloc[0]
                    sub_val = row.iloc[2]
                    rate_val = row.iloc[3]
                    copies_val = row.iloc[28]
                    if pd.notna(std_val):
                        current_class = roman_to_class.get(str(std_val).strip().upper())
                    if not current_class or pd.isna(sub_val):
                        continue
                    book_name_key = str(sub_val).strip().lower()
                    try:
                        copies = int(float(copies_val)) if pd.notna(copies_val) else 0
                    except ValueError:
                        copies = 0
                    try:
                        rate = float(rate_val) if pd.notna(rate_val) else 0.00
                    except ValueError:
                        rate = 0.00
                    stocks_dict[(current_class, book_name_key)] = {'copies': copies, 'rate': rate}
        except Exception as e:
            self.stdout.write(self.style.WARNING(f'- Error reading textbook stocks: {e}'))

        df = pd.read_excel(resource_file, sheet_name='STDWISE BOOKS')
        df.columns = [str(col).strip() for col in df.columns]
        current_class = None
        created_or_found = 0

        for _, row in df.iterrows():
            raw_std = row.get('Std')
            raw_subject = row.get('Name of the Subject')
            if pd.notna(raw_std):
                current_class = roman_to_class.get(str(raw_std).strip().upper())
            if not current_class or pd.isna(raw_subject):
                continue

            book_name = str(raw_subject).strip()
            if not book_name or book_name.lower() == 'nan':
                continue

            class_lvl = class_map.get(current_class)
            if not class_lvl:
                continue

            subject = book_name.split('-')[0].title()
            slug = re.sub(r'[^A-Z0-9]+', '-', book_name.upper()).strip('-')[:24]
            code = f"NCERT-{class_lvl.code}-{slug}"

            # Stock and rate lookup
            book_name_lower = book_name.lower().strip()
            matched_info = stocks_dict.get((current_class, book_name_lower))
            if not matched_info:
                for (c, b), info in stocks_dict.items():
                    if c == current_class and (b in book_name_lower or book_name_lower in b):
                        matched_info = info
                        break

            if matched_info:
                total_stock = matched_info['copies']
                rate = matched_info['rate']
            else:
                total_stock = 5000
                rate = 80.00

            if not rate or rate <= 0:
                rate = 80.00

            Textbook.objects.get_or_create(
                code=code,
                defaults={
                    'name': book_name,
                    'class_level': class_lvl,
                    'subject': subject,
                    'medium': 'English',
                    'curriculum': 'NCERT',
                    'status': active_status,
                    'total_stock': total_stock,
                    'rate': rate
                }
            )
            created_or_found += 1

        self.stdout.write(f'- NCERT textbooks seeded from resource workbook: {created_or_found} rows.')
        return created_or_found > 0

    def seed_schools_and_students(self, active_status, academic_year):
        resource_file = Path(__file__).resolve().parents[4] / 'resource' / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx'
        if not resource_file.exists():
            self.stdout.write(self.style.WARNING(f'- Resource workbook {resource_file} not found!'))
            return

        try:
            import pandas as pd
        except ImportError:
            self.stdout.write(self.style.WARNING('- pandas is unavailable; cannot seed school student counts.'))
            return

        xl = pd.ExcelFile(resource_file)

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

        regions_map = {}
        with transaction.atomic(using='default'):
            for r_name, r_code in [('Puducherry', 'PDY'), ('Karaikal', 'KKL'), ('Mahe', 'MAHE'), ('Yanam', 'YANAM')]:
                reg, _ = Region.objects.get_or_create(
                    code=r_code,
                    defaults={'name': r_name, 'status': active_status}
                )
                regions_map[r_name.lower()] = reg

        for sheet_name, r_name, mgmt_type in sheets_to_process:
            if sheet_name not in xl.sheet_names:
                self.stdout.write(self.style.WARNING(f'- Sheet {sheet_name} not found in Excel file.'))
                continue

            df = xl.parse(sheet_name)
            region = regions_map[r_name.lower()]

            schools_count = 0
            student_rows_count = 0

            # Process sheet in transactions to speed up
            with transaction.atomic(using='default'):
                with transaction.atomic(using='students'):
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

                        sheet_slug = re.sub(r'[^A-Z0-9]+', '-', sheet_name.upper()).strip('-')
                        try:
                            sl_num = int(float(sl_no))
                        except ValueError:
                            sl_num = idx
                        school_code = f"SCH-{sheet_slug}-{sl_num}"

                        school, _ = School.objects.get_or_create(
                            udise_code=school_code,
                            defaults={
                                'name': school_name,
                                'zone': zone,
                                'school_type': 'AIDED' if mgmt_type == 'Aided' else 'GOVT',
                                'contact_person': head_name,
                                'mobile_number': mobile
                            }
                        )
                        lkg = ClassLevel.objects.filter(name='LKG').first()
                        c12 = ClassLevel.objects.filter(name='Class 12').first()
                        c7 = ClassLevel.objects.filter(name='Class 7').first()
                        c8 = ClassLevel.objects.filter(name='Class 8').first()
                        is_govt = school.school_type == 'GOVT'
                        SchoolBenefitSettings.objects.get_or_create(
                            school=school,
                            defaults={
                                'uniform_enabled': True,
                                'textbook_enabled': True,
                                'notebook_enabled': True,
                                'ncert_enabled': is_govt,
                                'samacheer_enabled': True, # All schools have some samacheer
                                'ncert_start_class': lkg if is_govt else None,
                                'ncert_end_class': c7 if is_govt else None,
                                'samacheer_start_class': c8 if is_govt else lkg,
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
                                    academic_year=academic_year,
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

            self.stdout.write(f"- Sheet '{sheet_name}': Seeded {schools_count} schools and {student_rows_count} class student counts.")

    def populate_requirements(self, academic_year):
        boys_gender = Gender.objects.get(name='Boys')
        girls_gender = Gender.objects.get(name='Girls')

        # Cache config configurations and costs to avoid thousands of queries
        boys_configs = {
            c.class_level_id: list(UniformConfigurationItem.objects.filter(configuration=c))
            for c in UniformConfiguration.objects.filter(gender=boys_gender)
        }
        girls_configs = {
            c.class_level_id: list(UniformConfigurationItem.objects.filter(configuration=c))
            for c in UniformConfiguration.objects.filter(gender=girls_gender)
        }
        
        costs_dict = {}
        for tc in TailoringCost.objects.filter(academic_year=academic_year):
            costs_dict[(tc.class_level_id, tc.gender_id, tc.item_id)] = float(tc.cost)

        tbs_dict = {}
        for tb in Textbook.objects.all():
            tbs_dict.setdefault(tb.class_level_id, []).append(tb)

        # Pre-fetch notebook configs
        nb_configs = {}
        for nbc in NotebookConfiguration.objects.all():
            items = NotebookConfigurationItem.objects.filter(configuration=nbc)
            nb_configs[(nbc.curriculum, nbc.class_level_id, nbc.gender_id)] = [
                (item.notebook_item_id, item.quantity) for item in items
            ]

        # Get school curriculums map
        school_curriculums = {
            (scurr.school_id, scurr.class_level_id): scurr.curriculum
            for scurr in SchoolCurriculum.objects.all()
        }

        # Pre-fetch schools to avoid select_related cross-database join constraint in SQLite
        schools_dict = {s.id: s for s in School.objects.all()}

        uniform_reqs_to_create = {}
        textbook_reqs_to_create = []
        notebook_reqs_to_create = {}

        for sc in StudentCount.objects.filter(is_deleted=False):
            # Boys Uniform Requirements
            if sc.boys_count > 0:
                config_items = boys_configs.get(sc.class_level_id, [])
                for config_item in config_items:
                    item = config_item.item
                    required_meter = sc.boys_count * float(config_item.meter)
                    item_cost = costs_dict.get((sc.class_level_id, boys_gender.id, item.id), 150.00)
                    tailoring_cost = sc.boys_count * item_cost

                    key = (sc.school_id, item.id)
                    if key not in uniform_reqs_to_create:
                        uniform_reqs_to_create[key] = {
                            'required_meter': 0.0,
                            'tailoring_cost': 0.0
                        }
                    uniform_reqs_to_create[key]['required_meter'] += required_meter
                    uniform_reqs_to_create[key]['tailoring_cost'] += tailoring_cost

            # Girls Uniform Requirements
            if sc.girls_count > 0:
                config_items = girls_configs.get(sc.class_level_id, [])
                for config_item in config_items:
                    item = config_item.item
                    required_meter = sc.girls_count * float(config_item.meter)
                    item_cost = costs_dict.get((sc.class_level_id, girls_gender.id, item.id), 150.00)
                    tailoring_cost = sc.girls_count * item_cost

                    key = (sc.school_id, item.id)
                    if key not in uniform_reqs_to_create:
                        uniform_reqs_to_create[key] = {
                            'required_meter': 0.0,
                            'tailoring_cost': 0.0
                        }
                    uniform_reqs_to_create[key]['required_meter'] += required_meter
                    uniform_reqs_to_create[key]['tailoring_cost'] += tailoring_cost

            # Textbook Requirements
            tbs = tbs_dict.get(sc.class_level_id, [])
            total_students = sc.boys_count + sc.girls_count
            for tb in tbs:
                textbook_reqs_to_create.append(
                    TextbookRequirement(
                        school_id=sc.school_id,
                        textbook_id=tb.id,
                        academic_year=academic_year,
                        required_quantity=total_students,
                        distributed_quantity=0,
                        cost=total_students * float(tb.rate or 0.00)
                    )
                )

            # Notebook Requirements
            curriculum = school_curriculums.get((sc.school_id, sc.class_level_id))
            if not curriculum:
                sch = schools_dict.get(sc.school_id)
                sch_type = sch.school_type if sch else 'GOVT'
                curriculum = 'NCERT' if sch_type == 'GOVT' else 'SAMACHEER'

            # Boys Notebook
            if sc.boys_count > 0:
                nb_items = nb_configs.get((curriculum, sc.class_level_id, boys_gender.id), [])
                for nb_item_id, qty in nb_items:
                    key = (sc.school_id, nb_item_id)
                    notebook_reqs_to_create.setdefault(key, 0)
                    notebook_reqs_to_create[key] += sc.boys_count * qty

            # Girls Notebook
            if sc.girls_count > 0:
                nb_items = nb_configs.get((curriculum, sc.class_level_id, girls_gender.id), [])
                for nb_item_id, qty in nb_items:
                    key = (sc.school_id, nb_item_id)
                    notebook_reqs_to_create.setdefault(key, 0)
                    notebook_reqs_to_create[key] += sc.girls_count * qty

        # Bulk create everything inside a transaction
        with transaction.atomic(using='default'):
            bulk_uniform = [
                UniformRequirement(
                    school_id=school_id,
                    item_id=item_id,
                    academic_year=academic_year,
                    required_meter=val['required_meter'],
                    tailoring_cost=val['tailoring_cost']
                )
                for (school_id, item_id), val in uniform_reqs_to_create.items()
            ]
            bulk_notebook = [
                NotebookRequirement(
                    school_id=school_id,
                    notebook_item_id=notebook_item_id,
                    academic_year=academic_year,
                    required_quantity=qty,
                    distributed_quantity=0
                )
                for (school_id, notebook_item_id), qty in notebook_reqs_to_create.items()
            ]
            UniformRequirement.objects.bulk_create(bulk_uniform, batch_size=500)
            TextbookRequirement.objects.bulk_create(textbook_reqs_to_create, batch_size=500)
            NotebookRequirement.objects.bulk_create(bulk_notebook, batch_size=500)
        
        self.stdout.write(f"- Pre-calculated requirements: seeded {len(bulk_uniform)} uniform requirements, {len(textbook_reqs_to_create)} textbook requirements and {len(bulk_notebook)} notebook requirements.")

    def seed_notebooks_and_configurations(self, active_status, class_map, boys_gender, girls_gender):
        with transaction.atomic(using='default'):
            # 1. Create Notebook Items
            notebook_items = [
                '80 Pages Rule',
                '80 Pages Unruled',
                '120 Pages Rule',
                '120 Pages Unruled',
                'Drawing Book'
            ]
            nb_item_map = {}
            for name in notebook_items:
                item, _ = NotebookItem.objects.get_or_create(
                    name=name,
                    defaults={'status': active_status}
                )
                nb_item_map[name] = item

            # 2. Setup Notebook Configurations for NCERT and SAMACHEER
            for curriculum in ['NCERT', 'SAMACHEER']:
                for name, class_lvl in class_map.items():
                    # For LKG / UKG
                    if name in ['LKG', 'UKG']:
                        items_config = [
                            ('80 Pages Rule', 2),
                            ('Drawing Book', 1)
                        ]
                    # For Class 1 to 5
                    elif name in [f'Class {i}' for i in range(1, 6)]:
                        items_config = [
                            ('120 Pages Rule', 4),
                            ('80 Pages Unruled', 2)
                        ]
                    # For Class 6 to 10
                    elif name in [f'Class {i}' for i in range(6, 11)]:
                        items_config = [
                            ('120 Pages Rule', 6),
                            ('120 Pages Unruled', 4)
                        ]
                    # For Class 11 & 12
                    else:
                        items_config = [
                            ('120 Pages Rule', 8),
                            ('120 Pages Unruled', 6)
                        ]

                    for gender in [boys_gender, girls_gender]:
                        config, _ = NotebookConfiguration.objects.get_or_create(
                            curriculum=curriculum,
                            class_level=class_lvl,
                            gender=gender
                        )
                        # Re-create config items
                        NotebookConfigurationItem.objects.filter(configuration=config).delete()
                        for nb_name, qty in items_config:
                            NotebookConfigurationItem.objects.create(
                                configuration=config,
                                notebook_item=nb_item_map[nb_name],
                                quantity=qty
                            )
