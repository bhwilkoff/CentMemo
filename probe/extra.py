import sys, json, shutil
from pathlib import Path
S=str(Path.cwd()/'.engine/fleet-plugin/scripts')
from pathlib import Path
S=str(Path.cwd()/'.engine/fleet-plugin/scripts')
sys.path[:0]=[S, S+'/mac']
from shots.lanes import web
root=Path.cwd()
out=root/'extra'; out.mkdir(exist_ok=True)
cfg=json.loads((root/'tools/shots.json').read_text())
share="document.querySelector('details.one-share > summary').click(); setTimeout(()=>document.querySelector('details.one-share').scrollIntoView({block:'start'}),600)"
W="wait:"
screens={
 'share-memo':{'open':'/#/t/a0000000-0000-4000-8000-000000000004','do':[W+'Every visit','js:'+share]},
 'share-memo-link':{'open':'/#/t/a0000000-0000-4000-8000-000000000004','do':[W+'Every visit','js:'+share,"js:setTimeout(()=>{document.querySelector('details.one-share input[value=link]').click()},300)"]},
 'share-theme':{'open':'/#/story/value:a0000000-0000-4000-8000-000000000093','do':[W+'Share this theme','js:'+share]},
 'signed-out':{'open':'/#/settings','do':[W+'Sign out',"js:[...document.querySelectorAll('button')].find(b=>b.textContent.trim()==='Sign out').click()"]},
}
exp={'share-memo':'A picture you send','share-memo-link':'A page at centmemo.com','share-theme':'A picture you send','signed-out':'Every cent tells'}
with web.Lane(root,cfg) as lane:
    for name,how in screens.items():
        for shape in [k for k in web.SIZES if k in ('web, 375 wide','web, 1440 wide')]:
            try:
                png,words,errors,moving=lane.take('view txn',how,shape,exp[name])
                shutil.copy(png,out/f"extra-{name}-{shape.replace(', ','-').replace(' ','-')}-now.png"); print(name,shape,errors,moving,words[:60].replace('\n',' '))
            except Exception as e: print(name,shape,'FAILED',repr(e)[:200])
print(list(web.SIZES))
