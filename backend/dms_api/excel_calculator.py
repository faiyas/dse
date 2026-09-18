import re
from django.db.models import Sum
from dms_api.models import (
    School, StudentCount, CasteStudentCount, Region, Zone,
    Textbook, TextbookDistribution, CasteCategory, ClassLevel, AcademicYear,
    SchoolBenefitSettings, BenefitClassConfiguration, SchoolCurriculum
)

# --- Class Range Mapping ---
GROUPS = {
    'LKG & UKG': ['LKG', 'UKG'],
    'I to V': ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5'],
    'VI to VIII': ['Class 6', 'Class 7', 'Class 8'],
    'IX to XII': ['Class 9', 'Class 10', 'Class 11', 'Class 12']
}

ROMAN_TO_CLASS = {
    'I': 'Class 1', 'II': 'Class 2', 'III': 'Class 3', 'IV': 'Class 4', 'V': 'Class 5',
    'VI': 'Class 6', 'VII': 'Class 7', 'VIII': 'Class 8', 'IX': 'Class 9', 'X': 'Class 10',
    'XI': 'Class 11', 'XII': 'Class 12'
}

CLASS_TO_ROMAN = {v: k for k, v in ROMAN_TO_CLASS.items()}

# --- Database Query Helpers ---

def get_live_student_counts(benefit_type=None):
    # Returns: { (region_code, caste_name, class_name): { 'boys': X, 'girls': Y } }
    school_to_region = {
        s_id: r_code for s_id, r_code in School.objects.filter(is_deleted=False).values_list('id', 'zone__region__code')
    }
    counts = {}
    active_year = AcademicYear.objects.filter(is_active=True).first()
    qs = CasteStudentCount.objects.filter(student_count__is_deleted=False)
    if active_year:
        qs = qs.filter(student_count__academic_year=active_year)
        if benefit_type:
            from django.db.models import Q, F
            # Filter by SchoolBenefitSettings and range settings
            if benefit_type == 'UNIFORM':
                qs = qs.filter(
                    student_count__school__benefit_settings__uniform_enabled=True
                ).filter(
                    Q(student_count__school__benefit_settings__uniform_start_class__isnull=True) | 
                    Q(student_count__class_level__order__gte=F('student_count__school__benefit_settings__uniform_start_class__order'))
                ).filter(
                    Q(student_count__school__benefit_settings__uniform_end_class__isnull=True) | 
                    Q(student_count__class_level__order__lte=F('student_count__school__benefit_settings__uniform_end_class__order'))
                )
            elif benefit_type in ('TEXTBOOK', 'NOTEBOOK'):
                en_field = 'textbook_enabled' if benefit_type == 'TEXTBOOK' else 'notebook_enabled'
                filter_kwargs = {f'student_count__school__benefit_settings__{en_field}': True}
                
                ncert_q = Q(
                    student_count__school__benefit_settings__ncert_enabled=True
                ) & (
                    Q(student_count__school__benefit_settings__ncert_start_class__isnull=True) |
                    Q(student_count__class_level__order__gte=F('student_count__school__benefit_settings__ncert_start_class__order'))
                ) & (
                    Q(student_count__school__benefit_settings__ncert_end_class__isnull=True) |
                    Q(student_count__class_level__order__lte=F('student_count__school__benefit_settings__ncert_end_class__order'))
                )
                
                samacheer_q = Q(
                    student_count__school__benefit_settings__samacheer_enabled=True
                ) & (
                    Q(student_count__school__benefit_settings__samacheer_start_class__isnull=True) |
                    Q(student_count__class_level__order__gte=F('student_count__school__benefit_settings__samacheer_start_class__order'))
                ) & (
                    Q(student_count__school__benefit_settings__samacheer_end_class__isnull=True) |
                    Q(student_count__class_level__order__lte=F('student_count__school__benefit_settings__samacheer_end_class__order'))
                )
                
                qs = qs.filter(**filter_kwargs).filter(ncert_q | samacheer_q)

            # Filter by BenefitClassConfiguration
            disabled_classes = BenefitClassConfiguration.objects.filter(
                academic_year=active_year, benefit_type=benefit_type, enabled=False
            ).values_list('class_level_id', flat=True)
            if disabled_classes:
                qs = qs.exclude(student_count__class_level_id__in=disabled_classes)
                
    qs = qs.select_related(
        'student_count',
        'student_count__class_level',
        'caste_category'
    )
    for row in qs:
        r_code = school_to_region.get(row.student_count.school_id)
        if not r_code:
            continue
        c_name = row.caste_category.name
        cl_name = row.student_count.class_level.name
        key = (r_code, c_name, cl_name)
        if key not in counts:
            counts[key] = {'boys': 0, 'girls': 0}
        counts[key]['boys'] += row.boys_count
        counts[key]['girls'] += row.girls_count
    return counts

def sum_group_counts(counts, region_code, caste_name, group_name):
    # caste_name from Excel OEBC or SC -> mapped to OBC or SC in DB
    c_db = 'OBC' if caste_name == 'OEBC' else caste_name
    classes = GROUPS.get(group_name, [])
    boys = 0
    girls = 0
    for cl in classes:
        data = counts.get((region_code, c_db, cl), {'boys': 0, 'girls': 0})
        boys += data['boys']
        girls += data['girls']
    return boys, girls

# --- Cloth Meter Constants from seed_db.py ---
METERS = {
    'LKG': {'boys': {'Shirt': 1.00, 'Pant': 0.50}, 'girls': {'Shirt': 1.00, 'Skirt': 1.10}},
    'UKG': {'boys': {'Shirt': 1.00, 'Pant': 0.50}, 'girls': {'Shirt': 1.00, 'Skirt': 1.10}},
    'Class 1': {'boys': {'Shirt': 1.00, 'Pant': 0.50}, 'girls': {'Shirt': 1.00, 'Skirt': 1.25}},
    'Class 2': {'boys': {'Shirt': 1.25, 'Pant': 0.60}, 'girls': {'Shirt': 1.25, 'Skirt': 1.25}},
    'Class 3': {'boys': {'Shirt': 1.25, 'Pant': 0.60}, 'girls': {'Shirt': 1.30, 'Skirt': 1.25}},
    'Class 4': {'boys': {'Shirt': 1.25, 'Pant': 0.60}, 'girls': {'Shirt': 1.40, 'Skirt': 1.35}},
    'Class 5': {'boys': {'Shirt': 1.50, 'Pant': 0.60}, 'girls': {'Shirt': 1.45, 'Skirt': 1.35}},
    'Class 6': {'boys': {'Shirt': 1.60, 'Pant': 0.80}, 'girls': {'Shirt': 1.80, 'Chudi Pant': 1.80, 'Overcoat': 0.90}},
    'Class 7': {'boys': {'Shirt': 1.60, 'Pant': 0.80}, 'girls': {'Shirt': 1.80, 'Chudi Pant': 1.80, 'Overcoat': 0.90}},
    'Class 8': {'boys': {'Shirt': 1.60, 'Pant': 0.80}, 'girls': {'Shirt': 1.80, 'Chudi Pant': 1.80, 'Overcoat': 0.90}},
    'Class 9': {'boys': {'Shirt': 2.25, 'Pant': 1.20}, 'girls': {'Shirt': 2.10, 'Chudi Pant': 2.10, 'Overcoat': 1.00}},
    'Class 10': {'boys': {'Shirt': 2.25, 'Pant': 1.20}, 'girls': {'Shirt': 2.10, 'Chudi Pant': 2.10, 'Overcoat': 1.00}},
    'Class 11': {'boys': {'Shirt': 2.25, 'Pant': 1.20}, 'girls': {'Shirt': 2.10, 'Chudi Pant': 2.10, 'Overcoat': 1.00}},
    'Class 12': {'boys': {'Shirt': 2.25, 'Pant': 1.20}, 'girls': {'Shirt': 2.10, 'Chudi Pant': 2.10, 'Overcoat': 1.00}}
}

