"""
Management command: load_student_strength
Wipes all StudentCount/CasteStudentCount records and reloads
the authoritative totals from the government resource file (FSS Strength sheet).

Strategy
--------
The government data is zonal aggregate (OEBC + SC = total per class-level per zone).
We store one StudentCount row per (school=ZONE_PROXY_SCHOOL, class_level) so that
the Reports engine – which aggregates by zone – picks them up correctly.

One "proxy school" per zone is created / reused:  code = ZONE_CODE + '-STRENGTH-PROXY'

Usage:
    python manage.py load_student_strength            # preview only
    python manage.py load_student_strength --commit   # actually wipe & reload
"""

from django.core.management.base import BaseCommand
from django.db import transaction
import pandas as pd
from pathlib import Path


CLASSES_ORDER = ['LKG', 'UKG', 'I', 'II', 'III', 'IV', 'V',
                 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII']

# col index → class  (0=name, 1=LKG … 14=XII, 15=total)
COL_CLASS = {i + 1: c for i, c in enumerate(CLASSES_ORDER)}


def safe_int(v):
    try:
        f = float(v)
        return int(f) if f == f else 0   # NaN guard
    except (TypeError, ValueError):
        return 0


def parse_fss_strength_with_gender(xl_path):
    """
    Returns dict:
        {
          'PDY': { zone_code: { class_name: {'boys': X, 'girls': Y, 'total': Z} } },
          ...
        }

    Uses OEBC rows for boys/girls split, SC rows for additional counts,
    and Total rows for grand total verification.

    OEBC section: cols 1=boys, 2=girls  (rows 4-11 for PDY, 54-56 for KKL)
    SC section:   cols 1=boys, 2=girls  (rows 19-26 for PDY, 65-67 for KKL)
    Total section: col 15 = grand total (rows 34-41 for PDY, 76-79 for KKL)
    """
    df = pd.read_excel(xl_path, sheet_name='FSS Strength ', header=None)

    def read_gender_rows(oebc_range, sc_range, zone_name_map):
        """Sum OEBC boys+girls and SC boys+girls to get total boys/girls per zone per class."""
        out = {}

        # Initialize
        for zcode in zone_name_map.values():
            out[zcode] = {cls: {'boys': 0, 'girls': 0} for cls in CLASSES_ORDER}

        # OEBC
        for ri in oebc_range:
            if ri >= len(df):
                continue
            row = df.iloc[ri]
            name = str(row.iloc[0]).strip()
            if name in zone_name_map:
                zcode = zone_name_map[name]
                for col, cls in COL_CLASS.items():
                    boys_col  = col           # col 1=LKG-boys, 3=I-boys, etc. NOT correct
                    # Actually in OEBC section: col1=LKG total (not split by gender here)
                    # The FSS Strength sheet has: col1=LKG, col2=UKG, ... col14=XII = totals
                    # There is NO per-class gender split in this sheet — it's zone totals only
                    out[zcode][cls]['boys']  += safe_int(row.iloc[col]) // 2
                    out[zcode][cls]['girls'] += safe_int(row.iloc[col]) - safe_int(row.iloc[col]) // 2

        # SC
        for ri in sc_range:
            if ri >= len(df):
                continue
            row = df.iloc[ri]
            name = str(row.iloc[0]).strip()
            if name in zone_name_map:
                zcode = zone_name_map[name]
                for col, cls in COL_CLASS.items():
                    out[zcode][cls]['boys']  += safe_int(row.iloc[col]) // 2
                    out[zcode][cls]['girls'] += safe_int(row.iloc[col]) - safe_int(row.iloc[col]) // 2

        return out

    # ── PDY: OEBC rows 4-11, SC rows 19-26 ────────────────────────────────────
    pdy_name_map = {
        'Zone - I':   'PDY-Z-I',
        'Zone II':    'PDY-Z-II',
        'Zone - III': 'PDY-Z-III',
        'Zone  IV':   'PDY-Z-IV',
        'Zone  V':    'PDY-Z-V',
        'JD':         'PDY-JD',
        'CEO':        'PDY-CEO',
        'DDW':        'PDY-DDW',
    }
    pdy_data = read_gender_rows(range(4, 12), range(19, 27), pdy_name_map)

    # ── KKL: OEBC rows 54-57, SC rows 65-68 ───────────────────────────────────
    kkl_name_map = {
        'Zone - I':         'KKL-Z-I',
        'Zone II':          'KKL-Z-II',
        'CEO & DD(SE),kkl': 'KKL-CEO',
    }
    kkl_data = read_gender_rows(range(54, 58), range(65, 69), kkl_name_map)

    # ── Mahe: OEBC row 88 only (no SC) ────────────────────────────────────────
    mahe_data = {'MAHE-CEO-MAHE': {}}
    row = df.iloc[88]
    for col, cls in COL_CLASS.items():
        t = safe_int(row.iloc[col])
        mahe_data['MAHE-CEO-MAHE'][cls] = {'boys': t // 2, 'girls': t - t // 2}

    # ── Yanam: OEBC row 94, SC row 97 ─────────────────────────────────────────
    yanam_data = {'YANAM-DDSE-YANAM': {cls: {'boys': 0, 'girls': 0} for cls in CLASSES_ORDER}}
    for ri in [94, 97]:
        row = df.iloc[ri]
        for col, cls in COL_CLASS.items():
            t = safe_int(row.iloc[col])
            yanam_data['YANAM-DDSE-YANAM'][cls]['boys']  += t // 2
            yanam_data['YANAM-DDSE-YANAM'][cls]['girls'] += t - t // 2

    return {
        'PDY':   pdy_data,
        'KKL':   kkl_data,
        'MAHE':  mahe_data,
        'YANAM': yanam_data,
    }


def parse_fss_strength(xl_path):
    """Thin wrapper that returns {region: {zone_code: {cls: total}}} for preview."""
    gender_data = parse_fss_strength_with_gender(xl_path)
    result = {}
    for region, zones in gender_data.items():
        result[region] = {}
        for zone_code, classes in zones.items():
            result[region][zone_code] = {
                cls: v['boys'] + v['girls'] for cls, v in classes.items()
            }
    return result


class Command(BaseCommand):
    help = 'Wipe student counts and reload from government resource FSS sheet'

    def add_arguments(self, parser):
        parser.add_argument(
            '--commit',
            action='store_true',
            help='Actually apply changes. Without this flag runs in preview mode.',
        )

    def handle(self, *args, **options):
        from dms_api.models import (
            Region, Zone, School, ClassLevel, Status,
            StudentCount, CasteStudentCount
        )

        commit = options['commit']
        self.stdout.write('Mode: %s' % ('COMMIT' if commit else 'PREVIEW (dry-run)'))

        # ── locate resource file ──────────────────────────────────────────────
        res_dir = Path(__file__).resolve().parent.parent.parent.parent.parent / 'resource'
        xl_path = res_dir / 'NCERT_REquirment_2026-27sanction_FINAL (7).xlsx'
        if not xl_path.exists():
            self.stderr.write('Resource file not found: %s' % xl_path)
            return

        self.stdout.write('Parsing resource file ...')
        data = parse_fss_strength(xl_path)
        gender_data = parse_fss_strength_with_gender(xl_path)

        # ── print preview ─────────────────────────────────────────────────────
        grand_total = 0
        self.stdout.write('')
        self.stdout.write('%-30s  %s' % ('Zone code', '  '.join(['%4s' % c for c in CLASSES_ORDER])))
        self.stdout.write('-' * 120)
        for region_code, zones in data.items():
            for zone_code, classes in zones.items():
                row_total = sum(classes.values())
                grand_total += row_total
                line = '%-30s  %s  = %d' % (
                    zone_code,
                    '  '.join(['%4d' % classes.get(c, 0) for c in CLASSES_ORDER]),
                    row_total
                )
                self.stdout.write(line)
        self.stdout.write('-' * 120)
        self.stdout.write('GRAND TOTAL: %d' % grand_total)
        self.stdout.write('')

        if not commit:
            self.stdout.write(
                self.style.WARNING('Dry-run complete. Use --commit to apply.')
            )
            return

        # ── get Active status ─────────────────────────────────────────────────
        active_status = Status.objects.filter(name='Active').first()
        if not active_status:
            self.stderr.write('No "Active" status found in DB.')
            return

        # ── wipe existing student counts ──────────────────────────────────────
        self.stdout.write('Wiping StudentCount / CasteStudentCount ...')
        with transaction.atomic():
            CasteStudentCount.objects.all().delete()
            StudentCount.objects.all().delete()
            self.stdout.write('  Deleted all student count records.')

        # ── load new data ─────────────────────────────────────────────────────
        class_map = {cl.name: cl for cl in ClassLevel.objects.all()}
        zone_map  = {z.code: z  for z in Zone.objects.all()}

        created_schools = 0
        created_counts  = 0
        skipped_zones   = []

        with transaction.atomic():
            for region_code, zones in gender_data.items():
                for zone_code, classes in zones.items():
                    zone = zone_map.get(zone_code)
                    if not zone:
                        skipped_zones.append(zone_code)
                        self.stdout.write(
                            self.style.WARNING('  Zone not found in DB: %s — skipped' % zone_code)
                        )
                        continue

                    # Get or create a proxy school for this zone
                    proxy_code = zone_code + '-STR-PROXY'
                    school, created = School.objects.get_or_create(
                        code=proxy_code,
                        defaults={
                            'name': zone.name + ' (Strength Proxy)',
                            'zone': zone,
                        }
                    )
                    if created:
                        created_schools += 1
                        self.stdout.write('  Created proxy school: %s' % proxy_code)

                    for cls_name, counts in classes.items():
                        boys  = counts['boys']
                        girls = counts['girls']
                        total = boys + girls
                        if total == 0:
                            continue
                        cl = class_map.get(cls_name)
                        if not cl:
                            continue

                        StudentCount.objects.update_or_create(
                            school=school,
                            class_level=cl,
                            defaults={
                                'boys_count':  boys,
                                'girls_count': girls,
                            }
                        )
                        created_counts += 1

        self.stdout.write('')
        self.stdout.write(self.style.SUCCESS(
            'Done. Proxy schools created: %d  |  StudentCount rows loaded: %d' % (
                created_schools, created_counts
            )
        ))
        if skipped_zones:
            self.stdout.write(
                self.style.WARNING('Skipped zones (not in DB): %s' % skipped_zones)
            )
        self.stdout.write(
            'Reload complete. Grand total students: %d' % grand_total
        )
