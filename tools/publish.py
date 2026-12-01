"""Upload a release, verify it through the public domain, then publish signed latest.json."""
import argparse
import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import requests
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from r2 import ROOT,delete,list_keys,request


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--apk',default='build/app/outputs/flutter-apk/app-release.apk')
    parser.add_argument('--notes',default='release-notes.md')
    args=parser.parse_args()
    version,code=re.search(r'^version:\s*([\d.]+)\+(\d+)',(ROOT/'pubspec.yaml').read_text(),re.M).groups()
    code=int(code)
    base=os.environ.get('UPDATE_BASE_URL','https://apk.blog.fmcoral.com').rstrip('/')
    if base!='https://apk.blog.fmcoral.com': raise ValueError('Unexpected distribution domain')
    tag=os.environ.get('GITHUB_REF','')
    if tag.startswith('refs/tags/') and tag!='refs/tags/v'+version: raise ValueError('Tag and pubspec version differ')
    apk=Path(args.apk).read_bytes()
    digest=hashlib.sha256(apk).hexdigest()
    key=f'android/releases/{version}/blog-app-{version}.apk'
    seed=os.environ.get('UPDATE_SIGNING_KEY')
    if not seed: seed=json.loads((ROOT/'.local/manifest-signing.json').read_text())['privateKey']
    notes=Path(args.notes).read_text(encoding='utf-8').strip()
    payload={'version':version,'code':code,'minSdk':24,'url':base+'/'+key,'size':len(apk),
        'sha256':digest,'notes':notes,'publishedAt':datetime.datetime.now(datetime.timezone.utc).isoformat()}
    raw=json.dumps(payload,ensure_ascii=False,separators=(',',':')).encode()
    private=Ed25519PrivateKey.from_private_bytes(base64.b64decode(seed))
    envelope={'payload':base64.b64encode(raw).decode(),'signature':base64.b64encode(private.sign(raw)).decode()}
    manifest=json.dumps(envelope,separators=(',',':')).encode()
    # Re-runs may reuse the identical object, but never replace an existing version with different bytes.
    existing=request('GET','android/latest.json') if _exists('android/latest.json') else None
    if existing is not None:
        old_envelope=existing.json(); old_raw=base64.b64decode(old_envelope['payload'])
        private.public_key().verify(base64.b64decode(old_envelope['signature']),old_raw)
        old=json.loads(old_raw)
        if int(old['code'])>code: raise ValueError('A newer release already exists')
    if _exists(key):
        if hashlib.sha256(request('GET',key).content).hexdigest()!=digest:
            raise ValueError('Refusing to overwrite an immutable release; increment version and code')
    else: request('PUT',key,apk,'application/vnd.android.package-archive')
    public=requests.get(base+'/'+key,timeout=(25,180))
    public.raise_for_status()
    if hashlib.sha256(public.content).hexdigest()!=digest: raise ValueError('Public APK verification failed')
    request('PUT','android/latest.json',manifest,'application/json','no-cache, max-age=0, must-revalidate')
    published=requests.get(base+'/android/latest.json',headers={'Cache-Control':'no-cache'},timeout=30)
    published.raise_for_status()
    if published.json()!=envelope: raise ValueError('Public version manifest has not refreshed')
    # Only the newest release stays in the bucket: latest.json now points at it,
    # so every older APK and manifest can go.
    removed=_prune('android/releases/'+version+'/')
    output=ROOT/'build/release'
    output.mkdir(parents=True,exist_ok=True)
    (output/'latest.json').write_bytes(manifest)
    (output/'SHA256SUMS').write_text(digest+'  '+Path(args.apk).name+'\n')
    print(f'Published {version} ({code}), verified SHA-256 through {base}, pruned {removed} old object(s)')


def _prune(keep):
    removed=0
    for key in list_keys('android/releases/'):
        if not key.startswith(keep):
            delete(key); removed+=1
    return removed


def _exists(key):
    # Inspect 404 without swallowing authentication, connection or other failures.
    try: request('HEAD',key); return True
    except RuntimeError as e:
        if 'HTTP 404,' in str(e): return False
        raise


if __name__=='__main__': main()
