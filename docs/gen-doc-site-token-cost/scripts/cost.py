import json,sys
P={'in':4,'out':20,'w5':5,'w1':8,'r':0.2}
for f in sys.argv[1:]:
    seen={}
    for line in open(f):
        try: o=json.loads(line)
        except: continue
        if o.get('type')=='assistant': seen[o['message'].get('id')]=o['message'].get('usage',{})
    t=dict(inp=0,out=0,w5=0,w1=0,r=0)
    for u in seen.values():
        cc=u.get('cache_creation') or {}
        w1=cc.get('ephemeral_1h_input_tokens',0) or 0; w5=cc.get('ephemeral_5m_input_tokens',None)
        if w5 is None: w5=(u.get('cache_creation_input_tokens',0) or 0)-w1
        t['inp']+=u.get('input_tokens',0) or 0; t['out']+=u.get('output_tokens',0) or 0; t['w5']+=w5; t['w1']+=w1; t['r']+=u.get('cache_read_input_tokens',0) or 0
    usd={k:t[k]*P[{'inp':'in','out':'out','w5':'w5','w1':'w1','r':'r'}[k]]/1e6 for k in t}
    print(f.split('/')[-1][:8], t, {k:round(v,2) for k,v in usd.items()}, 'total $%.2f'%sum(usd.values()))
