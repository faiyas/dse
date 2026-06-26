"""
Resource Data Validation Script
Compares database records with government resource Excel files
"""

import os
import sys
import django
import pandas as pd
from pathlib import Path
from collections import defaultdict

if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8')
if hasattr(sys.stderr, 'reconfigure'):
    sys.stderr.reconfigure(encoding='utf-8')

# Setup Django environment
sys.path.append(str(Path(__file__).resolve().parent))
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'backend.settings')
django.setup()

from django.db.models import Count
from dms_api.models import (
    ClassLevel, Region, Zone, School, Textbook, StudentCount
)


class ResourceValidator:
    def __init__(self):
        self.resource_dir = Path(__file__).resolve().parent.parent / 'resource'
        self.ncert_file = self.resource_dir / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
        self.uniform_file = self.resource_dir / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx'
        self.validation_results = {
            'class_levels': {},
            'regions': {},
            'zones': {},
            'schools': {},
            'textbooks': {},
            'student_counts': {}
        }
    
    def validate_class_levels(self):
        """Validate class levels from database against expected values"""
        print("\n" + "="*60)
        print("VALIDATING CLASS LEVELS")
        print("="*60)
        
        # Expected class levels from resource files
        expected_classes = [
            'LKG', 'UKG', 'Class 1', 'Class 2', 'Class 3', 'Class 4',
            'Class 5', 'Class 6', 'Class 7', 'Class 8', 'Class 9',
            'Class 10', 'Class 11', 'Class 12'
        ]
        
        # Get database class levels
        db_classes = list(ClassLevel.objects.all().order_by('order').values_list('name', flat=True))
        
        print(f"\nExpected: {len(expected_classes)} class levels")
        print(f"Database: {len(db_classes)} class levels")
        
        # Check for missing classes
        db_set = set(db_classes)
        expected_set = set(expected_classes)
        
        missing = expected_set - db_set
        extra = db_set - expected_set
        
        if missing:
            print(f"\n⚠️  Missing from database: {missing}")
        
        if extra:
            print(f"\n⚠️  Extra in database (not in resource): {extra}")
        
        if not missing and not extra:
            print("\n✅ Class levels match perfectly!")
        
        self.validation_results['class_levels'] = {
            'expected_count': len(expected_classes),
            'database_count': len(db_classes),
            'missing': list(missing),
            'extra': list(extra)
        }
    
    def validate_regions(self):
        """Extract and validate regions from resource files"""
        print("\n" + "="*60)
        print("VALIDATING REGIONS")
        print("="*60)
        
        # Database regions
        db_regions = list(Region.objects.all().values_list('name', 'code'))
        
        print(f"\nDatabase has {len(db_regions)} regions:")
        for name, code in db_regions:
            print(f"  - {name} ({code})")
        
        # Extract regions from resource files
        print("\n📁 Analyzing resource files for region information...")
        
        # Look for region-specific sheets in uniform file
        if self.uniform_file.exists():
            xls = pd.ExcelFile(self.uniform_file)
            print(f"\nUniform file sheets: {xls.sheet_names}")
            
            # Sheets like 'Pondy-Req.', 'Karaikal-Req.', 'Mahe-Req. ', 'Yanam- Req.'
            region_sheets = [s for s in xls.sheet_names if 'Req.' in s or 'Req' in s]
            print(f"\nDetected region requirement sheets: {region_sheets}")
        
        self.validation_results['regions'] = {
            'database_count': len(db_regions),
            'database_regions': [{'name': n, 'code': c} for n, c in db_regions]
        }
    
    def validate_zones(self):
        """Extract and validate zones from NCERT file"""
        print("\n" + "="*60)
        print("VALIDATING ZONES")
        print("="*60)
        
        # Database zones
        db_zones = list(Zone.objects.select_related('region').values_list(
            'name', 'code', 'region__name'
        ))
        
        print(f"\nDatabase has {len(db_zones)} zones:")
        for name, code, region in db_zones:
            print(f"  - {name} ({code}) → Region: {region}")
        
        # Extract zones from NCERT file
        if self.ncert_file.exists():
            try:
                # FSS Strength sheet has zone information
                df = pd.read_excel(self.ncert_file, sheet_name='FSS Strength ')
                
                print("\n📁 Analyzing NCERT file for zone information...")
                print(f"Sheet columns: {df.columns.tolist()[:5]}")  # First 5 columns
                
                # Look for zone names in first column
                zone_indicators = ['Zone - I', 'Zone II', 'Zone - III', 'Zone  IV', 'Zone  V', 'JD', 'CEO']
                detected_zones = []
                
                for col in df.columns[:3]:  # Check first 3 columns
                    for idx, val in df[col].items():
                        if pd.notna(val):
                            val_str = str(val).strip()
                            if any(z.lower() in val_str.lower() for z in zone_indicators):
                                detected_zones.append(val_str)
                
                if detected_zones:
                    print(f"\n✅ Detected zones in resource file: {set(detected_zones)}")
                else:
                    print("\n⚠️  Could not automatically detect zones from resource file")
                
            except Exception as e:
                print(f"\n⚠️  Error reading NCERT file: {e}")
        
        self.validation_results['zones'] = {
            'database_count': len(db_zones),
            'database_zones': [{'name': n, 'code': c, 'region': r} for n, c, r in db_zones]
        }
    
    def validate_schools(self):
        """Validate schools data"""
        print("\n" + "="*60)
        print("VALIDATING SCHOOLS")
        print("="*60)
        
        # Database schools
        db_schools_count = School.objects.count()
        schools_by_zone = School.objects.select_related('zone').values(
            'zone__name'
        ).annotate(count=django.db.models.Count('id'))
        
        print(f"\nDatabase has {db_schools_count} schools")
        print("\nSchools per zone:")
        for item in schools_by_zone:
            print(f"  - {item['zone__name']}: {item['count']} schools")
        
        # Check for schools without proper codes
        schools_no_code = School.objects.filter(udise_code__isnull=True) | School.objects.filter(udise_code='')
        if schools_no_code.exists():
            print(f"\n⚠️  {schools_no_code.count()} schools missing codes!")
        
        # Check for duplicate codes
        from django.db.models import Count
        duplicate_codes = School.objects.values('udise_code').annotate(
            count=Count('udise_code')
        ).filter(count__gt=1)
        
        if duplicate_codes.exists():
            print(f"\n⚠️  {duplicate_codes.count()} duplicate school codes found!")
            for dup in duplicate_codes:
                print(f"    Code '{dup['udise_code']}' appears {dup['count']} times")
        
        self.validation_results['schools'] = {
            'total_count': db_schools_count,
            'by_zone': list(schools_by_zone),
            'missing_codes': schools_no_code.count(),
            'duplicate_codes': duplicate_codes.count()
        }
    
    def validate_textbooks(self):
        """Validate textbooks against NCERT resource file"""
        print("\n" + "="*60)
        print("VALIDATING TEXTBOOKS")
        print("="*60)
        
        # Database textbooks
        ncert_books = Textbook.objects.filter(curriculum__iexact='NCERT')
        samacheer_books = Textbook.objects.filter(curriculum__iexact='Samacheer')
        
        print(f"\nDatabase has:")
        print(f"  - NCERT books: {ncert_books.count()}")
        print(f"  - Samacheer books: {samacheer_books.count()}")
        print(f"  - Total: {Textbook.objects.count()}")
        
        # Books by class level
        books_by_class = Textbook.objects.values(
            'class_level__name', 'curriculum'
        ).annotate(count=Count('id')).order_by('class_level__order', 'curriculum')
        
        print("\nBooks per class level:")
        for item in books_by_class:
            print(f"  - {item['class_level__name']} ({item['curriculum']}): {item['count']} books")
        
        # Check for books without proper codes
        books_no_code = Textbook.objects.filter(code__isnull=True) | Textbook.objects.filter(code='')
        if books_no_code.exists():
            print(f"\n⚠️  {books_no_code.count()} books missing codes!")
        
        # Check for duplicate codes
        duplicate_codes = Textbook.objects.values('code').annotate(
            count=Count('code')
        ).filter(count__gt=1)
        
        if duplicate_codes.exists():
            print(f"\n⚠️  {duplicate_codes.count()} duplicate book codes found!")
        
        # Analyze NCERT resource file
        if self.ncert_file.exists():
            try:
                print("\n📁 Analyzing NCERT resource file...")
                xls = pd.ExcelFile(self.ncert_file)
                
                # Look at STDWISE BOOKS sheet
                if 'STDWISE BOOKS' in xls.sheet_names:
                    df = pd.read_excel(self.ncert_file, sheet_name='STDWISE BOOKS', nrows=20)
                    print(f"\nSTDWISE BOOKS sheet preview:")
                    print(df.head(10).to_string())
                
            except Exception as e:
                print(f"\n⚠️  Error reading NCERT file: {e}")
        
        self.validation_results['textbooks'] = {
            'ncert_count': ncert_books.count(),
            'samacheer_count': samacheer_books.count(),
            'by_class': list(books_by_class),
            'missing_codes': books_no_code.count(),
            'duplicate_codes': duplicate_codes.count()
        }
    
    def validate_student_counts(self):
        """Validate student count records"""
        print("\n" + "="*60)
        print("VALIDATING STUDENT COUNTS")
        print("="*60)
        
        # Database student counts
        total_counts = StudentCount.objects.count()
        
        print(f"\nDatabase has {total_counts} student count records")
        
        # Calculate total students
        from django.db.models import Sum
        totals = StudentCount.objects.aggregate(
            total_boys=Sum('boys_count'),
            total_girls=Sum('girls_count')
        )
        
        total_students = (totals['total_boys'] or 0) + (totals['total_girls'] or 0)
        
        print(f"\nTotal students across all records:")
        print(f"  - Boys: {totals['total_boys'] or 0:,}")
        print(f"  - Girls: {totals['total_girls'] or 0:,}")
        print(f"  - Total: {total_students:,}")
        
        # Students by class (avoiding cross-database join on SQLite)
        class_levels = {cl.id: cl for cl in ClassLevel.objects.all()}
        by_class_raw = StudentCount.objects.values('class_level_id').annotate(
            boys=Sum('boys_count'),
            girls=Sum('girls_count')
        )
        by_class = []
        for item in by_class_raw:
            cl = class_levels.get(item['class_level_id'])
            by_class.append({
                'class_level__name': cl.name if cl else f"Unknown ({item['class_level_id']})",
                'order': cl.order if cl else 999,
                'boys': item['boys'],
                'girls': item['girls']
            })
        by_class.sort(key=lambda x: x['order'])
        
        print("\nStudents per class level:")
        for item in by_class:
            total = (item['boys'] or 0) + (item['girls'] or 0)
            print(f"  - {item['class_level__name']}: {total:,} ({item['boys'] or 0:,} boys, {item['girls'] or 0:,} girls)")
        
        # Compare with resource file if available
        if self.ncert_file.exists():
            try:
                print("\n📁 Comparing with NCERT resource file...")
                df = pd.read_excel(self.ncert_file, sheet_name='FSS Strength ')
                
                # Extract student counts from resource
                # (This would need custom parsing based on actual file structure)
                print("Resource file analysis would require custom parsing based on file structure")
                
            except Exception as e:
                print(f"\n⚠️  Error reading NCERT file: {e}")
        
        self.validation_results['student_counts'] = {
            'record_count': total_counts,
            'total_students': total_students,
            'total_boys': totals['total_boys'] or 0,
            'total_girls': totals['total_girls'] or 0,
            'by_class': list(by_class)
        }
    
    def generate_report(self):
        """Generate comprehensive validation report"""
        print("\n" + "="*80)
        print("VALIDATION SUMMARY REPORT")
        print("="*80)
        
        import json
        
        # Save to JSON file
        report_path = Path(__file__).resolve().parent / 'validation_report.json'
        with open(report_path, 'w') as f:
            json.dump(self.validation_results, f, indent=2, default=str)
        
        print(f"\n✅ Detailed report saved to: {report_path}")
        
        # Print summary
        print("\n" + "-"*80)
        print("QUICK SUMMARY")
        print("-"*80)
        
        print(f"\n📊 Class Levels:")
        print(f"   Expected: {self.validation_results['class_levels']['expected_count']}")
        print(f"   Database: {self.validation_results['class_levels']['database_count']}")
        
        print(f"\n📍 Geographic Data:")
        print(f"   Regions: {self.validation_results['regions']['database_count']}")
        print(f"   Zones: {self.validation_results['zones']['database_count']}")
        print(f"   Schools: {self.validation_results['schools']['total_count']}")
        
        print(f"\n📚 Textbooks:")
        print(f"   NCERT: {self.validation_results['textbooks']['ncert_count']}")
        print(f"   Samacheer: {self.validation_results['textbooks']['samacheer_count']}")
        
        print(f"\n👨‍🎓 Student Data:")
        print(f"   Records: {self.validation_results['student_counts']['record_count']}")
        print(f"   Total Students: {self.validation_results['student_counts']['total_students']:,}")
        
        print("\n" + "="*80)
        print("RECOMMENDATIONS")
        print("="*80)
        
        recommendations = []
        
        if self.validation_results['class_levels']['missing']:
            recommendations.append("⚠️  Add missing class levels to database")
        
        if self.validation_results['schools']['missing_codes'] > 0:
            recommendations.append(f"⚠️  Fix {self.validation_results['schools']['missing_codes']} schools with missing codes")
        
        if self.validation_results['schools']['duplicate_codes'] > 0:
            recommendations.append(f"⚠️  Resolve {self.validation_results['schools']['duplicate_codes']} duplicate school codes")
        
        if self.validation_results['textbooks']['missing_codes'] > 0:
            recommendations.append(f"⚠️  Fix {self.validation_results['textbooks']['missing_codes']} textbooks with missing codes")
        
        if self.validation_results['textbooks']['duplicate_codes'] > 0:
            recommendations.append(f"⚠️  Resolve {self.validation_results['textbooks']['duplicate_codes']} duplicate textbook codes")
        
        if recommendations:
            for i, rec in enumerate(recommendations, 1):
                print(f"{i}. {rec}")
        else:
            print("\n✅ No critical issues found! Database appears to be in good shape.")
        
        print("\n" + "="*80)
        print("Next Steps:")
        print("="*80)
        print("\n1. Review validation_report.json for detailed findings")
        print("2. Create Django management commands to sync data from Excel files")
        print("3. Implement Excel import/export functionality (Phase 3)")
        print("4. Add data validation rules to prevent future inconsistencies")
        print("\n")
    
    def run(self):
        """Run all validations"""
        print("="*80)
        print("GOVERNMENT EDUCATION MANAGEMENT SYSTEM")
        print("Resource Data Validation Script")
        print("="*80)
        print(f"\nResource Directory: {self.resource_dir}")
        print(f"NCERT File: {'✅ Found' if self.ncert_file.exists() else '❌ Not Found'}")
        print(f"Uniform File: {'✅ Found' if self.uniform_file.exists() else '❌ Not Found'}")
        
        try:
            self.validate_class_levels()
            self.validate_regions()
            self.validate_zones()
            self.validate_schools()
            self.validate_textbooks()
            self.validate_student_counts()
            self.generate_report()
            
        except Exception as e:
            print(f"\n❌ Error during validation: {e}")
            import traceback
            traceback.print_exc()


if __name__ == '__main__':
    validator = ResourceValidator()
    validator.run()
