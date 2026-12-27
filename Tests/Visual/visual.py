"""Compare native captures, generate a portable review gallery and export two silent reels."""
import argparse, base64, html, json, math, os, shutil, subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from functools import lru_cache

ROOT=Path(__file__).resolve().parents[2]
os.chdir(ROOT)
ACT=Path('.build/visual/actual')
BASE=Path('Tests/Visual/Baselines')
OUT=Path('VisualReport')
DIFF=OUT/'Diff'
MAN='states.json'
def manifest(folder):
    data=json.loads((folder/MAN).read_text())
    ids={x['id'] for x in data}
    if len(ids)!=len(data) or not ids: raise ValueError('Empty or duplicate capture IDs')
    return data

def pixels(path):
    with Image.open(path) as im:
        return np.array(im.convert('RGBA'),dtype=np.int16)

def compare(gold,now,delta):
    if not now.exists():return 'Missing capture'
    if not gold.exists():return 'New state'
    before,after=pixels(gold),pixels(now)
    if before.shape!=after.shape:return 'Dimensions changed'
    # Ignore tiny differences from font antialiasing, but catch localized icon or label changes.
    m=np.abs(before-after).max(axis=-1)>12
    count=int(m.sum())
    if count<=20:return ''
    out=(after[:,:,:3]*0.28).astype(np.uint8)
    out[m]=[255,82,128]
    Image.fromarray(out).save(delta)
    return f'{count:,} changed pixels ({count/m.size:.3%})'

def src(p):
    return 'data:image/png;base64,'+base64.b64encode(p.read_bytes()).decode()

def report(states,results):
    rows=[]
    for s in states:
        key=s['id']
        err=results.get(key,'')
        pics=[]
        for name,folder in [('Current',ACT),('Expected',BASE),('Changes',DIFF)]:
            path=folder/(key+'.png')
            if path.exists() and (err or name=='Current'):
                pics.append(f'<figure><figcaption>{name}</figcaption><a href="#"><img loading="lazy" src="{src(path)}"></a></figure>')
        rows.append(f'<article class="{"fail" if err else "pass"}"><small>{html.escape(s["flow"])}</small><h2>{html.escape(s["title"])}</h2><code>{key}</code><p>{html.escape(err) or "Passed"}</p><section>{"".join(pics)}</section></article>')
    template="""<!doctype html><meta charset=utf-8><title>Fold · Visual review</title>
<style>*{box-sizing:border-box}body{margin:0;background:#131419;color:#eeedf5;font:15px -apple-system,sans-serif}
header{position:sticky;top:0;background:#1b1c22fa;padding:21px 4%;display:flex;align-items:center;gap:20px;z-index:2;border-bottom:1px solid #383843;flex-wrap:wrap}b{font-size:21px}input{color:inherit;background:#2d2f3a;border:0;border-radius:6px;padding:10px}
main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,450px),1fr));gap:28px;padding:32px 4%}article{min-width:0;border-bottom:1px solid #42414d;padding:12px 0}small,code{color:#bdb3ff}h2{font-size:19px;margin:8px 0}p{float:right;margin:0;color:#9ae1cf}.fail{grid-column:1/-1}.fail p{color:#ff8da8}section{display:flex;gap:10px}figure{flex:1;margin:14px 0;min-width:0}figcaption{color:#aaaab8;font-size:12px;margin:8px 0}img{width:100%;cursor:zoom-in}dialog{background:#171820;border:none;max-width:98%;padding:10px}dialog img{width:auto;max-width:94vw;max-height:90vh;cursor:zoom-out}dialog::backdrop{background:#08080bda}</style>
<header><b>Fold / Visual review</b>SUMMARY<input type=search placeholder="Filter by flow or state"><label><input type=checkbox> Changes only</label></header><main>ROWS</main><dialog><img></dialog>
<script>const d=document.querySelector('dialog'),[q,c]=document.querySelectorAll('input');function filter(){for(const a of document.querySelectorAll('article'))a.hidden=(c.checked&&a.className=='pass')||!a.textContent.toLowerCase().includes(q.value.toLowerCase())}q.oninput=c.onchange=filter;document.querySelectorAll('a').forEach(a=>a.onclick=e=>{e.preventDefault();d.firstChild.src=a.firstChild.src;d.showModal()});d.onclick=()=>d.close()</script>"""
    (OUT/'index.html').write_text(template.replace('SUMMARY',f'{len(states)} states · {len(results)} differences').replace('ROWS',''.join(rows)))
    (OUT/'results.json').write_text(json.dumps({'states':states,'differences':results},indent=2))

@lru_cache(None)
def font(size,weight):
    f=ImageFont.truetype('Resources/InterVariable.ttf',size)
    f.set_variation_by_axes([20,weight])
    return f

