"""Builds src/data_decks.lua (monster ability cards as structured Lua) from the data of Gloomhaven Secretariat.

    python3 tools/gen_decks.py path/to/gloomhavensecretariat

Last used with commit 0c5e7d0 of https://github.com/Lurkars/gloomhavensecretariat (December 2026)."""
import json,glob,os,re,sys
R=os.path.join(sys.argv[1],'data','')
COND={'poison':'Poison','wound':'Wound','muddle':'Muddle','immobilize':'Immobilize','disarm':'Disarm','stun':'Stun','curse':'Curse',
      'strengthen':'Strengthen','invisible':'Invisible','bless':'Bless','regenerate':'Regenerate'}
EL={'fire':'Feuer','ice':'Eis','air':'Luft','earth':'Erde','light':'Licht','dark':'Dunkelheit','wild':'ein beliebiges Element'}
WHO={'self':'selbst','enemiesAdjacent':'alle angrenzenden Gegner','enemyAdjacent':'ein angrenzender Gegner','alliesAdjacentAffect':'alle angrenzenden Verbündeten',
     'enemies':'alle Gegner','selfAlliesAffect':'selbst und alle Verbündeten','selfAllies':'selbst und alle Verbündeten','targets':'alle Ziele',
     'selfAlliesAdjacentAffect':'selbst und alle angrenzenden Verbündeten'}
FIX=[
     # cards with a focus rule of their own (texts as printed on the cards of the mod)
     ('X("Fokus ist hier der Gegner mit der HÖCHSTEN Initiative"), X("Teleport auf das nächste freie Hex neben dem Fokus")','F("ini"), T()'),
     ('X("Nur Elite: Sondertext der Karte beachten"), M(1), A(0)','F("low",{only="elite"}), M(1), A(0)'),
     ('X("Nur Elite: Sondertext der Karte beachten"), M(0), A(-1,{cond={"Wound"}})','F("high",{only="elite"}), M(0), A(-1,{cond={"Wound"}})'),
     ('X("Sondertext der Karte beachten")','X("Falle (Disarm) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner")'),
     ('A(0,{only="normal"}), A(0,{area="tt_st",only="elite"})','A(0,{only="normal"}), A(1,{area="tt_st",only="elite"})')]
CUSTOM={
 'gh.ancient-artillery.1':'Alle angrenzenden Gegner erleiden 2 Schaden',
 'gh.archer.1':'Falle (3 Schaden) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner',
 'gh.flame-demon.1':'Alle angrenzenden Gegner erleiden 2 Schaden',
 'gh.flame-demon.2':'Falle (4 Schaden) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner',
 'gh.giant-viper.1':'+2 Angriff, wenn das Ziel an einen Verbündeten dieses Monsters angrenzt',
 'gh.giant-viper.2':'Alle Angriffe auf dieses Monster haben diese Runde Nachteil',
 'gh.harrower-infester.1':'Heilung 2 (selbst) für jedes getroffene Ziel',
 'gh.hound.1':'+2 Angriff, wenn das Ziel an einen Verbündeten dieses Monsters angrenzt',
 'gh.night-demon.1':'Alle angrenzenden Gegner und Verbündeten erleiden 1 Schaden',
 'gh.ooze.1':'mit H = aktuelle Trefferpunkte der beschwörenden Ooze (höchstens das Maximum einer normalen Ooze)',
 'gh.savvas-lavaflow.1':'Alle Figuren, die an das Ziel angrenzen, erleiden 2 Schaden',
 'gh.savvas-lavaflow.2':'Alle Gegner erleiden 2 Schaden',
 'gh.deep-terror.1':'in ein an das Ziel angrenzendes Hex',
 'gh.city-guard-saw-solo.1':'Erleidet am Rundenende 1 Schaden, bis vollständig geheilt',
 'gh.char-am-deck':'Nutzt das Angriffsmodifikator-Deck des Charakters',
 'fc.ashblade.1':'Fokus ist hier der Gegner mit der HÖCHSTEN Initiative',
 'fc.ashblade.2':'Teleport auf das nächste freie Hex neben dem Fokus',
 'fc.tracker.1':'Sondertext der Karte beachten','fc.tracker.2':'Sondertext der Karte beachten',
 'gh.bandit-commander.1':'Bewegt sich zur nächsten Tür und deckt den Raum auf',
 'gh.captain-of-the-guard.1':'Alle Verbündeten: +1 Angriff auf alle Angriffe diese Runde',
 'gh.elder-drake.1':'Fliegt zum nächsten Felsen-Sitzplatz',
 'gh.merciless-overseer.1':'Alle Scouts handeln noch einmal (Gruppe erneut anklicken)',
 'gh.prime-demon.1':'Der Thron bewegt sich','gh.the-betrayer.1':'Gedankenkontrolle (siehe Statuskarte)',
 'gh.winged-horror.1':'Eier schlüpfen','gh.winged-horror.2':'Beschwört Eier (Anzahl = Charaktere)',
}
def title(s): return ' '.join(w if w in('of','the') and i else w.capitalize() for i,w in enumerate(s.split('-')))
def q(s): return '"'+s.replace('\\','\\\\').replace('"','\\"')+'"'
def custom(v):
    if v=='%game.custom.ondeath%': return None
    m=re.match(r'%data\.custom\.(.+)%$',v or '')
    if m and m.group(1) in CUSTOM: return CUSTOM[m.group(1)]
    return 'Sondertext der Karte beachten'