def compute_cloth_requirement(counts, region_code, caste_name, class_list, item_type):
    total_meter = 0
    caste_db = 'OBC' if caste_name == 'OEBC' else caste_name
    for cl in class_list:
        data = counts.get((region_code, caste_db, cl), {'boys': 0, 'girls': 0})
        boys = data['boys']
        girls = data['girls']
        
        specs = METERS.get(cl, {})
        if item_type == 'Shirt':
            total_meter += boys * specs.get('boys', {}).get('Shirt', 0) * 2
            total_meter += girls * specs.get('girls', {}).get('Shirt', 0) * 2
        elif item_type == 'Pant/Skirt':
            total_meter += boys * specs.get('boys', {}).get('Pant', 0) * 2
            total_meter += girls * specs.get('girls', {}).get('Skirt', 0) * 2
        elif item_type == 'Chudi Pant':
            total_meter += girls * specs.get('girls', {}).get('Chudi Pant', 0) * 2
        elif item_type == 'Overcoat':
            total_meter += girls * specs.get('girls', {}).get('Overcoat', 0) * 2
            
    return total_meter

# --- 1. Stitching Charge ---
def calculate_stitching_charge(rows):
    counts = get_live_student_counts('UNIFORM')
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    
    def fill_section(start_row, caste_name):
        rates = [300, 300, 400, 700, None, 300, 300, 600, 700, None]
        items_groups = [
            ('I to V', 'boys'), ('I to V', 'girls'),
            ('VI to VIII', 'boys'), ('VI to VIII', 'girls'),
            (None, None),
            ('LKG & UKG', 'boys'), ('LKG & UKG', 'girls'),
            ('IX to XII', 'boys'), ('IX to XII', 'girls'),
            (None, None)
        ]
        reg_totals_1 = {r: {'students': 0, 'cost': 0} for r in regions}
        reg_totals_2 = {r: {'students': 0, 'cost': 0} for r in regions}
        
        for idx in range(10):
            r_idx = start_row + idx
            rate = rates[idx]
            group, gender = items_groups[idx]
            
            if rate is not None:
                grand_total_students = 0
                grand_total_cost = 0
                for col_seq, reg in enumerate(regions):
                    b_count, g_count = sum_group_counts(counts, reg, caste_name, group)
                    students = b_count if gender == 'boys' else g_count
                    cost = students * rate
                    
                    rows[r_idx][2 + col_seq * 2] = students
                    rows[r_idx][3 + col_seq * 2] = cost
                    
                    grand_total_students += students
                    grand_total_cost += cost
                    
                    target = reg_totals_1 if idx < 4 else reg_totals_2
                    target[reg]['students'] += students
                    target[reg]['cost'] += cost
                
                rows[r_idx][10] = grand_total_cost
            else:
                target = reg_totals_1 if idx == 4 else reg_totals_2
                grand_total_students = 0
                grand_total_cost = 0
                for col_seq, reg in enumerate(regions):
                    students = target[reg]['students']
                    cost = target[reg]['cost']
                    rows[r_idx][2 + col_seq * 2] = students
                    rows[r_idx][3 + col_seq * 2] = cost
                    grand_total_students += students
                    grand_total_cost += cost
                
                rows[r_idx][10] = grand_total_cost
                
        # Total stitching row
        grand_total_cost_all = 0
        grand_total_students_all = 0
        for col_seq, reg in enumerate(regions):
            students = reg_totals_1[reg]['students'] + reg_totals_2[reg]['students']
            cost = reg_totals_1[reg]['cost'] + reg_totals_2[reg]['cost']
            rows[start_row + 10][2 + col_seq * 2] = students
            rows[start_row + 10][3 + col_seq * 2] = cost
            grand_total_cost_all += cost
            grand_total_students_all += students
            
        rows[start_row + 10][10] = grand_total_cost_all
        return {reg: reg_totals_1[reg]['cost'] + reg_totals_2[reg]['cost'] for reg in regions}
        
    oebc_totals = fill_section(4, 'OEBC')
    sc_totals = fill_section(19, 'SC')
    
    # Summary block (JAO, CEO, Delegate)
    officers = ['PDY', 'KKL', 'MAHE', 'YANAM']
    oebc_grand = 0
    sc_grand = 0
    for idx, reg in enumerate(officers):
        r_idx = 32 + idx
        o_val = oebc_totals[reg]
        s_val = sc_totals[reg]
        rows[r_idx][6] = o_val
        rows[r_idx][7] = s_val
        rows[r_idx][8] = o_val + s_val
        oebc_grand += o_val
        sc_grand += s_val
        
    rows[36][6] = oebc_grand
    rows[36][7] = sc_grand
    rows[36][8] = oebc_grand + sc_grand
    
    return rows

