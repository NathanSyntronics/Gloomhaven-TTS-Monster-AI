"""Builds src/data_frost.lua (Frosthaven: monster ability cards, special actions, summons, map tiles).

    python3 tools/gen_fh.py path/to/gloomhavensecretariat path/to/mod

Last used with commit 6806ccf of https://github.com/Lurkars/gloomhavensecretariat (December 2026) and Frosthaven Enhanced 2.5.3.
The second folder is not part of this repository, because it holds texts of the mod, read from a saved game:

    fhe_cards.json    {"<deck>|<id>": [{"gm": text of the card in the GM notes}, ...], ...}
    stats_fh.json     {"<monster>": {"abilityDeck": deck, "amount": number of figures, ...}, ...}
    shapes_fh.json    {"<number of the map tile>": [[q, r], ...], ...}   axial coordinates of its hexes
    summons_fh.json   {"<summon>": class, ...}

Only checksums of the card texts end up in data_frost.lua. They tell the cube which card lies open."""
import json,glob,os,re,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import gen_decks as G
R=os.path.join(sys.argv[1],'data','fh',''); FH=os.path.join(sys.argv[2],'')
G.COND.update(bane='Bane',brittle='Brittle',impair='Impair',ward='Ward')
q,title=G.q,None
def title(s): return ' '.join(w if w in('of','the','in') and i else w.capitalize() for i,w in enumerate(s.split('-')))
G.title=title
ADJ='Alle angrenzenden Gegner erleiden %d Schaden'
CUSTOM={
 'algox-icespeaker.1':'Hindernis (1 Feld) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner',
 'algox-icespeaker.2':'Alle Gegner neben dem neuen Hindernis erleiden Schaden wie durch gefährliches Gelände',
 'algox-snowspeaker.1':'Alle Gegner in Reichweite 3 erleiden 2 Schaden',
 'ancient-artillery.2':'Alle Gegner, die an das Ziel angrenzen, erleiden 2 Schaden',
 'archer.1':'Falle (3 Schaden) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner',
 'burrowing-blade.1':ADJ%2,
 'burrowing-blade.2':'Alle Gegner in Reichweite 2 erleiden 2 Schaden',
 'flame-demon.1':'Falle (4 Schaden) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner',
 'flame-demon.2':ADJ%2,
 'flaming-bladespinner.1':'Alle Gegner in Reichweite 2 erleiden 2 Schaden',
 'flaming-bladespinner.2':'Alle Gegner in Reichweite 2 erleiden 1 Schaden',
 'harrower-infester.1':'Heilung 2 (selbst) für jedes getroffene Ziel',
 'ice-wraith.1':'Formwechsel: Elite wird normal, normal wird Elite',
 'lurker-clawcrusher.1':'Das Ziel erleidet Schaden in Höhe seines Schildwerts gegen diesen Angriff',
 'lurker-clawcrusher.2':'dieser Schaden ist doppelt so hoch',
 'lurker-wavethrower.2':'Wasser (1 Feld) in ein angrenzendes freies Hex legen',
 'night-demon.1':'Alle angrenzenden Gegner und Verbündeten erleiden 1 Schaden',
 'ooze.1':'mit H = aktuelle Trefferpunkte der beschwörenden Ooze (höchstens das Maximum einer normalen Ooze)',
 'piranha-pig.4':'Heilung (selbst) in Höhe des Schadens, den das Ziel des Angriffs erlitten hat',
 'savvas-lavaflow.1':'Alle Figuren, die an das Ziel angrenzen, erleiden 2 Schaden',
 'savvas-lavaflow.2':'Alle Gegner in Reichweite 4 erleiden 2 Schaden',
 'shrike-fiend.1':'Alle Gegner in Reichweite 3 erleiden 2 Schaden',
 'steel-automaton.1':ADJ%1,
 'steel-automaton.2':'Alle angrenzenden Gegner erleiden Schaden wie durch gefährliches Gelände',
}
unknown={}
def custom(v):
    m=re.match(r'%data\.custom\.fh\.(.+)%$',v or '')
    k=m.group(1) if m else v
    if k in CUSTOM: return CUSTOM[k]
    unknown.setdefault(k,0); unknown[k]+=1
    return 'Sondertext der Karte beachten'
