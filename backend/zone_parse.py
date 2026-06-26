"""Parse zone-wise student strength from NCERT FSS Strength sheet"""
import os, sys, pandas as pd
from pathlib import Path

os.environ['DJANGO_SETTINGS_MODULE'] = 'backend.settings'
sys.path.insert(0, '.')
import django; django.setup()

res = Path('.').resolve().parent / 'resource'
df = pd.read_excel(
    res / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx',
    sheet_name='FSS Strength ', header=None
)
print('Total rows:', len(df))
print()

# Print all rows to understand structure
for i, row in df.iterrows():
    vals = []
    for j in range(len(row)):
        v = row.iloc[j]
        if str(v) not in ('nan', 'None', ''):
            vals.append((j, str(v)[:30]))
    if vals:
        print('Row %3d: %s' % (i, vals[:15]))
