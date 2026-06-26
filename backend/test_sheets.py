import os
import django
import sys

# Set up Django environment
os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'backend.settings')
django.setup()

from dms_api.excel_calculator import calculate_dynamic_sheet
import pandas as pd
from pathlib import Path

def test_all_sheets():
    sheet_mapping = {
        'stitching_charge': 'Stitching charge',
        'uniform_sanction_oebc': 'Uniform sanction',
        'uniform_sanction_sc': 'Sanction new',
        'total_students': 'TOTAL STUDENTS',
        'total_schools': 'TOTAL SCHOOLS',
        'ncert_subject_wise': 'Subject wise requirement',
        'ncert_xi_xii': 'XI & XII',
        'ncert_abstract': 'abstract',
        'ncert_final_req': 'final requirement',
        'ncert_fss_strength': 'FSS Strength ',
        'ncert_requirement': 'REquirement',
        'ncert_vocational': 'Vocational',
        'ncert_stdwise': 'STDWISE BOOKS',
    }

    for key, name in sheet_mapping.items():
        print(f"Testing sheet: {key} ({name})")
        if key.startswith('ncert_'):
            resource_file = Path(__file__).resolve().parent.parent / 'resource' / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
        else:
            resource_file = Path(__file__).resolve().parent.parent / 'resource' / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx'

        if not resource_file.exists():
            print(f"Error: {resource_file} does not exist")
            continue

        try:
            df = pd.read_excel(resource_file, sheet_name=name, header=None)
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
                rows.append(row_vals)
            
            res = calculate_dynamic_sheet(key, rows)
            print(f"Success: {key} processed, row count: {len(res)}")
        except Exception as e:
            print(f"FAILED sheet {key}: {str(e)}")
            import traceback
            traceback.print_exc()

if __name__ == "__main__":
    test_all_sheets()
