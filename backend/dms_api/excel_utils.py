"""
Excel Template Generation and Import Utilities
"""

import pandas as pd
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils.dataframe import dataframe_to_rows
from io import BytesIO
from django.http import HttpResponse


class ExcelTemplateGenerator:
    """Generate Excel templates for bulk data import"""
    
    @staticmethod
    def create_template(sheet_name, columns, instructions=None, data_rows=None):
        """
        Create an Excel template with headers and instructions
        
        Args:
            sheet_name: Name of the main sheet
            columns: List of column names (use * for required fields)
            instructions: List of instruction strings
        
        Returns:
            BytesIO buffer with Excel file
        """
        wb = Workbook()
        
        # Main data sheet
        ws = wb.active
        ws.title = sheet_name
        
        # Add headers
        ws.append(columns)
        
        # Style header row
        header_fill = PatternFill(start_color="366092", end_color="366092", fill_type="solid")
        header_font = Font(bold=True, color="FFFFFF", size=12)
        thin_border = Border(
            left=Side(style='thin'),
            right=Side(style='thin'),
            top=Side(style='thin'),
            bottom=Side(style='thin')
        )
        
        for cell in ws[1]:
            cell.font = header_font
            cell.fill = header_fill
            cell.alignment = Alignment(horizontal='center', vertical='center')
            cell.border = thin_border
            
        if data_rows:
            for row in data_rows:
                ws.append(row)
        
        # Auto-adjust column widths
        for column in ws.columns:
            max_length = 0
            column_letter = column[0].column_letter
            for cell in column:
                try:
                    if len(str(cell.value)) > max_length:
                        max_length = len(str(cell.value))
                except:
                    pass
            adjusted_width = min(max_length + 2, 50)
            ws.column_dimensions[column_letter].width = adjusted_width
        
        # Add instructions sheet
        ws_inst = wb.create_sheet("Instructions")
        
        default_instructions = [
            ["Excel Template Instructions", ""],
            ["", ""],
            ["How to use this template:", ""],
            ["1. Fill in the data starting from row 2 (below the header)", ""],
            ["2. Do NOT modify or delete column headers in row 1", ""],
            ["3. Fields marked with * are REQUIRED", ""],
            ["4. For foreign key fields (ending with 'Code'), use exact codes from the system", ""],
            ["5. Save the file and upload it through the system", ""],
            ["", ""],
            ["Field Descriptions:", ""],
        ]
        
        for row in default_instructions:
            ws_inst.append(row)
        
        # Add custom instructions if provided
        if instructions:
            ws_inst.append(["", ""])
            ws_inst.append(["Additional Notes:", ""])
            for instruction in instructions:
                ws_inst.append([instruction, ""])
        
        # Style instructions sheet
        ws_inst['A1'].font = Font(bold=True, size=14, color="366092")
        ws_inst['A3'].font = Font(bold=True, size=12)
        ws_inst['A10'].font = Font(bold=True, size=12)
        
        for col in ['A', 'B']:
            ws_inst.column_dimensions[col].width = 60
        
        # Save to BytesIO buffer
        buffer = BytesIO()
        wb.save(buffer)
        buffer.seek(0)
        
        return buffer
    
    @staticmethod
    def generate_http_response(buffer, filename):
        """
        Generate HTTP response for Excel file download
        
        Args:
            buffer: BytesIO buffer with Excel data
            filename: Name of the file (without extension)
        
        Returns:
            HttpResponse with Excel file
        """
        response = HttpResponse(
            buffer.getvalue(),
            content_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        )
        response['Content-Disposition'] = f'attachment; filename="{filename}.xlsx"'
        return response


