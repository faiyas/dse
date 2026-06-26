import os, sys, pandas as pd
from pathlib import Path

os.environ['DJANGO_SETTINGS_MODULE'] = 'backend.settings'
sys.path.insert(0, '.')
import django; django.setup()

res = Path('.').resolve().parent / 'resource'
df = pd.read_excel(
    res / 'Calculation for Uniform and Stitching charge- 26.03.2026.xlsx',
    sheet_name='FSS', header=None
)
print('Total rows:', len(df))

CLASSES = ['LKG','UKG','I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII']

sections = []
cur = None
for i, row in df.iterrows():
    v0 = str(row.iloc[0]).strip()
    if 'Student Strenght' in v0 or 'Student Strength' in v0:
        if cur is not None:
            sections.append(cur)
        cur = {'start': i, 'rows': []}
    elif v0 in CLASSES and cur is not None:
        cur['rows'].append((v0, row))
    elif 'Grand Total' in str(v0) and cur is not None:
        cur['grand'] = row
        sections.append(cur)
        cur = None

if cur is not None:
    sections.append(cur)

print('Found %d region sections' % len(sections))

# Print first section detail
for si, s in enumerate(sections):
    print()
    print('--- Section %d (row %s) ---' % (si, s['start']))
    for cls, r in s['rows']:
        vals = []
        for j in range(min(16, len(r))):
            vals.append(str(r.iloc[j]))
        print('  %s: %s' % (cls, vals))
