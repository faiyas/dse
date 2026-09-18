
import urllib.request
import urllib.parse
from io import BytesIO
import json
import pandas as pd
import openpyxl

df = pd.DataFrame([
    {'School Code*': '1234', 'Class Level*': 'Class 1', 'Book Code*': 'B1', 'SC Count*': '10', 'OEBC Count*': '20', 'Old Stock': '5'}
])
df.to_excel('test.xlsx', index=False)

with open('test.xlsx', 'rb') as f:
    file_data = f.read()

boundary = '----WebKitFormBoundary7MA4YWxkTrZu0gW'
body = (
    '--' + boundary + '\r\n'
    'Content-Disposition: form-data; name="file"; filename="test.xlsx"\r\n'
    'Content-Type: application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\r\n\r\n'
).encode('utf-8') + file_data + ('\r\n--' + boundary + '--\r\n').encode('utf-8')

req = urllib.request.Request(
    'http://127.0.0.1:8000/api/textbook-distributions/bulk-upload/',
    data=body,
    headers={'Content-Type': f'multipart/form-data; boundary={boundary}'}
)
try:
    urllib.request.urlopen(req)
    print("Success")
except Exception as e:
    print(e.read().decode('utf-8'))
