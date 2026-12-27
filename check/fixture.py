import json,uuid,datetime,sys,random
random.seed(4); T=datetime.date.today(); S=(T.replace(day=1)-datetime.timedelta(days=20)); U=lambda:str(uuid.UUID(int=random.getrandbits(128))).upper()
shops=['Green Market','Coffee corner','Train tickets','Pizza da Marco','Book shop']; P=[]; g1,g2=U(),U()
d=S;i=0
def buy(d,a,s,n=1): P.append(dict(id=U(),day=str(d),addedAt=800000000+len(P)*60,amount=a,shop=s,source='applePay',splitDays=n,paidFromGoal=0))
while d<T:
    r=random.random()
    if r>.15: buy(d,random.choice([420,980,1250,1540,1890,2400,3850]),shops[i%5])
    d+=datetime.timedelta(days=1); i+=1
buy(T,480,'Coffee corner'); buy(T-datetime.timedelta(days=2),3600,'Winter boots with a long name',6)
json.dump(dict(version=1,currency=dict(code='EUR'),startDay=str(S),spentBeforeStart=5000,limits=[{'from':str(S),'monthly':60000}],purchases=P,
 decisions=[dict(day=str(S),amount=900,choice=dict(goal=dict(_0=g1))),],goals=[dict(id=g1,name='New headphones',price=3000),dict(id=g2,name='Weekend in Rome',price=40000)],
 goalReturns=[],addedMoney=[dict(id=U(),day=str(T-datetime.timedelta(days=1)),addedAt=810000000,amount=4000,note='Gift')],sentWarnings=[dict(kind='seventyPercent',day=str(T),limit=60000)]),open(sys.argv[1],'w'))