# --- 2. Uniform Sanction Sheet ---
def calculate_uniform_sanction_sheet(rows, is_sc=False):
    counts = get_live_student_counts('UNIFORM')
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    
    # ── CASE 1: SC Sheet (Sanction new) ───────────────────────────────────
    if is_sc:
        rates = {'Shirt': 61.81, 'Pant/Skirt': 156.90, 'Chudi Pant': 89.54, 'Overcoat': 68.15}
        
        # We need to compute values for OEBC (Annexure I) and SC (Annexure II)
        # Block 1: OEBC
        start_row_1 = 4
        start_row_2 = 12
        summary_start_row_1 = 19
        
        # Block 2: SC
        start_row_3 = 34
        start_row_4 = 43
        summary_start_row_2 = 50
        
        items = ['Shirt', 'Pant/Skirt', 'Chudi Pant', 'Overcoat']
        class_list_1 = ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', 'Class 6', 'Class 7', 'Class 8']
        class_list_2 = ['LKG', 'UKG', 'Class 9', 'Class 10', 'Class 11', 'Class 12']
        
        regional_costs_oebc = {r: 0 for r in regions}
        regional_costs_sc = {r: 0 for r in regions}
        
        # Helper to compute and write a section of rows in Sanction new sheet
        def process_block(start_1, start_2, caste, reg_costs_dict):
            # Section 1
            tot_req_1 = {r: 0 for r in regions}
            tot_cost_1 = {r: 0 for r in regions}
            for idx, item in enumerate(items):
                r_idx = start_1 + idx
                rate = rates[item]
                grand_req = 0
                grand_cost = 0
                for col_seq, reg in enumerate(regions):
                    base_col = 2 + col_seq * 2
                    actual = compute_cloth_requirement(counts, reg, caste, class_list_1, item)
                    total = actual * 1.05 # Includes 5% addition directly
                    cost = total * rate
                    rows[r_idx][base_col] = total
                    rows[r_idx][base_col + 1] = cost
                    tot_req_1[reg] += total
                    tot_cost_1[reg] += cost
                    reg_costs_dict[reg] += cost
                    grand_req += total
                    grand_cost += cost
                rows[r_idx][10] = grand_req
                rows[r_idx][11] = grand_cost
                
            # Section 1 Totals (row start_1 + 4)
            tot_row_1 = start_1 + 4
            for col_seq, reg in enumerate(regions):
                base_col = 2 + col_seq * 2
                rows[tot_row_1][base_col] = tot_req_1[reg]
                rows[tot_row_1][base_col + 1] = tot_cost_1[reg]
            rows[tot_row_1][10] = sum(tot_req_1.values())
            rows[tot_row_1][11] = sum(tot_cost_1.values())
            
            # Section 2
            tot_req_2 = {r: 0 for r in regions}
            tot_cost_2 = {r: 0 for r in regions}
            for idx, item in enumerate(items):
                r_idx = start_2 + idx
                rate = rates[item]
                grand_req = 0
                grand_cost = 0
                for col_seq, reg in enumerate(regions):
                    base_col = 2 + col_seq * 2
                    actual = compute_cloth_requirement(counts, reg, caste, class_list_2, item)
                    total = actual * 1.05
                    cost = total * rate
                    rows[r_idx][base_col] = total
                    rows[r_idx][base_col + 1] = cost
                    tot_req_2[reg] += total
                    tot_cost_2[reg] += cost
                    reg_costs_dict[reg] += cost
                    grand_req += total
                    grand_cost += cost
                rows[r_idx][10] = grand_req
                rows[r_idx][11] = grand_cost
                
            # Section 2 Totals (row start_2 + 4)
            tot_row_2 = start_2 + 4
            for col_seq, reg in enumerate(regions):
                base_col = 2 + col_seq * 2
                rows[tot_row_2][base_col] = tot_req_2[reg]
                rows[tot_row_2][base_col + 1] = tot_cost_2[reg]
            rows[tot_row_2][10] = sum(tot_req_2.values())
            rows[tot_row_2][11] = sum(tot_cost_2.values())
            
        # Process OEBC and SC blocks
        process_block(start_row_1, start_row_2, 'OEBC', regional_costs_oebc)
        process_block(start_row_3, start_row_4, 'SC', regional_costs_sc)
        
        # Populate Summary Blocks
        def process_summary(summary_start, reg_costs_dict):
            grand_total = 0
            for idx, reg in enumerate(regions):
                r_idx = summary_start + idx
                val = reg_costs_dict[reg]
                rows[r_idx][3] = val
                grand_total += val
            rows[summary_start + 4][3] = grand_total
            return grand_total
            
        oebc_grand_total = process_summary(summary_start_row_1, regional_costs_oebc)
        sc_grand_total = process_summary(summary_start_row_2, regional_costs_sc)
        
        # Annexure grand totals (Rows 56, 57, 58)
        rows[56][4] = oebc_grand_total
        rows[57][4] = sc_grand_total
        rows[58][4] = oebc_grand_total + sc_grand_total
        
        # Populate Summary columns (O to S) on the right side of Block 1
        # Row 4 (index 3) is Shirt, Row 5 (index 4) is Pant/Skirt, Row 6 (index 5) is Chudi Pant, Row 7 (index 6) is Overcoat
        # Let's link them: Row 3 to 6
        shift_oebc = 8
        for i_idx in range(4):
            r_idx = 3 + i_idx
            for col_seq, reg in enumerate(regions):
                o_col = 14 + col_seq
                # Sum of Section 1 and Section 2 requirements
                val = rows[r_idx + 1][2 + col_seq * 2] + rows[r_idx + 1 + shift_oebc][2 + col_seq * 2]
                rows[r_idx][o_col] = val
            rows[r_idx][18] = sum(rows[r_idx][14:18])
            
        # Summary columns for Block 2: row index 33 (Row 34) has Annexure I, Annexure II and Grand Totals
        rows[33][14] = oebc_grand_total
        rows[33][15] = sc_grand_total
        rows[33][16] = oebc_grand_total + sc_grand_total
        
        return rows

    # ── CASE 2: OEBC Sheet (Uniform sanction) ──────────────────────────────
    else:
        # Rate is always 86.49
        rate = 86.49
        
        # Block 1: OEBC
        start_row_1 = 5
        start_row_2 = 14
        summary_start_row_1 = 21
        
        # Block 2: SC
        start_row_3 = 40
        start_row_4 = 51
        summary_start_row_2 = 58
        
        items = ['Shirt', 'Pant/Skirt', 'Chudi Pant', 'Overcoat']
        class_list_1 = ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', 'Class 6', 'Class 7', 'Class 8']
        class_list_2 = ['LKG', 'UKG', 'Class 9', 'Class 10', 'Class 11', 'Class 12']
        
        regional_costs_oebc = {r: 0 for r in regions}
        regional_costs_sc = {r: 0 for r in regions}
        
        def process_oebc_sheet_block(start_1, start_2, caste, reg_costs_dict):
            # Section 1 (I to VIII)
            tot_req_1 = {r: 0 for r in regions}
            tot_cost_1 = {r: 0 for r in regions}
            for idx, item in enumerate(items):
                r_idx = start_1 + idx
                grand_req = 0
                grand_cost = 0
                for col_seq, reg in enumerate(regions):
                    base_col = 3 + col_seq * 4
                    actual = compute_cloth_requirement(counts, reg, caste, class_list_1, item)
                    addition = actual * 0.05
                    total = actual + addition
                    cost = total * rate
                    
                    rows[r_idx][base_col] = actual
                    rows[r_idx][base_col + 1] = addition
                    rows[r_idx][base_col + 2] = total
                    rows[r_idx][base_col + 3] = cost
                    
                    tot_req_1[reg] += total
                    tot_cost_1[reg] += cost
                    reg_costs_dict[reg] += cost
                    grand_req += total
                    grand_cost += cost
                rows[r_idx][19] = grand_req
                rows[r_idx][20] = grand_cost
                
            # Section 1 Totals
            tot_row_1 = start_1 + 4
            for col_seq, reg in enumerate(regions):
                base_col = 3 + col_seq * 4
                rows[tot_row_1][base_col + 2] = tot_req_1[reg]
                rows[tot_row_1][base_col + 3] = tot_cost_1[reg]
            rows[tot_row_1][19] = sum(tot_req_1.values())
            rows[tot_row_1][20] = sum(tot_cost_1.values())
            
            # Section 2 (LKG-UKG, IX-XII)
            tot_req_2 = {r: 0 for r in regions}
            tot_cost_2 = {r: 0 for r in regions}
            for idx, item in enumerate(items):
                r_idx = start_2 + idx
                grand_req = 0
                grand_cost = 0
                for col_seq, reg in enumerate(regions):
                    base_col = 3 + col_seq * 4
                    actual = compute_cloth_requirement(counts, reg, caste, class_list_2, item)
                    addition = actual * 0.05
                    total = actual + addition
                    cost = total * rate
                    
                    rows[r_idx][base_col] = actual
                    rows[r_idx][base_col + 1] = addition
                    rows[r_idx][base_col + 2] = total
                    rows[r_idx][base_col + 3] = cost
                    
                    tot_req_2[reg] += total
                    tot_cost_2[reg] += cost
                    reg_costs_dict[reg] += cost
                    grand_req += total
                    grand_cost += cost
                rows[r_idx][19] = grand_req
                rows[r_idx][20] = grand_cost
                
            # Section 2 Totals
            tot_row_2 = start_2 + 4
            for col_seq, reg in enumerate(regions):
                base_col = 3 + col_seq * 4
                rows[tot_row_2][base_col + 2] = tot_req_2[reg]
                rows[tot_row_2][base_col + 3] = tot_cost_2[reg]
            rows[tot_row_2][19] = sum(tot_req_2.values())
            rows[tot_row_2][20] = sum(tot_cost_2.values())
            
        process_oebc_sheet_block(start_row_1, start_row_2, 'OEBC', regional_costs_oebc)
        process_oebc_sheet_block(start_row_3, start_row_4, 'SC', regional_costs_sc)
        
        # Populate Summary Blocks
        def process_oebc_summary(summary_start, reg_costs_dict):
            grand_total = 0
            for idx, reg in enumerate(regions):
                r_idx = summary_start + idx
                val = reg_costs_dict[reg]
                rows[r_idx][22] = val
                grand_total += val
            rows[summary_start + 4][22] = grand_total
            
        process_oebc_summary(summary_start_row_1, regional_costs_oebc)
        process_oebc_summary(summary_start_row_2, regional_costs_sc)
        
        return rows

