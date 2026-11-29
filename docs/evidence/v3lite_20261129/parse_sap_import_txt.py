import re,sys,collections,json,os
d=sys.argv[1]
res={}
for L in ('23850','23851','23883','23884'):
    rows=collections.OrderedDict()
    for line in open(os.path.join(d,L+'.txt'),encoding='utf-8-sig'):
        m=re.match(r'Row#(\d+),(Ref\.Row\[(\d+)\])?OrderId:(\w+),(.*)',line.strip())
        if not m: continue
        row,ref,oid,rest=int(m.group(1)),m.group(3),m.group(4),m.group(5)
        msgs=[x.strip() for x in rest.rstrip(',').split(',') if x.strip()]
        rows[row]=dict(order=oid,ref=int(ref) if ref else None,msgs=msgs)
    res[L]=rows
sigs={}
for L,rows in res.items():
    c=collections.Counter(); o=collections.defaultdict(set)
    anchors=set(); propagated=0
    for r,v in rows.items():
        if v['ref']: propagated+=1
        for mm in v['msgs']:
            c[mm]+=1; o[mm].add(v['order'])
    orders={v['order'] for v in rows.values()}
    print(f"== {L}: rows={len(rows)} orders={len(orders)} propagated_ref_rows={propagated}")
    for k,n in c.most_common(): print(f"   {n:4d} lines {len(o[k]):3d} orders | {k}")
    sigs[L]={k:sorted(o[k]) for k in c}
    res[L]['_orders']=sorted(orders)
for a,b in (('23850','23883'),('23851','23884')):
    A=set(res[a]['_orders']);B=set(res[b]['_orders'])
    print(f"-- {a} vs {b}: both={len(A&B)} only_{a}={len(A-B)} only_{b}={len(B-A)}")
    print("   carried over:", sorted(A&B))
print("-- cancel vs creditshell order overlap 26Nov:", sorted(set(res['23850']['_orders'])&set(res['23851']['_orders'])))
print("-- cancel vs creditshell order overlap 27Nov:", sorted(set(res['23883']['_orders'])&set(res['23884']['_orders'])))
json.dump({L:{'orders':res[L]['_orders'],'sigs':sigs[L]} for L in res}, open(os.path.join(d,'parsed.json'),'w'))
