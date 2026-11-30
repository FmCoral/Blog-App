"""Back up only the target blog and deploy its versioned API plugin."""
from pathlib import Path
import datetime
import json
import shlex
from remote import ROOT, connect, run

SITE = '/www/wwwroot/blog.fmcoral.com'


def main():
    client = connect()
    try:
        stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
        record = ROOT / '.local/deployment.json'
        if not record.exists():
            backup = f'/home/admin/.blog-app-backups/{stamp}'
            run(client, f'mkdir -p {shlex.quote(backup)} && chmod 700 /home/admin/.blog-app-backups {shlex.quote(backup)}')
            # Credentials are passed only between remote child processes, never printed or saved locally.
            backup_script = r'''
import json, os, subprocess, sys
site, backup = sys.argv[1:]
php = "require '"+site+"/config.inc.php'; echo json_encode(\\Typecho\\Db::get()->getConfig(\\Typecho\\Db::WRITE)->toArray());"
cfg = json.loads(subprocess.check_output(['/www/server/php/84/bin/php','-r',php], stderr=subprocess.DEVNULL))
path=backup+'/mysql.cnf'
def esc(value): return str(value).replace('\\','\\\\').replace('"','\\"').replace('\n','\\n')
try:
 with open(path,'w',encoding='utf-8') as f:
  os.chmod(path,0o600)
  f.write('[client]\nuser="'+esc(cfg['user'])+'"\npassword="'+esc(cfg['password'])+'"\nhost="'+esc(cfg.get('host','localhost'))+'"\nport='+str(cfg.get('port',3306))+'\n')
 with open(backup+'/database.sql','wb') as out:
  os.chmod(backup+'/database.sql',0o600)
  subprocess.run(['mysqldump','--defaults-extra-file='+path,'--single-transaction','--skip-lock-tables','--no-tablespaces',cfg['database']],stdout=out,stderr=subprocess.PIPE,check=True)
finally:
 if os.path.exists(path): os.unlink(path)
subprocess.run(['sudo','-n','tar','-czf',backup+'/site.tar.gz','-C','/www/wwwroot','blog.fmcoral.com'],check=True)
print('Target site and database backed up: '+backup)
'''
            print(run(client, 'python3 - ' + shlex.quote(SITE) + ' ' + shlex.quote(backup), backup_script, timeout=180), end='')
            record.write_text(json.dumps({'backup': backup, 'created': stamp}), encoding='utf-8')
        staging = f'/home/admin/.blog-app-staging/{stamp}'
        run(client, f'mkdir -p {shlex.quote(staging)} && chmod 700 /home/admin/.blog-app-staging')
        sftp = client.open_sftp()
        for file in (ROOT / 'server/BlogApp').glob('*.php'):
            sftp.put(str(file), staging + '/' + file.name)
            print(run(client, '/www/server/php/84/bin/php -l ' + shlex.quote(staging + '/' + file.name)).strip())
        target = SITE + '/usr/plugins/BlogApp'
        # Preserve every previous plugin version outside the web root.
        run(client, f'if [ -d {shlex.quote(target)} ]; then sudo -n cp -a {shlex.quote(target)} {shlex.quote(staging + "/previous")}; fi')
        run(client, 'sudo -n install -d -o www -g www -m 755 ' + shlex.quote(target))
        for file in (ROOT / 'server/BlogApp').glob('*.php'):
            run(client, 'sudo -n install -o www -g www -m 644 ' + shlex.quote(staging + '/' + file.name) + ' ' + shlex.quote(target + '/' + file.name))
        php = r'''$_SERVER['HTTP_HOST']='blog.fmcoral.com'; $_SERVER['SERVER_NAME']='blog.fmcoral.com';
$_SERVER['HTTPS']='on'; $_SERVER['SERVER_PORT']='443'; $_SERVER['REQUEST_URI']='/';
require '/www/wwwroot/blog.fmcoral.com/config.inc.php';
if (!defined('__TYPECHO_SITE_URL__')) { define('__TYPECHO_SITE_URL__', 'https://blog.fmcoral.com/'); }
if (!defined('__TYPECHO_ROOT_URL__')) { define('__TYPECHO_ROOT_URL__', 'https://blog.fmcoral.com/'); }
\Widget\Init::alloc();
$db=\Typecho\Db::get();
$active=\Typecho\Plugin::export()['activated']??[];
require_once '/www/wwwroot/blog.fmcoral.com/usr/plugins/BlogApp/Plugin.php';
if (!isset($active['BlogApp'])) {
 BlogApp_Plugin::activate();
 \Typecho\Plugin::activate('BlogApp');
 \Utils\Helper::setOption('plugins', \Typecho\Plugin::export());
 echo 'Plugin activated';
} else { echo 'Plugin updated'; }
'''
        print(run(client, '/www/server/php/84/bin/php -r ' + shlex.quote(php)))
        print('Deployment complete. Backup record: .local/deployment.json')
    finally:
        client.close()


if __name__ == '__main__':
    main()