G.custom=custom
# "all enemies within range n" is written as target: all + range here; a plain range means one enemy, target n several
old_who=G.who
def who(sub):
    w=old_who(sub)
    if w: return w
    t=[s['value'] for s in sub if s['type']=='target']; r=[s['value'] for s in sub if s['type']=='range']
    if not t and not r: return None
    if t and t[0]=='%game.target.all%': return 'alle angrenzenden Gegner' if r and r[0]==1 else 'alle Gegner in Reichweite %d'%r[0]
    if t and isinstance(t[0],int): return '%d Gegner in Reichweite %d'%(t[0],r[0])
    if t: return None
    return 'ein angrenzender Gegner' if r[0]==1 else 'ein Gegner in Reichweite %d'%r[0]
G.who=who
GOOD={'strengthen','invisible','bless','regenerate','ward'}
def side(w,conds):
    """who gets a condition: good ones the own side, the others the enemies"""
    if w and all(c in GOOD for c in conds): w=re.sub(r'^alle (angrenzenden )?Gegner',lambda m:'selbst und alle '+(m[1] or '')+'Verbündeten',w)
    return w
old_text=G.text
def total(a):
    """a consumed element adds to push, shield, retaliate: the card data hold the sum"""
    a=json.loads(json.dumps(a))
    for s in a.get('subActions') or []:
        if s['type']=='element' and s.get('valueType')=='minus':
            for x in s.get('subActions') or []:
                if x['type']==a['type'] and x.get('valueType')=='add' and a['type'] in('push','pull','shield','retaliate'): x['value']+=a['value']; x.pop('valueType')
    return a
def text(a):
    a=total(a); t=a['type']; v=a.get('value'); sub=a.get('subActions') or []
    if t=='condition' and any('abael-herder.7' in str(s.get('value')) for s in sub): return G.COND[v]+' (alle Piranha Pig in Reichweite 3)'
    if t in('condition','push','pull') and who(sub):
        w=side(who(sub),[v]) if t=='condition' else who(sub); base=G.COND[v] if t=='condition' else f"{'Stoßen' if t=='push' else 'Ziehen'} {v}"
        extra=''.join(G.consume_text(s) for s in sub if s['type']=='element'); more=[G.COND[s['value']] for s in sub if s['type']=='condition']
        return ' + '.join([base]+more)+f' ({w})'+extra
    if t=='element' and a.get('valueType')!='minus':
        e=v.split(':')
        if len(e)==2: return 'Erzeugt '+' oder '.join(G.EL[x] for x in e)
        return 'Erzeugt '+G.EL[v]
    if t=='element':
        # effects of a consumed element that are no part of an attack
        out=[]
        for s in sub:
            if s['type']=='concatenation':
                c=[x for x in s['subActions'] if x['type']=='condition']; w=who(s['subActions']) or who(c[0].get('subActions') or [])
                out.append(' + '.join(G.COND[x['value']] for x in c)+(f' ({w})' if w else ''))
            elif s['type']=='damage': out.append(f"Erleidet selbst {s['value']} Schaden")
            elif s['type']!='specialTarget': out.append(text(s) or G.atk_text(s))
        return f"Verbraucht {G.EL[v]}: "+', '.join(out)
    if t=='concatenation':
        c=[s for s in sub if s['type'] in('condition','push','pull')]
        if c:
            w=who(sub) or who(c[0].get('subActions') or [])
            return ' + '.join(G.COND[s['value']] if s['type']=='condition' else f"{'Stoßen' if s['type']=='push' else 'Ziehen'} {s['value']}" for s in c)+(f' ({w})' if w else '')
    return old_text(a)
