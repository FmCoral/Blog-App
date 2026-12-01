"""Small S3 SigV4 client used identically by local release and GitHub Actions."""
import datetime
import hashlib
import hmac
import json
import os
from pathlib import Path
from urllib.parse import quote,urlparse
import xml.etree.ElementTree as ET
import requests

ROOT = Path(__file__).resolve().parents[1]


def config():
    local=ROOT/'.local/r2.json'
    if os.environ.get('R2_ENDPOINT'):
        return {'endpoint':os.environ['R2_ENDPOINT'],'accessKeyId':os.environ['R2_ACCESS_KEY_ID'],
            'secretAccessKey':os.environ['R2_SECRET_ACCESS_KEY'],'bucket':os.environ['R2_BUCKET']}
    return json.loads(local.read_text(encoding='utf-8'))


def request(method,key='',data=b'',content_type='application/octet-stream',cache='public, max-age=31536000, immutable',query=None):
    cfg=config()
    endpoint=urlparse(cfg['endpoint'])
    if endpoint.scheme!='https' or not endpoint.hostname.endswith('.r2.cloudflarestorage.com'):
        raise ValueError('Expected HTTPS R2 S3 endpoint')
    uri='/'+quote(cfg['bucket'],safe='')+('/'+quote(key,safe='/~') if key else '')
    canonical_query='&'.join(f'{quote(k,safe="-_.~")}={quote(v,safe="-_.~")}' for k,v in sorted((query or {}).items()))
    now=datetime.datetime.now(datetime.timezone.utc)
    date=now.strftime('%Y%m%d'); timestamp=now.strftime('%Y%m%dT%H%M%SZ')
    payload_hash=hashlib.sha256(data).hexdigest()
    canonical_headers=f'host:{endpoint.netloc}\nx-amz-content-sha256:{payload_hash}\nx-amz-date:{timestamp}\n'
    signed='host;x-amz-content-sha256;x-amz-date'
    canonical=f'{method}\n{uri}\n{canonical_query}\n{canonical_headers}\n{signed}\n{payload_hash}'
    scope=f'{date}/auto/s3/aws4_request'
    to_sign='AWS4-HMAC-SHA256\n'+timestamp+'\n'+scope+'\n'+hashlib.sha256(canonical.encode()).hexdigest()
    def sign(key,value): return hmac.new(key,value.encode(),hashlib.sha256).digest()
    key_date=sign(('AWS4'+cfg['secretAccessKey']).encode(),date)
    signing=sign(sign(sign(key_date,'auto'),'s3'),'aws4_request')
    signature=hmac.new(signing,to_sign.encode(),hashlib.sha256).hexdigest()
    headers={'x-amz-date':timestamp,'x-amz-content-sha256':payload_hash,
        'Authorization':f'AWS4-HMAC-SHA256 Credential={cfg["accessKeyId"]}/{scope}, SignedHeaders={signed}, Signature={signature}',
        'Content-Type':content_type,'Cache-Control':cache}
    response=requests.request(method,cfg['endpoint'].rstrip('/')+uri+('?'+canonical_query if canonical_query else ''),data=data,headers=headers,timeout=(25,180))
    if not response.ok:
        try: code=ET.fromstring(response.content).findtext('Code')
        except ET.ParseError: code='non-XML response'
        raise RuntimeError(f'R2 {method} failed: HTTP {response.status_code}, {code}')
    return response


def _field(element,tag):
    for child in element:
        if child.tag.split('}')[-1]==tag: return child.text
    return None


def list_keys(prefix=''):
    """Every object key under the prefix, following continuation tokens."""
    keys=[]; token=None
    while True:
        query={'list-type':'2','prefix':prefix}
        if token: query['continuation-token']=token
        root=ET.fromstring(request('GET',query=query).content)
        for item in root:
            if item.tag.split('}')[-1]=='Contents':
                key=_field(item,'Key')
                if key: keys.append(key)
        token=_field(root,'NextContinuationToken')
        if _field(root,'IsTruncated')!='true' or not token: return keys


def delete(key):
    request('DELETE',key)


if __name__=='__main__':
    request('HEAD')
    print('R2 bucket accessible: '+config()['bucket'])
