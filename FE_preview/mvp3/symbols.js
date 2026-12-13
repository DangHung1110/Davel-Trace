'use strict';
// Original 24-unit pictograms shared by the itinerary pins and vector-tile symbols.
const symbols={
  cafe:['#955026','M4 8h13v5q0 5-5 5H9q-5 0-5-5z M17 9h2q5 3-2 6 M3 21h16 M8 3v2m5-2v2'],
  restaurant:['#ce5d0c','M5 3v6q3 4 6 0V3M8 3v18M18 21V3q-5 3-4 11h4'],
  hotel:['#4058bc','M3 20V5M3 16h18v4-7q0-3-3-3h-6v6M3 13h9M9 9a2 2 0 1 1-4 0 2 2 0 1 1 4 0'],
  hospital:['#da344b','M9 3h6v6h6v6h-6v6H9v-6H3V9h6Z'],
  parking:['#1563ce','M8 20V4h5a5 5 0 0 1 0 10H8'],
  park:['#208751','M12 2 5 11h3l-5 6h18l-5-6h3zM12 17v5'],
  museum:['#b42269','M2 9 12 3l10 6ZM5 12v6m5-6v6m4-6v6m5-6v6M3 21h18'],
  market:['#c75807','M3 10 5 4h14l2 6q-2 5-6 1-3 4-6 0-4 4-6-1ZM5 14v6h14v-6m-9 6v-5h4v5'],
  church:['#aa336c','M3 21h18M5 21V11l7-5 7 5v10M12 2v4m-2-2h4M10 21v-5a2 2 0 0 1 4 0v5'],
  bridge:['#2262cf','M2 16h20M5 5v15M19 5v15M2 10l3-4q7 11 14 0l3 4M9 11v5m6-5v5'],
  beach:['#00876a','M3 19q2-2 5 0t5 0 5 0l3 1M3 9q6-12 18 0zM12 9v7M8 9q1-6 4-6t4 6'],
  search:['#007451','M16 10a6 6 0 1 1-12 0 6 6 0 1 1 12 0M15 15l6 6'],
  sun:['#ca6808','M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1'],
  moon:['#2e6694','M21 14A9 9 0 0 1 10 3a9 9 0 1 0 11 11Z'],
  rain:['#2175aa','M6 14a4 4 0 0 1-1-8 7 7 0 0 1 13 1 4 4 0 0 1 0 8M8 16l-2 4m6-4-2 5m6-5-2 4'],
  dawn:['#bc5a17','M3 16h18m-15 4h12M6 16a6 6 0 0 1 12 0M12 3v3M3 7l2 2m14 0 2-2'],
  dusk:['#ac4d30','M3 16h18m-15 4h12M7 16a5 5 0 0 1 10 0M12 2v6m-3-3 3 3 3-3'],
  list:['#007451','M4 5h1m4 0h11M4 12h1m4 0h11M4 19h1m4 0h11'],
  forward:['#007451','M9 5l7 7-7 7'],
  back:['#007451','M15 5l-7 7 7 7']
};
const glyph=key=>`<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="${symbols[key][1]}"/></svg>`;

function sprite(kind){
  const canvas=document.createElement('canvas');
  canvas.width=canvas.height=64;
  const ctx=canvas.getContext('2d');
  ctx.scale(2,2);
  ctx.beginPath();
  if(kind==='lamp'){
    const light=ctx.createRadialGradient(16,16,0,16,16,16);
    for(const [r,c] of [[0,'#fffbd4'],[.09,'#ffe995'],[.19,'#ffc050b0'],[.48,'#ffa63745'],[1,'#ff982000']])light.addColorStop(r,c);
    ctx.fillStyle=light;
    ctx.fillRect(0,0,32,32);
  }else{
    const [fill,path]=symbols[kind];
    ctx.arc(16,16,14,0,2*Math.PI);
    ctx.fillStyle=fill;
    ctx.fill();
    ctx.strokeStyle='#fff';
    ctx.lineWidth=2;
    ctx.stroke();
    ctx.translate(6,6);
    ctx.scale(20/24,20/24);
    ctx.lineCap=ctx.lineJoin='round';
    ctx.lineWidth=2.4;
    ctx.stroke(new Path2D(path));
  }
  return ctx.getImageData(0,0,64,64);
}
