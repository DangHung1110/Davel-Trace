/* ==========================================================================
   Davel-Trace Design Board — View 1 (All 6 Feats) & View 2 (Component Kit)
   Tactile Map-First System inspired by Forest 3D Map reference.
   ========================================================================== */

(() => {
  "use strict";

  // Reusable crisp Lucide-style SVG icons (zero emojis)
  const IC = {
    search: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></svg>`,
    map: `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><polygon points="3 6 9 3 15 6 21 3 21 18 15 21 9 18 3 21"/><line x1="9" y1="3" x2="9" y2="18"/><line x1="15" y1="6" x2="15" y2="21"/></svg>`,
    calendar: `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect width="18" height="18" x="3" y="4" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>`,
    wallet: `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1"/><path d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4"/></svg>`,
    users: `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>`,
    user: `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4"/><path d="M20 21a8 8 0 0 0-16 0"/></svg>`,
    sparkle: `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l1.9 5.8L20 11l-6.1 2.2L12 19l-1.9-5.8L4 11l6.1-2.2z"/></svg>`,
    play: `<svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor"><polygon points="6 4 20 12 6 20 6 4"/></svg>`,
    locate: `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="3 11 22 2 13 21 11 13 3 11"/></svg>`,
    info: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/></svg>`,
    more: `<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="1"/><circle cx="12" cy="5" r="1"/><circle cx="12" cy="19" r="1"/></svg>`,
    plus: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 5v14M5 12h14"/></svg>`,
    check: `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>`,
    logout: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/></svg>`,
    alert: `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>`,
    refresh: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/></svg>`,
  };


  const paths = {
    grid:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
    kit:'m12 2 10 5-10 5L2 7z M2 12l10 5 10-5 M2 17l10 5 10-5',
    sun:'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0 M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1 1m12 12 1 1M5 19l1-1M18 6l1-1',
    moon:'M21 14A9 9 0 0 1 10 3a9 9 0 1 0 11 11Z',
    phone:'M7 2h10q2 0 2 2v16q0 2-2 2H7q-2 0-2-2V4q0-2 2-2M11 19h2',
    desktop:'M2 4h20v13H2z M12 17v4M8 21h8', minus:'M5 12h14',
    expand:'M14 4h6v6m0-6-7 7m-9 3v6h6m-6 0 7-7',
    left:'m15 6-6 6 6 6',right:'m9 6 6 6-6 6',close:'m5 5 14 14M5 19 19 5',
    pin:'M20 10q0 5-8 12Q4 15 4 10a8 8 0 1 1 16 0M15 10a3 3 0 1 1-6 0 3 3 0 1 1 6 0',
    sliders:'M3 7h4m4 0h10M3 17h10m4 0h4M7 5h4v4H7zM13 15h4v4h-4z',
    food:'M4 3v6q3 5 6 0V3M7 3v18M19 21V3q-5 1-5 11h5',
    bed:'M3 20V5M3 17h18v3-7q0-3-3-3h-6v7M3 14h9M9 10a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
    car:'M4 10l2-6h12l2 6M3 18v-8h18v8zM5 18v2m14-2v2M6 14h2m8 0h2',
    clock:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 6v6l4 2',
    heart:'M12 21 3 12C-2 5 7 0 12 7c5-7 14-2 9 5z',
    arrow:'M3 12h17m-7-7 7 7-7 7', pause:'M8 5v14M16 5v14',
    bag:'M4 7h16v14H4zM9 7V3h6v4m-6 4v6m6-6v6',
    cloud:'M6 19a5 5 0 0 1-1-10A7 7 0 0 1 19 11a4 4 0 0 1 0 8z',
    chat:'M21 11a9 9 0 0 1-12 9l-6 1 1-6a9 9 0 1 1 17-4Z',
    link:'M10 13a5 5 0 0 1 0-7l3-3a5 5 0 0 1 7 7l-2 2M14 11a5 5 0 0 1 0 7l-3 3a5 5 0 0 1-7-7l2-2',
  };
  const icon = key => IC[key] || `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[key]}"/></svg>`;
  const $ = selector => document.querySelector(selector);
  const features = ['Bản đồ','Lịch trình','Lập lịch AI','Chi tiêu','Nhóm','Hồ sơ'];
  const symbols = ['map','calendar','sparkle','wallet','users','user'];

  // Illustrative street blocks, with separate walls, roofs and tree shadows.
  function city(){
    let seed=23;
    const random=()=> (seed=seed*16807%2147483647)/2147483647;
    let blocks='';
    for(let y=0;y<142;y+=71) for(let x=0;x<174;x+=87){
      blocks+=`<rect x="${x+3}" y="${y+3}" width="80" height="64" rx="5" fill="var(--land)"/>`;
      for(let j=0;j<3;j++) for(let i=0;i<4;i++){
        const u=x+i*19+7,v=y+9+j*19,h=2+Math.floor(random()*8),w=10+Math.floor(random()*8);
        blocks+=random()<.22?`<circle cx="${u+6}" cy="${v+5}" r="7" fill="var(--park)"/>`:
          `<g transform="translate(${u} ${v-h})"><rect width="${w}" height="${12+h}" fill="var(--wall)" rx="1"/><rect width="${w}" height="12" fill="var(--roof)" rx="1"/></g>`;
      }
    }
    return `<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" style="position:absolute"><defs>
      <pattern id="blocks" width="174" height="142" patternUnits="userSpaceOnUse"><rect width="174" height="142" fill="var(--road)"/>${blocks}</pattern>
    </defs></svg>`;
  }
  document.body.insertAdjacentHTML('afterbegin',city());
  function map(){
    const road='M-36 346H83Q95 346 95 334V283Q95 275 105 275H319Q328 275 328 265V148';
    return `<svg class="city" viewBox="0 0 390 500" preserveAspectRatio="xMidYMid slice">
      <g transform="rotate(-17 195 250)">
        <rect x="-400" y="-400" width="1250" height="1300" fill="url(#blocks)"/>
        <path d="M174-400C80 100 308 184 112 900" stroke="var(--road)" fill="none" stroke-width="125"/>
        <path d="M174-400C80 100 308 184 112 900" stroke="var(--water)" fill="none" stroke-width="108"/>
        <path d="M430-400Q360 140 435 900H900V-400" fill="var(--water)" stroke="var(--park)" stroke-width="21"/>
        <path d="M136 206v65H98v-65zM270 280h46v85h-46zM20 115h75v58H20z" fill="var(--park)"/>
        <path d="M-300 275H400M-300 64H400M-300 492H400M95-200V900M328-200V900" fill="none" stroke="var(--road)" stroke-width="14"/>
        <path d="${road}" stroke="white" fill="none" stroke-width="11"/><path d="${road}" stroke="#087962" fill="none" stroke-width="6"/>
        <text x="203" y="194" fill="var(--river)" font-size="12" font-style="italic" transform="rotate(84 203 194)">Sông Hàn</text>
        ${[[42,346],[95,275],[328,148]].map(([x,y],i)=>`<g transform="translate(${x} ${y}) rotate(17)"><circle r="15" fill="${i===2?'#C85832':'#115e50'}" stroke="white" stroke-width="3"/><text y="5" fill="white" text-anchor="middle" font-size="14" font-weight="700">${i+1}</text></g>`).join('')}
        <g transform="translate(209 275)"><circle r="31" fill="#198aaa" opacity=".18"/><circle r="20" fill="#287cc5" stroke="white" stroke-width="3"/><path d="M11 0-8-9-4 0-8 9Z" fill="white"/></g>
      </g>
      <g font-size="12" font-weight="700" fill="var(--ink)" stroke="var(--paper)" stroke-width="4" paint-order="stroke">
        <text x="27" y="251">Bảo tàng Chăm</text><text x="186" y="316">Cầu Rồng</text><text x="218" y="125">Mỹ Khê</text><text x="40" y="426">Chợ Hàn</text>
      </g></svg>`;
  }

  // A miniature coastal print for the planning page.
  const coast = `<svg class="coast" viewBox="0 0 360 144" preserveAspectRatio="xMidYMid slice">
    <rect width="360" height="144" fill="#cce9e7"/><circle cx="258" cy="45" r="28" fill="#ffb579"/>
    <path fill="#f7fcf2" d="M35 38q9-10 17-7 15-23 33 1 16-2 23 6M286 53q11-10 17-6 13-22 31 0l12 6"/>
    <path fill="#85b8a9" d="M0 74 58 47 127 79 194 55 226 79 309 63 360 79v27H0"/>
    <path fill="#41897e" d="M0 79q40-32 90-8t80 14q43-24 87-7l103 12v11H0"/>
    <path fill="#65bdb9" d="M0 89h360v55H0z"/><path fill="#ffdfac" d="M360 91Q123 104 113 144h247"/>
    <path d="M360 91Q123 104 113 144M139 103h42m-123 12h61m-40 8h11m132-25h26" fill="none" stroke="#fff9de" stroke-width="3"/>
    <path fill="#14564f" d="M0 51q49 9 74 41l47 5-121 36M360 104q-69 4-97 40h97"/>
    <path fill="#fff9ea" d="M173 76v17h-12zm2-5v22h12z"/><path fill="#9e472c" d="M158 95h32l-7 4h-19"/>
    <g fill="none" stroke="#164d45" stroke-width="2"><path d="M151 34q6-1 9 4 1-6 8-7m12-7q4 0 6 3 2-5 6-5"/></g>
    ${[0,1].map(i=>`<g transform="translate(${i?335:32} ${i?142:117}) scale(${i?-.82:1} .92)" fill="#164f46"><path d="M-7 0Q9-53 2-72Q15-48 0 0"/><path d="M4-66q-28-27-49 6 30-13 49-6-34-2-33 34 13-24 33-34 32-5 44 21 4-35-44-21 19-23 40-18-26-16-40 18-3-31-35-25 24 5 35 25"/></g>`).join('')}
  </svg>`;


  const action=(text,key='arrow')=>`<div class="action">${text} ${icon(key)}</div>`;
  const chips=(items,selected=[0])=>`<div class="chips">${items.split('|').map((s,i)=>`<span class="${selected.includes(i)?'chosen':''}">${s}</span>`).join('')}</div>`;
  const heading=(title,right='')=>`<h3>${title}<small>${right}</small></h3>`;
  const badge=(key,i=0)=>`<i class="tone t${i%4}">${icon(key)}</i>`;
  const row=(key,title,sub='',right=icon('right'),tone=0)=>`<div class="row">${badge(key,tone)}<div><b>${title}</b><small>${sub}</small></div><strong>${right}</strong></div>`;
  const search=(s='Tìm địa điểm ở Đà Nẵng')=>`<div class="search">${icon('search')}${s}<i>${icon('sliders')}</i></div>`;
  const faces=`<div class="faces">${['An','Vy','Đạt','Mi'].map((s,i)=>`<i class="tone t${i}">${s}</i>`).join('')}</div>`;
  const trip=`<div class="trip"><div>${faces}<b>Đà Nẵng</b><span>14 – 16 thg 3, 2027 · 3 ngày 2 đêm</span></div></div>`;
  const stops=[
    ['07:30','Chợ Hàn','Ăn sáng · 45 phút','food'],
    ['08:30','Bảo tàng Chăm','Tham quan · 1 giờ','bag'],
    ['10:00','Biển Mỹ Khê','Tắm biển · 1 giờ 30','sun'],
    ['12:00','Mì Quảng Bà Mua','Ăn trưa · 1 giờ','food']
  ];
  const stop=i=>`<div class="stop"><time>${stops[i][0]}</time><em></em>${badge(stops[i][3],[1,3,2,0][i])}<div><b>${stops[i][1]}</b><small>${stops[i][2]}</small></div>${icon('more')}</div>`;
  const schedule=chips('14/3 · Ngày 1|15/3 · Ngày 2|16/3 · Ngày 3')+heading('Buổi sáng','3 điểm dừng')+[0,1,2].map(stop).join('')+heading('Buổi trưa')+stop(3);
  const hud=`<div class="hud"><i>${icon('pause')}</i><div><b>1,8 km <small>/ 4,6 km</small></b><div class="track"><span></span></div></div><b>1×</b></div>`;
  const route=`<div class="route"><div class="handle"></div><small>Điểm tiếp theo · 3/3</small>
    <h2>Biển Mỹ Khê ${badge('locate')}</h2><p>${icon('car')} 2,8 km <span>·</span> 12 phút <span>·</span> Đến lúc 10:00</p>${hud}</div>`;
  const wish=`<div class="wish">Mình muốn đi biển buổi sáng, ăn đặc sản địa phương và ghé vài quán cà phê ven sông.</div>`;
  const dates=row('calendar','14 – 16 tháng 3','3 ngày 2 đêm')+row('users','4 người lớn','Đi cùng bạn bè',icon('right'),2)+row('wallet','6.000.000 đ','Ngân sách cả nhóm',icon('right'),1);
  const categories=['Ăn uống','Lưu trú','Di chuyển','Vé tham quan'];
  const budget=`<div class="budget"><small>Đã chi trong chuyến đi</small><h2>3.000.000 đ</h2><div class="track"><span></span></div><div>Còn 3.000.000 đ <b>50%</b></div></div>`;
  const chart=`<div class="chart"><div class="ring"><b>50%</b><small>đã chi</small></div><div>${categories.map((c,i)=>`<p><i class="c${i}"></i>${c}<b>${[40,30,18,12][i]}%</b></p>`).join('')}</div></div>`;
  const expenses=row('food','Mì Quảng Bà Mua','12:00 · An trả','240.000 đ',1)+row('car','Xe đến Mỹ Khê','09:48 · Vy trả','85.000 đ',2)+row('bed','Khách sạn ven biển','07:00 · Đạt trả','900.000 đ');
  const vote=`<div class="vote"><small>Bình chọn đến 17:00</small><h3>Tối nay đi đâu?</h3>${['Cầu Rồng','Chợ đêm Sơn Trà','Biển Mỹ Khê'].map((s,i)=>`<div class="option" style="--votes:${[75,25,0][i]}%">${s} ${i?'':icon('check')}<b>${[3,1,0][i]}</b></div>`).join('')}<small>4/4 thành viên đã chọn</small></div>`;
  const members=['Minh An','Thảo Vy','Quốc Đạt','Hà Mi'].map((s,i)=>row('user',s,i?'Thành viên':'Trưởng nhóm',icon('more'),i)).join('');
  const profile=`<div class="person"><i>MA</i><h2>Minh An</h2><small>an@example.com</small></div>`;
  const tastes=heading('Sở thích')+chips('Ẩm thực|Biển|Văn hóa|Mua sắm',[0,1])+heading('Nhịp độ')+chips('Thư thả|Vừa phải|Năng động',[1]);
  const field=(title,value)=>heading(title)+`<div class="field">${value}</div>`;
  const summary=heading('Đà Nẵng',faces)+dates;
  const plans=heading('Gợi ý cho nhóm')+row('sun','Biển và phố','4 điểm · 4,6 km · 1.200.000 đ',icon('check'))+row('bag','Văn hóa ven sông','5 điểm · 7,2 km · 1.450.000 đ',icon('right'),1);
  const accounts=row('user','Chỉnh sửa hồ sơ')+row('phone','Thiết bị đăng nhập')+row('bag','Xuất dữ liệu')+row('logout','Đăng xuất')+row('alert','Xóa tài khoản','','',1);
  const screens=[];
  function add(f,title,body,cta,side,caption=title){
    screens.push({f,title,body,cta,side,caption});
  }
  add(0,'Bản đồ 3D',route,'',schedule,'Theo dõi lộ trình');
  add(1,'Lịch trình',trip+schedule,'',map());
  add(2,'Lập lịch AI',coast+heading('Bạn muốn đi đâu?')+wish+dates+chips('Thư thả|Vừa phải|Năng động',[1]),'Gợi ý lịch trình',trip+tastes);
  add(3,'Chi tiêu',budget+heading('Theo danh mục')+chart+heading('Hôm nay','14 tháng 3')+expenses,'Thêm khoản chi',trip+heading('Ngân sách')+dates);
  add(4,'Du lịch nhóm',heading('Đà Nẵng',faces)+coast+vote+row('chat','Trò chuyện','Vy vừa gửi điểm hẹn')+row('users','4 thành viên'),'Mời bạn bè',members+row('wallet','Quỹ chung'));
  add(5,'Hồ sơ',profile+tastes+row('users','Nhóm của tôi')+row('heart','Địa điểm đã lưu')+row('user','Cài đặt tài khoản'),'Chỉnh sửa hồ sơ',accounts);
  add(0,'Tìm đường',search('Chợ Hàn')+search('Biển Mỹ Khê')+chips('Ô tô|Xe máy|Đi bộ')+heading('Qua Cầu Rồng')+row('car','4,6 km · 18 phút','Qua Bảo tàng Chăm')+row('locate','Vị trí hiện tại','GPS đang bật'),'Xem lộ trình',map());
  add(1,'Chuyến đi của tôi',chips('Sắp tới|Đã đi|Đã lưu')+trip+heading('Lịch đã lưu')+row('calendar','Biển và phố','14 tháng 3 · 4 điểm')+row('calendar','Một vòng Sơn Trà','15 tháng 3 · 3 điểm'),'Tạo chuyến đi',schedule);
  add(2,'So sánh lịch',plans+heading('Biển và phố','Ngày 1')+[0,1,2,3].map(stop).join(''),'Xem tuyến trước khi chọn',map());
  add(3,'Thêm khoản chi',field('Số tiền','240.000 đ')+field('Nội dung','Mì Quảng Bà Mua')+heading('Danh mục')+chips('Ăn uống|Lưu trú|Di chuyển')+row('user','Minh An','Người trả')+row('users','Chia đều cho 4 người','60.000 đ mỗi người',faces),'Lưu khoản chi',budget+expenses);
  add(4,'Thành viên',members+heading('Mời vào nhóm')+row('link','Sao chép liên kết','Có thể thu hồi bất cứ lúc nào')+row('plus','Thêm khách','Không cần tài khoản'),'Quản lý lời mời',trip+vote);
  add(5,'Đăng nhập',coast+field('Email','an@example.com')+field('Mật khẩu','••••••••')+heading('Quên mật khẩu?')+row('user','Tiếp tục với Google')+row('plus','Tạo tài khoản')+row('map','Xem chuyến đi mẫu'),'Đăng nhập',trip+schedule);
  add(0,'Chi tiết địa điểm',coast+heading('Biển Mỹ Khê',icon('heart'))+row('pin','Võ Nguyên Giáp','Sơn Trà, Đà Nẵng')+row('clock','Dự kiến 10:00 – 11:30','1 giờ 30 phút')+row('wallet','Miễn phí')+row('locate','Chỉ đường','2,8 km từ vị trí hiện tại'),'Thêm vào lịch',map());
  add(1,'Tạo chuyến đi',field('Tên chuyến đi','Ba ngày bên biển')+field('Khu vực','Đà Nẵng')+dates+chips('Cá nhân|Đi nhóm',[1]),'Tạo chuyến đi',coast+summary);
  add(2,'Kiểm tra yêu cầu',wish+heading('Ưu tiên của bạn')+chips('Biển|Ẩm thực|Cà phê',[0,1,2])+row('clock','Đi biển buổi sáng','Yêu cầu bắt buộc')+row('car','Di chuyển bằng ô tô')+row('pin','Điểm đầu · Chợ Hàn')+row('plus','Thêm điểm phải ghé'),'Tìm lịch phù hợp',summary);
  add(3,'Quỹ chung',budget+heading('Đóng góp')+members+row('wallet','Đối soát sau chuyến đi'),'Ghi nhận đóng góp',expenses+chart);
  add(4,'Trò chuyện',heading('Đà Nẵng',faces)+`<div class="chat">Vy · 09:35<p>Hẹn nhau ở lối xuống biển nhé!</p>${row('pin','Biển Mỹ Khê','10:00 · Xem bản đồ')}<p>Mình tới trong 12 phút nữa.</p>Đạt · 09:40<p>Mình đang ở bên kia cầu.</p></div>`+field('Tin nhắn','Nhập tin nhắn…'),'Gửi điểm hẹn',map());
  add(5,'Cài đặt tài khoản',profile+accounts,'',tastes);
  add(0,'Xem trước tuyến',heading('Thứ tự điểm dừng')+`<p>Chưa có đường đi thực tế. Các điểm dưới đây được xếp theo giờ dự kiến.</p>`+[0,1,2,3].map(stop).join(''),'Dùng lịch này',trip+summary);
  add(1,'Sửa điểm dừng',field('Điểm đến','Biển Mỹ Khê')+row('clock','10:00 – 11:30','Thời gian dự kiến')+row('calendar','Chuyển sang ngày khác')+row('check','Đánh dấu đã ghé')+row('minus','Bỏ khỏi lịch'),'Lưu thay đổi',schedule);
  add(2,'Lập lại lịch',heading('Giữ nguyên các điểm đã đi')+stop(0)+stop(1)+field('Bắt đầu lại từ','Bảo tàng Chăm')+field('Giờ xuất phát','10:15')+row('wallet','3.000.000 đ','Ngân sách còn lại'),'Sắp xếp lại phần còn lại',map());
  add(3,'Đối soát',heading('Cần hoàn trả')+row('user','Vy trả An','Chưa thanh toán','60.000 đ')+row('user','Mi trả Đạt','Chưa thanh toán','225.000 đ',2)+heading('Đã hoàn trả')+row('check','Đạt đã trả An','14 tháng 3','60.000 đ'),'Ghi nhận hoàn trả',budget+chart);
  add(4,'Chốt lịch nhóm',plans+heading('Phiếu cho Biển và phố',faces)+row('check','3/4 thành viên đồng ý')+row('chat','Xem thảo luận')+row('map','Xem tuyến chung')+row('plus','Đề xuất địa điểm'),'Chốt lịch với vai trò trưởng nhóm',schedule);
  add(5,'Tạo tài khoản',field('Tên hiển thị','Minh An')+field('Email','an@example.com')+field('Mật khẩu','••••••••••')+`<p>Bạn sẽ nhận mã xác minh qua email.</p>`,'Gửi mã xác minh',coast+tastes);
  add(5,'Khôi phục mật khẩu',field('Email','an@example.com')+field('Mã xác minh','–  –  –  –  –  –')+field('Mật khẩu mới','••••••••••')+heading('Gửi lại mã'),'Đặt lại mật khẩu',coast);


  const status=`<div class="status">9:41<svg viewBox="0 0 68 16" fill="currentColor"><path d="M0 13V9h3v4zm5 0V7h3v6zm5 0V4h3v9zm5 0V1h3v12zM22 5q9-8 18 0l-2 2q-7-6-14 0zm3 3q6-5 12 0l-2 2q-4-3-8 0zm3 3q3-3 6 0l-3 3z"/><rect x="44" y="2" width="21" height="11" rx="3" stroke="currentColor" fill="none"/><rect x="46" y="4" width="17" height="7" rx="1"/><path d="M67 6v4h1V6z"/></svg></div>`;
  function frame(s,desktop){
    const navigation=features.map((title,i)=>`<div class="${i===s.f?'active':''}">${icon(symbols[i])}${title}</div>`).join('');
    const main=s===screens[0]?`<div class="map">${map()}${search()}<div class="layers">${badge('kit')}${badge('locate')}</div></div>${route}`:
      `<div class="page-title">${icon('left')}${s.title}${icon('more')}</div><div class="content">${s.body}</div>${s.cta?action(s.cta,[3,4].includes(s.f)?'plus':s.f===2?'sparkle':'arrow'):''}`;
    if(!desktop) return `<div class="phone">${status}${main}<footer>${navigation}</footer></div>`;
    const isMap=s.side.startsWith('<svg class="city');
    return `<div class="desktop"><aside><strong class="brand">${$('.brand').innerHTML}</strong>${navigation}</aside>
      <section>${main}</section><article class="${isMap?'pan':''}">${s.side}</article></div>`;
  }

  const kit=[
    ['Buttons',action('Tạo chuyến đi','plus')+`<div class="outline">Xem lộ trình</div>`,'Chọn ngày để tiếp tục','Đang tạo chuyến đi','Chưa tạo được chuyến đi'],
    ['Search & Chips',search()+chips('Tất cả|Ăn uống|Bãi biển'),'Không tìm thấy địa điểm','Đang tìm quanh đây','Không thể tìm địa điểm'],
    ['Trip Card',trip,'Chưa có chuyến đi','Đang tải chuyến đi','Không tải được chuyến đi'],
    ['Stop Row',stop(2),'Chưa có điểm dừng','Đang tải điểm dừng','Không tải được điểm dừng'],
    ['Route Playback HUD',hud,'Chọn tuyến để phát','Đang tìm đường','Chưa có đường đi thực tế'],
    ['Expense Bar',budget,'Chưa ghi khoản chi nào','Đang tính tổng','Chưa đồng bộ chi tiêu'],
    ['Group Vote Card',vote,'Chưa có cuộc bình chọn','Đang kiểm phiếu','Chưa gửi được phiếu'],
  ];
  const states=['Default','Hover','Empty','Loading','Error'];
  function kitSample(i,mode,normal,message){
    if(mode<2)return normal;
    const mark=icon(['','','plus','refresh','alert'][mode]);
    const retry=mode===4?'<b>Thử lại</b>':'';
    const note=`<div class="message">${mark}${message}${retry}</div>`;
    return [
      `<div class="action">${mark}${message}</div>${retry}`,
      search('Mỹ Khê')+note,
      `<div class="trip blank">${note}</div>`,
      `<div class="stop"><time>– – : – –</time><em></em>${note}</div>`,
      `<div class="hud"><i>${mark}</i><div>${message}<div class="track"></div></div>${retry}</div>`,
      `<div class="budget"><small>Đã chi</small><h2>${mode===2?'0':'—'} đ</h2><div class="track"></div>${note}</div>`,
      heading('Bình chọn nhóm')+(mode===3?'<div class="option"></div><div class="option"></div>':'')+note
    ][i];
  }
  const query=new URLSearchParams(location.search);
  const valid=(k,choices)=>choices.includes(query.get(k))?query.get(k):choices[0];
  const state={
    view:valid('view',['screens','components']),theme:valid('theme',['light','dark']),
    device:valid('device',['both','mobile','desktop']),filter:valid('filter',['all',...features.map((_,i)=>String(i))]),
    mode:valid('mode',states),zoom:100,
  };
  const btn=(key,value,label,title='')=>`<button data-key="${key}" data-value="${value}" ${title?`aria-label="${title}" title="${title}"`:''} ${key in state?`aria-pressed="${state[key]===String(value)}"`:''}>${label}</button>`;
  const numbered=(f)=>`<i class="tag">F${f+1}</i>`;
  let boards=[],current,trigger;
  const dialog=$('dialog');
  function draw(){
    for(const k in state) if(k!=='zoom') query.set(k,state[k]);
    history.replaceState(null,'','?'+query);
    document.documentElement.dataset.theme=state.theme;
    const library=state.view==='components';
    $('#views').innerHTML=btn('view','screens',icon('grid')+'All Screens')+btn('view','components',icon('kit')+'Component Kit');
    $('#theme').innerHTML=btn('theme','light',icon('sun'),'Light')+btn('theme','dark',icon('moon'),'Dark');
    $('#devices').hidden=$('#zoom').hidden=library;
    $('#filters').innerHTML=library?states.map(s=>btn('mode',s,s)).join(''):
      btn('filter','all','Tất cả')+features.map((t,i)=>btn('filter',i,icon(symbols[i])+t)).join('');
    $('#devices').innerHTML=btn('device','both',icon('grid'),'Cả hai')+btn('device','mobile',icon('phone'),'Mobile 390 × 844')+btn('device','desktop',icon('desktop'),'Desktop 1280 × 844');
    $('#zoom').innerHTML=btn('step',-1,icon('minus'),'Thu nhỏ')+btn('step',0,state.zoom+'%','Đặt lại tỷ lệ')+btn('step',1,icon('plus'),'Phóng to');
    const main=$('main');
    if(library){
      main.innerHTML=`<div class="samples">${kit.map(([name,normal,...messages],i)=>{
        const mode=states.indexOf(state.mode);
        const sample=kitSample(i,mode,normal,messages[mode-2]);
        return `<section><h3><small>0${i+1}</small>${name}</h3><div class="sample ${state.mode}"><div>${sample}</div></div></section>`;
      }).join('')}<section><h3>Bảng màu · Be Vietnam Pro</h3><div class="swatches">${['accent','soft','ink','paper','water','error'].map(k=>`<span><i style="background:var(--${k})"></i>${getComputedStyle(document.documentElement).getPropertyValue('--'+k)}</span>`).join('')}</div></section></div>`;
      return;
    }
    boards=[];
    main.innerHTML=['mobile','desktop'].filter(d=>state.device==='both'||d===state.device).map(d=>{
      const wide=d==='desktop';
      return `<div class="group">${icon(wide?'desktop':'phone')}${wide?'Desktop':'Mobile'} <span>${wide?1280:390} × 844</span></div><div class="grid ${d}">${screens.filter(s=>state.filter==='all'||s.f===Number(state.filter)).map(s=>{
        const id=boards.push([s,wide])-1;
        return `<div class="board"><div class="label">${numbered(s.f)}${s.title}${icon('expand')}</div>
          <div class="frame" inert>${frame(s,wide)}</div>${btn('open',id,'','Phóng to '+s.title+' '+d)}</div>`;
      }).join('')}</div>`;
    }).join('');
    size();
  }

  function size(){
    document.querySelectorAll('.grid').forEach(g=>{
      const wide=g.classList.contains('desktop'),w=g.clientWidth,gap=w<650?20:32;
      const cols=Math.max(1,Math.round((w+gap)/((wide?620:316)*state.zoom/100+gap)));
      const scale=Math.min((w-1-(cols-1)*gap)/cols/(wide?1280:390),state.zoom/100);
      g.style.gridTemplateColumns=`repeat(${cols},var(--w))`;
      g.style.setProperty('--scale',scale);
      g.style.setProperty('--w',(wide?1280:390)*scale+'px');
      g.style.setProperty('--gap',gap+'px');
    });
    if(dialog.open){
      const w=boards[current][1]?1280:390;
      const ratio=fullSize?1:Math.min(1,($('#stage').clientWidth-25)/w);
      $('#stage').style.setProperty('--scale',ratio);
      $('#stage').style.setProperty('--w',ratio*w+'px');
    }
  }
  let fullSize=false,noteKey;
  const notes=new Map();
  $('#note').oninput=e=>notes.set(noteKey,e.target.value);
  function review(id){
    fullSize=false;
    current=(id+boards.length)%boards.length;
    const [s,wide]=boards[current];
    $('#name').innerHTML=numbered(s.f)+s.caption+' · '+(wide?'Desktop':'Mobile');
    noteKey='F'+(s.f+1)+' · '+s.title+' · '+(wide?'Desktop':'Mobile')+' · '+state.theme;
    $('#note').value=notes.get(noteKey)||'';
    $('#notes button').textContent='Sao chép';
    $('#review').innerHTML=btn('actual',1,icon('expand'),'Kích thước gốc / Vừa khung')+btn('next',-1,icon('left'),'Trước')+(current+1)+' / '+boards.length+btn('next',1,icon('right'),'Sau')+btn('close',0,icon('close'),'Đóng');
    $('#stage').innerHTML=`<div class="frame">${frame(s,wide)}</div>`;
    if(!dialog.open) dialog.showModal();
    size();
    $('#stage').scrollTop=0;
  }
  document.addEventListener('click',async e=>{
    if(e.target===dialog)return dialog.close();
    const button=e.target.closest('button');
    if(!button) return;
    const {key,value}=button.dataset;
    if(key==='copy'){
      const text=noteKey+' — '+$('#note').value;
      try{
        await navigator.clipboard.writeText(text);
        button.textContent='Đã chép';
      }catch{
        $('#note').select();
        button.textContent='Ctrl + C';
      }
      return;
    }
    if(key==='open'){trigger=button;return review(+value);}
    if(key==='close')return dialog.close();
    if(key==='actual'){fullSize=!fullSize;size();return;}
    if(key==='next')return review(current+Number(value));
    if(key==='step') state.zoom=value==='0'?100:Math.min(180,Math.max(60,state.zoom+20*value));
    else state[key]=value;
    draw();
    document.querySelector(`[data-key="${key}"][data-value="${value}"]`)?.focus({preventScroll:true});
    window.scrollTo(0,0);
  });
  dialog.addEventListener('close',()=>trigger?.focus({preventScroll:true}));
  dialog.addEventListener('keydown',e=>{
    if(e.target===$('#note'))return;
    if(['ArrowLeft','ArrowRight'].includes(e.key))review(current+(e.key==='ArrowLeft'?-1:1));
  });
  window.addEventListener('resize',size);
  draw();
})();
