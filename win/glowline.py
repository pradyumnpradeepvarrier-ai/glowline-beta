import asyncio, json, urllib.request, urllib.parse, webview
from datetime import datetime, timezone
from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager as Manager

def get(url, **q):
    try:
        r = urllib.request.Request(url + "?" + urllib.parse.urlencode(q), headers={"User-Agent": "Glowline beta"})
        return json.load(urllib.request.urlopen(r, timeout=10))
    except Exception:
        return None

async def read():
    s = (await Manager.request_async()).get_current_session()
    if not s: return None
    p = await s.try_get_media_properties_async()
    t = s.get_timeline_properties()
    playing = int(s.get_playback_info().playback_status) == 4
    pos = t.position.total_seconds()
    if playing: pos += (datetime.now(timezone.utc) - t.last_updated_time).total_seconds()
    return dict(title=p.title, artist=p.artist, pos=pos, playing=playing)

class Api:
    def now(self):
        try: return asyncio.run(read())
        except Exception: return None
    def song(self, title, artist):
        hits = get("https://lrclib.net/api/search", track_name=title.split(" - ")[0].split(" (")[0], artist_name=artist) or []
        lrc = next((h["syncedLyrics"] for h in hits if h.get("syncedLyrics")), "")
        found = get("https://itunes.apple.com/search", term=artist + " " + title, entity="song", limit=1) or {}
        art = "".join(r["artworkUrl100"].replace("100x100", "600x600") for r in found.get("results", []))
        return dict(lrc=lrc, art=art)
    def full(self):
        webview.windows[0].toggle_fullscreen()

HTML = r"""<!doctype html><meta charset="utf-8"><style>
body{margin:0;height:100vh;overflow:hidden;background:#08060f;color:#fff;font-family:'Segoe UI',sans-serif}
#bg{position:fixed;inset:-20%;background:linear-gradient(120deg,#ff5fa2,#6c4bff,#00c2ff) center/cover;filter:blur(70px) brightness(.45);animation:d 30s ease-in-out infinite alternate}
@keyframes d{to{transform:rotate(15deg) scale(1.2)}}
header,#stage{position:fixed;left:4vw;right:4vw}
header{top:2vh;display:flex;gap:12px;align-items:center}
header img{height:9vh;border-radius:12px}
#info{flex:1;font-weight:600}
button{background:#ffffff22;color:#fff;border:0;border-radius:20px;padding:8px 16px;cursor:pointer}
#stage{top:14vh;bottom:3vh;display:flex;align-items:center;justify-content:center}
#box{font-size:100px;font-weight:900;line-height:1.1;white-space:nowrap;flex:none}
.big{font-size:135px;color:#ffd36b;text-transform:uppercase}.w{text-transform:uppercase}
span{display:inline-block;margin-right:.25em;transition:.2s}.off{opacity:0;transform:translateX(-1em)}
.dim{opacity:.3}
.msg{font-size:50px;margin:20px;width:14em;white-space:normal}.msg small{display:block;font-size:.5em;opacity:.6}.r{text-align:right;color:#ffd36b}
</style><div id="bg"></div><header><img id="art" hidden><div id="info">Play a song to begin</div>
<button>Poster</button><button>Karaoke</button><button>Chat</button><button id="fs">Full screen</button><input id="sz" type="range" min="50" max="100" value="92" title="Screen fit"></header><div id="stage"><div id="box">glowline beta</div></div>
<div style="position:fixed;bottom:.6vh;width:100%;text-align:center;font-size:12px;opacity:.6">This app is a beta and is still being tested.</div>
<script>
let mode='Poster',lines=[],key='',base=0,at=0,playing=false,names=[],shown='';
const $=id=>document.getElementById(id),esc=s=>s.replace(/&/g,'&amp;').replace(/</g,'&lt;');
document.querySelectorAll('button').forEach(b=>b.onclick=()=>{if(b.id)return pywebview.api.full();mode=b.textContent;shown=''});
async function poll(){
 const n=await pywebview.api.now();
 playing=!!(n&&n.playing);
 if(n){base=n.pos;at=performance.now();
  if(n.title+n.artist!==key){key=n.title+n.artist;lines=[];shown='';$('info').textContent=n.title+' by '+n.artist;
   names=n.artist.split(/[,&;\/]/).map(s=>s.trim()).filter(Boolean);
   const spare=['Mira','Kabir','Zoe','Arjun','Luna','Theo'];while(names.length<2)names.push(spare[(key.length+names.length)%6]);
   pywebview.api.song(n.title,n.artist).then(s=>{
    lines=s.lrc.split('\n').map(r=>r.match(/^\[(\d+):([\d.]+)\](.*)/)).filter(m=>m&&m[3].trim()).map(m=>({t:+m[1]*60+ +m[2],w:m[3].trim().split(/\s+/)}));
    $('art').hidden=!s.art;$('art').src=s.art;$('bg').style.backgroundImage=s.art?`url(${s.art})`:'';
    if(!lines.length)$('info').textContent+=' (no synced lyrics)'})}}
 setTimeout(poll,500)}
function fit(){const s=$('stage'),b=$('box');b.style.transform=`scale(${$('sz').value/100*Math.min(s.clientWidth/b.offsetWidth,s.clientHeight/b.offsetHeight,mode==='Poster'?9:1.6)})`}
function draw(){
 requestAnimationFrame(draw);
 const t=base+(playing?(performance.now()-at)/1000:0)+.1;
 let i=-1;while(i+1<lines.length&&lines[i+1].t<=t)i++;
 if(i<0)return;
 const l=lines[i],len=Math.min(((lines[i+1]||{}).t||l.t+5)-l.t,l.w.length*.4)*.85;
 const on=n=>t>=l.t+len*n/l.w.length;
 const id=mode+i;
 if(shown!==id){shown=id;
  if(mode==='Chat')$('box').innerHTML=lines.slice(Math.max(0,i-2),i+1).map((x,k)=>{const p=(Math.max(0,i-2)+k)%2;return `<div class="msg ${p?'r':''}"><small>${esc(names[p])}</small>${esc(x.w.join(' '))}</div>`}).join('');
  else{const s=$('stage'),chars=l.w.join(' ').length,max=Math.max(8,Math.sqrt(2*chars*s.clientWidth/s.clientHeight));let h='',c=0;
   l.w.forEach((w,n)=>{if(c&&c+w.length>max){h+='<br>';c=0}c+=w.length+1;h+=`<span class="${mode==='Poster'?(n%3?'w':'big'):''}">${esc(w)}</span>`});$('box').innerHTML=h}
  fit()}
 if(mode!=='Chat')document.querySelectorAll('#box span').forEach((e,n)=>e.classList.toggle(mode==='Poster'?'off':'dim',!on(n)))}
onresize=()=>{shown=''};$('sz').oninput=fit;
addEventListener('pywebviewready',()=>{poll();draw()});
</script>"""

webview.create_window("Glowline beta", html=HTML, js_api=Api(), width=1100, height=700, background_color="#08060f")
webview.start()