class ExcelParser:
    """Parse and validate uploaded Excel files"""
    
    @staticmethod
    def parse_file(file, expected_columns):
        """
        Parse uploaded Excel file
        
        Args:
            file: Uploaded file object
            expected_columns: List of expected column names
        
        Returns:
            tuple: (DataFrame, error_message)
                   (df, None) if successful
                   (None, error_msg) if error
        """
        try:
            # Read Excel file
            df = pd.read_excel(file, header=0, engine='openpyxl')
            
            # Remove completely empty rows
            df = df.dropna(how='all')
            
            if df.empty:
                return None, "The uploaded file contains no data rows"
            
            # Validate columns with flexible asterisk matching
            df_columns = list(df.columns)
            expected_list = list(expected_columns)
            
            # Create a mapping from expected normalized name -> original expected name
            norm_expected = {col.replace('*', '').strip(): col for col in expected_list}
            
            # Map actual dataframe columns to expected names if they match without asterisks
            rename_map = {}
            for col in df_columns:
                norm_col = col.replace('*', '').strip()
                if norm_col in norm_expected:
                    rename_map[col] = norm_expected[norm_col]
            
            # Rename the dataframe columns so they exactly match what the backend expects
            df = df.rename(columns=rename_map)
            df_columns_set = set(df.columns)
            expected_set = set(expected_columns)
            
            missing_cols = expected_set - df_columns_set
            if missing_cols:
                return None, f"Missing required columns: {', '.join(missing_cols)}"
            
            # Keep only expected columns in correct order
            df = df[expected_columns]
            
            # Clean data - replace NaN with empty string
            df = df.fillna('')
            
            # Strip whitespace from string columns
            for col in df.columns:
                if df[col].dtype == 'object':
                    # Convert to string and handle 'nan' from pd.NA or np.nan
                    df[col] = df[col].astype(str).str.strip().replace('nan', '')
                    
            return df, None
            
        except Exception as e:
            return None, f"Error reading Excel file: {str(e)}"
    
    @staticmethod
    def validate_rows(df, validation_rules):
        """
        Validate data rows against rules
        
        Args:
            df: DataFrame with data
            validation_rules: Dict of {column: validation_function}
        
        Returns:
            tuple: (valid_rows, errors)
                   errors is list of {row_num, field, message}
        """
        errors = []
        
        for idx, row in df.iterrows():
            row_num = idx + 2  # Excel row number (1-indexed + header)
            
            for column, validator in validation_rules.items():
                if column in df.columns:
                    value = row[column]
                    error_msg = validator(value, row)
                    
                    if error_msg:
                        errors.append({
                            'row': row_num,
                            'field': column,
                            'value': value,
                            'message': error_msg
                        })
        
        return errors


# Validation helper functions
def validate_required(field_name):
    """Generate validator for required fields"""
    def validator(value, row):
        if not value or str(value).strip() == '':
            return f"{field_name} is required"
        return None
    return validator


def validate_unique(field_name, existing_values):
    """Generate validator for unique fields"""
    def validator(value, row):
        if value in existing_values:
            return f"{field_name} '{value}' already exists in database"
        return None
    return validator


def validate_foreign_key(field_name, valid_keys, key_type="code"):
    """Generate validator for foreign key fields"""
    def validator(value, row):
        if value and value not in valid_keys:
            return f"Invalid {field_name}: '{value}' not found in {key_type}s"
        return None
    return validator


def validate_phone(value, row):
    """Validate phone number format"""
    if not value:
        return None
    
    import re
    # Allow formats: +91XXXXXXXXXX, XXXXXXXXXX, XXX-XXX-XXXX
    pattern = r'^\+?\d{9,15}$|^\d{3}-\d{3}-\d{4}$'
    if not re.match(pattern, str(value).replace(' ', '')):
        return "Invalid phone number format (use 10-15 digits)"
    return None


def validate_positive_integer(field_name):
    """Generate validator for positive integers"""
    def validator(value, row):
        if value == '' or value is None:
            return None
        try:
            num = int(value)
            if num < 0:
                return f"{field_name} must be a positive number"
        except (ValueError, TypeError):
            return f"{field_name} must be a valid integer"
        return None
    return validator


def validate_decimal(field_name, min_val=0, max_decimals=2):
    """Generate validator for decimal fields"""
    def validator(value, row):
        if value == '' or value is None:
            return None
        try:
            num = float(value)
            if num < min_val:
                return f"{field_name} must be at least {min_val}"
            # Check decimal places
            if '.' in str(value):
                decimal_places = len(str(value).split('.')[1])
                if decimal_places > max_decimals:
                    return f"{field_name} can have at most {max_decimals} decimal places"
        except (ValueError, TypeError):
            return f"{field_name} must be a valid number"
        return None
    return validator
