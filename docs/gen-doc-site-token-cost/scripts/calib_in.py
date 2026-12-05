import json,sys
# Context size of each request = input + cache_read + cache_creation. A big tool result between 2 requests raises it.
for f in sys.argv[1:]:
    seq=[]  # ('a', ctx, out) or ('r', chars, label)
    seen=set()
    for line in open(f):
        try: o=json.loads(line)
        except: continue
        if o.get('type')=='assistant':
            m=o['message']; u=m.get('usage',{})
            if m.get('id') in seen: continue
            seen.add(m.get('id'))
            seq.append(('a',u.get('input_tokens',0)+u.get('cache_read_input_tokens',0)+u.get('cache_creation_input_tokens',0),u.get('output_tokens',0)))
        elif o.get('type')=='user' and isinstance(o['message'].get('content'),list):
            for b in o['message']['content']:
                if b.get('type')=='tool_result':
                    c=b.get('content'); s=c if isinstance(c,str) else ''.join(x.get('text','') for x in (c or []) if isinstance(x,dict))
                    seq.append(('r',len(s),s[:60].replace('\n',' ')))
    for i,x in enumerate(seq):
        if x[0]=='r' and x[1]>8000:
            prev=next((y for y in reversed(seq[:i]) if y[0]=='a'),None); nxt=next((y for y in seq[i+1:] if y[0]=='a'),None)
            if prev and nxt:
                d=nxt[1]-prev[1]-prev[2]
                if d>0: print('chars=%7d delta_tok=%6d chars/tok=%.2f  %s'%(x[1],d,x[1]/d,x[2]))
