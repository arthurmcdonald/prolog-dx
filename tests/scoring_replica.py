"""Independent re-implementation of the scoring model over the seed KB.

Used to derive the expected numbers in tests/test_dx.pl. Run: python3 tests/scoring_replica.py
"""
import math
P = {
 'influenza': ['fever','cough','sore_throat','headache','fatigue','body_aches','runny_nose'],
 'common_cold': ['cough','sore_throat','runny_nose','sneezing','fatigue'],
 'strep_throat': ['fever','sore_throat','headache','nausea'],
 'migraine': ['headache','nausea','light_sensitivity'],
 'meningitis': ['fever','headache','stiff_neck','nausea','light_sensitivity'],
 'allergic_rhinitis': ['runny_nose','sneezing','itchy_eyes','fatigue'],
 'pneumonia': ['fever','cough','dyspnea','chest_pain','fatigue'],
}
N=len(P); MAXW=0.9; LAM=0.5; PEN=0.7
df={}
for d,ss in P.items():
    for s in ss: df[s]=df.get(s,0)+1
w=lambda s: MAXW*math.log(N/df[s])/math.log(N)
def score(present, absent, d):
    m=[s for s in dict.fromkeys(present) if s in P[d]]
    if not m: return None
    cf=0.0
    for s in m: cf=cf+w(s)*(1-cf)
    cov=len(m)/len(P[d])
    nd=len([s for s in absent if s in P[d]])
    return cf*(1-LAM+LAM*cov)*PEN**nd
def rank(present, absent=()):
    r=[(score(present,absent,d),d) for d in P]
    r=[x for x in r if x[0] and x[0]>0]
    return sorted(r,reverse=True)
print({s:(df[s],round(w(s),6)) for s in df})
for pres,abs_ in [(['fever','cough','sore_throat'],[]),(['fever','cough','sore_throat'],['headache']),(['fever','headache','stiff_neck'],[]),(['sneezing'],[]),(['fever'],[])]:
    print(pres,abs_,[(d,round(s,6)) for s,d in rank(pres,abs_)])
# next question for fever+cough+sore_throat
pres=['fever','cough','sore_throat']; top=rank(pres)[:8]; K=len(top)
c={}
for s,d in top:
    for x in P[d]:
        if x not in pres: c[x]=c.get(x,0)+1
q=sorted(((min(v,K-v),w(x),x,v) for x,v in c.items()),reverse=True)
print(K,q[:4])
