import json,sys
# For assistant messages whose only big output is one Write/Edit tool call, compare its text length with output_tokens.
rows=[]
for f in sys.argv[1:]:
    msgs={}
    for line in open(f):
        try: o=json.loads(line)
        except: continue
        if o.get('type')!='assistant': continue
        m=o['message']; mid=m.get('id')
        d=msgs.setdefault(mid,{'usage':m.get('usage',{}),'blocks':[]})
        d['usage']=m.get('usage',d['usage']); d['blocks']+=m.get('content',[])
    for mid,d in msgs.items():
        tu=[b for b in d['blocks'] if b.get('type')=='tool_use']
        if len(tu)!=1: continue
        inp=tu[0].get('input',{}); name=tu[0]['name']
        txt=inp.get('content') or inp.get('new_string') or ''
        path=inp.get('file_path','')
        if len(txt)<4000: continue
        other=sum(len(b.get('text','')) for b in d['blocks'] if b.get('type')=='text')
        out=d['usage'].get('output_tokens',0)
        rows.append((path.split('/')[-1],name,len(txt),out,other))
for r in sorted(rows,key=lambda r:-r[2])[:25]:
    print('%-28s %-6s chars=%7d out_tok=%6d chars/tok=%.2f (text %d)'%(r[0],r[1],r[2],r[3],r[2]/max(1,r[3]),r[4]))