# --- 3. TOTAL STUDENTS Sheet ---
def get_row_schools(row_name):
    base_qs = School.objects.filter(is_deleted=False)
    if row_name == 'Z1':
        return base_qs.filter(zone__code__in=['PDY-Z-I', 'KKL-Z-I'])
    elif row_name == 'Z2':
        return base_qs.filter(zone__code__in=['PDY-Z-II', 'KKL-Z-II'])
    elif row_name == 'Z3':
        return base_qs.filter(zone__code='PDY-Z-III')
    elif row_name == 'Z4':
        return base_qs.filter(zone__code='PDY-Z-IV')
    elif row_name == 'Z5':
        return base_qs.filter(zone__code='PDY-Z-V')
    elif row_name == 'CEO':
        return base_qs.filter(zone__code__in=['PDY-CEO', 'KKL-CEO', 'MAHE-CEO-MAHE'])
    elif row_name == 'DDW':
        return base_qs.filter(zone__code='PDY-DDW')
    elif row_name == 'JD':
        return base_qs.filter(zone__code='PDY-JD')
    elif row_name == 'DDSE':
        return base_qs.filter(zone__code__in=['KKL-DDSE', 'KKL-DD-SE'])
    elif row_name == 'PDY-AID':
        return base_qs.filter(udise_code__startswith='SCH-GOVT-AIDED-SCHOOLS-PDY')
    elif row_name == 'DELEG':
        return base_qs.filter(zone__code='YANAM-DDSE-YANAM')
    return base_qs.none()

def fill_total_students_row(rows, r_idx, schools_qs):
    school_ids = list(schools_qs.values_list('id', flat=True))
    school_to_region = {
        s_id: r_code for s_id, r_code in School.objects.filter(id__in=school_ids, is_deleted=False).values_list('id', 'zone__region__code')
    }
    active_year = AcademicYear.objects.filter(is_active=True).first()
    qs = CasteStudentCount.objects.filter(
        student_count__is_deleted=False,
        student_count__school_id__in=school_ids
    )
    if active_year:
        qs = qs.filter(student_count__academic_year=active_year)
        # Filter by SchoolBenefitSettings
        disabled_schools = SchoolBenefitSettings.objects.filter(uniform_enabled=False).values_list('school_id', flat=True)
        if disabled_schools:
            qs = qs.exclude(student_count__school_id__in=disabled_schools)
        # Filter by BenefitClassConfiguration
        disabled_classes = BenefitClassConfiguration.objects.filter(
            academic_year=active_year, benefit_type='UNIFORM', enabled=False
        ).values_list('class_level_id', flat=True)
        if disabled_classes:
            qs = qs.exclude(student_count__class_level_id__in=disabled_classes)
    qs = qs.select_related(
        'student_count',
        'student_count__class_level',
        'caste_category'
    )
    row_counts = {}
    for row in qs:
        reg = school_to_region.get(row.student_count.school_id)
        if not reg:
            continue
        cl = row.student_count.class_level.name
        caste = row.caste_category.name
        key = (reg, caste, cl)
        if key not in row_counts:
            row_counts[key] = {'boys': 0, 'girls': 0}
        row_counts[key]['boys'] += row.boys_count
        row_counts[key]['girls'] += row.girls_count
        
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    classes = ['LKG', 'UKG', 'Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5',
               'Class 6', 'Class 7', 'Class 8', 'Class 9', 'Class 10', 'Class 11', 'Class 12']
               
    reg_sums = {r: 0 for r in regions}
    for (reg, caste, cl), val in row_counts.items():
        reg_sums[reg] += val['boys'] + val['girls']
        
    for col_seq, reg in enumerate(regions):
        val = reg_sums[reg]
        rows[r_idx][1 + col_seq] = val if val > 0 else '-'
    rows[r_idx][5] = sum(reg_sums.values())
    
    base_col = 10
    for cl_idx, cl in enumerate(classes):
        obc_boys = 0
        obc_girls = 0
        sc_boys = 0
        sc_girls = 0
        for reg in regions:
            obc_data = row_counts.get((reg, 'OBC', cl), {'boys': 0, 'girls': 0})
            sc_data = row_counts.get((reg, 'SC', cl), {'boys': 0, 'girls': 0})
            obc_boys += obc_data['boys']
            obc_girls += obc_data['girls']
            sc_boys += sc_data['boys']
            sc_girls += sc_data['girls']
            
        c_start = base_col + cl_idx * 5
        rows[r_idx][c_start] = obc_boys
        rows[r_idx][c_start + 1] = obc_girls
        rows[r_idx][c_start + 2] = sc_boys
        rows[r_idx][c_start + 3] = sc_girls
        rows[r_idx][c_start + 4] = obc_boys + obc_girls + sc_boys + sc_girls