G.text=text
def num(a): return -a['value'] if a.get('valueType') in('minus','subtract') else a['value']
FAR={'focusEnemyFarthest':'F("far")'}
def attack(a,out):
    """attacks with a rule that Gloomhaven does not know get a mark of their own"""
    a=dict(a); sub=[]; o={}
    for s in a.get('subActions') or []:
        t,v=s['type'],s.get('value')
        if t=='monsterType' and v=='normal' and s['subActions'][0]['type']=='range': o['rn']=s['subActions'][0]['value']; continue
        if t=='target' and s.get('valueType') in('add','subtract'): o['dt']=num(s); continue
        if t=='specialTarget' and v=='enemiesMovedThroughAdjacent': o['through']=True; continue
        if t=='custom' and v.endswith('chaos-demon.1%'): o['adv']=True; continue
        if t=='custom' and 'lurker-soldier.1' in v: o['r']=2; o['near']=True; continue   # FAQ: the usual number of targets, still melee
        if t=='custom' and ('hound.1' in v): o['flank']=2; continue
        if t=='custom' and ('piranha-pig.1' in v): o['flank']=1; continue
        if t=='custom' and ('piranha-pig.2' in v): o['vs']='Wound'; continue
        if t=='custom' and ('piranha-pig.3' in v): o['vs']='Wasser'; continue
        if t=='element' and s.get('valueType')=='minus':
            # target +n and target all of a consumed element
            s=json.loads(json.dumps(s)); flat=[]
            for x in s.get('subActions') or []:
                if x['type']=='target' and x['value']=='%game.target.all%': x=dict(type='specialTarget',value='enemiesRange:0')
                elif x['type'] in('push','pull') and x.get('valueType')=='add': x=dict(type=x['type'],value=x['value']+sum(y['value'] for y in a['subActions'] if y['type']==x['type']))
                elif x['type']=='target' and x.get('valueType')=='add': x=dict(type='target',value=x['value']+max([1]+[y['value'] for y in a['subActions'] if y['type']=='target']))
                flat.append(x)
            s['subActions']=flat
        sub.append(s)
    a['subActions']=sub; k=len(out); G_attack(a,out)
    if out[k][0]=='A': out[k][2].update(o)
