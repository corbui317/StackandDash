import json,os,sys,time,uuid
d=os.path.expanduser('~/Library/Application Support'); os.makedirs(d,exist_ok=True)
now=time.time()-978307200
I=[];S=[]; L=[]
def add(n,kind,name,size,data,status='ok',error=None):
    u=str(uuid.UUID(int=n+1)).upper()
    I.append(dict(id=u,name=name,kind=kind,baseURL=f'http://nas.local:{9000+n}',readOnly=False,mutedAlerts=[]))
    s=dict(id=u,name=name,kind=kind,status=status,host='nas.local',port=9000+n,failures=2 if error else 0,asOf=now)
    if data: s['data']=data
    if error: s['error']=error
    S.append(s); L.append(dict(id=u,size=size)); assert u
q=lambda i,t,p,l:dict(id=i,title=t,subtitle='1080p WEB-DL',state='downloading',progress=p,timeLeft=l,warning=False,failed=False)
cal=[dict(id=1,title='Sample Release',subtitle='Digital',date=now+86400,allDay=True)]
add(0,'radarr','Radarr 4K','large',dict(arr=dict(queue=[q(1,'The First Sample Movie With a Long Title',.72,'12 min'),q(2,'Second Sample',.4,'48 min'),q(3,'Third Sample',.1,'3 h')],calendar=cal,missing=[dict(id=1,title='Missing Movie',subtitle='2024')],health=[])))
add(1,'plex','Plex','medium',dict(plex=dict(streams=[dict(id='1',user='Sam',title='Sample Film',quality='1080p direct play',progress=.5),dict(id='2',user='Alex',title='Another Show S01E02',quality='4K transcode',progress=.2)],libraries=[dict(id=str(i),title=t,type='movie') for i,t in enumerate(['Movies','TV','Music'])],recentlyAdded=[dict(id='1',title='New Thing')])))
add(2,'tautulli','Tautulli','small',dict(tautulli=dict(history=[dict(id=1,user='Sam',title='Sample Film',date=now)],totalPlays=1284,totalDuration='41 days',topUsers=[dict(name='Sam',plays=40)],topMovies=[],topShows=[])))
add(3,'prowlarr','Prowlarr','small',dict(prowlarr=dict(indexers=[dict(id=i,name=f'Indexer {i}',state='healthy') for i in range(11)]+[dict(id=99,name='Broken',state='failing')],health=[])),'slow')
u4=str(uuid.UUID(int=5)).upper()
cs=[dict(id=str(i),source=u4,serverID='s',name=f'container-{i}',image='x/app',state='running',status='Up 3 days',ports=[],isRunning=True) for i in range(14)]
add(4,'glances','NAS','large',dict(glances=dict(cpu=23,memory=61,disks=[dict(mount='/mnt/media',percent=92),dict(mount='/',percent=40)],received=4e6,sent=1e6,history=[dict(date=now-3600*i,cpu=20+i%7*5,memory=60,received=1e6*i,sent=1e5*i) for i in range(24)])))
add(5,'sonarr','Sonarr','medium',dict(arr=dict(queue=[],calendar=[],missing=[],health=['Indexer unavailable'])))
add(6,'seerr','Overseerr','medium',dict(seerr=dict(pending=[dict(id=1,title='Requested Film',requestedBy='Alex',state='Pending',media='movie/1',titleResolved=True)],recent=[])))
add(7,'radarr','Radarr','medium',None,'unreachable','Could not connect to the server.')
ku=str(uuid.UUID(int=9)).upper()
def c(n,img,port=None,state='running',stack='media'):
    return dict(id=n,source=ku,serverID=ku+'/s1',name=n,image=img,state=state,status='Up 3 days' if state=='running' else 'Exited (0)',stack=stack,ports=[dict(privatePort=port,publicPort=port)] if port else [],updateAvailable=False)
cs=[c('radarr-4k','linuxserver/radarr',9000),c('radarr','linuxserver/radarr',9007),c('plex','linuxserver/plex',9001),c('tautulli','linuxserver/tautulli',9002),c('prowlarr','linuxserver/prowlarr',9003),c('sonarr','linuxserver/sonarr',9005),c('overseerr','linuxserver/overseerr',9006),c('postgres','postgres:16')]
cs+=[c('homepage','ghcr.io/gethomepage/homepage',stack='tools'),c('vaultwarden','vaultwarden/server',stack='tools'),c('old-job','x/old',state='exited',stack='tools'),c('glances','nicolargo/glances',9004,stack='tools')]
cs+=[c(f'worker-{i:03}','x/worker',stack='workers') for i in range(int(os.environ.get('N','30')))]
if not os.environ.get('NOKOMODO'): add(8,'komodo','Komodo','medium',dict(komodo=dict(stacks=[dict(id='1',name='media',state='running',updateAvailable=False),dict(id='2',name='tools',state='running',updateAvailable=True)]),topology=dict(servers=[dict(id=ku+'/s1',source=ku,name='nas',host='nas.local',online=True)],containers=cs)))
json.dump(I,open(d+'/instances.json','w')); json.dump(dict(date=now,instances=S),open(d+'/snapshot.json','w'))
json.dump(dict(theme=os.environ.get('THEME','dark'),setup='finished',downloadIcons=True,instanceLayout=dict(order=L,removed=[])),open(d+'/board.json','w'))

if os.environ.get('EMPTY'):
    for f in ('instances','snapshot','board'): os.remove(d+f'/{f}.json')
