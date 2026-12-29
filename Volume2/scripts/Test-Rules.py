"""Replay the installed EBX graph in a small offline model of the BF1 nodes used by this mode.
No game process, game memory, input, or network is accessed. This checks the wiring, not engine behavior.
"""
import math, json, heapq, itertools
from pathlib import Path
from collections import defaultdict
g=json.loads((Path(__file__).resolve().parents[1]/'checks'/'graph.json').read_text(encoding='utf-8-sig'))
nodes={int(k):v for k,v in g['nodes'].items()}
def slot(s):
    if type(s)==int:return s & 0xffffffff
    h=5381
    for c in s:h=(h*33^ord(c))&0xffffffff
    return h
kinds={n:a['kind'] for n,a in nodes.items()}
start,=[n for n,a in nodes.items() if a.get('channel')=='0beb3207-09de-11e5-aa05-c00699e33b77']
events=defaultdict(list)
inputs={}
for s,p,t,q in g['events']:events[(s,slot(p))].append((t,slot(q)))
for s,p,t,q in g['props']:inputs[(t,slot(q))]=(s,slot(p))
def incoming(n,name):return inputs[(n,slot(name))][0]
iterators=[z for z in nodes.values() if z['kind']=='PlayerIterator' and z['PlayerType']=='PlayerTypeEnum_All']
human=[n for n,z in nodes.items() if z.get('PlayerType')=='PlayerTypeEnum_HumanOnly']
core,=[n for n,z in kinds.items() if z=='SpatialPrefabReference']
equip,=[n for n,z in kinds.items() if z=='BFCustomizeSoldier']
assert (equip,slot('Apply')) not in events[core,slot('OnPlayerSpawned')]
assert len(human)==2 and {nodes[i]['Team'] for i in human}=={'Team1','Team2'} and all(nodes[i]['Alive'] for i in human)
assert any(z.get('EnableSquads') for z in nodes.values())
death,=[n for n,z in nodes.items() if z.get('StatEvent')=='StatEvent_Death' and z['Enabled']]
assert len(iterators)==2 and all(e['Alive'] and e['PlayerType']=='PlayerTypeEnum_All' for e in iterators)
assert {e['Team'] for e in iterators}=={'Team1','Team2'}
spawn=[n for n,z in kinds.items() if z=='CharacterSpawnReference']
assert len(spawn)==2
sync1,sync2=[incoming(n,'Enabled') for n in spawn]
assert sync1==sync2 and kinds[sync1]=='SyncedBool'
lock=incoming(sync1,'In')
def within(point,poly):
    x,y=point
    return sum(1 for (a,b),(c,d) in zip(poly,poly[1:]+poly[:1]) if (b>y)!=(d>y) and x<a+(y-b)*(c-a)/(d-b))%2==1
outer=g['outer']
from collections import Counter
assert len(outer)==57
starts=g['births']
guns=[p[:2] for p in g['loot']]
assert len(starts)==128 and len(guns)==96 and len(set(map(tuple,starts+guns)))==224
assert all(within(pt,outer) for pt in starts+guns)
assert Counter(p[2] for p in g['loot'])==dict.fromkeys('fc240c 9659fc 55979e f39508 67b8dc 210627 9e50ee 0a7ab7'.split(),12)
nearest=[min(math.dist(p,b) for p in guns) for b in starts]
assert min(nearest)>3 and max(nearest)<48
print('PASS 128 starts, 96 pickups inside boundary. Nearest gun (horizontal m): %.2f to %.2f'%(min(nearest),max(nearest)))
assert len(g['regions'])==16
assert all(sum(within(p,r) for p in starts)==8 for r in g['regions'])
assert all(sum(within(p,r) for r in g['regions'])==1 for p in starts)
gap=min(math.dist(p,q) for p,q in itertools.combinations(starts,2))
assert gap>=26
assert max(p[0] for p in starts)-min(p[0] for p in starts)>780
assert max(p[1] for p in starts)-min(p[1] for p in starts)>700
print('PASS 16 sectors x 8, min horizontal candidate spacing %.2f'%gap)
radii={}
centers={}
vertices={}
for r in sorted(g['rings'],key=lambda z:-z['points'][0][0]):
    pts=r['points']
    assert all(within(p,outer) for p in pts),'unsafe polygon vertex'
    mid=[sum(p[i] for p in pts)/len(pts) for i in (0,1)]
    centers[r['id']]=mid
    vertices[r['id']]=pts
    radii[r['id']]=round(math.dist(mid,pts[0]))
    assert all(abs(math.dist(mid,p)-radii[r['id']])<0.01 for p in pts)
    outer=pts