G_attack=G.attack
G.attack=attack
def summon_list(a): return G.summon(a)
def convert(acts,deck='',ini=0):
    out=[]
    for a in acts or []:
        t=a['type']; sub=a.get('subActions') or []; v=a.get('value')
        if t=='specialTarget' and v=='focusEnemyFarthest': out.append(('F','far',{})); out+=convert(sub,deck,ini); continue
        if t=='custom' and re.search(r'(ancient-artillery|lurker-wavethrower)\.1%',v): out.append(('F','far',{'r':7 if 'artillery' in v else 6})); continue
        if t=='move' and any(s['type']=='element' for s in sub):
            e=[s for s in sub if s['type']=='element'][0]; out.append(('M',num(a),{'use':[{'el':e['value'],'mv':e['subActions'][0]['value']}]}))
            out.append(('X',f"Nach einer Bewegung: Verbraucht {G.EL[e['value']]}: Erleidet selbst 2 Schaden")); continue   # FAQ: only who moved
        if t=='concatenation' and all(s['type']=='element' for s in sub): out+=[('X',text(s)) for s in sub]; continue
        if t=='concatenation' and any(s['type']=='attack' for s in sub):
            b=dict([s for s in sub if s['type']=='attack'][0]); b['subActions']=[s for s in sub if s['type']!='attack']; attack(b,out); continue
        if t=='custom' and 'frozen-corpse.1' in v: continue
        if t=='switchType': out.append(('X',custom(v))); continue
        if t=='custom' and 'ruined-machine.1' in v: out.append(('X','Nach einer Bewegung: Erleidet selbst 1 Schaden')); continue
        if t=='custom' and 'ruined-machine.2' in v: out.append(('X','Nach einem Angriff: Erleidet selbst 1 Schaden')); continue
        if t=='custom' and 'ruined-machine.3' in v: out.append(('X','Nach einem Angriff: Alle angrenzenden Gegner erleiden Schaden wie durch eine Falle, danach ist dieses Monster besiegt')); continue
        if t=='custom' and 'deep-terror.1' in v: out.append(('X','Nach einem Angriff: Beschwören: Deep Terror (normal) in ein an das Ziel angrenzendes Hex')); continue
        if t=='summon' and 'living-doom.1' in str(v)+json.dumps(sub): out.append(('X','Beschwören: Living Spirit (normal), Anzahl = Trefferpunkte / 5 (höchstens 3)')); continue
        if t=='nonCalc' and 'savvas-icestorm.1' in v: out.append(('X','Schild 1 (selbst und alle Verbündeten in Reichweite 2)')); continue
        if t=='concatenation' and any(s['type']=='monsterType' for s in sub): out.append(('X','Beschwören: Lightning Eel (Rang wie der Beschwörer) auf ein angrenzendes Hex mit Wasser')); continue
        if t=='grid' and any(s['type']=='custom' for s in sub) and any(s['type'] in('attack','heal') for s in sub):
            if deck=='abael-herder': out.append(('A',0,{'herd':'Piranha Pig'})); continue
            for s in sub:
                if s['type']=='attack': attack(s,out)
                elif s['type']=='custom' and s['value'].endswith('hound.1%'): [x for x in out if x[0]=='A'][-1][2]['flank']=2
                elif s['type']=='custom':
                    e=[x for x in s.get('subActions') or [] if x['type']=='element']
                    if 'piranha-pig.4' in s['value']: out.append(('X','Nach einem Angriff: '+custom(s['value']))); continue
                    if re.search(r'piranha-pig\.[123]%',s['value']):
                        b=[x for x in out if x[0]=='A'][-1][2]
                        if '.1%' in s['value']: b['flank']=1
                        else: b['vs']='Wound' if '.2%' in s['value'] else 'Wasser'
                        continue
                    n=custom(s['value'])+(f" [mit {G.EL[e[0]['value']]}: {custom(e[0]['subActions'][0]['value'])}]" if e else ''); b=[x for x in out if x[0]=='A'][-1][2]; b['note']=(b['note']+'; ' if b.get('note') else '')+n
                elif s['type']=='element' and s.get('valueType')=='minus':
                    b=[x for x in out if x[0]=='A'][-1][2]; u={'el':s['value']}
                    for x in s['subActions']:
                        if x['type']=='attack': u['atk']=num(x)
                        elif x['type']=='area': u['area']=G.area(x['value'])[0]
                    b.setdefault('use',[]).append(u)
            continue
        if t=='element' and v=='wild' and a.get('valueType')!='minus': out.append(('X','Erzeugt ein beliebiges Element')); continue
        if t=='element' and a.get('valueType')=='minus' and any(x['type']=='attack' for x in sub):
            for x in sub:
                if x['type']=='attack': k=len(out); attack(x,out); out[k][2]['needs']=v
            continue
        if t=='heal' and isinstance(v,int):
            r=G.rng(sub); o={}; notes=[]; w=[s['value'] for s in sub if s['type']=='specialTarget']; allt=any(s['type']=='target' and s['value']=='%game.target.all%' for s in sub)
            if r: o['r']=r['value']
            if 'self' in w: o['self']=True; o.pop('r',None)
            elif w: o['who']=who(sub); o.pop('r',None)
            if o.get('who')=='allies' or any(x.startswith('allies') for x in w): o['who']='alle angrenzenden Verbündeten' if r and r['value']==1 else 'alle Verbündeten in Reichweite %d'%r['value']
            for s in sub:
                if s['type']=='condition': notes.append('+ '+G.COND[s['value']])
                elif s['type']=='element':
                    x=s['subActions'][0]
                    if x['type']=='heal': notes.append(f"[mit {G.EL[s['value']]}: Heilung {x['value']}]")
                    elif x['value']=='%game.target.all%': notes.append(f"[mit {G.EL[s['value']]}: selbst und alle Verbündeten in Reichweite {o['r']}]")
                    else: notes.append(f"[mit {G.EL[s['value']]}: Ziele {1+x['value']}]")
            if notes: o['note']=' '.join(notes)
            out.append(('H',v,o)); continue
        if t=='grant' or t=='custom' and 'abael-herder' in str(v):
            out.append(('G',deck,ini,v)); continue
        n=len(out); out+=G_convert([a])
    return out
