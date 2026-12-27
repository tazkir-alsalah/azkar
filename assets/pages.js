(function(){
  fetch('../version.json?t='+Date.now(),{cache:'no-store'}).then(function(r){return r.json()}).then(function(o){
    if(!o||!o.versionName)return;
    document.querySelectorAll('[data-ver]').forEach(function(e){e.textContent=o.versionName});
    if(o.file)document.querySelectorAll('[data-dl]').forEach(function(a){a.setAttribute('href','https://github.com/tazkir-alsalah/azkar/releases/download/assets-2026-12-27/azkar.apk')});
  }).catch(function(){});
})();