def area(v):
    cells=[c.split(',') for c in re.findall(r'\(([^)]*)\)',v)]
    cells=[(int(x),int(y),t) for x,y,t in cells]
    rows=[]
    for y in range(max(c[1] for c in cells)+1):
        r={x:t for x,yy,t in cells if yy==y}; w=max(r)+1 if r else 0
        rows.append(''.join({'active':'s','target':'t'}.get(r.get(x),'e') for x in range(w)) or 'e')
    n=sum(t=='active' for *_,t in cells)
    return '_'.join(rows),n
def who(sub):
    for s in sub:
        if s['type']=='specialTarget':
            v=s['value']
            if v in WHO: return WHO[v]
            m=re.match(r'(\w+?)Range(Affect)?:(\d*)$',v)
            if m:
                base={'enemies':'alle Gegner','allies':'alle Verbündeten','selfAllies':'selbst und alle Verbündeten'}[m.group(1)]
                return base+(' in Reichweite '+m.group(3) if m.group(3) else ' in Reichweite')
            return v
    return None
def summon(a):
    v=a.get('valueObject')
    if not v: return 'Beschwören (siehe Karte)'
    if a['type']=='spawn' and any('marker' in x for x in v): # they appear on fixed hexes of the scenario
        two=[(x['marker'],[p for p in(2,3,4) if x['monster'].get('type') or x['monster'].get(f'player{p}')]) for x in v]
        always=[m for m,p in two if len(p)==3]; late=[(m,p[0]) for m,p in two if len(p)<3]
        return title(v[0]['monster']['name'])+' erscheint bei '+always[0]+''.join(f", {'mit 4' if p==4 else f'ab {p}'} Helden auch bei {m}" for m,p in late)+' (siehe Szenario)'
    if all('objective' in x for x in v): # not a monster of its own, its values stand on the stat card
        return 'Beschwören: '+', '.join(f"{x.get('count',1)} x {title(x['objective']['name'])} (siehe Statuskarte)" for x in v)
    names=[]; by={}
    for x in v:
        m=x.get('monster') or {}; t=m.get('type'); n=title(m.get('name','?')); c=x.get('count',1)
        if t or not isinstance(c,int): names+=[n+{'normal':' (normal)','elite':' (Elite)'}.get(t,'')]; continue
        # number and rank for 2, 3 and 4 characters: "n/ne/ee" = one normal, one of each, two elite
        for p in(2,3,4):
            r=m.get(f'player{p}')
            if r: by.setdefault(n,{}).setdefault(p,[]).extend([r[0]]*c)
    for n,k in by.items(): names.append(n+' (je nach Spielerzahl: '+'/'.join(''.join(sorted(k.get(p,[]),reverse=True)) for p in(2,3,4))+')')
    s='Beschwören: '+', '.join(dict.fromkeys(names))
    for c in a.get('subActions') or []:
        if c['type']=='custom': s+=' '+custom(c['value'])
    return s
