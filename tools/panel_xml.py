"""Builds the XML of the control panel in the style of the mod's own windows ("Options", "Item Shop").
Measures are in design pixels, 200 of them are one unit on the table. Texts and pictures are filled in by panel.lua."""
import json
W=1520; ROWS=8; WIDE=12; SMALL=30; KINDS=12
BRONZE,LIGHT,GOLD,PAPER,DIM,LINE,BACK,INK='#9E846A','#CDAE88','#F0C36D','#E9DDCB','#8A7762','#3B322A','#0E0E0E','#171614'
FONT='Fonts/PirataOne'
def esc(s): return str(s).replace('&','&amp;').replace('"','&quot;').replace('<','&lt;')
def el(tag,x,y,w,h,inner='',**a):
    at={'rectAlignment':'UpperLeft','offsetXY':'%g %g'%(x,-y),'width':'%g'%w,'height':'%g'%h}
    at.update({k:v for k,v in a.items() if v is not None})
    s='<'+tag+''.join(' %s="%s"'%(k,esc(v)) for k,v in at.items())
    return s+('>'+inner+'</'+tag+'>' if inner else '/>')
def box(x,y,w,h,color,inner='',**a): return el('Panel',x,y,w,h,inner,color=color,**a)
def group(id,x,y,w,h,*parts,active=True): return el('Panel',x,y,w,h,''.join(parts),id=id,active='true' if active else 'false')
def text(id,x,y,w,h,size,color=LIGHT,align='MiddleCenter',font=FONT,value='',low=14):
    return el('Text',x,y,w,h,id=id,text=value,color=color,alignment=align,font=font,fontSize=size,resizeTextForBestFit='true',resizeTextMinSize=low,resizeTextMaxSize=size,
              horizontalOverflow='Wrap',verticalOverflow='Truncate',raycastTarget='false')
def image(id,x,y,w,h,name,active=True,keep=False,color=None):
    return el('Image',x,y,w,h,id=id,image=name,preserveAspect='true' if keep else 'false',active='true' if active else 'false',raycastTarget='false',color=color)
def click(id,x,y,w,h,call,help=None):
    # invisible button on top: it lights up under the mouse and explains itself in the help line
    a=dict(id=id,onClick=call,colors='#FFFFFF00|#FFD9A02E|#FFFFFF1C|#00000000',text='')
    if help: a.update(onMouseEnter='uiHelp(%s)'%help,onMouseExit='uiHelp(none)')
    return el('Button',x,y,w,h,**a)
def framed(id,x,y,w,h,call,help=None,size=50,active=True,color=LIGHT,font=FONT,value=''):
    # same look as the mod's buttons, but drawn: its picture would be pulled out of shape in this width
    inner=box(3,3,w-6,h-6,INK)+box(3,h-13,w-6,10,'#FFFFFF1C')+box(3,h-6,w-6,3,'#FFFFFF24')+text(id+'_t',18,6,w-36,h-20,size,color,font=font,value=value)+click(id,0,0,w,h,call,help)
    return el('Panel',x,y,w,h,inner,id=id+'_g',active='true' if active else 'false',color=BRONZE)
def header(id,y,extra=''): return group(None,12,y,W-24,76,image(None,0,0,W-24,76,'option.header'),box(0,74,W-24,2,LINE),text(id,48,4,W-200,68,56,BRONZE,'MiddleLeft'),extra)
def row(y,h,*parts,id=None,active=True): return group(id,12,y,W-24,h,image(None,0,0,W-24,h,'option.row'),*parts,active=active)
def diamond(x,y,s,color=BRONZE,inner=BACK):
    core=el('Panel',s*.2,s*.2,s*.6,s*.6,color=inner) if inner else ''
    return el('Panel',x-s/2,y-s/2,s,s,el('Panel',0,0,s,s,core,color=color,rotation='0 0 45',rectAlignment='MiddleCenter',offsetXY='0 0'))
def tick(id,x,y,s): return image(id+'_on',x,y,s,s,'element.checkbox.true',active=False,keep=True)+image(id+'_off',x,y,s,s,'element.checkbox.false',keep=True)
ARROWS=None   # the game's own font has the arrows

