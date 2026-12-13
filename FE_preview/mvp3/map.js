'use strict';
const el=id=>document.getElementById(id);
const query=new URLSearchParams(location.search);
const clean=query.has('capture');
document.body.classList.toggle('clean',clean);
document.documentElement.dataset.theme=query.get('theme')==='dark'?'dark':'light';
const ids=[
  ['ChIJDcx-OTIYQjERP4eyjItPspA','Chợ Hàn'],
  ['osm:way/404714309','Nhà thờ Chính tòa'],
  ['ChIJLWoAs80ZQjERLKHDYD-ZymI','Bảo tàng Chăm'],
  ['ChIJL1GKWJYZQjERLrEGqlK2kwQ','Cầu Rồng'],
  ['ChIJ4w7694IXQjERrFXucqKL--o','Biển Mỹ Khê']
];
const palettes={
  a:['#f4f1e9','#a5d9e9','#b3dca7','#ffffff','#b6c0d1','#fff7e6','#546578','#fdfbf4'],
  b:['#93b2b8','#619eae','#79b38d','#b6cdd1','#668c99','#b1c7c9','#173e52','#d3e7e8']
};
let tone=query.get('tone')==='b'?'b':'a';
function style(key){
  const [land,water,park,street,road,roof,ink,halo]=palettes[key];
  const source='protomaps';
  const layer=(id,type,src,paint,extra={})=>({id,type,source,'source-layer':src,paint,...extra});
  const width=(lo,hi)=>['interpolate',['linear'],['zoom'],12,lo,17,hi];
  return {
    version:8,
    glyphs:'https://protomaps.github.io/basemaps-assets/fonts/{fontstack}/{range}.pbf',
    sources:{protomaps:{type:'vector',url:'pmtiles://'+new URL('../../data/danang.pmtiles',location.href).href,
      attribution:'© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'}},
    layers:[
      {id:'ground',type:'background',paint:{'background-color':land}},
      layer('garden','fill','landuse',{'fill-color':park},{filter:['in','kind','park','grass','garden','forest','wood','nature_reserve','recreation_ground']}),
      layer('water','fill','water',{'fill-color':water}),
      layer('streets','line','roads',{'line-color':street,'line-width':width(.4,8)}),
      layer('roads','line','roads',{'line-color':road,'line-width':width(1.2,14)},{filter:['in','kind','highway','major_road','medium_road']}),
      layer('buildings','fill-extrusion','buildings',{
        'fill-extrusion-color':roof,
        'fill-extrusion-height':['coalesce',['get','height'],8],
        'fill-extrusion-base':['to-number',['get','min_height'],0],
        'fill-extrusion-opacity':.97
      },{minzoom:14,filter:['in','kind','building','building_part']}),
      layer('street-names','symbol','roads',{'text-color':ink,'text-halo-color':halo,'text-halo-width':1.5},
        {minzoom:14,layout:{'symbol-placement':'line','text-field':['get','name'],'text-font':['Noto Sans Regular'],'text-size':11,'symbol-spacing':310}}),
      layer('points','circle','pois',{'circle-color':['match',['get','kind'],'restaurant','#ce721a','hotel','#50799c','#368f73'],
        'circle-radius':3,'circle-stroke-width':1.3,'circle-stroke-color':'#fff'},
        {minzoom:15,filter:['in','kind','museum','park','cafe','hotel','restaurant','hospital','parking']}),
      layer('names','symbol','pois',{'text-color':ink,'text-halo-color':halo,'text-halo-width':1.7},
        {minzoom:15,filter:['in','kind','museum','park','cafe','hotel','restaurant','hospital','parking'],
        layout:{'text-field':['get','name'],'text-font':['Noto Sans Regular'],'text-size':11,'text-padding':12,'text-offset':[0,1.2],'text-max-width':9}})
    ]
  };
}
async function start(){
  if(!window.maplibregl||!window.pmtiles)throw Error('Không tải được thư viện bản đồ. Kiểm tra kết nối và tải lại.');
  const response=await fetch('../../BE/data/snapshots/danang-v2/pois.json');
  if(!response.ok)throw Error('Không mở được danh mục Đà Nẵng.');
  const {pois}=await response.json();
  const places=ids.map(([id,label])=>{
    const p=pois.find(p=>p.poi_id===id);
    if(!p || !(p.lon>107.75 && p.lon<108.55 && p.lat>15.8 && p.lat<16.35))throw Error('Thiếu tọa độ '+label);
    return {label,name:p.name,point:[p.lon,p.lat]};
  });
  const protocol=new pmtiles.Protocol();
  maplibregl.addProtocol('pmtiles',protocol.tile);
  const map=new maplibregl.Map({container:'map',style:style(tone),center:places[0].point,
    zoom:16.3,pitch:49,bearing:-18,attributionControl:false,renderWorldCopies:false,
    maxBounds:[[107.75,15.8],[108.55,16.35]]});
  map.addControl(new maplibregl.AttributionControl({compact:false}));
  let index=0,timer=null,extra=null;
  const duration=matchMedia('(prefers-reduced-motion: reduce)').matches?0:600;
  function stop(){
    clearInterval(timer);timer=null;
    el('play').textContent='Phát thứ tự điểm';
  }
  const pins=places.map(({label,point},i)=>{
    const button=document.createElement('button');
    button.className='pin';
    button.innerHTML=`<b>${i+1}</b><span>${label}</span>`;
    button.setAttribute('aria-label',label);
    button.onclick=()=>{stop();select(i)};
    return new maplibregl.Marker({element:button,anchor:'bottom',subpixelPositioning:true}).setLngLat(point).addTo(map);
  });
  function labels(){
    const bounds=map.getContainer();
    bounds.classList.toggle('overview',map.getZoom()<14.5);
    pins.forEach((pin,i)=>{
      const b=pin.getElement(),pos=map.project(pin.getLngLat());
      b.classList.toggle('west',pos.x>bounds.clientWidth-150);
      b.classList.toggle('hidden-label',map.getZoom()<15 && (index!==i || extra!==null));
    });
  }
  map.on('move',labels);
  function focusPlace(p,ms){
    el('name').textContent=p.label;
    el('coords').textContent=`${p.point[1].toFixed(7)}° N   ·   ${p.point[0].toFixed(7)}° E ↗`;
    el('coords').href=`https://www.openstreetmap.org/?mlat=${p.point[1]}&mlon=${p.point[0]}#map=19/${p.point[1]}/${p.point[0]}`;
    map.easeTo({center:p.point,zoom:16.3,offset:clean?[0,-25]:[0,-55],duration:ms});
    labels();
  }
  function clearExtra(){
    extra?.remove();
    extra=null;
    el('play').textContent=timer?'Tạm dừng':'Phát thứ tự điểm';
  }
  function select(i,ms=duration){
    clearExtra();
    index=(i+places.length)%places.length;
    const p=places[index];
    pins.forEach((pin,n)=>pin.getElement().classList.toggle('selected',n===index));
    el('progress').textContent=`Đà Nẵng  /  Điểm ${index+1} trên ${places.length}`;
    focusPlace(p,ms);
  }
  const search=el('search'),results=el('results');
  search.addEventListener('click',()=>{if(results.hidden)lookup()});
  const fold=value=>value.toLowerCase().normalize('NFD').replace(/\p{M}/gu,'').replaceAll('đ','d');
  const catalog=pois.filter(p=>p.name && p.status!=='excluded' &&
    Number.isFinite(p.lon) && Number.isFinite(p.lat) &&
    p.lon>107.75 && p.lon<108.55 && p.lat>15.8 && p.lat<16.35);
  function lookup(){
    const q=fold(search.value.trim());
    const matches=q?catalog.filter(p=>fold(p.name).includes(q))
      .sort((a,b)=>a.name.length-b.name.length).slice(0,7):
      ids.map(([id])=>catalog.find(p=>p.poi_id===id)).filter(Boolean);
    results.hidden=false;
    results.replaceChildren();
    for(const p of matches){
      const button=document.createElement('button');
      button.textContent=p.name;
      const sub=document.createElement('small');
      sub.textContent=p.lat.toFixed(6)+' · '+p.lon.toFixed(6);
      button.append(sub);
      button.onclick=()=>{
        stop();
        results.hidden=true;
        search.value='';
        const i=ids.findIndex(([id])=>id===p.poi_id);
        if(i>=0)return select(i);
        clearExtra();
        pins.forEach(pin=>pin.getElement().classList.remove('selected'));
        const point=[p.lon,p.lat];
        extra=new maplibregl.Marker({color:'#c34824',subpixelPositioning:true}).setLngLat(point).addTo(map);
        el('progress').textContent='Kết quả tìm kiếm · Ngoài lịch';
        el('play').textContent='Về lịch trình';
        focusPlace({point,label:p.name},duration);
      };
      results.append(button);
    }
    if(!matches.length)results.textContent='Không tìm thấy trong danh mục.';
  }
  search.onfocus=search.oninput=lookup;
  search.onkeydown=e=>{
    if(e.key==='Enter')results.querySelector('button')?.click();
    if(e.key==='Escape'){results.hidden=true;search.blur()}
  };
  document.addEventListener('pointerdown',e=>{
    if(!e.target.closest('#lookup'))results.hidden=true;
  });
  function theme(key){
    tone=key;
    for(const k of ['a','b'])el(k).setAttribute('aria-pressed',k===key);
    query.set('tone',key);
    history.replaceState(null,'','?'+query);
  }
  theme(tone);
  for(const k of ['a','b'])el(k).onclick=()=>{theme(k);map.setStyle(style(k))};
  el('back').onclick=()=>{stop();select(index-1)};
  el('next').onclick=()=>{stop();select(index+1)};
  el('play').onclick=()=>{
    if(extra)return select(index);
    if(timer)return stop();
    if(index===places.length-1)select(0);
    el('play').textContent='Tạm dừng';
    timer=setInterval(()=>{select(index+1);if(index===places.length-1)stop()},2600);
  };
  el('all').onclick=()=>{
    stop();
    if(extra)select(index,0);
    const bounds=new maplibregl.LngLatBounds();
    places.forEach(p=>bounds.extend(p.point));
    map.fitBounds(bounds,{padding:{top:152,bottom:Math.min(242,innerHeight*.37),left:50,right:50},duration,pitch:0,bearing:0});
  };
  el('tilt').onclick=()=>map.easeTo({pitch:map.getPitch()>0?0:49,duration});
  map.on('moveend',()=>el('tilt').textContent=map.getPitch()>0?'2D':'3D');
  el('plus').onclick=()=>map.zoomIn();
  el('minus').onclick=()=>map.zoomOut();
  map.on('error',e=>{
    console.error(e.error);
    el('notice').hidden=false;
    el('notice').textContent='Thiếu dữ liệu bản đồ. Kiểm tra mạng và tải lại.';
  });
  map.once('load',()=>{
    if(el('notice').textContent.startsWith('Đang'))el('notice').hidden=true;
  });
  select(0,0);
}
start().catch(e=>{el('notice').textContent=e.message;console.error(e)});