def rng(sub):
    for s in sub:
        if s['type']=='range': return s
def text(a):
    """free text line for everything that is not move/attack"""
    t=a['type']; v=a.get('value'); sub=a.get('subActions') or []; w=who(sub); ws=f' ({w})' if w else ''
    r=rng(sub); rs=''
    if r: rs=f" (Reichweite {'+' if r.get('valueType')=='plus' else '-' if r.get('valueType')=='minus' else ''}{r['value']})"
    extra=''.join(x for x in (consume_text(s) for s in sub if s['type']=='element') if x)
    if isinstance(v,str) and v.startswith('['): v='(Wert siehe Statuskarte)'
    if t=='shield': return f'Schild {v}{ws}{extra}'
    if t=='retaliate': return f'Vergeltung {v}{rs}{extra}'
    if t=='heal': return f'Heilung {v}{ws}{rs}{extra}'
    if t=='condition': return f"{COND.get(v,v)}{ws or rs}{extra}"
    if t=='loot': return f'Plündern {v}'
    if t in('push','pull'): return f"{'Stoßen' if t=='push' else 'Ziehen'} {v}{ws}{extra}"
    if t=='sufferDamage': return f'Erleidet selbst {v} Schaden'
    if t=='summon': return summon(a)
    if t=='special': return None
    if t=='teleport': return 'Teleport (siehe Statuskarte)'
    if t=='concatenation':
        w=who(sub); parts=[]
        for s in sub:
            if s['type']=='condition': parts.append(COND.get(s['value'],s['value']))
            elif s['type'] in('push','pull'): parts.append(f"{'Stoßen' if s['type']=='push' else 'Ziehen'} {s['value']}")
            elif s['type']=='element': parts.append('erzeugt '+EL.get(s['value'],s['value']))
        return ' + '.join(parts)+(f' ({w})' if w else '')
    if t in('custom','hint'):
        if v=='%game.custom.ondeath%':
            s=sub[0]; return f"Beim Tod: Angriff +{s['value']} auf alle angrenzenden Figuren"
        s=custom(v); return s+extra
    if t=='element':
        if a.get('valueType')=='minus':
            inner=[text(s) or atk_text(s) for s in sub if s['type']!='specialTarget']
            return f"Verbraucht {EL[v]}: "+', '.join(x for x in inner if x)+(f' ({w})' if w else '')
        return f'Erzeugt {EL[v]}'
    if t=='monsterType': return ('Nur Elite: ' if v=='elite' else 'Nur normal: ')+', '.join(filter(None,(text(s) or atk_text(s) for s in sub)))
    return f'{t} {v}'
def atk_text(a):
    v=a.get('value'); s={'plus':'+','minus':'-','add':'+','subtract':'-'}.get(a.get('valueType'),'')
    if a['type']=='attack': return f'Angriff {s}{v}'
    if a['type']=='range': return f'Reichweite {s}{v}'
    if a['type']=='target': return f'Ziele {s}{v}'
    if a['type']=='area': return 'größerer Angriffsbereich'
    return None
def consume_text(s):
    if s.get('valueType')!='minus': return ''
    inner=[]
    for x in s.get('subActions') or []:
        if x['type']=='concatenation': inner+= [text(y) or atk_text(y) for y in x['subActions']]
        elif x['type']=='custom' and x['value']=='%game.custom.instead%': inner.append('(stattdessen)')
        elif x['type']=='specialTarget': inner.append(who([x]))
        else: inner.append(atk_text(x) or text(x))
    return f" [mit {EL[s['value']]}: {', '.join(i for i in inner if i)}]"
def num(a):
    return -a['value'] if a.get('valueType') in('minus','subtract') else a['value']
