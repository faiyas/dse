from django.core.management.base import BaseCommand
from dms_api.models import Textbook, ClassLevel, Status


class Command(BaseCommand):
    help = 'Seeds/updates NCERT textbook master data with exact rates and total copies from the resource Excel.'

    def handle(self, *args, **options):
        self.stdout.write('Re-seeding NCERT textbooks (wipe & insert)...')

        active_status, _ = Status.objects.get_or_create(name='Active')
        class_map = {c.name: c for c in ClassLevel.objects.all()}

        # ── Wipe old NCERT books ────────────────────────────────────────────
        deleted, _ = Textbook.objects.filter(curriculum='NCERT').delete()
        self.stdout.write(f'  Deleted {deleted} old NCERT records.')

        # ── Comprehensive book list ─────────────────────────────────────────
        # (class_name, subject_code, book_name, rate_INR, total_copies_OEBC_SC)
        # Rates from "Subject wise requirement" & "XI & XII" sheets.
        # Totals from "final requirement" sheet (OEBC + SC grand total).
        ncert_books = [

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASSES I – V  (New Curriculum 2024-26)               ║
            # ╚════════════════════════════════════════════════════════╝

            # ── CLASS I ──────────────────────────────────────────────
            ('Class 1',  'TB-I-TAMIL',    'TAMIL-CBSE',           65,  7881),
            ('Class 1',  'TB-I-MRID',     'Mridang',              65,  7881),
            ('Class 1',  'TB-I-JMAT',     'Joyful Mathematics',   65,  5183),

            # ── CLASS II ─────────────────────────────────────────────
            ('Class 2',  'TB-II-TAMIL',   'TAMIL-CBSE',           65,  5243),
            ('Class 2',  'TB-II-MRID',    'Mridang',              65,  5243),
            ('Class 2',  'TB-II-JMAT',    'Joyful Mathematics',   65,  5314),

            # ── CLASS III ────────────────────────────────────────────
            ('Class 3',  'TB-III-TAMIL',  'TAMIL-CBSE',           65,  5933),
            ('Class 3',  'TB-III-SANT',   'Santoor',              65,  5933),
            ('Class 3',  'TB-III-MMAT',   'Maths Mela',           65,  5933),
            ('Class 3',  'TB-III-OWW',    'Our Wondrous World',   65,  5878),

            # ── CLASS IV ─────────────────────────────────────────────
            ('Class 4',  'TB-IV-TAMIL',   'TAMIL-CBSE',           65,  5960),
            ('Class 4',  'TB-IV-MARG',    'Marigold - IV',        65,  5960),
            ('Class 4',  'TB-IV-MTHM',    'Mathmagic- IV',        65,  5913),
            ('Class 4',  'TB-IV-LOOK',    'Looking around',       65,  5955),

            # ── CLASS V ──────────────────────────────────────────────
            ('Class 5',  'TB-V-TAMIL',    'TAMIL-CBSE',           65,  6345),
            ('Class 5',  'TB-V-MARG',     'Marigold - IV',        65,  6345),
            ('Class 5',  'TB-V-MTHM',     'Mathmagic- V',         65,  6347),
            ('Class 5',  'TB-V-LOOK',     'Looking around',       65,  6342),

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASSES VI – VIII  (New Curriculum 2024-26)           ║
            # ╚════════════════════════════════════════════════════════╝

            # ── CLASS VI ─────────────────────────────────────────────
            ('Class 6',  'TB-VI-TAMIL',   'TAMIL-CBSE',                        65, 6411),
            ('Class 6',  'TB-VI-POORVI',  'Poorvi',                            65, 6411),
            ('Class 6',  'TB-VI-GANITA',  'Ganita Prakash',                    65, 6454),
            ('Class 6',  'TB-VI-CURIO',   'Curiosity',                         65, 6470),
            ('Class 6',  'TB-VI-ESIB',    'Exploring Society India and Beyond', 65, 6331),
            ('Class 6',  'TB-VI-DURVA',   'Durva (Second Lng.)',                65, 2287),
            ('Class 6',  'TB-VI-DEEP',    'Deepakam Sanskrit',                 65, 2287),

            # ── CLASS VII ────────────────────────────────────────────
            ('Class 7',  'TB-VII-TAMIL',  'TAMIL-CBSE',                        65, 6816),
            ('Class 7',  'TB-VII-POORV',  'Poorvi',                            65, 6816),
            ('Class 7',  'TB-VII-GNTA',   'Ganita Prakash',                    65, 6832),
            ('Class 7',  'TB-VII-CURIO',  'Curiosity',                         65, 6854),
            ('Class 7',  'TB-VII-ESIB',   'Exploring Society India and Beyond', 65, 6816),
            ('Class 7',  'TB-VII-HCOMB',  'Honey comb - English',              65, 6816),
            ('Class 7',  'TB-VII-AHAN',   'An Alien Hand -Suppl. Eng',         65, 6769),
            ('Class 7',  'TB-VII-MATH',   'Mathematics',                       65, 6832),
            ('Class 7',  'TB-VII-SCI',    'Science',                           65, 6854),

            # ── CLASS VIII ───────────────────────────────────────────
            ('Class 8',  'TB-VIII-TAMIL', 'TAMIL-CBSE',                        65, 7122),
            ('Class 8',  'TB-VIII-POORV', 'Poorvi',                            65, 7122),
            ('Class 8',  'TB-VIII-GNTA',  'Ganita Prakash',                    65, 7122),
            ('Class 8',  'TB-VIII-CURIO', 'Curiosity',                         65, 7079),
            ('Class 8',  'TB-VIII-ESIB',  'Exploring Society India and Beyond', 65, 7122),
            ('Class 8',  'TB-VIII-HDEW',  'Honey Dew - English',               65, 7122),
            ('Class 8',  'TB-VIII-ISH',   'It So Happened - Suppl. English',   65, 7122),
            ('Class 8',  'TB-VIII-MATH',  'Mathematics',                       65, 7122),
            ('Class 8',  'TB-VIII-SCI',   'Science',                           65, 7079),

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASS IX                                              ║
            # ╚════════════════════════════════════════════════════════╝
            ('Class 9',  'TB-IX-TAMIL',   'TAMIL-CBSE',                                65, 7231),
            ('Class 9',  'TB-IX-BEE',     'Beehive - English Text',                    65, 7130),
            ('Class 9',  'TB-IX-MOM',     'Moments - English Suppl. Rdr',              50, 7130),
            ('Class 9',  'TB-IX-MATH',    'Mathematics',                              115, 7130),
            ('Class 9',  'TB-IX-SCI',     'Science',                                  150, 7137),
            ('Class 9',  'TB-IX-HIST',    'India & Comtemprary World - History',       100, 7128),
            ('Class 9',  'TB-IX-GEO',     'Contemprary India - Geogrophy',             90, 7231),
            ('Class 9',  'TB-IX-ECO',     'Economics',                                 65, 7307),
            ('Class 9',  'TB-IX-DPOL',    'Democretic Politics',                       65, 7167),

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASS X                                               ║
            # ╚════════════════════════════════════════════════════════╝
            ('Class 10', 'TB-X-TAMIL',    'TAMIL-CBSE',                                   65, 6881),
            ('Class 10', 'TB-X-FFET',     'First Flight - English Text',                 100, 6548),
            ('Class 10', 'TB-X-FPWF',     'Footprints without Feet- English Suppl. Rdr',  55, 6881),
            ('Class 10', 'TB-X-MATH',     'Mathematics',                                 170, 6701),
            ('Class 10', 'TB-X-SCI',      'Science',                                     210, 6648),
            ('Class 10', 'TB-X-HIST',     'India & Comtemprary World II- History',        130, 6607),
            ('Class 10', 'TB-X-GEO',      'Contemprary India II- Geogrophy',              95, 6440),
            ('Class 10', 'TB-X-ECO',      'understanding Economics Development - Economics', 100, 6809),
            ('Class 10', 'TB-X-DPOL',     'Democretic Politics II',                       90, 6716),

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASS XI                                              ║
            # ╚════════════════════════════════════════════════════════╝
            ('Class 11', '11069', 'Antral',                                      70,   48),
            ('Class 11', '11070', 'Antra',                                       40,   48),
            ('Class 11', '11066', 'Anroh I - Hindi Core',                        75,  217),
            ('Class 11', '11067', 'Vitan',                                       35,  217),
            ('Class 11', '11071', 'Abhivyakthi aur Madhyam',                    150, 1327),
            ('Class 11', '11072', 'Horn Bill Text Book English Core',             65, 6278),
            ('Class 11', '11073', 'Snapshot Supplementary Reader English',        45, 5790),
            ('Class 11', '11086', 'Physics Part I',                             150, 4956),
            ('Class 11', '11087', 'Physics Part II',                            135, 3288),
            ('Class 11', '11082', 'Chemistry Part I',                           215, 3389),
            ('Class 11', '11083', 'Chemistry Part II',                          120, 3170),
            ('Class 11', '11076', 'Mathematics',                                210, 2193),
            ('Class 11', '11080', 'Biology',                                    230, 2238),
            ('Class 11', '11108', 'Business Studies',                           135, 2468),
            ('Class 11', '11110', 'Accountancy Part I Financial Accounting',    135, 2388),
            ('Class 11', '11112', 'Accountancy Part II Financial Accounting',   110, 2381),
            ('Class 11', '12103', 'Introductory Microeconomics',                 85, 2464),
            ('Class 11', '11098', 'Statistics for Economics',                    80, 2000),
            ('Class 11', '11090', 'Themes in World History',                   180,   343),
            ('Class 11', '11102', 'Indian Constitution at Work',               145,   253),
            ('Class 11', '11117', 'Political Theory',                          100,   134),
            ('Class 11', '11152', 'Health and Physical Education',             195,   383),
            ('Class 11', '11120', 'computer science class XI',                 290, 1235),
            ('Class 11', '11149', 'Informatics Practices',                     205, 1225),
            ('Class 11', '11092', 'Fundamental Of Physical Geography',         110,   116),
            ('Class 11', '11096', 'Practical Work In Geography',               100,   116),
            ('Class 11', '11094', 'India Physical Environment',                 70,   101),
            ('Class 11', '11114', 'Psychology',                                140,    20),

            # ╔════════════════════════════════════════════════════════╗
            # ║  CLASS XII                                             ║
            # ╚════════════════════════════════════════════════════════╝
            ('Class 12', '12072', 'Antral -II',                                  75,    89),
            ('Class 12', '12073', 'Antra - II',                                  30,  1168),
            ('Class 12', '12066', 'Anroh I - Hindi Core',                        70,    70),
            ('Class 12', '12067', 'Vitan',                                       40,    70),
            ('Class 12', '12074', 'Flamingo- English Core',                      65,  4988),
            ('Class 12', '12075', 'Vistas- Eng Suppl . Reader Core',             50,  4462),
            ('Class 12', '12089', 'Physics Part I',                             195,  2737),
            ('Class 12', '12090', 'Physics Part II',                            140,  2739),
            ('Class 12', '12085', 'Chemistry Part I',                           200,  2754),
            ('Class 12', '12086', 'Chemistry Part II',                          140,  2536),
            ('Class 12', '12079', 'Mathematics Part I',                         140,  1753),
            ('Class 12', '12080', 'Mathematics Part II',                        150,  1653),
            ('Class 12', '12083', 'Biology',                                    205,  2021),
            ('Class 12', '12113', 'Business Studies I',                         130,  1919),
            ('Class 12', '12114', 'Business Studies II',                         80,  1990),
            ('Class 12', '12117', 'Accountancy I',                              110,  2088),
            ('Class 12', '12128', 'Accountancy II',                             180,  1634),
            ('Class 12', '12127', 'Accountancy Computerised Accounting System', 120,   388),
            ('Class 12', '11100', 'Indian Economic Development',                105,  2360),
            ('Class 12', '12105', 'Introductory Macroeconomics',                 95,  1786),
            ('Class 12', '12107', 'Contemporary World Politics',                115,    35),
            ('Class 12', '12119', 'Politics in India since Independence',       155,   206),
            ('Class 12', '12130', 'computer science',                           240,   996),
            ('Class 12', '12149', 'Informatics practices',                      200,  1052),
            ('Class 12', '12093', 'Themes in Indian History Part I',            115,   266),
            ('Class 12', '12094', 'Themes in Indian History Part II',           115,   240),
            ('Class 12', '12125', 'Themes in Indian History Part III',          130,   205),
            ('Class 12', '12097', 'Fundamentals Of Human Geography',             75,   126),
            ('Class 12', '12101', 'Practical Work In Geography part II',         75,   126),
            ('Class 12', '12099', 'India: People and Economy',                  100,   110),
            ('Class 12', '12123', 'Psychology',                                 140,   168),
            ('Class 12', '12153', 'Health and Physical Education',              190,   173),
        ]

        created = 0
        skipped = 0
        for class_name, code, name, rate, total_copies in ncert_books:
            class_lvl = class_map.get(class_name)
            if not class_lvl:
                self.stdout.write(self.style.WARNING(f'  Class not found: {class_name}'))
                skipped += 1
                continue

            # Derive subject name: strip Part I/II, dashes, brackets
            subject = name.split(' Part')[0].split(' -')[0].split(' I -')[0].split('(')[0].strip()

            obj, was_created = Textbook.objects.get_or_create(
                code=code,
                defaults={
                    'name': name,
                    'class_level': class_lvl,
                    'subject': subject,
                    'medium': 'English',
                    'curriculum': 'NCERT',
                    'status': active_status,
                    'total_stock': total_copies,
                    'rate': float(rate),
                }
            )
            if not was_created:
                # Update rate and stock even if code already existed
                obj.rate = float(rate)
                obj.total_stock = total_copies
                obj.name = name
                obj.class_level = class_lvl
                obj.subject = subject
                obj.save()
            created += 1

        self.stdout.write(self.style.SUCCESS(
            f'NCERT textbook seed complete: {created} books written, {skipped} skipped.'
        ))