def build():
    # ---- frame, title and status
    top=''.join([
        text('title',200,30,W-400,112,96,LIGHT), text('version',W-250,48,190,44,36,DIM,'MiddleRight'),
        box(70,152,560,4,BRONZE), box(W-630,152,560,4,BRONZE), box(70,160,560,1,LINE), box(W-630,160,560,1,LINE),
        diamond(W/2,154,44), diamond(W/2-74,154,20,inner=None), diamond(W/2+74,154,20,inner=None),
        text('status',60,184,W-120,62,50,PAPER),
    ])
    # ---- the big button
    big=group(None,40,262,W-80,184,box(0,0,W-80,184,BRONZE),box(5,5,W-90,174,'#1D3B22','',id='main_c'),box(5,171,W-90,5,'#FFFFFF33'),box(12,12,W-104,2,'#FFFFFF1A'),
        image('main_i',26,22,140,140,'Enemy-Icon-Bandit Guard',active=False,keep=True),text('main_t',186,16,W-80-206,146,82,'#F6E7CB'),click('main',0,0,W-80,184,'uiPress(kiNext)','next'))
    third=(W-80-42)/3
    acts=''.join([framed('undo',40,468,third,108,'uiPress(kiUndo)','undo'),framed('other',61+third,468,third,108,'uiPress(kiAlternative)','other'),
                  framed('round',82+2*third,468,third,108,'uiPress(kiNewRound)','new'),
                  framed('grid',40,594,third,108,'uiPress(kiGrid)','grid'),framed('looks',61+third,594,third,108,'uiPress(kiLooks)','looks'),
                  framed('lang',82+2*third,594,third,108,'uiPress(kiLanguage)','language')])
    Y=728
    # ---- page 1: switches and monster groups
    p=[header('h_set',0)]
    for i,(k,f) in enumerate([('auto','kiAuto'),('helpers','kiHelpers'),('effects','kiEffects'),('random','kiRandom'),('figures','kiFigures'),('paper','kiPaper'),('motion','kiMotion'),('calm','kiCalm')]):
        p.append(row(80+i*82,80,text(k+'_t',48,6,W-260,68,48,LIGHT,'MiddleLeft'),tick(k,W-140,10,60),click(k,0,0,W-24,80,'uiPress(%s)'%f,k)))
    p.append(header('h_groups',748))
    for i in range(1,ROWS+1):
        p.append(row(828+(i-1)*96,94,image('g%d_i'%i,34,7,80,80,'Enemy-Icon-Bandit Guard',keep=True),text('g%d_n'%i,136,6,110,82,64,GOLD),
            text('g%d_t'%i,268,6,W-660,82,54,LIGHT,'MiddleLeft'),text('g%d_c'%i,W-380,6,150,82,54,BRONZE),image('g%d_on'%i,W-146,17,60,60,'element.checkbox.true',active=False,keep=True),
            click('g%d'%i,0,0,W-24,94,'uiPress(kiGroup%d)'%i,'group'),id='g%d_g'%i,active=False))
    page1=group('page_main',0,Y,W,828+ROWS*96,*p)
    # ---- page 2: a question to the players
    p=[box(40,8,W-80,150,LINE,box(3,3,W-86,144,'#15110D')),text('ask_t',70,16,W-140,134,60,GOLD)]
    for i in range(1,WIDE+1): p.append(framed('a%d'%i,40,178+(i-1)*106,W-80,98,'uiPress(kiAnswer%d)'%i,size=48,active=False))
    w=(W-80-5*16)/6
    for i in range(1,SMALL+1): p.append(framed('n%d'%i,40+((i-1)%6)*(w+16),178+((i-1)//6)*122,w,112,'uiPress(kiAnswer%d)'%i,size=72,active=False,color=GOLD,value=str(i)))
    page2=group('page_ask',0,Y,W,178+WIDE*106,*p,active=False)
    # ---- page 3: which figure for whom?
    close=lambda call: image(None,W-112,8,60,60,'element.close',keep=True)+click('back_'+call,W-122,0,80,76,'uiPress(%s)'%call,'back')
    p=[header('h_looks',0,framed('more',W-370,8,200,60,'uiPress(kiMore)','more',size=40,active=False)+close('kiLooks')),text('looks_none',60,90,W-120,90,48,DIM)]
    for i in range(1,KINDS+1):
        p.append(row(80+(i-1)*96,94,image('k%d_i'%i,34,7,80,80,'Enemy-Icon-Bandit Guard',keep=True),text('k%d_t'%i,140,6,650,82,54,LIGHT,'MiddleLeft'),
            text('k%d_m'%i,800,6,W-24-800-60,82,46,BRONZE,'MiddleRight'),click('k%d'%i,0,0,W-24,94,'uiPress(kiKind%d)'%i,'kind'),id='k%d_g'%i,active=False))
    page3=group('page_looks',0,Y,W,80+KINDS*96,*p,active=False)
    # ---- page 4: one of them
    def choose(id,y,key,left,right,a,b): return row(y,110,text('l_'+id,48,10,360,88,50,BRONZE,'MiddleLeft'),
        framed('d_'+id+'1',440,8,110,94,'uiLook(%s)'%a,key,size=56,font=ARROWS,value=left),text('d_'+id,566,10,W-24-566-172,90,54,PAPER),framed('d_'+id+'2',W-24-156,8,110,94,'uiLook(%s)'%b,key,size=56,font=ARROWS,value=right))
    half=(W-80-20)/2
    p=[header('h_look',0,close('kiLookBack')),image('look_i',W-250,2,72,72,'Enemy-Icon-Bandit Guard',active=False,keep=True),
       choose('figure',86,'l_figure','◄','►','figure-','figure+'),choose('color',200,'l_color','◄','►','color-','color+'),choose('size',314,'l_size','-','+','size-','size+'),
       choose('part',428,'l_part','◄','►','part-','part+'),
       framed('d_attack',40,560,half,108,'uiLook(attack)','l_attack'),framed('d_turn',60+half,560,half,108,'uiLook(turn)','l_turn'),
       framed('d_mode',40,686,half,108,'uiLook(mode)','l_mode'),framed('d_own',60+half,686,half,108,'uiLook(own)','l_own'),
       framed('d_reset',40,812,W-80,108,'uiLook(reset)','l_reset')]
    page4=group('page_look',0,Y,W,934,*p,active=False)
    # ---- help line at the bottom; the background grows and shrinks with the page
    H=Y+max(178+WIDE*106,828+ROWS*96)+176
    foot=el('Panel',12,0,W-24,150,box(28,0,W-80,2,LINE)+text('help',36,12,W-96,126,40,DIM,low=20),id='foot',rectAlignment='LowerLeft',offsetXY='12 14')
    edge=''.join([el('Panel',0,0,W,6,color=BRONZE),el('Panel',0,0,W,6,color=BRONZE,rectAlignment='LowerLeft',offsetXY='0 0'),
        el('Panel',0,0,6,10,color=BRONZE,height='100%'),el('Panel',0,0,6,10,color=BRONZE,height='100%',rectAlignment='UpperRight',offsetXY='0 0'),
        el('Panel',0,0,W-28,1,color=LINE,offsetXY='14 -14'),el('Panel',0,0,W-28,1,color=LINE,rectAlignment='LowerLeft',offsetXY='14 14')])
    def corner(al,dx,dy): return el('Panel',0,0,46,46,diamond(23,23,46),rectAlignment=al,offsetXY='%g %g'%(dx,dy))
    corners=''.join(corner(*c) for c in [('UpperLeft',-20,20),('UpperRight',20,20),('LowerLeft',-20,-20),('LowerRight',20,-20)])
    back=box(0,0,W,1700,BACK,edge+foot+corners,id='back')
    # On an object turned by 180 degrees +x of the interface points left and +y towards the players, and the window has to be turned upright.
    # Window and cube: the window starts 0.75 units right of the cube's centre and 0.5 units above it (seen from the players).
    S=0.5; left,upper=75,-50
    pos='%g %g -14'%(-(left+W*S/2),upper+H*S/2)
    badge=el('Panel',0,0,180,180,box(0,0,180,180,BRONZE)+box(8,8,164,164,'#15110D')+image('badge',22,22,136,136,'Attack-W',keep=True),
             rectAlignment='MiddleCenter',offsetXY=None,position='0 0 -58',rotation='0 0 180',scale='0.5 0.5 0.5')
    win=el('Panel',0,0,W,H,back+top+big+acts+page1+page2+page3+page4,id='window',rectAlignment='MiddleCenter',offsetXY=None,position=pos,rotation='0 0 180',scale='%g %g %g'%(S,S,S))
    return badge+win,H
