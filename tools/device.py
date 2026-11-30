"""USB QA helpers. Screenshots and credentials remain under ignored .local/."""
import json
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT=Path(__file__).resolve().parents[1]
ADB='D:/dev/android-sdk/platform-tools/adb.exe'

def adb(*args):
    result=subprocess.run([ADB,*args],capture_output=True,check=True)
    return result.stdout

def tree():
    require_app()
    adb('shell','uiautomator','dump','/sdcard/blog-app-ui.xml')
    raw=adb('shell','cat','/sdcard/blog-app-ui.xml')
    (ROOT/'.local/phone-ui.xml').write_bytes(raw)
    return ET.fromstring(raw)

def require_app():
    windows=adb('shell','dumpsys','window','windows').decode(errors='replace')
    focused='\n'.join(line for line in windows.splitlines() if 'mCurrentFocus=' in line)
    if 'com.fmcoral.blog_app' not in focused:
        raise RuntimeError('The blog app is not foreground; refusing to inspect another app')

def tap_node(node):
    import re
    x1,y1,x2,y2=map(int,re.findall(r'\d+',node.attrib['bounds']))
    adb('shell','input','tap',str((x1+x2)//2),str((y1+y2)//2))

if __name__=='__main__':
    operation=sys.argv[1]
    if operation=='screenshot':
        require_app()
        path=ROOT/'.local'/(sys.argv[2]+'.png')
        path.write_bytes(adb('exec-out','screencap','-p'))
        print(str(path))
    elif operation=='tree':
        for node in tree().iter('node'):
            a=node.attrib
            if a.get('text') or a.get('content-desc') or a.get('class')=='android.widget.EditText':
                print(json.dumps({k:a.get(k) for k in ['text','content-desc','class','bounds','password']},ensure_ascii=True))
    elif operation=='tap':
        nodes=list(tree().iter('node'))
        text=sys.argv[2]
        target=next(n for n in nodes if n.attrib.get('text')==text or n.attrib.get('content-desc')==text)
        tap_node(target)
    elif operation=='credentials':
        config=json.loads((ROOT/'.local/blog.json').read_text())
        fields=[n for n in tree().iter('node') if n.attrib.get('class')=='android.widget.EditText']
        if len(fields)!=2: raise RuntimeError('Expected the blog login form')
        tap_node(fields[0]); adb('shell','input','text',config['username'])
        adb('shell','input','keyevent','61'); adb('shell','input','text',config['password'])
        adb('shell','input','keyevent','4')
        print('Credentials entered into the current login form without logging values.')