G_convert=G.convert
def lua(x):
    if x[0]=='F': return f'F("{x[1]}"{","+G.lua(x[2]) if x[2] else ""})'
    if x[0]=='RAW': return x[1]
    return G.act(x)
# Abael Herder: the pigs act on its turn
GRANT={
 88:'G("Piranha Pig",{r=4,none="Beschwören: Piranha Pig (normal)"}, M(0), A(0,{cond={"Muddle"}}))',
 72:'G("Piranha Pig",{r=3,all=true}, M(-1), A(-2), X("Erleidet selbst 1 Schaden"))',
 18:'G("Piranha Pig",{r=4}, M(0), A(1))'}
def cards(d):
    seen=[]
    for ab in d['abilities']:
        out=convert(ab.get('actions'),d['name'],ab['initiative']); grant=[x for x in out if x[0]=='G']
        if d['name']=='abael-herder' and grant: out=[x for x in out if x[0]=='M']+[('RAW',GRANT[ab['initiative']])]
        if d['name']=='lurker-mindsnipper' and grant: out=[x for x in out if x[0]!='G']+[('X','Nach einem Angriff: Jedes Ziel greift einen eigenen Verbündeten neben sich an: Angriff 3 im Nahkampf mit dem eigenen Modifikatordeck, nach Initiative (Gedankenkontrolle)')]
        seen.append((ab['initiative'],bool(ab.get('shuffle')),', '.join(lua(x) for x in out)))
    return seen
REST='Sondertext der Statuskarte beachten'
def boss_part(a,out):
    """one part of a special action; False = has to be done by hand"""
    t=a['type']; v=a.get('value'); sub=a.get('subActions') or []; ok={'range','target','push','pull','condition','area','specialTarget','element','pierce'}
    if t=='move' and isinstance(v,int):
        out.append(('M',num(a),{'jump':True} if any(s['type']=='jump' for s in sub) else {})); return all(s['type']=='jump' for s in sub)
    if t=='attack' and isinstance(v,int):
        b=json.loads(json.dumps(a)); keep=[]; good=True; late=None
        for s in b.get('subActions') or []:
            if s['type'] not in ok or (s['type']=='specialTarget' and s['value']!='enemiesAdjacent') or (s['type']=='element' and s.get('valueType')!='minus') : good=False; continue
            if s['type']=='element' and any(x['type'] not in('condition','attack','target') or isinstance(x.get('value'),str) and x['type']!='condition' for x in s.get('subActions') or []): good=False; continue
            if s['type']=='target' and isinstance(s['value'],str): late=s['value'].strip('[]'); continue
            keep.append(s)
        b['subActions']=keep; k=len(out); attack(b,out)
        if late and out[k][0]=='A': out[k][2]['t']=late
        return good
    if t in('push','pull') and isinstance(v,int):
        rest=[s for s in sub if s['type'] not in('target','range')]; tg=[s['value'] for s in sub if s['type']=='target']
        if tg==['%game.target.all%'] and not rest: out.append(('X',text(a))); return True
        return False
    if t=='shield': out.append(('X',f'Schild {v}' if isinstance(v,int) else 'Schild (Wert siehe Statuskarte)')); return True
    if t=='heal' and isinstance(v,int) and [s['value'] for s in sub]==['self']: out.append(('H',v,{'self':True})); return True
    if t in('summon','spawn'):
        x=G.summon(a); out.append(('X','Beschwören: Chaos Spark, Chaos Spark' if 'Chaos Spark, ' in x or x.count('Chaos Spark')>1 else x)); return True
    if t=='element' and a.get('valueType')!='minus' and ':' not in v: out.append(('X',text(a))); return True
    if t=='specialTarget' and v=='focusEnemyFarthest' and all(s['type'] in('attack','move') for s in sub):
        out.append(('F','far',{})); return all([boss_part(s,out) for s in sub])
    if t=='element' and a.get('valueType')=='minus' and [s['type'] for s in sub]==['heal'] and isinstance(sub[0]['value'],int): out.append(('X',text(a))); return True
    return False