def attack(a,out):
    o={}; cond=[]; notes=[]; post=[]
    v=a.get('value')
    for s in a.get('subActions') or []:
        t=s['type']
        if t=='range':
            if s.get('valueType') in('plus','minus'): o['dr']=num(s)
            else: o['r']=s['value']
        elif t=='target': o['t']=s['value']
        elif t=='condition': cond.append(COND[s['value']])
        elif t=='pierce': o['pierce']=s['value']
        elif t in('push','pull'): o[t]=s['value']
        elif t=='area':
            ar,n=area(s['value'])
            if n>1: out.append(('X','Flächenangriff laut Statuskarte – Ziele bitte selbst bestimmen')); return
            else: o['area']=ar
        elif t=='specialTarget':
            w=s['value']
            if w=='enemiesAdjacent': o['all']=1
            elif w=='enemyOneAll': o['one']=True
            elif w.startswith('enemiesRange:'): o['all']=int(w.split(':')[1]) if w.split(':')[1] else 0
        elif t=='custom' and re.search(r'giant-viper\.1|hound\.1',s['value']): o['flank']=2
        # a line of its own on the card: it happens even if the attack does not
        elif t=='custom' and re.search(r'ancient-artillery\.1|archer\.1|giant-viper\.2|night-demon\.1',s['value']): post.append(custom(s['value']))
        elif t=='custom': notes.append(custom(s['value']))
        elif t=='summon': post.append(text(s))
        elif t=='sufferDamage': post.append(text(s))
        elif t=='concatenation':
            for y in s['subActions']:
                if y['type']=='condition': cond.append(COND[y['value']])
        elif t=='element':
            if s.get('valueType')=='minus':
                u={'el':s['value']}; uc=[]
                flat=[]
                for x in s.get('subActions') or []:
                    flat+= x['subActions'] if x['type']=='concatenation' else [x]
                for x in flat:
                    if x['type']=='attack':
                        u['atk']=num(x)
                        for y in x.get('subActions') or []:
                            if y['type']=='area': u['area']=area(y['value'])[0]
                    elif x['type']=='condition' and not who(x.get('subActions') or []): uc.append(COND[x['value']])
                    elif x['type']=='range': u['dr']=num(x)
                    elif x['type']=='target': u['t']=x['value']
                    elif x['type']=='area': u['area']=area(x['value'])[0]
                    elif x['type'] in('push','pull','pierce'): u[x['type']]=x['value']
                    elif x['type']=='specialTarget' and x['value'].startswith('enemiesRange:'): u['all']=int(x['value'].split(':')[1])
                    else: u['note']=(u.get('note')+', ' if u.get('note') else '')+(text(x) or atk_text(x) or '?')
                if uc: u['cond']=uc
                o.setdefault('use',[]).append(u)
            else: post.append(text(s))
        else: notes.append(text(s) or atk_text(s) or t)
    if cond: o['cond']=cond
    if notes: o['note']='; '.join(notes)
    out.append(('A',num(a) if isinstance(v,(int,float)) else 0,o))
    for p in post: out.append(('X',p))