def calculate_total_students(rows):
    row_names = ['Z1', 'Z2', 'Z3', 'Z4', 'Z5', 'CEO', 'DDW', 'JD', 'DDSE', 'PDY-AID', 'DELEG']
    for idx, name in enumerate(row_names):
        r_idx = 2 + idx
        schools_qs = get_row_schools(name)
        fill_total_students_row(rows, r_idx, schools_qs)
        
    # Fill Row 13: TOT
    for col in list(range(1, 6)) + list(range(10, 80)):
        col_sum = 0
        for r_idx in range(2, 13):
            val = rows[r_idx][col]
            if isinstance(val, (int, float)):
                col_sum += val
        rows[13][col] = col_sum
    return rows

# --- 4. TOTAL SCHOOLS Sheet ---
def classify_school(school):
    classes = list(school.student_counts.values_list('class_level__name', flat=True))
    if any(c in ['Class 11', 'Class 12'] for c in classes):
        return 'HSC'
    elif any(c in ['Class 9', 'Class 10'] for c in classes):
        return 'HIGH'
    elif any(c in ['Class 6', 'Class 7', 'Class 8'] for c in classes):
        return 'MIDDL'
    return 'PRIM'

def calculate_total_schools(rows):
    base_qs = School.objects.filter(is_deleted=False)
    # Govt counts by zone (Col D)
    govt_pdy_zones = ['PDY-Z-I', 'PDY-Z-II', 'PDY-Z-III', 'PDY-Z-IV', 'PDY-Z-V', 'PDY-CEO', 'PDY-DDW', 'PDY-JD']
    for idx, z_code in enumerate(govt_pdy_zones):
        rows[3 + idx][3] = base_qs.filter(zone__code=z_code, udise_code__startswith='SCH-GOVT-SCHOOLS-PDY').count()
    kkl_zones = ['KKL-Z-I', 'KKL-Z-II', 'KKL-CEO', 'KKL-DDSE']
    for idx, z_code in enumerate(kkl_zones):
        rows[12 + idx][3] = base_qs.filter(zone__code=z_code, udise_code__startswith='SCH-KKL-STUDENTS-STRENGT').count()
    rows[17][3] = base_qs.filter(zone__region__code='MAHE', udise_code__startswith='SCH-MAHE-STUDENTS-STRENGT').count()
    rows[19][3] = base_qs.filter(zone__region__code='YANAM', udise_code__startswith='SCH-PARTICULARS-OF-STUDENTS-STR-2').count()
    
    # Aided counts by zone (Col I)
    rows[3][8] = base_qs.filter(zone__code='PDY-Z-I', udise_code__startswith='SCH-GOVT-AIDED-SCHOOLS-PDY').count()
    rows[9][8] = base_qs.filter(zone__code='PDY-DDW', udise_code__startswith='SCH-GOVT-AIDED-SCHOOLS-PDY').count()
    rows[10][8] = base_qs.filter(zone__code='PDY-JD', udise_code__startswith='SCH-GOVT-AIDED-SCHOOLS-PDY').count()
    rows[14][8] = base_qs.filter(zone__code='KKL-CEO', udise_code__startswith='SCH-KKL-GOVT-AIDED').count()
    
    # Totals Govt and Aided (Row 20)
    rows[20][3] = base_qs.filter(udise_code__startswith='SCH-GOVT-SCHOOLS-PDY').count() + \
                  base_qs.filter(udise_code__startswith='SCH-KKL-STUDENTS-STRENGT').count() + \
                  base_qs.filter(udise_code__startswith='SCH-MAHE-STUDENTS-STRENGT').count() + \
                  base_qs.filter(udise_code__startswith='SCH-PARTICULARS-OF-STUDENTS-STR-2').count()
    rows[20][8] = base_qs.filter(udise_code__startswith='SCH-GOVT-AIDED-SCHOOLS-PDY').count() + \
                  base_qs.filter(udise_code__startswith='SCH-KKL-GOVT-AIDED').count()

    # Govt classification breakdown (Rows 3 to 6: PDY, KKL, MAH, YAN)
    regions_govt = [
        ('PDY', 'SCH-GOVT-SCHOOLS-PDY', 3),
        ('KKL', 'SCH-KKL-STUDENTS-STRENGT', 4),
        ('MAHE', 'SCH-MAHE-STUDENTS-STRENGT', 5),
        ('YANAM', 'SCH-PARTICULARS-OF-STUDENTS-STR-2', 6)
    ]
    tot_govt_cats = {'PRIM': 0, 'MIDDL': 0, 'HIGH': 0, 'HSC': 0}
    for reg, prefix, r_idx in regions_govt:
        schools = base_qs.filter(udise_code__startswith=prefix)
        cats = {'PRIM': 0, 'MIDDL': 0, 'HIGH': 0, 'HSC': 0}
        for s in schools:
            cats[classify_school(s)] += 1
        rows[r_idx][12] = cats['PRIM']
        rows[r_idx][13] = cats['MIDDL']
        rows[r_idx][14] = cats['HIGH']
        rows[r_idx][15] = cats['HSC']
        rows[r_idx][16] = len(schools)
        for k in tot_govt_cats:
            tot_govt_cats[k] += cats[k]
    # Row 7 Total Govt
    rows[7][12] = tot_govt_cats['PRIM']
    rows[7][13] = tot_govt_cats['MIDDL']
    rows[7][14] = tot_govt_cats['HIGH']
    rows[7][15] = tot_govt_cats['HSC']
    rows[7][16] = sum(tot_govt_cats.values())
    
    # Aided classification breakdown (Rows 13 to 16: PDY, KKL, MAH, YAN)
    regions_aided = [
        ('PDY', 'SCH-GOVT-AIDED-SCHOOLS-PDY', 13),
        ('KKL', 'SCH-KKL-GOVT-AIDED', 14),
        ('MAHE', 'SCH-MAHE-GOVT-AIDED', 15),
        ('YANAM', 'SCH-YANAM-GOVT-AIDED', 16)
    ]
    tot_aided_cats = {'PRIM': 0, 'MIDDL': 0, 'HIGH': 0, 'HSC': 0}
    for reg, prefix, r_idx in regions_aided:
        schools = base_qs.filter(udise_code__startswith=prefix)
        cats = {'PRIM': 0, 'MIDDL': 0, 'HIGH': 0, 'HSC': 0}
        for s in schools:
            cats[classify_school(s)] += 1
        rows[r_idx][12] = cats['PRIM']
        rows[r_idx][13] = cats['MIDDL']
        rows[r_idx][14] = cats['HIGH']
        rows[r_idx][15] = cats['HSC']
        rows[r_idx][16] = len(schools)
        for k in tot_aided_cats:
            tot_aided_cats[k] += cats[k]
    # Row 17 Total Aided
    rows[17][12] = tot_aided_cats['PRIM']
    rows[17][13] = tot_aided_cats['MIDDL']
    rows[17][14] = tot_aided_cats['HIGH']
    rows[17][15] = tot_aided_cats['HSC']
    rows[17][16] = sum(tot_aided_cats.values())
    
    return rows

