"""Verify private publishing, revisions, original HTML, uploads and plugin status round-trips."""
import base64
import io
import json
import shlex
import uuid
from remote import ROOT,connect,run
from smoke_api import call,config,session


def main():
    fixture=json.loads((ROOT/'.local/smoke-fixture.json').read_text(encoding='utf-8'))
    login=call('login',{'username':config['username'],'password':config['password']})
    session.headers['Authorization']='Bearer '+login['token']
    post=call('post',id=fixture['id'])
    assert post['title']==fixture['title'] and post['title'].startswith('[BlogApp test]')
    client=connect()
    try:
        php="require '/www/wwwroot/blog.fmcoral.com/config.inc.php'; $db=\\Typecho\\Db::get(); $cid="+str(post['id'])+"; $db->query($db->insert('table.fields')->rows(['cid'=>$cid,'name'=>'blogapp_fixture','type'=>'json','str_value'=>json_encode(['中文'=>42]),'int_value'=>0,'float_value'=>0]));"
        if 'blogapp_fixture' not in post['fields']:
            run(client,'/www/server/php/84/bin/php -r '+shlex.quote(php))
    finally: client.close()
    post=call('post',id=post['id'])
    def save(source,action='draft',**changes):
        return call('save',{**source,'action':action,'requestKey':uuid.uuid4().hex,**changes})
    # MIME-validated 1x1 PNG goes through Typecho and existing R2Static hooks.
    png=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aD0sAAAAASUVORK5CYII=')
    uploaded=session.post(config['url']+'/index.php/action/blog-app',params={'op':'upload'},
        data={'requestKey':uuid.uuid4().hex},files={'file':('test.png',png,'image/png')},timeout=60)
    assert uploaded.status_code==200,(uploaded.status_code,uploaded.text[:200])
    image=uploaded.json()['data']; assert image['url'].startswith('https://')
    post=save(post,attachments=[image['id']],text=post['text']+'\n\n![测试图片]('+image['url']+')')
    fixture['attachments']=[image['id']]
    (ROOT/'.local/smoke-fixture.json').write_text(json.dumps(fixture,ensure_ascii=False),encoding='utf-8')
    print('PASS MIME-validated attachment upload and association')
    published=save(post,'publish',visibility='private')
    assert published['status']=='private' and not published['hasRevision']
    assert published['fields']['blogapp_fixture']==['json',{'中文':42}]
    revision=save(published,text=published['text']+'\n修订稿')
    assert revision['status']=='private' and revision['hasRevision']
    restored=save(revision,'publish',visibility='private')
    assert not restored['hasRevision'] and restored['text'].endswith('修订稿')
    assert restored['fields']['blogapp_fixture']==['json',{'中文':42}]
    print('PASS private publish, revision save/publish and unknown typed field preservation')
    if login['user']['loginOnly']:
        protected=save(restored,'publish',visibility='login_only')
        assert protected['status']=='login_only' and protected['visibility']=='login_only'
        restored=save(protected,'publish',visibility='private')
        print('PASS LoginOnly status preserved through actual plugin hook')
    html='<p>原始 <strong>HTML</strong> &amp; 中文</p>'
    final=save(restored,markdown=False,text=html)
    assert not final['markdown'] and final['text']==html
    assert final['fields']['blogapp_fixture']==['json',{'中文':42}]
    call('logout',{})
    print('PASS original HTML format preserved. Fixture is private, with an unpublished revision.')


if __name__=='__main__': main()
