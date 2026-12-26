(function(){
  fetch('../version.json?t='+Date.now(),{cache:'no-store'}).then(function(r){return r.json()}).then(function(o){
    if(!o||!o.versionName)return;
    document.querySelectorAll('[data-ver]').forEach(function(e){e.textContent=o.versionName});
    if(o.file)document.querySelectorAll('[data-dl]').forEach(function(a){a.setAttribute('href','../'+o.file)});
  }).catch(function(){});
})();