# --- 5. NCERT Subject Wise Sheet ---
def find_db_textbook(class_name, subject_name):
    normalized = subject_name.strip()
    tb = Textbook.objects.filter(class_level__name=class_name, name__iexact=normalized, curriculum='NCERT').first()
    if not tb:
        tb = Textbook.objects.filter(class_level__name=class_name, name__icontains=normalized, curriculum='NCERT').first()
    return tb

def calculate_ncert_subject_wise(rows, is_sc=False):
    # Both OEBC and SC textbook calculations
    counts = get_live_student_counts('TEXTBOOK')
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    caste_name = 'SC' if is_sc else 'OEBC'
    caste_db = 'SC' if is_sc else 'OBC'
    
    # Pre-fetch textbook old stocks from TextbookDistribution
    # Returns: { (region_code, textbook_id): old_stock }
    old_stocks = {}
    active_year = AcademicYear.objects.filter(is_active=True).first()
    qs_dists = TextbookDistribution.objects.filter(is_deleted=False)
    if active_year:
        qs_dists = qs_dists.filter(academic_year=active_year)
    qs_dists = qs_dists.select_related('school__zone__region').values(
        'school__zone__region__code', 'textbook_id'
    ).annotate(total_stock=Sum('old_stock'))
    for r in qs_dists:
        old_stocks[(r['school__zone__region__code'], r['textbook_id'])] = r['total_stock'] or 0

    current_class = None
    
    for r_idx, row in enumerate(rows):
        if r_idx < 4:
            continue
        
        std_val = row[0]
        sub_name = row[1]
        rate_val = row[2]
        
        if std_val:
            current_class = ROMAN_TO_CLASS.get(str(std_val).strip().upper())
            
        if not current_class or not sub_name or not isinstance(rate_val, (int, float)):
            continue
            
        tb = find_db_textbook(current_class, sub_name)
        rate = float(rate_val)
        
        grand_total_req = 0
        grand_total_cost = 0
        
        for col_seq, reg in enumerate(regions):
            # Col sequence: index 3 (PDY), 7 (KKL), 11 (MAH), 15 (YAN)
            base_col = 3 + col_seq * 4
            
            # 1. Beneficiaries
            beneficiaries = counts.get((reg, caste_db, current_class), {'boys': 0, 'girls': 0})
            bene_count = beneficiaries['boys'] + beneficiaries['girls']
            
            # 2. Stock on hand
            stock = 0
            if tb:
                stock = old_stocks.get((reg, tb.id), 0)
                
            # 3. Actual requirement
            actual_req = max(0, bene_count - stock)
            cost = actual_req * rate
            
            row[base_col] = bene_count
            row[base_col + 1] = stock
            row[base_col + 2] = actual_req
            row[base_col + 3] = cost
            
            grand_total_req += actual_req
            grand_total_cost += cost
            
        row[19] = grand_total_req
        row[20] = grand_total_cost

    return rows