assert list(radii.values())==[316,214,133,72,20]
print('PASS five nested 48-vertex circles inside expanded 57-vertex boundary')
def replay(players,deaths=(),spawn_time=0,side=1,spawn_burst=(),filtered=False):
    received=[];who_is_live=False
    lit=set(); flashes=set()
    signals={int(k):v for k,v in g['signals'].items()}
    def lights():
        if outcome:
            assert not lit,('stale',len(lit))
            return
        i=sum(now>=at for at in (20,36,52,68,86))
        reds=[signals[z] for z in lit if signals[z][0]=='56']
        greens=[signals[z] for z in lit if signals[z][0]=='2c']
        assert len(reds)==[0,24,24,16,12,8][i],(now,i,len(reds))
        assert len(greens)==3,(now,i,len(greens))
        target=centers[list(radii)[min(4,i)]]
        assert all(math.dist(p[1:3],target)<.01 for p in greens)
        assert max(z[3] for z in greens)-min(z[3] for z in greens)>24
        assert all(110<signals[z][3]<220 for z in lit)
        if i:
            cur=list(radii)[i-1]
            assert all(min(math.dist(p[1:3],v) for v in vertices[cur])<.01 for p in reds)
            assert len(set(tuple(p[1:3]) for p in reds))==len(reds)
        flashes.add(i)

    gates={n:z['Default'] for n,z in nodes.items() if z['kind']=='EventGate'}
    timers={}; bits={}; numbers=defaultdict(int)
    deployed=nodes[lock]['DefaultValue']
    q=[]; serial=itertools.count(); outcome=[]; timeline=[]; now=0
    victim=None; captured=False
    for who in deaths: heapq.heappush(q,(who[0],next(serial),who))
    for sec in spawn_burst:heapq.heappush(q,(sec,next(serial),(sec,'spawn',side)))
    def emit(n,port):
        for t,v in events[(n,slot(port))]:act(t,v)
    def act(n,v):
        nonlocal deployed, captured, who_is_live
        kind=kinds.get(n)
        if kind=='EffectReference':
            assert v in (slot('Start'),slot('Stop'))
            if v==slot('Start'):lit.add(n)
            else:lit.discard(n)
        elif kind=='EventGate':
            if v==slot('Open'):gates[n]=True
            if v==slot('Close'):gates[n]=False
            if v==slot('In') and gates[n]:emit(n,'Out')
        elif kind=='Delay':
            if v==slot('Reset'):timers.pop(n,None)
            if v==slot('In'):
                seq=next(serial);timers[n]=seq
                heapq.heappush(q,(round(now+nodes[n]['Delay'],3),seq,n))
        elif kind=='Bool' and n==lock:
            assert v in (slot('SetTrue'),slot('SetFalse'))
            if v==slot('SetTrue'):assert now==0 and not timeline,'deployment reopened after death'
            if deployed and v==slot('SetFalse'):timeline.append((now,'lock'))
            deployed=(v==slot('SetTrue'))
        elif kind=='PlayerIterator':
            assert v==0x0c51e7bf
            if n in human:
                if not filtered and now>=spawn_time and nodes[n]['Team']=='Team'+str(side):
                    who_is_live=True
                    emit(n,'Player')
                    who_is_live=False
                return
            team=int(nodes[n]['Team'][-1])-1
            for _ in range(players(now)[team]):emit(n,'Player')
        elif kind=='BFCustomizeSoldier':
            assert who_is_live and v==slot('Apply')
            received.append(now)
        elif kind=='ComparePlayer':
            if v==slot('Reset'):captured=False
            if v==0x51a9e849:captured=True
            if v==slot('ComparePlayer') and captured and victim[1]=='human':emit(n,'Match')
        elif kind=='TeamFilter' and v==slot('In') and victim:
            if int(nodes[n]['Team'][-1])==victim[2]:emit(n,0xd647e388)
        elif kind=='Int':
            if v==slot('Reset'):numbers[n]=nodes[n]['DefaultValue']
            if v==slot('Increment'):numbers[n]+=nodes[n]['IncDecValue']
        elif kind=='CompareInt' and v==slot('In'):
            def value(port):
                idx=inputs.get((n,slot(port)))
                return numbers[idx[0]] if idx else nodes[n][port]
            a,b=value('A'),value('B')
            emit(n,'A>B' if a>b else 'A<B' if a<b else 'A=B')
        elif kind=='LogicPrefabReference':
            if v in (0xb3a43636,0xb3a43635,0xbf943d23,0xbf943d20):
                team=1 if v in (0xb3a43636,0xbf943d23) else 2
                bits[n,team]=v in (0xb3a43636,0xb3a43635)
                if bits[n,team] and n in radii and team==1:timeline.append((now,radii[n]))
            if v in (0xa6af1faa,0xa6c00f29,0x7c7fd685):
                outcome.append((now,{0xa6af1faa:1,0xa6c00f29:2,0x7c7fd685:0}[v]))
        elif kind=='EventSplitter' and v==0x66b8ed9e:emit(n,0xf7ce107f)
    emit(start,'RoundStarted')
    lights()
    while q:
        now,seq,n=heapq.heappop(q)
        if isinstance(n,tuple):
            if n[1]=='spawn':
                emit(core,'OnPlayerSpawned')
                if filtered:
                    who_is_live=True
                    emit(core,0xc3329e1e)
                    who_is_live=False
                continue
            victim=n
            if n[1]=='stat':emit(death,0x736825ba)
            else:emit(core,'PlayerDied')
            assert not deployed,'re-deploy is possible on death'
            victim=None
            continue
        if timers.get(n)!=seq:continue
        assert now<=600,'round did not stop'
        del timers[n]
        emit(n,'Out')
        lights()
        assert all(sum(v for (z,i),v in bits.items() if i==team)==1 for team in (1,2)),'overlap or empty ring'
    assert len(outcome)==1,outcome
    lights()
    if outcome[0][0]>86:assert len(flashes)==6
    assert len(received)==(1 if spawn_time<outcome[0][0] else 0),received
    if received:assert spawn_time<=received[0]<=spawn_time+1.4,(spawn_time,received)
    return timeline,outcome[0]
