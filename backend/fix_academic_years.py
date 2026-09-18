import os
import django

os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'backend.settings')
django.setup()

from dms_api.models import AcademicYear

def fix_active_years():
    active_years = list(AcademicYear.objects.filter(is_active=True).order_by('-start_date'))
    if len(active_years) > 1:
        # Keep the most recent one active, set others to inactive
        for year in active_years[1:]:
            year.is_active = False
            year.save(update_fields=['is_active'])
            print(f"Deactivated {year.name}")
        print(f"Kept {active_years[0].name} as the only active year.")
    else:
        print("Database already has at most one active year.")

if __name__ == '__main__':
    fix_active_years()
