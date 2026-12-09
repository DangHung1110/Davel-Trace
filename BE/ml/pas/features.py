"""Input-only request/POI features; teacher solution is never accepted here."""
from BE.ml.filter import features as base
from collections import Counter
from BE.common import merged_into,visit_fee,to_min

FEATURES = [*base.FEATURES,'fee_budget_ratio','origin_minutes','origin_same_zone','day_count','meal_fit']
CATEGORICAL = base.CATEGORICAL


def normalized_trip(trip, by_id):
    names={(p.get('name') or '').strip().lower():pid for pid,p in by_id.items()}
    must=[]
    for value in trip.get('must_visit') or []:
        pid=value if value in by_id else names.get(str(value).strip().lower())
        if pid:
            pid=merged_into(by_id[pid]) or pid
            if pid in by_id and pid not in must:must.append(pid)
    return {**trip,'must_visit':must}


def rows(trip, profile, ranked, selected_ids, by_id, cells, vocab):
    trip=normalized_trip(trip,by_id)
    pairs=[];seen=set()
    for item in ranked:
        pid=item['poi_id'] if isinstance(item,dict) else item[0]
        score=item.get('score',0) if isinstance(item,dict) else item[1]
        if pid not in seen:pairs.append([pid,score]);seen.add(pid)
    pairs += [[pid,0.] for pid in selected_ids if pid not in seen]
    pairs=[(pid,score) for pid,score in pairs if pid in by_id]
    positions={pid:i for i,(pid,_) in enumerate(pairs)};scores=dict(pairs)
    selected=[(pid,scores[pid]) for pid in selected_ids if pid in positions]
    ids,x=base.rows(trip,profile,selected,by_id,cells,vocab);lookup=dict(zip(ids,x))
    top_counts=Counter(base.poi_category(by_id[pid]) for pid,_ in pairs[:50])
    cat_seen=Counter();cat_rank={}
    for pid,_ in pairs:
        cat=base.poi_category(by_id[pid]);cat_seen[cat]+=1;cat_rank[pid]=cat_seen[cat]
    index={name:i for i,name in enumerate(base.FEATURES)};top1=pairs[0][0] if pairs else None
    for pid,values in lookup.items():
        for name,value in {'pos':positions[pid],'pos_frac':positions[pid]/max(1,len(pairs)),
                           'n_cand':len(pairs),'cat_rank':cat_rank[pid],
                           'cat_count_top50':top_counts[base.poi_category(by_id[pid])],
                           'min_to_top1':(base._minutes(cells,top1,pid) if top1 and top1!=pid else 0.)}.items():
            values[index[name]]=value if value is not None else -1.
    origin=trip.get('origin_id')
    if not origin:
        raw=trip.get('origin');origin=raw.get('poi_id') if isinstance(raw,dict) else raw
    start=to_min(trip.get('start_time') or '07:00');end=to_min(trip.get('end_time') or '18:00')
    result=[];kept=[]
    for pid in selected_ids:
        if pid not in lookup:continue
        p=by_id[pid];minutes=base._minutes(cells,origin,pid) if origin and origin!=pid else (0. if origin==pid else None)
        slots=sum(base._overlap(p,max(start,lo),min(end,hi))>=60 for lo,hi in ((660,780),(1050,1170)) if max(start,lo)<min(end,hi))
        extra=[min(100.,(visit_fee(p) or 0)*float(trip.get('travelers') or 1)/max(1,float(trip.get('budget') or 0))),
               minutes if minutes is not None else -1.,
               int(p.get('zone')==by_id[origin].get('zone')) if origin in by_id else -1,
               int(trip.get('days') or 1),int(base.poi_category(p)=='restaurant')*slots]
        kept.append(pid);result.append([*lookup[pid],*extra])
    return kept,result
