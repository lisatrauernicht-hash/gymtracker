import re
root='/home/user/gymtracker/'
idx=open(root+'index.html',encoding='utf-8').read()
old=open(root+'demo.html',encoding='utf-8').read()
anchor='<script>(function(){\n  try{\n    var RAW=window.localStorage;'
a=old.index('<script>window.__STRIVE_NO_CLOUD=1;'); b=old.index(anchor)
shim=old[a:b]
assert idx.count(anchor)==1
d=idx
def rep(o,n):
    global d
    assert d.count(o)==1,o[:60]; d=d.replace(o,n)
rep('<title>Strive</title>\n<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.min.js" onerror="window.__sbLoadFail=1"></script>','<title>Strive – Demo-Vorschau</title>\n')
rep('<link rel="manifest" href="manifest.webmanifest">','<link rel="manifest" href="demo.webmanifest">')
# Demo-Fusszeile (Zeile 418 der alten Demo)
foot='  <div style="text-align:center;padding:14px 0 4px;font-size:10px;letter-spacing:2px;color:var(--muted2);font-weight:700">DEMO-VORSCHAU · © 2026 STRIVE</div>\n'
# Demo-Fusszeile im Kalender entfernt (Lisa, 13.12.2026)
d=d.replace(anchor,shim+anchor)

# Demo: Gym Buddies und Gym Date gleich eingeschaltet
GBDEMO='''<script>/* Nur Demo: Gym Buddies + Gym Date vorab eingeschaltet */
(function(){var done={};function go(){try{
  if(!window.__STRIVE_NO_CLOUD||window.__striveReady!==true||typeof gbCfg!=="function")return;
  var acc=localStorage.getItem("session")||"x";if(done[acc])return;done[acc]=1;
  var c=gbCfg();if(c.on&&c.date)return;
  var nm=(typeof gbName==="function"&&gbName())||"";
  c.on=true;c.visible=true;c.radius=c.radius||50;c.status=c.status||"available";
  c.gender=c.gender||((localStorage.getItem("userGender")||"female")==="male"?"male":"female");
  c.prof=c.prof||{about:"Trainiere meist abends und suche jemanden zum gegenseitig Motivieren.",gym:"FitX Mitte",tags:["Krafttraining","Beine"],times:["Abends"]};
  c.birth=c.birth||"1998-05-10";c.date=true;c.dVisible=true;c.dRadius=c.dRadius||c.radius||50;
  c.dprof=c.dprof||{about:"Gym ist mein Happy Place. Danach gern noch einen Kaffee.",seek:"all",amin:18,amax:45};
  c.loc=c.loc||{lat:52.02,lng:8.53};
  gbCfgSave(c,false);if(typeof gbDemoSeed==="function")gbDemoSeed();
  try{renderStartSettings();}catch(e){}try{gbRefresh();}catch(e){}
}catch(e){}}
setInterval(go,800);})();
</script>
'''
if 'Nur Demo: Gym Buddies' not in d:
    assert d.count(anchor)==1
    d=d.replace(anchor,GBDEMO+anchor)
open(root+'demo.html','w',encoding='utf-8').write(d)
print('demo ok', len(d))
