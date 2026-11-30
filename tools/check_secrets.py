"""Check staged content against private values without printing those values."""
import json
import subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
values=set()
names={'password','storePassword','keyPassword','accessKeyId','secretAccessKey','apiToken','privateKey'}
for path in (ROOT/'.local').glob('*.json'):
    try: data=json.loads(path.read_text(encoding='utf-8'))
    except (ValueError,UnicodeError): continue
    for name,value in data.items():
        if name in names and isinstance(value,str) and len(value)>=8: values.add(value.encode())
files=subprocess.check_output(['git','diff','--cached','--name-only','-z']).decode().split('\0')
bad=[]
for name in filter(None,files):
    result=subprocess.run(['git','show',':'+name],capture_output=True)
    if result.returncode: continue
    if any(value in result.stdout for value in values) or (b'-----BEGIN ' + b'PRIVATE KEY-----') in result.stdout:
        bad.append(name)
if bad: raise SystemExit('Private values detected in staged files: '+', '.join(bad))
print(f'Secret check passed for {len(list(filter(None,files)))} staged files.')