full=[(6.5,'lock'),(20,316),(36,214),(52,133),(68,72),(86,20)]
for label,fn,route,result,deaths in [
    ('team 1 survives to time', lambda t:(6,3),full,(116.9,1),()),
    ('team 2 survives to time', lambda t:(1,6),full,(116.9,2),()),
    ('draw on equal survivors',lambda t:(8,8),full,(116.9,0),()),
    ('late enemy deployment',lambda t:(40,0 if t<26 else 33),[full[1],(26.5,'lock')]+full[2:],(116.9,1),()),
    ('team 1 eliminated',lambda t:(int(t<75),10),full[:5],(76.9,2),()),
    ('team 2 eliminated',lambda t:(2,int(t<48)),full[:3],(48.9,1),()),
    ('simultaneous elimination',lambda t:(int(t<90),)*2,full,(90.9,0),()),
    ('human team 1 dies ahead',lambda t:(36,4),full[:3],(45,2),[(45,'human',1)]),
    ('human team 2 dies in assembly',lambda t:(2,38),[(4,'lock')],(4,1),[(4,'human',2)]),
    ('human after final ring',lambda t:(36,4),full,(100,2),[(100,'human',1)]),
    ('bot death seals both teams early',lambda t:(39,40),[(5,'lock')]+full[1:],(116.9,2),[(5,'bot',1),(33,'bot',2)]),
    ('stat-only death fallback',lambda t:(40,39),[(5,'lock')]+full[1:],(116.9,1),[(5,'stat',2)]),
    ('bot then human',lambda t:(12,35),[(5,'lock')],(18,1),[(5,'bot',1),(18,'human',2)]),
    ('repeated human death event',lambda t:(33,3),full,(98,2),[(98,'human',1),(98.1,'human',1)]),
    ('no bots present',lambda t:(1,0),full[1:],(116.9,1),()),
]:
    side=next((t for _,who,t in deaths if who=='human'),1)
    actual=replay(fn,deaths,side=side)
    assert actual==(route,result),(label,actual)
    print('PASS',label,actual[1])
for side in (1,2):
    for spawn_time in (0.5,2,4.7):
        shots=[spawn_time,spawn_time+.07,8,10,45,80]
        assert replay(lambda t:(40,40),[],spawn_time,side,shots)==(full,(116.9,0))
        print('PASS pistol once on live human, no late weapon reset',side,spawn_time)
for side in (1,2):
    actual=replay(lambda t:(40,40),[],13,side,[13])
    assert actual==([(14.5,'lock')]+full[1:],(116.9,0)),('human not yet deployed',actual)
    print('PASS wait for delayed human deploy',side)
assert replay(lambda t:(40,40),[],999,1)==([full[1],(24.5,'lock')]+full[2:],(116.9,0))
print('PASS first circle independent of human tag and late deployment lock')
assert replay(lambda t:(0,0),[],999,1)==(full[1:],(116.9,0))
print('PASS independent clock with no player data, red edges on vertices, green centers, shutdown')
for side in (1,2):
    result=replay(lambda t:(40,40),[(41,'human',side)],1.5,side,[1.5,2.1,3,10,30],True)
    assert result==(full[:3],(41,3-side)),result
    print('PASS filtered spawn as only identity path, single grant and correct defeat',side)