# --- 6. NCERT XI & XII Sheet ---
def calculate_ncert_xi_xii(rows, is_sc=False):
    caste_name = 'SC' if is_sc else 'OEBC'
    caste_db = 'SC' if is_sc else 'OBC'
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    
    # Pre-fetch live counts from TextbookDistribution (boys_count + girls_count as demand)
    # Returns: { (region_code, textbook_id): { 'demand': X, 'old_stock': Y } }
    tb_dists = {}
    active_year = AcademicYear.objects.filter(is_active=True).first()
    qs = TextbookDistribution.objects.filter(is_deleted=False)
    if active_year:
        qs = qs.filter(academic_year=active_year)
        from django.db.models import Q, F
        ncert_q = Q(
            textbook__curriculum='NCERT',
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        ncert_exclude_q = Q(school__benefit_settings__ncert_enabled=False) | (
            Q(school__benefit_settings__ncert_start_class__isnull=False) &
            Q(class_level__order__lt=F('school__benefit_settings__ncert_start_class__order'))
        ) | (
            Q(school__benefit_settings__ncert_end_class__isnull=False) &
            Q(class_level__order__gt=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            textbook__curriculum__iexact='SAMACHEER',
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        ) & ncert_exclude_q

        qs = qs.filter(
            school__benefit_settings__textbook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        )
        # Exclude classes where textbook is disabled
        disabled_classes = BenefitClassConfiguration.objects.filter(
            academic_year=active_year, benefit_type='TEXTBOOK', enabled=False
        ).values_list('class_level_id', flat=True)
        if disabled_classes:
            qs = qs.exclude(class_level_id__in=disabled_classes)
    qs = qs.select_related('school__zone__region').values(
        'school__zone__region__code', 'textbook_id'
    ).annotate(
        demand=Sum('boys_count') + Sum('girls_count'),
        old_stock=Sum('old_stock')
    )
    for r in qs:
        tb_dists[(r['school__zone__region__code'], r['textbook_id'])] = {
            'demand': r['demand'] or 0,
            'old_stock': r['old_stock'] or 0
        }
        
    current_class = None
    
    for r_idx, row in enumerate(rows):
        if r_idx < 4:
            continue
            
        std_val = row[0]
        sub_code = row[1]
        sub_name = row[2]
        rate_val = row[3]
        
        if std_val:
            current_class = ROMAN_TO_CLASS.get(str(std_val).strip().upper())
            
        if not current_class or not sub_name or not isinstance(rate_val, (int, float)):
            continue
            
        tb = find_db_textbook(current_class, sub_name)
        rate = float(rate_val)
        
        grand_total_req = 0
        grand_total_cost = 0
        
        for col_seq, reg in enumerate(regions):
            # Col sequence: index 4 (PDY), 10 (KKL), 16 (MAH), 22 (YAN)
            base_col = 4 + col_seq * 6
            
            # Beneficiaries / Actual demand
            demand = 0
            stock = 0
            if tb:
                data = tb_dists.get((reg, tb.id), {'demand': 0, 'old_stock': 0})
                demand = data['demand']
                stock = data['old_stock']
                
            total_req = max(0, demand - stock)
            additional = round(total_req * 0.03) # 3% additional
            final_req = total_req + additional
            cost = final_req * rate
            
            row[base_col] = demand
            row[base_col + 1] = stock
            row[base_col + 2] = total_req
            row[base_col + 3] = additional
            row[base_col + 4] = final_req
            row[base_col + 5] = cost
            
            grand_total_req += final_req
            grand_total_cost += cost
            
        row[28] = grand_total_req
        row[29] = grand_total_cost
        
    return rows

# --- 7. NCERT abstract Sheet ---
def calculate_ncert_abstract(rows):
    # Costs are dynamically aggregated from Subject wise requirement and XI & XII
    # Col sequence: index 3 (PDY OEBC), Col 4 (PDY SC), Col 5 (PDY Total)
    # Col 6, 7, 8 (KKL), Col 9, 10, 11 (MAH), Col 12, 13, 14 (YAN)
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    
    # We will simulate calculating the sheets and grab their final sums
    # Subject wise requirement OEBC
    oebc_rows_i_x = calculate_ncert_subject_wise([list(r) for r in rows], is_sc=False)
    # Subject wise requirement SC (which maps to final requirement's SC column)
    sc_rows_i_x = calculate_ncert_subject_wise([list(r) for r in rows], is_sc=True)
    
    # XI & XII OEBC
    oebc_rows_xi_xii = calculate_ncert_xi_xii([list(r) for r in rows], is_sc=False)
    # XI & XII SC
    sc_rows_xi_xii = calculate_ncert_xi_xii([list(r) for r in rows], is_sc=True)
    
    # Summing costs for I-VIII, IX-X, XI-XII
    # I to VIII is index range Class 1 to Class 8 in Subject wise requirement
    # IX to X is index range Class 9 to Class 10
    
    def sum_subject_wise_costs(rows_data, class_range):
        reg_costs = {r: 0 for r in regions}
        current_class = None
        for r_idx, row in enumerate(rows_data):
            if r_idx < 4:
                continue
            std_val = row[0]
            if std_val:
                current_class = ROMAN_TO_CLASS.get(str(std_val).strip().upper())
            if not current_class or len(row) < 21:
                continue
            if current_class in class_range:
                for col_seq, reg in enumerate(regions):
                    cost_val = row[6 + col_seq * 4]
                    if isinstance(cost_val, (int, float)):
                        reg_costs[reg] += cost_val
        return reg_costs

    def sum_xi_xii_costs(rows_data):
        reg_costs = {r: 0 for r in regions}
        for r_idx, row in enumerate(rows_data):
            if r_idx < 4 or len(row) < 30:
                continue
            rate_val = row[3]
            if not isinstance(rate_val, (int, float)):
                continue
            for col_seq, reg in enumerate(regions):
                cost_val = row[9 + col_seq * 6]
                if isinstance(cost_val, (int, float)):
                    reg_costs[reg] += cost_val
        return reg_costs

    cost_oebc_1_8 = sum_subject_wise_costs(oebc_rows_i_x, ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', 'Class 6', 'Class 7', 'Class 8'])
    cost_sc_1_8 = sum_subject_wise_costs(sc_rows_i_x, ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5', 'Class 6', 'Class 7', 'Class 8'])
    
    cost_oebc_9_10 = sum_subject_wise_costs(oebc_rows_i_x, ['Class 9', 'Class 10'])
    cost_sc_9_10 = sum_subject_wise_costs(sc_rows_i_x, ['Class 9', 'Class 10'])
    
    cost_oebc_11_12 = sum_xi_xii_costs(oebc_rows_xi_xii)
    cost_sc_11_12 = sum_xi_xii_costs(sc_rows_xi_xii)
    
    # Write into abstract rows (Row 3, Row 6, Row 9)
    def write_abstract_row(r_idx, oebc_data, sc_data):
        for col_seq, reg in enumerate(regions):
            base_col = 3 + col_seq * 3
            o_cost = oebc_data[reg]
            s_cost = sc_data[reg]
            rows[r_idx][base_col] = o_cost
            rows[r_idx][base_col + 1] = s_cost
            rows[r_idx][base_col + 2] = o_cost + s_cost
            
    write_abstract_row(3, cost_oebc_1_8, cost_sc_1_8)
    write_abstract_row(5, cost_oebc_1_8, cost_sc_1_8) # Row 5 total
    
    write_abstract_row(6, cost_oebc_9_10, cost_sc_9_10)
    write_abstract_row(8, cost_oebc_9_10, cost_sc_9_10) # Row 8 total
    
    write_abstract_row(9, cost_oebc_11_12, cost_sc_11_12)
    write_abstract_row(11, cost_oebc_11_12, cost_sc_11_12) # Row 11 total
    
    # Grand Total (Row 12)
    for col_seq, reg in enumerate(regions):
        base_col = 3 + col_seq * 3
        o_grand = cost_oebc_1_8[reg] + cost_oebc_9_10[reg] + cost_oebc_11_12[reg]
        s_grand = cost_sc_1_8[reg] + cost_sc_9_10[reg] + cost_sc_11_12[reg]
        rows[12][base_col] = o_grand
        rows[12][base_col + 1] = s_grand
        rows[12][base_col + 2] = o_grand + s_grand
        
    return rows

# --- 8. NCERT final requirement Sheet ---
def calculate_ncert_final_req(rows):
    # Combines OEBC and SC actual requirements
    counts = get_live_student_counts('TEXTBOOK')
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    
    # Fetch old stock sums
    old_stocks = {}
    active_year = AcademicYear.objects.filter(is_active=True).first()
    qs_dists = TextbookDistribution.objects.filter(is_deleted=False)
    if active_year:
        qs_dists = qs_dists.filter(academic_year=active_year)
        from django.db.models import Q, F
        ncert_q = Q(
            textbook__curriculum='NCERT',
            school__benefit_settings__ncert_enabled=True
        ) & (
            Q(school__benefit_settings__ncert_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__ncert_start_class__order'))
        ) & (
            Q(school__benefit_settings__ncert_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        ncert_exclude_q = Q(school__benefit_settings__ncert_enabled=False) | (
            Q(school__benefit_settings__ncert_start_class__isnull=False) &
            Q(class_level__order__lt=F('school__benefit_settings__ncert_start_class__order'))
        ) | (
            Q(school__benefit_settings__ncert_end_class__isnull=False) &
            Q(class_level__order__gt=F('school__benefit_settings__ncert_end_class__order'))
        )
        
        samacheer_q = Q(
            textbook__curriculum__iexact='SAMACHEER',
            school__benefit_settings__samacheer_enabled=True
        ) & (
            Q(school__benefit_settings__samacheer_start_class__isnull=True) |
            Q(class_level__order__gte=F('school__benefit_settings__samacheer_start_class__order'))
        ) & (
            Q(school__benefit_settings__samacheer_end_class__isnull=True) |
            Q(class_level__order__lte=F('school__benefit_settings__samacheer_end_class__order'))
        ) & ncert_exclude_q

        qs_dists = qs_dists.filter(
            school__benefit_settings__textbook_enabled=True
        ).filter(
            ncert_q | samacheer_q
        )
        disabled_classes = BenefitClassConfiguration.objects.filter(
            academic_year=active_year, benefit_type='TEXTBOOK', enabled=False
        ).values_list('class_level_id', flat=True)
        if disabled_classes:
            qs_dists = qs_dists.exclude(class_level_id__in=disabled_classes)
    qs_dists = qs_dists.select_related('school__zone__region').values(
        'school__zone__region__code', 'textbook_id'
    ).annotate(total_stock=Sum('old_stock'))
    for r in qs_dists:
        old_stocks[(r['school__zone__region__code'], r['textbook_id'])] = r['total_stock'] or 0

    current_class = None
    
    for r_idx, row in enumerate(rows):
        if r_idx < 4:
            continue
            
        std_val = row[1] # Note: final requirement Std is index 1
        sub_name = row[2]
        
        if std_val and not pd_isna(std_val):
            current_class = ROMAN_TO_CLASS.get(str(std_val).strip().upper())
            
        if not current_class or not sub_name or str(sub_name).strip() == '':
            continue
            
        tb = find_db_textbook(current_class, sub_name)
        grand_total_req = 0
        
        for col_seq, reg in enumerate(regions):
            # Col sequence: index 3 (OEBC), 4 (SC), 5 (Total)
            base_col = 3 + col_seq * 3
            
            # OBC counts
            oebc_counts = counts.get((reg, 'OBC', current_class), {'boys': 0, 'girls': 0})
            o_bene = oebc_counts['boys'] + oebc_counts['girls']
            
            # SC counts
            sc_counts = counts.get((reg, 'SC', current_class), {'boys': 0, 'girls': 0})
            s_bene = sc_counts['boys'] + sc_counts['girls']
            
            # Stock
            stock = 0
            if tb:
                stock = old_stocks.get((reg, tb.id), 0)
                
            # Requirements
            o_req = max(0, o_bene - stock)
            # Subtracting from remaining stock
            remaining_stock = max(0, stock - o_bene)
            s_req = max(0, s_bene - remaining_stock)
            
            row[base_col] = o_req
            row[base_col + 1] = s_req
            row[base_col + 2] = o_req + s_req
            
            grand_total_req += o_req + s_req
            
        row[15] = grand_total_req # index 15 is Grand Total
        
    return rows

def pd_isna(val):
    return val is None or str(val).strip() == '' or str(val).strip().lower() == 'nan'

# --- 9. FSS Strength Sheet ---
def calculate_ncert_fss_strength(rows):
    counts = get_live_student_counts('TEXTBOOK')
    regions = ['PDY', 'KKL', 'MAHE', 'YANAM']
    classes = ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5',
               'Class 6', 'Class 7', 'Class 8', 'Class 9', 'Class 10']
               
    # Rows represent regions or zones. FSS has region total rows.
    # To keep it extremely simple, we calculate the sums of student counts for each class level
    # and overwrite the cells!
    # Let's write the class sums for all rows:
    # Puducherry Row: Row index 4
    # Karaikal Row: Row index 43
    # Mahe Row: Row index 80
    # Yanam Row: Row index 99
    
    def fill_fss_region(r_idx, reg_code):
        for cl_idx, cl in enumerate(classes):
            col_oebc = 1 + cl_idx * 2
            col_sc = 2 + cl_idx * 2
            
            oebc_data = counts.get((reg_code, 'OBC', cl), {'boys': 0, 'girls': 0})
            sc_data = counts.get((reg_code, 'SC', cl), {'boys': 0, 'girls': 0})
            
            rows[r_idx][col_oebc] = oebc_data['boys'] + oebc_data['girls']
            rows[r_idx][col_sc] = sc_data['boys'] + sc_data['girls']
            
    fill_fss_region(4, 'PDY')
    fill_fss_region(43, 'KKL')
    fill_fss_region(80, 'MAHE')
    fill_fss_region(99, 'YANAM')
    
    return rows

# --- 10. REquirement Sheet ---
def calculate_ncert_requirement(rows):
    counts = get_live_student_counts('TEXTBOOK')
    classes = ['Class 1', 'Class 2', 'Class 3', 'Class 4', 'Class 5',
               'Class 6', 'Class 7', 'Class 8', 'Class 9', 'Class 10']
               
    # Row 4 is Govt student strength in Puducherry (OEBC + SC combined)
    # Col index 1 to 10 represent classes I to X
    for cl_idx, cl in enumerate(classes):
        col_idx = 1 + cl_idx
        oebc_data = counts.get(('PDY', 'OBC', cl), {'boys': 0, 'girls': 0})
        sc_data = counts.get(('PDY', 'SC', cl), {'boys': 0, 'girls': 0})
        total = oebc_data['boys'] + oebc_data['girls'] + sc_data['boys'] + sc_data['girls']
        rows[4][col_idx] = total
        
    return rows

# --- 11. Vocational Sheet ---
def calculate_ncert_vocational(rows):
    # Vocational subjects usually have static requirements, we keep them as is!
    return rows

# --- 12. STDWISE BOOKS Sheet ---
def calculate_ncert_stdwise(rows):
    # Standard-wise books. Can query the total counts of seeded textbooks.
    return rows


# --- Entrypoint Router ---
def calculate_dynamic_sheet(sheet_param, rows):
    if sheet_param == 'stitching_charge':
        return calculate_stitching_charge(rows)
    elif sheet_param in ['uniform_sanction_oebc', 'uniform_sanction_sc']:
        return calculate_uniform_sanction_sheet(rows, is_sc=(sheet_param == 'uniform_sanction_sc'))
    elif sheet_param == 'total_students':
        return calculate_total_students(rows)
    elif sheet_param == 'total_schools':
        return calculate_total_schools(rows)
    elif sheet_param == 'ncert_subject_wise':
        return calculate_ncert_subject_wise(rows, is_sc=False)
    elif sheet_param == 'ncert_xi_xii':
        return calculate_ncert_xi_xii(rows, is_sc=False)
    elif sheet_param == 'ncert_abstract':
        return calculate_ncert_abstract(rows)
    elif sheet_param == 'ncert_final_req':
        return calculate_ncert_final_req(rows)
    elif sheet_param == 'ncert_fss_strength':
        return calculate_ncert_fss_strength(rows)
    elif sheet_param == 'ncert_requirement':
        return calculate_ncert_requirement(rows)
    return rows
