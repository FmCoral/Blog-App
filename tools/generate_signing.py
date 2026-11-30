"""Generate once, keep ignored private signing files and commit only the public key."""
from pathlib import Path
import base64
import json
import os
import secrets
import subprocess
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PrivateFormat, PublicFormat, NoEncryption

ROOT = Path(__file__).resolve().parents[1]
private = ROOT / '.local'
private.mkdir(exist_ok=True)
manifest_file = private / 'manifest-signing.json'
if not manifest_file.exists():
    key = Ed25519PrivateKey.generate()
    manifest_file.write_text(json.dumps({
        'privateKey': base64.b64encode(key.private_bytes(Encoding.Raw, PrivateFormat.Raw, NoEncryption())).decode(),
        'publicKey': base64.b64encode(key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)).decode(),
    }, indent=2), encoding='utf-8')
manifest = json.loads(manifest_file.read_text())
(ROOT / 'lib/release_key.dart').write_text("// Public update verification key. Private seed lives only in .local/ and Actions Secrets.\nconst releasePublicKey = '"+manifest['publicKey']+"';\n",encoding='utf-8')

signing_file = private / 'android-signing.json'
if not signing_file.exists():
    signing_file.write_text(json.dumps({'storePassword': secrets.token_urlsafe(32), 'keyPassword': None,
        'keyAlias': 'blog-app', 'storeFile': 'upload-keystore.jks'}, indent=2),encoding='utf-8')
signing = json.loads(signing_file.read_text())
if signing['keyPassword'] is None:
    signing['keyPassword'] = signing['storePassword']
    signing_file.write_text(json.dumps(signing,indent=2),encoding='utf-8')
keystore = private / signing['storeFile']
if not keystore.exists():
    env = dict(os.environ, BLOG_STORE_PASSWORD=signing['storePassword'], BLOG_KEY_PASSWORD=signing['keyPassword'])
    result = subprocess.run(['D:/dev/jdk17/bin/keytool.exe','-genkeypair','-v','-keystore',str(keystore),
        '-storepass:env','BLOG_STORE_PASSWORD','-keypass:env','BLOG_KEY_PASSWORD','-alias',signing['keyAlias'],
        '-keyalg','RSA','-keysize','3072','-validity','10000','-dname','CN=FmCoral Blog, O=FmCoral, C=CN'],
        env=env, capture_output=True)
    if result.returncode: raise RuntimeError('Failed to generate Android keystore')
(ROOT/'android/key.properties').write_text('storeFile='+str(keystore.resolve()).replace('\\','/')+'\nstorePassword='+signing['storePassword']+'\nkeyAlias='+signing['keyAlias']+'\nkeyPassword='+signing['keyPassword']+'\n',encoding='utf-8')
print('Private signing files saved under ignored .local/. Public update key generated.')