def convert(acts):
    out=[]
    for a in acts or []:
        t=a['type']; sub=a.get('subActions') or []
        if t=='move':
            jump=any(s['type']=='jump' for s in sub); out.append(('M',num(a),{'jump':True} if jump else {}))
            for s in sub:
                if s['type']=='custom': out.append(('X',custom(s['value'])))
        elif t=='attack': attack(a,out)
        elif t=='grid' and any(s['type']=='attack' for s in sub):
            atk=[s for s in sub if s['type']=='attack'][0]
            b=dict(atk); b['subActions']=list(atk.get('subActions') or [])+[s for s in sub if s['type']=='element']; attack(b,out)
        elif t=='heal' and isinstance(a.get('value'),(int,float)):
            r=rng(sub); w=[s['value'] for s in sub if s['type']=='specialTarget']; o={}
            if r and not r.get('valueType'): o['r']=r['value']
            if 'self' in w: o['self']=True
            elif w: o['who']=who(sub)
            ex=''.join(consume_text(s) for s in sub if s['type']=='element').strip()
            if any(s['type']=='condition' for s in sub): ex=(ex+' ' if ex else '')+'+ '+', '.join(COND[s['value']] for s in sub if s['type']=='condition')
            if ex: o['note']=ex
            out.append(('H',a['value'],o))
        elif t=='element' and a.get('valueType')=='minus' and any(x['type']=='attack' for x in sub):
            for x in sub:
                if x['type']=='attack':
                    k=len(out); attack(x,out); out[k][2]['needs']=a['value']
        elif t=='special': out.append(('SP',a['value']))
        elif t=='monsterType':
            inner=convert(sub)
            for x in inner:
                if x[0] in('A','M','H'): x=(x[0],x[1],dict(x[2],only=a['value'])); out.append(x)
                else: out.append(('X',('Nur Elite: ' if a['value']=='elite' else 'Nur normal: ')+x[1]))
        else:
            s=text(a)
            if s: out.append(('X',s))
    return out
def lua(v):
    if v is True: return 'true'
    if isinstance(v,str): return q(v)
    if isinstance(v,list): return '{'+','.join(lua(x) for x in v)+'}'
    if isinstance(v,dict): return '{'+','.join(f'{k}={lua(x)}' for k,x in v.items())+'}'
    return repr(v)
def act(x):
    if x[0]=='X': return f'X({q(x[1])})'
    if x[0]=='SP': return f'SP({x[1]})'
    n=x[1]; return f"{x[0]}({n}{','+lua(x[2]) if x[2] else ''})"
def main():
    L=[]; n=0
    skip={'bandit-archer-music-note-solo','bandit-guard-music-note-solo','city-guard-sun-solo','city-guard-saw-solo','tendril-of-corruption','manifestation-of-corruption',
          'cultist-scenario-89','cultist-scenario-99','ancient-artillery-scenario-98','sraka-the-wise','inox-necromancer'}
    L.append('D.decks = {')
    for ed in('gh','fc'):
        for f in sorted(glob.glob(R+ed+'/monster/deck/*.json')):
            d=json.load(open(f,encoding='utf-8'))
            if d['name'] in skip: continue
            L.append(f'  [{q(title(d["name"]))}] = {{')
            for ab in d['abilities']:
                c=convert(ab.get('actions')); n+=1
                L.append(f"    C({ab['initiative']}{', true' if ab.get('shuffle') else ', false'}, {', '.join(act(x) for x in c)}),")
            L.append('  },')
    L.append('}')
    L.append('-- welches Monster zieht aus welchem Deck (nur wo der Name abweicht)')
    L.append('D.deckOf = {')
    bosses=[]
    for ed in('gh','fc'):
        for f in sorted(glob.glob(R+ed+'/monster/*.json')):
            d=json.load(open(f,encoding='utf-8')); nm=d['name']; dk=d.get('deck') or nm
            if re.search(r'-(scenario|section)-|-solo$',nm) or dk in skip: continue
            if title(dk)!=title(nm): L.append(f'  [{q(title(nm))}] = {q(title(dk))},')
            sp=(d.get('baseStat') or {}).get('special')
            if sp: bosses.append((title(nm),[convert(x) for x in sp]))
    L.append('  ["Vicious Drake"] = "Rending Drake",')
    L.append('}')
    L.append('-- Spezialaktionen der Bosse')
    L.append('D.boss = {')
    for nm,sp in bosses: L.append(f'  [{q(nm)}] = {{ '+', '.join('{ '+', '.join(act(x) for x in s)+' }' for s in sp)+' },')
    L.append('}')
    text='\n'.join(L)+'\n'
    # corrections after comparing every card with the ones in the mod
    for old,new in FIX:
        assert text.count(old)==1,old
        text=text.replace(old,new)
    open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'src','data_decks.lua'),'w',encoding='utf-8',newline='\n').write(text); print(n,'cards',len(bosses),'bosses')
if __name__=='__main__': main()
