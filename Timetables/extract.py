import pandas as pd

# Load your Excel file
file_path = "1st year a.csv "
df = pd.read_excel(file_path, sheet_name="1ST YEAR A", header=None)

# Inspect first few rows to find header row
print(df.head(10))