import os
import django
import random

os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'backend.settings')
django.setup()

from dms_api.models import School, ClassLevel, AcademicYear, StudentCount, CasteCategory, CasteStudentCount

def run():
    ay = AcademicYear.objects.first()
    classes = ClassLevel.objects.all()
    
    # Ensure all caste categories exist
    castes_to_create = ['SC', 'OBC', 'General', 'MBC', 'EBC', 'BCM', 'BT']
    for c_name in castes_to_create:
        CasteCategory.objects.get_or_create(name=c_name)
    
    castes = list(CasteCategory.objects.all())
    sc_caste = next(c for c in castes if c.name == 'SC')
    obc_caste = next(c for c in castes if c.name == 'OBC')
    
    # Set half schools to GOVT and half to AIDED
    schools = list(School.objects.all())[:50]
    for i, s in enumerate(schools):
        s.school_type = 'GOVT' if i % 2 == 0 else 'AIDED'
        s.save()

    print(f"Seeding caste counts for {len(schools)} schools (Half GOVT, Half AIDED)...")
    
    StudentCount.objects.all().delete()
    CasteStudentCount.objects.all().delete()
    
    counts = []
    
    for s in schools:
        for c in classes:
            b = random.randint(20, 80)
            g = random.randint(20, 80)
            sc = StudentCount(
                school=s,
                class_level=c,
                academic_year=ay,
                boys_count=b,
                girls_count=g
            )
            counts.append(sc)
                
    StudentCount.objects.bulk_create(counts)
    
    # Reload to get IDs
    created_counts = StudentCount.objects.all()
    
    caste_counts = []
    for sc in created_counts:
        # Give 30% to SC and 70% to OBC
        sc_b = int(sc.boys_count * 0.3)
        sc_g = int(sc.girls_count * 0.3)
        obc_b = sc.boys_count - sc_b
        obc_g = sc.girls_count - sc_g
        
        caste_counts.append(CasteStudentCount(
            student_count=sc,
            caste_category=sc_caste,
            academic_year=ay,
            boys_count=sc_b,
            girls_count=sc_g
        ))
        
        caste_counts.append(CasteStudentCount(
            student_count=sc,
            caste_category=obc_caste,
            academic_year=ay,
            boys_count=obc_b,
            girls_count=obc_g
        ))
            
    CasteStudentCount.objects.bulk_create(caste_counts)
    
    print(f"Successfully seeded {len(counts)} student counts and {len(caste_counts)} caste counts across Govt & Aided schools!")

if __name__ == '__main__':
    run()
