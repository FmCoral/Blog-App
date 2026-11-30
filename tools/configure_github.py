"""Put private values into Actions encrypted Secrets via stdin, never CLI args."""
import base64
import json
import subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
REPO='FmCoral/Blog-App'

def secret(name,value):
    subprocess.run(['gh','secret','set',name,'--repo',REPO],input=value.encode(),check=True,capture_output=True)
    print('Configured secret: '+name)

def main():
    r2=json.loads((ROOT/'.local/r2.json').read_text())
    android=json.loads((ROOT/'.local/android-signing.json').read_text())
    manifest=json.loads((ROOT/'.local/manifest-signing.json').read_text())
    values={'R2_ENDPOINT':r2['endpoint'],'R2_ACCESS_KEY_ID':r2['accessKeyId'],'R2_SECRET_ACCESS_KEY':r2['secretAccessKey'],
        'ANDROID_KEYSTORE_BASE64':base64.b64encode((ROOT/'.local'/android['storeFile']).read_bytes()).decode(),
        'ANDROID_STORE_PASSWORD':android['storePassword'],'ANDROID_KEY_PASSWORD':android['keyPassword'],
        'ANDROID_KEY_ALIAS':android['keyAlias'],'UPDATE_SIGNING_KEY':manifest['privateKey']}
    for name,value in values.items(): secret(name,value)
    for name,value in {'R2_BUCKET':r2['bucket'],'UPDATE_BASE_URL':'https://apk.blog.fmcoral.com'}.items():
        subprocess.run(['gh','variable','set',name,'--body',value,'--repo',REPO],check=True,capture_output=True)
        print('Configured variable: '+name)

if __name__=='__main__': main()