def bosses(names):
    out=[]
    for f in sorted(glob.glob(R+'monster/*.json')):
        d=json.load(open(f,encoding='utf-8')); sp=(d.get('baseStat') or {}).get('special') or next((x['special'] for x in d.get('stats') or [] if x.get('special')),None)
        if not sp or d.get('deck')!='boss': continue
        n=title(d['name']); n=next((x for x in names if x.lower()==n.lower()),n); L=[]
        for acts in sp:
            o=[]
            for a in acts:
                if not boss_part(a,o) and (not o or o[-1]!=('X',REST)): o.append(('X',REST))
            L.append('{ '+', '.join(lua(x) for x in o)+' }')
        out.append(f'  [{q(n)}] = {{ '+', '.join(L)+' },')
    return out
def digest(t):
    n=0
    for c in re.findall(r'[a-z0-9+\-]',t.lower()): n=(n*31+ord(c))%1000003
    return n
def traits(t):
    """what a card does, read off its Lua code"""
    return dict(move=re.findall(r'\bM\((-?\d+)',t),att=re.findall(r'\bA\((-?\d+)',t),words=sorted(set(re.findall(r'Poison|Wound|Muddle|Immobilize|Disarm|Stun|Curse|Bane|Brittle|Impair|Strengthen|Invisible|Bless|Schild|Vergeltung|Heilung|Beschw|Stoßen|Ziehen|Feuer|Eis|Luft|Erde|Licht|Dunkelheit|Frost Demon|Wind Demon|Earth Demon|Flame Demon|Plündern',t.replace('"fire"','Feuer').replace('"ice"','Eis').replace('"air"','Luft').replace('"earth"','Erde').replace('"light"','Licht').replace('"dark"','Dunkelheit').replace('push=','Stoßen').replace('pull=','Ziehen')))),r=re.findall(r'\br=(\d+)',t),t=re.findall(r'\{t=(\d+)|,t=(\d+)',t),one='one=' in t)
def traits_mod(g):
    x=re.sub(r'\{[ec]\.([\w ]+)\}',r' \1 ',g).lower(); tr=dict(poison='Poison',wound='Wound',muddle='Muddle',immobilize='Immobilize',disarm='Disarm',stun='Stun',curse='Curse',bane='Bane',brittle='Brittle',impair='Impair',strengthen='Strengthen',bless='Bless',shield='Schild',retaliate='Vergeltung',heal='Heilung',summon='Beschw',push='Stoßen',pull='Ziehen',fire='Feuer',ice='Eis',air='Luft',earth='Erde',light='Licht',dark='Dunkelheit',loot='Plündern')
    w=[v for k,v in tr.items() if re.search(r'(?<![a-z])'+k+r'(?![a-z])',x)]
    if 'invisib' in x: w.append('Invisible')
    for n in('Frost Demon','Wind Demon','Earth Demon','Flame Demon'):
        if n.lower() in x: w.append(n)
    s=lambda k:[str(int(v.replace(' ',''))) for v in re.findall(k+r'\s*([+\-]?\s*\d+)',x)]
    return dict(move=s('move') or s('jump'),att=s('attack'),words=sorted(set(w)),r=[v for v in re.findall(r'range\s*(\d+)',x)],one='one enemy' in x or '1 enemy' in x)
def match(cs,texts):
    """which text of the mod belongs to which card? Returns the checksums for every card and what does not fit"""
    sums=[[] for _ in cs]; odd=[]
    for g in texts:
        m=re.match(r'\s*(\d+)',g); ini=int(m[1]); sh='shuffle' in g; T=traits_mod(g); best=None
        for i,(a,b,x) in enumerate(cs):
            if a!=ini: continue
            t=traits(x); score=(b==sh)*4+(t['move'][:1]==T['move'][:1])*4+(t['att'][:2]==[v for v in T['att'][:2]])*4+(t['one']==T['one'])*3-len(set(t['words'])^set(T['words']))*2+(t['r'][:1]==T['r'][:1])
            if best is None or score>best[0]: best=(score,i)
        if best is None: odd.append(('NO CARD',g)); continue
        i=best[1]; t=traits(cs[i][2])
        if set(t['words'])!=set(T['words']) or t['move'][:1]!=T['move'][:1] or t['att'][:2]!=T['att'][:2]: odd.append((cs[i],g))
        if digest(g) not in sums[i]: sums[i].append(digest(g))
    return sums,odd
