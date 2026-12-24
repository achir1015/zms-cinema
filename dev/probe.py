"""查片單每一部影片的寬高、長度、幀率與有沒有聲音（寫回 films.json，播放時就不用再探測）"""
import json,re,subprocess,sys,time,urllib.request,urllib.parse
from concurrent.futures import ThreadPoolExecutor
sys.stdout.reconfigure(encoding='utf8')
FF=sys.argv[1];P='assets/data/films.json'
L=json.load(open(P,encoding='utf8'))
def one(f):
    if "fps" in f: return f["title"],"ok"
    time.sleep(6)
    u=f['url'];t=time.time()
    if 'archive.org/details/' in u:
        i=u.split('/')[-1]
        d=json.load(urllib.request.urlopen(urllib.request.Request('https://archive.org/metadata/'+i,headers={'User-Agent':'ZMSCinema/0.9'}),timeout=30))
        best=None;bs=-1
        for x in d['files']:
            e=x['name'].rsplit('.',1)[-1].lower()
            if e not in('mp4','webm','mkv','m4v','ogv'):continue
            h=float(x.get('height',0) or 0);s=(h if h<=2160 else 500)+{'mp4':400,'m4v':300,'webm':200,'mkv':100}.get(e,0)
            if s>bs:bs,best=s,x['name']
        u='https://archive.org/download/%s/%s'%(i,urllib.parse.quote(best))
    try:o=subprocess.run([FF,'-hide_banner','-user_agent','ZMSCinema/0.9','-i',u],capture_output=True,timeout=50).stderr.decode('utf8','replace')
    except Exception as e:return f['title'],str(e)[:80]
    m=re.search(r'Video: .*?[ ,](\d{2,5})x(\d{2,5})',o);d=re.search(r'Duration: (\d+):(\d+):([\d.]+)',o);q=re.search(r'([\d.]+) fps',o)
    if m:
        f['w'],f['h']=int(m[1]),int(m[2])
        if d:f['dur']=round(int(d[1])*3600+int(d[2])*60+float(d[3]),2)
        f['fps']=float(q[1]) if q else 25;f['audio']='Audio:' in o
    return f['title'],m and m[0][-60:],round(time.time()-t,1),o[-200:] if not m else ''
with ThreadPoolExecutor(1) as e:
    for r in e.map(one,L):print(*r)
open(P,'w',encoding='utf8').write('[\n'+',\n'.join(json.dumps(f,ensure_ascii=False) for f in L)+'\n]\n')
