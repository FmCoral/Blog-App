"""Exercise the deployed API against a clearly labelled, non-public test draft."""
import json
import uuid
from pathlib import Path
import requests

ROOT = Path(__file__).resolve().parents[1]
config = json.loads((ROOT/'.local/blog.json').read_text(encoding='utf-8'))
api = config['url'] + '/index.php/action/blog-app'
session = requests.Session()
session.headers.update({'Accept':'application/json','User-Agent':'FmCoralBlog/1.0 Android'})


def call(op, body=None, expected=200, **params):
    response = session.request('GET' if body is None else 'POST', api, params={'op':op,**params}, json=body, timeout=60)
    if response.status_code != expected:
        message = response.json().get('error') if 'json' in response.headers.get('Content-Type','') else 'non-JSON response'
        raise AssertionError(f'{op}: expected {expected}, got {response.status_code}, {message}')
    return response.json()['data']


def main():
    assert call('health')['api']==1
    call('posts',expected=401)
    login=call('login',{'username':config['username'],'password':config['password']})
    session.headers['Authorization']='Bearer '+login['token']
    assert call('me')['id']==login['user']['id']
    taxonomy=call('taxonomy')
    assert isinstance(call('posts')['items'],list)
    print('PASS authentication, permissions, taxonomy and list')
    key=uuid.uuid4().hex
    body={'requestKey':key,'title':'[BlogApp test] Markdown draft '+key[:8],
        'text':'## 中文草稿\n\n手机 **Markdown** 联调。\n\n<!-- 原始 HTML 保留 -->',
        'markdown':True,'action':'draft','visibility':'private','password':'',
        'allowComment':False,'categories':[int(taxonomy['categories'][0]['mid'])] if taxonomy['categories'] else [],
        'tags':['BlogApp-test'],'fields':{'excerpt':['str','测试摘要'],'banner':['str','']},'attachments':[]}
    post=call('save',body)
    (ROOT/'.local/smoke-fixture.json').write_text(json.dumps({'id':post['id'],'title':body['title']},ensure_ascii=False),encoding='utf-8')
    assert post['text']==body['text'] and post['markdown'] and post['visibility']=='private'
    assert post['fields']['excerpt'][1]=='测试摘要'
    assert post['status']=='draft'
    replay=call('save',body)
    assert replay['id']==post['id'] and replay['version']==post['version']
    receipt=call('request',key=key)
    assert receipt['found'] and receipt['result']['id']==post['id']
    call('save',{**body,'title':'different'},expected=409)
    print('PASS Markdown, typed fields, private draft and idempotent create/replay')
    edited={**body,'id':post['id'],'version':post['version'],'requestKey':uuid.uuid4().hex,'text':body['text']+'\n\n第二次编辑。'}
    changed=call('save',edited)
    assert changed['id']==post['id'] and changed['text']==edited['text']
    assert changed['version']!=post['version']
    call('save',{**edited,'version':post['version'],'requestKey':uuid.uuid4().hex},expected=409)
    assert call('post',id=post['id'])['text']==edited['text']
    print('PASS edit, stale version rejection and content preservation')
    call('logout',{})
    call('me',expected=401)
    print('PASS logout revokes mobile token')
    print('Fixture remains a private draft; ID stored in ignored .local/smoke-fixture.json')


if __name__=='__main__': main()
