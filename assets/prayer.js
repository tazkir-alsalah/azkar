(function(root){
  var D2R=Math.PI/180,R2D=180/Math.PI;
  function sn(d){return Math.sin(d*D2R)} function cs(d){return Math.cos(d*D2R)} function tn(d){return Math.tan(d*D2R)}
  function asn(x){return R2D*Math.asin(x)} function acs(x){return R2D*Math.acos(x)}
  function at2(y,x){return R2D*Math.atan2(y,x)} function act(x){return R2D*Math.atan(1/x)}
  function fa(a){return ((a%360)+360)%360}
  function fh(a){return ((a%24)+24)%24}
  function pad2(n){n=Math.floor(n);return (n<10?'0':'')+n}
  function julian(y,m,d){ if(m<=2){y-=1;m+=12;} var A=Math.floor(y/100),B=2-A+Math.floor(A/4);
    return Math.floor(365.25*(y+4716))+Math.floor(30.6001*(m+1))+d+B-1524.5; }
  function sunPos(jd){ var D=jd-2451545.0;
    var g=fa(357.529+0.98560028*D), q=fa(280.459+0.98564736*D);
    var L=fa(q+1.915*sn(g)+0.020*sn(2*g)), e=23.439-0.00000036*D;
    var RA=fh(at2(cs(e)*sn(L),cs(L))/15);
    return [asn(sn(e)*sn(L)), q/15-RA]; }
  function times(y,m,d,lat,lng,tz){
    var jd=julian(y,m,d)-lng/(15*24);
    function midDay(t){return fh(12-sunPos(jd+t)[1])}
    function angleTime(ang,t,ccw){ var dec=sunPos(jd+t)[0], noon=midDay(t);
      var v=(1/15)*acs((-sn(ang)-sn(dec)*sn(lat))/(cs(dec)*cs(lat)));
      return noon+(ccw?-v:v); }
    function asrTime(t){ var dec=sunPos(jd+t)[0]; return angleTime(-act(1+tn(Math.abs(lat-dec))),t); }
    function add(t){return fh(t-lng/15+tz)}
    return {fajr:add(angleTime(19.5,5/24,true)),sunrise:add(angleTime(0.833,6/24,true)),
      dhuhr:add(midDay(12/24)),asr:add(asrTime(13/24)),maghrib:add(angleTime(0.833,18/24,false)),
      isha:add(angleTime(17.5,18/24,false))};
  }
  function egyptOffsetHours(ms){
    var d=new Date(ms), y=d.getUTCFullYear();
    var apr=new Date(Date.UTC(y,3,30)); while(apr.getUTCDay()!==5){apr.setUTCDate(apr.getUTCDate()-1);}
    var start=apr.getTime()-2*3600000;
    var oct=new Date(Date.UTC(y,9,31)); while(oct.getUTCDay()!==4){oct.setUTCDate(oct.getUTCDate()-1);}
    var end=oct.getTime()+24*3600000-3*3600000;
    return (ms>=start&&ms<end)?3:2;
  }
  function hhmm(h){var t=Math.round(h*60);return pad2(Math.floor(t/60)%24)+':'+pad2(t%60)}
  var cities=[
    {g:'القاهرة',n:'القاهرة',lat:30.0444,lng:31.2357},
    {g:'الجيزة',n:'الجيزة',lat:30.0094,lng:31.2086},
    {g:'الإسكندرية',n:'الإسكندرية',lat:31.2018,lng:29.9158},
    {g:'القليوبية',n:'بنها',lat:30.4598,lng:31.1842},
    {g:'الشرقية',n:'الزقازيق',lat:30.5877,lng:31.5020},
    {g:'الدقهلية',n:'المنصورة',lat:31.0364,lng:31.3807},
    {g:'الغربية',n:'طنطا',lat:30.7885,lng:31.0019},
    {g:'المنوفية',n:'شبين الكوم',lat:30.5545,lng:31.0090},
    {g:'كفر الشيخ',n:'كفر الشيخ',lat:31.1117,lng:30.9399},
    {g:'البحيرة',n:'دمنهور',lat:31.0341,lng:30.4682},
    {g:'دمياط',n:'دمياط',lat:31.4165,lng:31.8133},
    {g:'بورسعيد',n:'بورسعيد',lat:31.2653,lng:32.3019},
    {g:'الإسماعيلية',n:'الإسماعيلية',lat:30.6043,lng:32.2723},
    {g:'السويس',n:'السويس',lat:29.9737,lng:32.5263},
    {g:'شمال سيناء',n:'العريش',lat:31.1316,lng:33.7984},
    {g:'جنوب سيناء',n:'الطور',lat:28.2417,lng:33.6222},
    {g:'بني سويف',n:'بني سويف',lat:29.0744,lng:31.0979},
    {g:'الفيوم',n:'الفيوم',lat:29.3084,lng:30.8428},
    {g:'المنيا',n:'المنيا',lat:28.0919,lng:30.7581},
    {g:'أسيوط',n:'أسيوط',lat:27.1810,lng:31.1837},
    {g:'سوهاج',n:'سوهاج',lat:26.5570,lng:31.6948},
    {g:'قنا',n:'قنا',lat:26.1642,lng:32.7267},
    {g:'الأقصر',n:'الأقصر',lat:25.6989,lng:32.6421},
    {g:'أسوان',n:'أسوان',lat:24.0908,lng:32.8994},
    {g:'البحر الأحمر',n:'الغردقة',lat:27.2574,lng:33.8129},
    {g:'الوادي الجديد',n:'الخارجة',lat:25.4514,lng:30.5464},
    {g:'مطروح',n:'مرسى مطروح',lat:31.3529,lng:27.2373}
  ];
  var order=['fajr','sunrise','dhuhr','asr','maghrib','isha'];
  var names={fajr:'الفجر',sunrise:'الشروق',dhuhr:'الظهر',asr:'العصر',maghrib:'المغرب',isha:'العشاء'};
  var wk=['الأحد','الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت'];
  var mn=['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
  var state={lat:30.0444,lng:31.2357,place:'القاهرة',day:'',next:'',r:null,off:2};
  var timer=null;
  function dayKey(local){return local.getUTCFullYear()+'-'+(local.getUTCMonth()+1)+'-'+local.getUTCDate()}
  function nowLocal(){var ms=(new Date()).getTime(), off=egyptOffsetHours(ms); return {off:off,d:new Date(ms+off*3600000)};}
  function roundMin(h){ return Math.round(h*60)/60; }
  function secsToNext(r,local){
    var nowH=local.getUTCHours()+local.getUTCMinutes()/60+local.getUTCSeconds()/3600, next=null, i, target;
    var rr={};
    for(i=0;i<order.length;i++){ rr[order[i]]=roundMin(r[order[i]]); }
    for(i=0;i<order.length;i++){ if(rr[order[i]]>nowH){ next=order[i]; break; } }
    if(!next) next='fajr';
    target=rr[next];
    if(next==='fajr'&&rr.fajr<=nowH) target=rr.fajr+24;
    var secs=Math.round((target-nowH)*3600);
    if(secs<0) secs=0;
    return {next:next,secs:secs};
  }
  function nextText(n){
    var s=n.secs, h=Math.floor(s/3600), m=Math.floor((s%3600)/60), sec=s%60;
    return 'الصلاة القادمة في '+state.place+': '+names[n.next]+' بعد '+h+' ساعة و'+m+' دقيقة و'+sec+' ثانية.';
  }

  var hijriMonths=['محرم','صفر','ربيع الأول','ربيع الآخر','جمادى الأولى','جمادى الآخرة','رجب','شعبان','رمضان','شوال','ذو القعدة','ذو الحجة'];
  var wkShort=['أحد','اثنين','ثلاثاء','أربعاء','خميس','جمعة','سبت'];
  function hijriFromIntl(y,m,d){
    try{
      if(typeof Intl==='undefined'||!Intl.DateTimeFormat) return null;
      var dt=new Date(Date.UTC(y,m-1,d,12,0,0));
      var f=new Intl.DateTimeFormat('en-US-u-ca-islamic-umalqura',{day:'numeric',month:'numeric',year:'numeric',timeZone:'UTC'});
      var str=f.format(dt), mm=str.match(/(\d+)\D+(\d+)\D+(\d+)/);
      if(!mm) return null;
      return {m:parseInt(mm[1],10),d:parseInt(mm[2],10),y:parseInt(mm[3],10)};
    }catch(e){ return null; }
  }
  function gregorianToJD(y,m,d){
    if(m<=2){y-=1;m+=12;}
    var A=Math.floor(y/100), B=2-A+Math.floor(A/4);
    return Math.floor(365.25*(y+4716))+Math.floor(30.6001*(m+1))+d+B-1524.5;
  }
  function hijriTabular(y,m,d){
    var jd=Math.floor(gregorianToJD(y,m,d))+1;
    var l=jd-1948440+10632;
    var n=Math.floor((l-1)/10631); l=l-10631*n+354;
    var j=(Math.floor((10985-l)/5316))*(Math.floor((50*l)/17719))+(Math.floor(l/5670))*(Math.floor((43*l)/15238));
    l=l-(Math.floor((30-j)/15))*(Math.floor((17719*j)/50))-(Math.floor(j/16))*(Math.floor((15238*j)/43))+29;
    var mo=Math.floor((24*l)/709), da=l-Math.floor((709*mo)/24), yr=30*n+j-30;
    return {y:yr,m:mo,d:da};
  }
  function hijriFor(y,m,d){
    var h=hijriFromIntl(y,m,d);
    if(h&&h.y>1300&&h.y<1600&&h.m>=1&&h.m<=12) return h;
    var t=hijriTabular(y,m,d);
    if(t&&t.y>1300&&t.y<1600&&t.m>=1&&t.m<=12) return t;
    return null;
  }
  function setTxt(id,v){var e=document.getElementById(id); if(e) e.textContent=v;}
  function renderCal(local){
    var box=document.getElementById('pccal'); if(!box) return;
    var y=local.getUTCFullYear(), m=local.getUTCMonth()+1, today=local.getUTCDate();
    var startDow=new Date(Date.UTC(y,m-1,1,12)).getUTCDay();
    var dim=new Date(Date.UTC(y,m,0,12)).getUTCDate();
    var hMid=hijriFor(y,m,15);
    var html='<div class="calhead"><span>'+mn[m-1]+' '+y+'</span><span>'+(hMid?hijriMonths[hMid.m-1]+' '+hMid.y:'')+'</span></div><div class="calgrid">';
    var i,d,h;
    for(i=0;i<7;i++) html+='<span class="cw">'+wkShort[i]+'</span>';
    for(i=0;i<startDow;i++) html+='<span class="cd empty"></span>';
    for(d=1;d<=dim;d++){
      h=hijriFor(y,m,d);
      html+='<span class="cd'+(d===today?' today':'')+'"><b>'+d+'</b>'+(h?'<i>'+h.d+'</i>':'')+'</span>';
    }
    html+='</div>';
    try{ box.innerHTML=html; }catch(e){}
  }
  function renderDates(local){
    var y=local.getUTCFullYear(), mo=local.getUTCMonth()+1, day=local.getUTCDate();
    setTxt('pc-weekday', wk[local.getUTCDay()]);
    setTxt('pc-greg', day+' '+mn[mo-1]+' '+y);
    var h=hijriFor(y,mo,day), el=document.getElementById('pc-hijri');
    if(h){ setTxt('pc-hijri', h.d+' '+hijriMonths[h.m-1]+' '+h.y); if(el&&el.style) el.style.display=''; }
    else if(el&&el.style){ el.style.display='none'; }
    renderCal(local);
  }
  function paint(){
    var nl=nowLocal(), local=nl.d, i, el;
    try{ renderDates(local); }catch(e){}
    var y=local.getUTCFullYear(), mo=local.getUTCMonth()+1, day=local.getUTCDate();
    var r=times(y,mo,day,state.lat,state.lng,nl.off);
    state.r=r; state.off=nl.off; state.day=dayKey(local);
    for(i=0;i<order.length;i++){el=document.getElementById('v-'+order[i]); if(el) el.textContent=hhmm(r[order[i]]);}
    var pn=document.getElementById('placename'); if(pn) pn.textContent=state.place;
    var dl=document.getElementById('todayline');
    if(dl) dl.textContent='مواقيت '+wk[local.getUTCDay()]+' '+day+' '+mn[mo-1]+' '+y+' لـ'+state.place+' بتوقيت مصر، محسوبة بطريقة الهيئة المصرية العامة للمساحة.';
    var n=secsToNext(r,local); state.next=n.next;
    if(document.querySelectorAll){ var rows=document.querySelectorAll('tr[data-p]'),k;
      for(k=0;k<rows.length;k++){ rows[k].className=''; }
      var row=document.querySelector('tr[data-p="'+n.next+'"]'); if(row) row.className='next'; }
    var nlEl=document.getElementById('nextline'); if(nlEl) nlEl.textContent=nextText(n);
    return r;
  }
  function tick(){
    try{
      if(!state.r) return;
      var nl=nowLocal();
      if(dayKey(nl.d)!==state.day){ paint(); return; }
      var n=secsToNext(state.r,nl.d);
      if(n.next!==state.next){ paint(); return; }
      var el=document.getElementById('nextline'); if(el) el.textContent=nextText(n);
    }catch(e){}
  }
  function startTimer(){
    if(timer) return;
    try{ timer=setInterval(tick,1000); }catch(e){}
  }
  function render(lat,lng,place){
    state.lat=lat; state.lng=lng; state.place=place;
    paint();
  }
  function fillGovTable(){
    var tb=document.getElementById('govtable'); if(!tb) return;
    var rows=tb.getElementsByTagName('tr'), i, j, cells, lat, lng, r, off, now=new Date(), local, y, mo, day;
    off=egyptOffsetHours(now.getTime());
    local=new Date(now.getTime()+off*3600000);
    y=local.getUTCFullYear(); mo=local.getUTCMonth()+1; day=local.getUTCDate();
    for(i=0;i<rows.length;i++){
      lat=rows[i].getAttribute?parseFloat(rows[i].getAttribute('data-lat')):NaN;
      lng=rows[i].getAttribute?parseFloat(rows[i].getAttribute('data-lng')):NaN;
      if(isNaN(lat)||isNaN(lng)) continue;
      try{
        r=times(y,mo,day,lat,lng,off);
        cells=rows[i].getElementsByTagName('td');
        for(j=0;j<order.length&&j<cells.length;j++){ cells[j].textContent=hhmm(r[order[j]]); }
      }catch(e){}
    }
  }
  function init(opts){
    opts=opts||{};
    var lat=opts.lat||30.0444, lng=opts.lng||31.2357, place=opts.place||'القاهرة';
    render(lat,lng,place);
    fillGovTable();
    startTimer();
    if(!opts.withSelect) return;
    var sel=document.getElementById('citysel'), st=document.getElementById('geostatus'), btn=document.getElementById('geobtn');
    if(sel){
      try{
        sel.innerHTML='';
        for(var i=0;i<cities.length;i++){
          var o=document.createElement('option');
          o.value=i; o.textContent=(cities[i].g===cities[i].n)?cities[i].n:(cities[i].g+' · '+cities[i].n);
          sel.appendChild(o);
        }
        sel.value='0';
        sel.onchange=function(){
          var c=cities[parseInt(sel.value,10)]||cities[0];
          try{ render(c.lat,c.lng,c.n); }catch(e){}
          if(st) st.textContent='';
        };
      }catch(e){}
    }
    function locate(){
      if(st) st.textContent='بنحدد موقعك...';
      try{
        navigator.geolocation.getCurrentPosition(function(pos){
          try{
            render(pos.coords.latitude,pos.coords.longitude,'موقعك');
            if(st) st.textContent='المواقيت دي محسوبة على إحداثيات موقعك الحالي.';
            if(sel) sel.value='';
          }catch(e){ if(st) st.textContent='حصلت مشكلة في حساب المواقيت من موقعك.'; }
        },function(){
          if(st) st.textContent='المتصفح مش سامح بتحديد الموقع. اختار محافظتك من القائمة أو من قايمة المحافظات تحت.';
        },{timeout:12000,maximumAge:600000});
      }catch(e){ if(st) st.textContent='تحديد الموقع مش متاح في المتصفح ده.'; }
    }
    if(opts.autoLocate&&navigator.geolocation&&navigator.permissions&&navigator.permissions.query){
      try{
        navigator.permissions.query({name:'geolocation'}).then(function(res){
          if(res&&res.state==='granted'){ locate(); }
        })['catch'](function(){});
      }catch(e){}
    }
    if(btn&&navigator.geolocation){
      btn.onclick=locate;
    } else if(btn&&st){ st.textContent='المتصفح ده مش بيدعم تحديد الموقع، اختار محافظتك من القائمة.'; }
  }
  root.AzkarPrayer={hijriFor:hijriFor,hijriTabular:hijriTabular,init:init,fillGovTable:fillGovTable,tick:tick,paint:paint,times:times,egyptOffsetHours:egyptOffsetHours,hhmm:hhmm,cities:cities,names:names,order:order};
})(typeof window!=='undefined'?window:global);
