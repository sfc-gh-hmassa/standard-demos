import json,glob,os,re,sys
import os
HERE=os.path.dirname(os.path.abspath(__file__))
D=os.path.join(HERE,'runs')
s=open(os.path.join(HERE,'..','sql','04_load_eval.sql')).read()
gt={int(i):(c,g.replace("''","'")) for i,c,q,g in re.findall(r"\((\d+),'(\w+)','((?:[^']|'')*)','((?:[^']|'')*)'\)",s)}
out=[]
for f in sorted(glob.glob(D+'/*.raw.json')):
    parts=os.path.basename(f).split('.')[0].split('_'); ag=parts[0]; i=int(parts[1]); run=parts[2] if len(parts)>2 else 'r1'
    try:
        d=json.load(open(f)); r=json.loads(d[-1][0]['R'])
        txt=' '.join(c.get('text','') for c in r.get('content',[]) if c.get('type')=='text')
        tools=[c['tool_use'].get('name') for c in r.get('content',[]) if c.get('type')=='tool_use']
    except Exception as e:
        txt='ERROR '+open(f).read()[:200]; tools=[]
    out.append(dict(agent=ag,id=i,run=run,cat=gt[i][0],truth=gt[i][1],ntools=len(tools),answer=re.sub(r'\s+',' ',txt)[:900]))
json.dump(out,open(D+'/../answers.json','w'),indent=1)
flt=sys.argv[1:] 
for o in out:
    if flt and not any(x==o['agent'] or x==str(o['id']) for x in flt): continue
    print(f"[{o['agent']} {o['id']:02d} {o['run']} {o['cat']}] TRUTH={o['truth']}\n   {o['answer'][:380]}\n")