def video(states):
    # The same ordered state list drives each export. Preserve every screenshot's aspect ratio.
    w,h=1920,1200
    bg=Image.new('RGB',(w,h),'#101116')
    d=ImageDraw.Draw(bg)
    mark=Image.open('Resources/FolioMark.png').convert('RGBA').resize((52,52),Image.Resampling.LANCZOS)
    bg.paste(mark,(64,53),mark)
    d.text((135,51),'Fold',font=font(40,680),fill='#f0eff9')
    d.line((268,56,268,100),fill='#41414e',width=2)
    d.text((1850,75),'VISUAL REGRESSION   /   MACOS',font=font(20,580),anchor='rm',fill='#989aa9')
    groups=list(dict.fromkeys(s['flow'] for s in states))
    # Group secondary dialogs with their workflows and end on the review branch.
    groups.append(groups.pop(groups.index("Review and publish")))
    order=["git-empty","git-history","git-delete","git-restore","git-error","git-conflict","git-diff","git-confirm","git-review"]
    states=sorted(states,key=lambda s:(groups.index(s["flow"]),order.index(s["id"]) if s["id"] in order else 0))
    n=len(states)
    proc=subprocess.Popen(['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{w}x{h}','-r','1','-i','-','-vf','fps=24,format=yuv420p','-c:v','libx264','-threads','5','-preset','veryfast','-crf','15','-movflags','+faststart',str(OUT/'Folio.mp4')],stdin=subprocess.PIPE)
    for i,s in enumerate(states):
        frame=bg.copy()
        im=Image.open(ACT/(s['id']+'.png')).convert('RGBA')
        scale=min(1730/im.width,920/im.height,2.1)
        im=im.resize((round(im.width*scale),round(im.height*scale)),Image.Resampling.LANCZOS)
        x,y=(w-im.width)//2,598-im.height//2
        shadow=Image.new('L',(w,h))
        ImageDraw.Draw(shadow).rounded_rectangle((x,y+20,x+im.width,y+im.height+20),16,165)
        frame.paste((0,0,0),mask=shadow.filter(ImageFilter.GaussianBlur(24)))
        d=ImageDraw.Draw(frame)
        d.text((300,74),s['flow'],font=font(32,540),anchor='lm',fill='#beb7ff')
        d.rounded_rectangle((x-2,y-2,x+im.width+1,y+im.height+1),14,fill='#424350')
        mask=Image.new('L',im.size)
        ImageDraw.Draw(mask).rounded_rectangle((0,0,im.width-1,im.height-1),12,255)
        backdrop=Image.new('RGB',im.size,'#1b1c22')
        backdrop.paste(im,mask=im.getchannel('A'))
        frame.paste(backdrop,(x,y),mask)
        d.text((69,1116),s['title'],font=font(34,570),anchor='lm',fill='#f3f2fa')
        d.text((1850,1116),f'{i+1:02d}   /   {n}',font=font(27,520),anchor='rm',fill='#c1bbf8')
        for j in range(n):
            a=69+1781*j/n
            d.rectangle((a,1160,a+1781/n-4,1165),fill='#b9b0ff' if j<=i else '#383944')
        if i==0:frame.save(OUT/'Cover.png')
        proc.stdin.write(frame.tobytes())
    proc.stdin.close()
    if proc.wait():raise RuntimeError('video encoding failed')
    subprocess.run(['ffmpeg','-loglevel','error','-y','-i',str(OUT/'Folio.mp4'),'-vf','select=not(mod(n\\,24)),setpts=N/(6*TB),fps=24','-c:v','libx264','-threads','4','-preset','veryfast','-crf','15','-movflags','+faststart',str(OUT/'Folio-fast.mp4')],check=True)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--record',action='store_true')
    parser.add_argument('--video',action='store_true')
    args=parser.parse_args()
    states=manifest(ACT)
    OUT.mkdir(exist_ok=True)
    DIFF.mkdir(exist_ok=True)
    for p in DIFF.glob('*.png'):p.unlink()
    if args.record:
        BASE.mkdir(parents=True,exist_ok=True)
        for s in states:
            file=s['id']+'.png'
            shutil.copyfile(ACT/file,BASE/file)
        for p in BASE.glob('*.png'):
            if p.stem not in {x['id'] for x in states}:p.unlink()
        shutil.copyfile(ACT/MAN,BASE/MAN)
        print('Recorded',len(states),'reference states. Re-run independently to verify.')
        return
    old=manifest(BASE)
    lost=[x for x in old if x['id'] not in {s['id'] for s in states}]
    errors={}
    for s in states+lost:
        k=s['id'];file=k+'.png'
        reason='Removed state' if s in lost else compare(BASE/file,ACT/file,DIFF/file)
        if reason:errors[k]=reason
    report(states+lost,errors)
    print(len(states),'states,',len(errors),'differences',errors,flush=True)
    if args.video:video(states)
    if errors:sys.exit(1)
if __name__=='__main__':main()