def tiles():
    """map tiles: rows of hexes like in data_shapes.lua"""
    S=json.load(open(FH+'shapes_fh.json')); out=[]
    for name,hexes in sorted(S.items()):
        rows={}
        for a,r in hexes: rows.setdefault(r,[]).append(a+(r-(r%2))//2)
        t=[]
        for r in sorted(rows):
            js=sorted(rows[r]); runs=[]
            for j in js:
                if runs and runs[-1][1]==j-1: runs[-1][1]=j
                else: runs.append([j,j])
            t.append('{ '+', '.join([str(r)]+[f'{x}, {y}' for x,y in runs])+' }')
        out.append(f'D.shapes["{name}"] = {{ "p", '+', '.join(t)+' }')
    return out
def main():
    L=['-- Frosthaven. Erzeugt von tools/gen_fh.py','D.fh = {}','D.fh.decks = {']
    texts={}; n=0; dev={}; odd=[]
    for k,v in json.load(open(FH+'fhe_cards.json')).items(): texts.setdefault(k.split('|')[0],[]).extend(c['gm'] for c in v)
    texts={k:list(dict.fromkeys(v)) for k,v in texts.items()}; have=set(texts)
    for f in sorted(glob.glob(R+'monster/deck/*.json')):
        d=json.load(open(f,encoding='utf-8')); t=title(d['name'])
        if t not in have: continue
        L.append(f'  [{q(t)}] = {{'); cs=cards(d)
        if t=='Algox Snowspeaker': cs.append((43,True,[x for i,sh,x in cs if i==27][0])) # the mod has 43 instead of 27 on this card
        dev[t]=cs; one=[]
        for c in cs:
            if c not in one: one.append(c)
        sums,o=match(one,texts[t]); odd+=[(t,)+x for x in o]
        for (ini,sh,x),h in zip(one,sums): n+=1; L.append(f"    K({ini}, {'true' if sh else 'false'}, {{{', '.join(map(str,h))}}}, {x}),")
        L.append('  },')
    L.append('}')
    st=json.load(open(FH+'stats_fh.json'))
    L.append('-- welche Art zieht aus welchem Deck; benannte Monster eines Szenarios nennt der Mod selbst'); L.append('D.fh.deckOf = {')
    for k,v in sorted(st.items()):
        if v.get('abilityDeck') and v['abilityDeck']!=k: L.append(f'  [{q(k)}] = {q(v["abilityDeck"])},')
        elif not v.get('amount'): L.append(f'  [{q(k)}] = "Boss",')
    L.append('}')
    L.append('-- Monster, die ein Szenario auf den Plan stellt, ohne dass sie handeln: Initiative, die nur für den Fokus ihrer Gegner zählt')
    L.append('D.fh.still = { ["City Guard"] = 50 }')
    L.append('-- Spezialaktionen der Bosse; was dort nicht steht, müssen die Spieler von der Statuskarte ablesen'); L.append('D.fh.boss = {'); L+=bosses(list(st)); L.append('}')
    L.append('-- Beschwörungen und ihre Klasse'); L.append('D.fh.summonOf = {')
    for k,v in sorted(json.load(open(FH+'summons_fh.json')).items()): L.append(f'  [{q(k)}] = {q(v)},')
    L.append('}')
    L+=tiles()
    open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'src','data_frost.lua'),'w',encoding='utf-8',newline='\n').write('\n'.join(L)+'\n')
    print(n,'cards',len(dev),'decks; without a text:',unknown)
    for o in odd: print('  ?',o)
    return dev
if __name__=='__main__': main()
