import json,re,sys,collections
A=json.load(open(__import__('os').path.join(__import__('os').path.dirname(__import__('os').path.abspath(__file__)),'answers.json')))
# NORMALIZE unicode hyphens
def _n(t): return t.replace('\u2011','-').replace('\u2010','-').replace('\u2013','-')
def has(t,*pats):
    t=_n(t)
    return all(re.search(p,t,re.I) for p in pats)
def _old_has(t,*pats): return all(re.search(p,t,re.I) for p in pats)
def lead(t,n=400): return t[:n]
CHECK={
 1: lambda t: has(lead(t),r'\b298\b'),
 2: lambda t: has(lead(t),r'11[.,]70|11,703'),
 3: lambda t: has(lead(t),r'9,?041'),
 4: lambda t: has(lead(t),r'\b685\b|\b939\b'),
 5: lambda t: has(lead(t),r'FAC_DCE') and has(lead(t),r'Q2 2024|2024-04|2024‑04') and has(lead(t),r'72[45]'),
 6: lambda t: has(lead(t,600),r'FM07|Steering cylinder') and has(lead(t,600),r'FM02|brake fade') and has(lead(t,600),r'FM04|Final drive') and not has(lead(t,250),r'Turbo'),
 7: lambda t: has(lead(t),r'14[.,]9|14,94'),
 8: lambda t: has(lead(t),r'53[.,]9|53,9'),
 9: lambda t: has(lead(t,600),r'CPI|campaign') and not has(lead(t,200),r'\bescalate (it|FM06|harness)'),
 10: lambda t: has(lead(t,300),r'FM06|harness chafe'),
 11: lambda t: has(lead(t),r'\b40 dealers|\*\*40\*\*|\b40\b'),
 12: lambda t: has(lead(t),r'\b6\b|six'),
 13: lambda t: has(lead(t,600),r'5,?003') and has(lead(t,600),r'5,?001'),
 14: lambda t: has(lead(t),r'\b8\b|eight|FM01.*FM08'),
 15: lambda t: has(lead(t),r'Empire Cat Branch 6'),
 16: lambda t: has(lead(t),r'3,?333'),
 17: lambda t: has(lead(t),r'231,?895'),
 18: lambda t: has(lead(t),r'4,?361'),
 19: lambda t: has(lead(t),r'Mining Trucks'),
 20: lambda t: has(lead(t),r'2,?558'),
 21: lambda t: has(lead(t,300),r'L-2417'),
 22: lambda t: has(lead(t),r'4[.,]76'),
 23: lambda t: has(lead(t),r'\b340\b'),
 24: lambda t: has(lead(t,500),r'L-2417') and has(lead(t,600),r'FAC_DCE|cohort|partly|other (hose )?lots'),
 26: lambda t: has(lead(t,500),r'\b298\b') and has(t,r'revision|claim record|resubmi|duplicate'),
 25: lambda t: has(lead(t),r'\b1 open|\*\*1\*\*|one\b.{0,60}\bopen|\b1\b'),
}
res=collections.defaultdict(dict)
for a in A: res[(a['agent'],a['run'])][a['id']]=(CHECK[a['id']](a['answer']), a['cat'], a['ntools'])
for k in sorted(res):
    v=res[k]; rule=[i for i in v if v[i][1]=='rule']; ctl=[i for i in v if v[i][1]=='control']
    rp=sum(v[i][0] for i in rule); cp=sum(v[i][0] for i in ctl)
    fails=[i for i in sorted(v) if not v[i][0]]
    print(f"{k[0]:6s} {k[1]}  rule {rp}/{len(rule)}  control {cp}/{len(ctl)}  avg tools {sum(x[2] for x in v.values())/len(v):.1f}  fails {fails}")
