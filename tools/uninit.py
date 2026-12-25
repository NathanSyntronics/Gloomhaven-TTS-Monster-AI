"""Lists local declarations without a start value: the game's Lua interpreter leaves old stack contents in them inside loops."""
import re,sys
bad=0
for f in sys.argv[1:]:
    t=open(f,encoding='utf-8').read()
    # blank strings and comments
    t=re.sub(r'--[^\n]*','',t); t=re.sub(r'"(?:\\.|[^"\\\n])*"','""',t)
    for m in re.finditer(r'\blocal\s+((?:[A-Za-z_]\w*\s*,\s*)*[A-Za-z_]\w*)\s*(=)?',t):
        names=m.group(1)
        if names.split()[0]=='function': continue
        line=t.count('\n',0,m.start())+1
        if not m.group(2): bad+=1; print(f"{f.split('/')[-1]}:{line}: local {names}")
        else:
            # fewer values than names?
            n=names.count(',')+1
            if n>1:
                rest=t[m.end():t.find('\n',m.end())]; depth=0; c=1
                for ch in rest:
                    if ch in '({[': depth+=1
                    elif ch in ')}]': depth-=1
                    elif ch==',' and depth==0: c+=1
                if c<n and not re.search(r'\)\s*(or .*)?$|\(',rest): bad+=1; print(f"{f.split('/')[-1]}:{line}: local {names} = {rest.strip()[:80]}")
print(bad,'found')
