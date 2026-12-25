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

  const map=()=>'<div class="map-print"><small>© OpenStreetMap contributors</small></div>';
  const coast='<div class="coast"></div>';
  const action=(text,key='arrow')=>`<div class="action">${text} ${icon(key)}</div>`;
  const chips=(items,selected=[0])=>`<div class="chips">${items.split('|').map((s,i)=>`<span class="${selected.includes(i)?'chosen':''}">${s}</span>`).join('')}</div>`;
  const heading=(title,right='')=>`<h3>${title}<small>${right}</small></h3>`;
  const badge=(key,i=0)=>`<i class="tone t${i%4}">${icon(key)}</i>`;
  const row=(key,title,sub='',right=icon('right'),tone=0)=>`<div class="row">${badge(key,tone)}<div><b>${title}</b><small>${sub}</small></div><strong>${right}</strong></div>`;
  const search=(s='Tìm địa điểm ở Đà Nẵng')=>`<div class="search">${icon('search')}${s}<i>${icon('sliders')}</i></div>`;
  const faces=`<div class="faces">${['An','Vy','Đạt','Mi'].map((s,i)=>`<i class="tone t${i}">${s}</i>`).join('')}</div>`;
  const trip=`<div class="trip"><div>${faces}<b>Đà Nẵng</b><span>14 – 16 thg 3, 2027 · 3 ngày 2 đêm</span></div></div>`;
  const stops=[
    ['07:30','Chợ Hàn','Ăn sáng · 40 phút','food'],
    ['08:20','Nhà thờ Chính tòa','Tham quan · 25 phút','pin'],
    ['09:00','Bảo tàng Chăm','Tham quan · 1 giờ','bag'],
    ['10:15','Cầu Rồng','Chụp ảnh · 15 phút','map'],
    ['10:45','Biển Mỹ Khê','Tắm biển · 1 giờ','sun']
  ];
  const stop=i=>`<div class="stop"><time>${stops[i][0]}</time><em>${i+1}</em><div><b>${stops[i][1]}</b><small>${stops[i][2]}</small></div>${icon('more')}</div>`;
  const schedule=`<div class="days"><b>14/3 <span>Chủ nhật</span></b><b>15/3 <span>Thứ hai</span></b><b>16/3 <span>Thứ ba</span></b></div>`+
    heading('Buổi sáng','5 điểm dừng')+stops.map((_,i)=>stop(i)).join('');
  const hud=`<div class="hud forest-hud">${icon('left')}<b>Phát thứ tự điểm</b><div></div>${icon('right')}</div>`;
  function liveMap(wide,preview){
    const src=`mvp3/map.html?tone=${state.tone}&theme=${state.theme}${wide?'':'&dock=1'}`;
    return `<iframe title="Bản đồ tương tác Đà Nẵng" src="${src}" loading="${preview?'lazy':'eager'}"></iframe>`;
  }
  const wish=`<div class="wish">Nhóm mình có 4 người. Muốn ăn sáng ở Chợ Hàn, ghé bảo tàng, rồi tắm biển trước bữa trưa.<div>${icon('sliders')} Chỉnh yêu cầu</div></div>`;
  const dates=row('calendar','14 – 16 tháng 3','3 ngày 2 đêm')+row('users','4 người lớn','Đi cùng bạn bè',icon('right'),2)+row('wallet','6.000.000 đ','Ngân sách cả nhóm',icon('right'),1);
  const categories=['Ăn uống','Lưu trú','Di chuyển','Vé tham quan'];
  const amounts=['1.200.000','900.000','540.000','360.000'];
  const budget=`<div class="budget"><small>Đã chi · 4 người</small><h2>3.000.000 <span>đ</span></h2>
    <div class="track"><span></span></div><div>Còn 3.000.000 đ <b>50%</b></div></div>`;
  const chart=`<div class="breakdown">${categories.map((c,i)=>`<div><i class="c${i}"></i>${c}<span>${[40,30,18,12][i]}%</span><b>${amounts[i]} đ</b></div>`).join('')}</div>`;
  const expenses=row('food','Mì Quảng Bà Mua','12:00 · An trả','240.000 đ',1)+row('car','Xe đến Mỹ Khê','10:35 · Vy trả','85.000 đ',2)+row('bed','Khách sạn ven biển','07:00 · Đạt trả','900.000 đ');
  const vote=`<div class="vote"><small>Bình chọn đến 17:00</small><h3>Tối nay đi đâu?</h3>${['Cầu Rồng','Chợ đêm Sơn Trà','Biển Mỹ Khê'].map((s,i)=>`<div class="option" style="--votes:${[75,25,0][i]}%">${s} ${i?'':icon('check')}<b>${[3,1,0][i]}</b></div>`).join('')}<small>4/4 thành viên đã chọn</small></div>`;
  const members=['Minh An','Thảo Vy','Quốc Đạt','Hà Mi'].map((s,i)=>row('user',s,i?'Thành viên':'Trưởng nhóm',icon('more'),i)).join('');
  const profile=`<div class="person"><i>MA</i><h2>Minh An</h2><small>an@example.com</small></div>`;
  const tastes=heading('Sở thích')+chips('Ẩm thực|Biển|Văn hóa|Mua sắm',[0,1])+heading('Nhịp độ')+chips('Thư thả|Vừa phải|Năng động',[1]);
  const field=(title,value)=>heading(title)+`<div class="field">${value}</div>`;
  const summary=heading('Đà Nẵng',faces)+dates;
  const plans=heading('Gợi ý cho nhóm')+row('sun','Biển và phố','5 điểm · dự kiến · 1.200.000 đ',icon('check'))+row('bag','Văn hóa ven sông','5 điểm · 7,2 km · 1.450.000 đ',icon('right'),1);
  const accounts=row('user','Chỉnh sửa hồ sơ')+row('phone','Thiết bị đăng nhập')+row('bag','Xuất dữ liệu')+row('logout','Đăng xuất')+row('alert','Xóa tài khoản','','',1);
  const screens=[];
  function add(f,title,body,cta,side,caption=title){
    screens.push({f,title,body,cta,side,caption});
  }
  add(0,'Bản đồ 3D','','',schedule,'Bản đồ 3D');
  add(1,'Lịch trình',trip+schedule,'',map());
  add(2,'Lập lịch AI',`<div class="steps"><i></i><i></i><i></i></div><h2>Bạn muốn đi đâu<br>ở Đà Nẵng?</h2>`+wish+dates+heading('Nhịp độ')+chips('Thư thả|Vừa phải|Năng động',[1]),'Kiểm tra yêu cầu',trip+tastes);
  add(3,'Chi tiêu',budget+heading('Theo danh mục','6.000.000 đ dự chi')+chart+heading('Gần đây','14 tháng 3')+expenses,'Thêm khoản chi',trip+heading('Ngân sách')+dates);
  add(4,'Du lịch nhóm',trip+vote+row('chat','Trò chuyện','Vy vừa gửi điểm hẹn')+row('users','4 thành viên'),'Mời bạn bè',members+row('wallet','Quỹ chung'));
  add(5,'Hồ sơ',profile+tastes+row('users','Nhóm của tôi')+row('heart','Địa điểm đã lưu')+row('user','Cài đặt tài khoản'),'Chỉnh sửa hồ sơ',accounts);
  add(0,'Tìm đường',search('Chợ Hàn')+search('Biển Mỹ Khê')+chips('Ô tô|Xe máy|Đi bộ')+heading('Qua Cầu Rồng')+row('car','Xem thứ tự điểm','Qua Bảo tàng Chăm')+row('locate','Vị trí hiện tại','GPS chưa bật'),'Xem lộ trình',map());
  const showcase=`<div class="trip" style="height:210px;cursor:pointer" data-dest="0"><div style="display:flex;flex-direction:column;justify-content:space-between;height:100%"><div style="display:flex;justify-content:space-between;align-items:center"><span style="background:rgba(8,30,43,.45);color:#fff;padding:4px 10px;border-radius:99px;font-size:11px;font-weight:600">Hòa Vang · 18–24°C</span><span style="background:rgba(255,255,255,.92);color:#102c3a;padding:4px 10px;border-radius:99px;font-size:11px;font-weight:700">Bản đồ 3D</span></div><div><b style="font-size:22px">Sun World Bà Nà Hills</b><span>Cầu Vàng giữa biển mây và khí hậu mát dịu quanh năm.</span></div></div></div>`;
  add(1,'Chuyến đi của tôi',chips('Tất cả|Sắp tới|Đã đi')+showcase+heading('Lịch đã lưu','2 lịch')+row('calendar','Biển và phố','14 tháng 3 · 5 điểm')+row('calendar','Một vòng Sơn Trà','15 tháng 3 · 3 điểm'),'Tạo chuyến đi',schedule);
  add(2,'So sánh lịch',plans+heading('Biển và phố','Ngày 1')+[0,1,2,3,4].map(stop).join(''),'Xem tuyến trước khi chọn',map());
  add(3,'Thêm khoản chi',field('Số tiền','240.000 đ')+field('Nội dung','Mì Quảng Bà Mua')+heading('Danh mục')+chips('Ăn uống|Lưu trú|Di chuyển')+row('user','Minh An','Người trả')+row('users','Chia đều cho 4 người','60.000 đ mỗi người',faces),'Lưu khoản chi',budget+expenses);
  add(4,'Thành viên',members+heading('Mời vào nhóm')+row('link','Sao chép liên kết','Có thể thu hồi bất cứ lúc nào')+row('plus','Thêm khách','Không cần tài khoản'),'Quản lý lời mời',trip+vote);
  add(5,'Đăng nhập','','','');
  add(0,'Chi tiết địa điểm',map()+heading('Chợ Hàn',icon('heart'))+row('pin','Đường Trần Phú','Hải Châu, Đà Nẵng')+row('clock','Dự kiến 07:30 – 08:10','40 phút')+row('locate','Chỉ đường','Chưa có vị trí GPS'),'Thêm vào lịch',map());
  add(1,'Tạo chuyến đi',field('Tên chuyến đi','Ba ngày bên biển')+field('Khu vực','Đà Nẵng')+dates+chips('Cá nhân|Đi nhóm',[1]),'Tạo chuyến đi',coast+summary);
  add(2,'Kiểm tra yêu cầu',wish+heading('Ưu tiên của bạn')+chips('Biển|Ẩm thực|Cà phê',[0,1,2])+row('clock','Đi biển buổi sáng','Yêu cầu bắt buộc')+row('car','Di chuyển bằng ô tô')+row('pin','Điểm đầu · Chợ Hàn')+row('plus','Thêm điểm phải ghé'),'Tìm lịch phù hợp',summary);
  add(3,'Quỹ chung',budget+heading('Đóng góp')+members+row('wallet','Đối soát sau chuyến đi'),'Ghi nhận đóng góp',expenses+chart);
  add(4,'Trò chuyện',heading('Đà Nẵng',faces)+`<div class="chat">Vy · 09:35<p>Hẹn nhau ở lối xuống biển nhé!</p>${row('pin','Biển Mỹ Khê','10:45 · Xem bản đồ')}<p>Mình tới trong 12 phút nữa.</p>Đạt · 09:40<p>Mình đang ở bên kia cầu.</p></div>`+field('Tin nhắn','Nhập tin nhắn…'),'Gửi điểm hẹn',map());
  add(5,'Cài đặt tài khoản',profile+accounts,'',tastes);
  add(0,'Xem trước tuyến',heading('Thứ tự điểm dừng')+`<p>Chưa có đường đi thực tế. Các điểm dưới đây được xếp theo giờ dự kiến.</p>`+[0,1,2,3,4].map(stop).join(''),'Dùng lịch này',trip+summary);
  add(1,'Sửa điểm dừng',field('Điểm đến','Biển Mỹ Khê')+row('clock','10:45 – 11:45','Thời gian dự kiến')+row('calendar','Chuyển sang ngày khác')+row('check','Đánh dấu đã ghé')+row('minus','Bỏ khỏi lịch'),'Lưu thay đổi',schedule);
  add(2,'Lập lại lịch',heading('Giữ nguyên các điểm đã đi')+stop(0)+stop(1)+field('Bắt đầu lại từ','Bảo tàng Chăm')+field('Giờ xuất phát','10:15')+row('wallet','3.000.000 đ','Ngân sách còn lại'),'Sắp xếp lại phần còn lại',map());
  add(3,'Đối soát',heading('Cần hoàn trả')+row('user','Vy trả An','Chưa thanh toán','60.000 đ')+row('user','Mi trả Đạt','Chưa thanh toán','225.000 đ',2)+heading('Đã hoàn trả')+row('check','Đạt đã trả An','14 tháng 3','60.000 đ'),'Ghi nhận hoàn trả',budget+chart);
  add(4,'Chốt lịch nhóm',plans+heading('Phiếu cho Biển và phố',faces)+row('check','3/4 thành viên đồng ý')+row('chat','Xem thảo luận')+row('map','Xem tuyến chung')+row('plus','Đề xuất địa điểm'),'Chốt lịch với vai trò trưởng nhóm',schedule);
  add(5,'Tạo tài khoản','','','');
  add(5,'Khôi phục mật khẩu','','','');


  add(0,'Chọn điểm trên bản đồ',search('Chợ Hàn')+map()+row('pin','Chợ Hàn','Hải Châu · Đà Nẵng')+row('map','Xem thứ tự các điểm'),'Đặt làm điểm đầu',schedule);
  add(1,'Lịch đã xác nhận',trip+schedule,'',map());
  add(2,'Đang lập lịch',coast+heading('Đang xếp 5 điểm dừng')+row('check','Đã kiểm tra giờ mở cửa')+row('refresh','Đang so sánh thời gian đi lại')+row('clock','Tiếp theo · Kiểm tra ngân sách'),'Hủy yêu cầu',summary);
  add(3,'Sửa khoản chi',field('Nội dung','Mì Quảng Bà Mua')+field('Số tiền','240.000 đ')+row('users','Chia đều cho 4 người', '60.000 đ mỗi người')+row('minus','Xóa khoản chi'),'Lưu thay đổi',budget+expenses);
  add(4,'Đề xuất của nhóm',row('pin','Cầu Rồng','Thảo Vy · 2 phiếu')+row('food','Chợ Hàn','Hà Mi · 4 phiếu')+search('Thêm địa điểm')+heading('Mong muốn của bạn')+wish,'Gửi đề xuất',members);
  add(5,'Chỉnh sửa hồ sơ',field('Tên hiển thị','Minh An')+tastes+heading('Khả năng đi bộ')+chips('Dưới 1 km|1 – 3 km|Trên 3 km',[1]),'Lưu hồ sơ',trip);
  add(5,'Xác minh email','','','');
  add(5,'Tiếp tục với Google','','','');
  add(5,'Chào mừng','','','');
  // Keep existing screen IDs stable for links across features.
  add(5,'Đặt lại mật khẩu','','','');
  const login=screens[11],register=screens[23],recovery=screens[24],verify=screens[31],google=screens[32],welcome=screens[33],reset=screens[34];
  add(5,'Chọn sở thích','','','');
  add(5,'Hồ sơ ban đầu','','','');
  const interests=screens[35],details=screens[36];
  const authScreens=[welcome,login,register,verify,recovery,reset,google,interests,details];
  const picked=new Set(['Biển','Thiên nhiên']);
  const rest=screens.filter(s=>!authScreens.includes(s));
  const accountFirst=[...authScreens,...rest];
  const canvasOrder=[...rest.slice(0,11),...authScreens,...rest.slice(11)];
  let googleOrigin=login, registerOrigin=welcome;
  const status=`<div class="status">9:41<svg viewBox="0 0 68 16" fill="currentColor"><path d="M0 13V9h3v4zm5 0V7h3v6zm5 0V4h3v9zm5 0V1h3v12zM22 5q9-8 18 0l-2 2q-7-6-14 0zm3 3q6-5 12 0l-2 2q-4-3-8 0zm3 3q3-3 6 0l-3 3z"/><rect x="44" y="2" width="21" height="11" rx="3" stroke="currentColor" fill="none"/><rect x="46" y="4" width="17" height="7" rx="1"/><path d="M67 6v4h1V6z"/></svg></div>`;
  function authFrame(desktop,screen){
    const entry=screen===welcome;
    const mark=`<div class="dt-mark"><svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#adf3d5" d="M2 10 22 2l-8 20-3-9Z"/></svg>Davel Trace</div>`;
    const art='<img alt="" src="../FE/assets/images/travel-kit.png">';
    const jump=(id,label,cls='')=>`<button type="button" data-auth="${id}" class="${cls}">${label}</button>`;
    const back=screen===verify?'':jump('back',icon('left')+'<span>Quay lại</span>','dt-back');
    const hero=`<div class="dt-hero">${mark}Lên lịch khám phá Đà Nẵng${art}</div>`;
    if(screen===interests || screen===details){
      const first=screen===interests;
      const choice=(name,asset)=>`<button type="button" data-auth="pick" aria-pressed="${picked.has(name)}" ${asset?`style="background-image:linear-gradient(transparent 25%,#00191ecc),url('../FE/assets/images/${asset.startsWith('interest-')?asset:'danang-'+asset}.jpg')"`:''}>${name}</button>`;
      const options=(label,items,index)=>`<b>${label}</b><div class="dt-tags">${items.split('|').map((name,i)=>`<button type="button" data-auth="single" aria-pressed="${index===i}">${name}</button>`).join('')}</div>`;
      return `<div class="${desktop?'desktop':'phone'} dt-auth dt-setup">
        ${desktop?hero:status}
        <form class="dt-form" autocomplete="off">
          <div class="dt-setup-bar">${first?mark:jump(35,icon('left')+' Davel Trace')}${jump(7,'Để sau')}</div>
          <div class="dt-meter ${first?'':'complete'}"></div>
          ${first?`<strong>Bạn thích khám phá gì?</strong><div>Chọn nhiều sở thích để gợi ý của Davel Trace hợp với bạn hơn.</div>
            <div class="dt-photos">${choice('Biển','my-khe')}${choice('Thiên nhiên','son-tra')}${choice('Văn hóa','marble-mountains')}${choice('Phố đêm','dragon-bridge')}${choice('Ẩm thực','interest-food')}${choice('Cà phê','interest-coffee')}${choice('Bảo tàng','interest-museum')}${choice('Mua sắm','interest-shopping')}</div>`:
            `<strong>Bạn thường đi thế nào?</strong><div>Davel Trace sẽ dùng các lựa chọn này khi gợi ý lịch trình.</div>
            <div class="dt-field">${icon('user')}<input maxlength="120" required aria-label="Tên bạn muốn được gọi" placeholder="Tên bạn muốn được gọi"></div>
            ${options('Bạn thường đi cùng ai?','Một mình|Cặp đôi|Gia đình|Nhóm bạn',0)}
            ${options('Nhịp độ','Thư thả|Vừa phải|Năng động',1)}
            ${options('Mức chi tiêu','Tiết kiệm|Vừa phải|Thoải mái',1)}`}
          <button type="submit" class="dt-main">${first?'Tiếp tục · '+picked.size+' đã chọn':'Lưu hồ sơ'}</button>
        </form></div>`;
    }
    const actions=`<div class="dt-start">${jump(23,'Tạo tài khoản','dt-main') }${jump(11,'Đăng nhập')}</div>`;
    const glyph=path=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" aria-hidden="true">${path}</svg>`;
    const mail=glyph('<rect x="2" y="5" width="20" height="14" rx="3"/><path d="m3 6 9 7 9-7"/>');
    const lock=glyph('<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3M12 14v3"/>');
    const key=glyph('<circle cx="7" cy="12" r="5"/><path d="M12 12h10m-2 0v4m-4-4v3"/>');
    const eye=`<button type="button" data-auth="eye" aria-label="Hiện mật khẩu">${glyph('<path d="M2 12Q12 -3 22 12Q12 27 2 12Z"/><circle cx="12" cy="12" r="3"/><path class="slash" d="M3 3 21 21"/>')}</button>`;
    const input=(label,type,symbol,attrs='')=>`<div class="dt-field">${symbol}<input aria-label="${label}" placeholder="${label}" type="${type}" required ${attrs}>${type==='password'?eye:''}</div>`;
    const email=input('Email','email',mail);
    const password=label=>input(label,'password',lock,'autocomplete="new-password"'+(screen===login?'':' minlength="10" maxlength="128"'));
    const title=(name,sub)=>`<strong>${name}</strong><div>${sub}</div>`;
    const submit=label=>`<button type="submit" class="dt-main">${label}</button>`;
    const googleButton=jump(32,icon('user')+'Tiếp tục bằng Google','dt-google');
    function fields(){
      switch(screen){
        case register:return `${title('Tạo tài khoản','Lưu lịch trình và cùng bạn bè lên kế hoạch cho chuyến đi.')}
          ${googleButton}<div class="dt-or">hoặc bằng email</div>
          ${email}${password('Mật khẩu')}<small>10–128 ký tự, có chữ và số.</small>${password('Nhập lại mật khẩu')}
          <label class="dt-check"><input type="checkbox" required>Tôi đồng ý với điều khoản sử dụng Davel Trace cho bản demo học tập.</label>
          ${submit('Tạo tài khoản')}`;
        case recovery:return `${title('Quên mật khẩu?','Nhập email đăng nhập để nhận mã đặt lại mật khẩu.')}
          ${email}${submit('Gửi mã')}${jump(11,'Quay lại đăng nhập','dt-link')}`;
        case reset:return `${title('Đặt lại mật khẩu','an@example.com')}
          <div>Kiểm tra email để lấy mã khôi phục.</div>
          ${input('Mã khôi phục','text',key)}${password('Mật khẩu mới')}<small>10–128 ký tự, có chữ và số.</small>
          ${submit('Đổi mật khẩu')}${jump(24,'Dùng email khác','dt-link')}`;
        case verify:return `${title('Xác nhận email','an@example.com')}
          <div>Nhập mã trong email của Davel Trace để xác nhận tài khoản.</div>
          ${input('Mã xác thực','text',key)}${submit('Xác thực')}
          ${jump('resend','Gửi lại mã xác thực','dt-link')}<output aria-live="polite"></output>`;
        case google:return `${title('Tiếp tục bằng Google','Đăng nhập bằng email Google của bạn.')}
          <div class="dt-identity">${icon('user')}<div><b>Tài khoản Google</b>Nếu đây là lần đầu, Davel Trace sẽ tạo tài khoản bằng email Google của bạn.</div></div>
          <div>Khi tiếp tục, bạn đồng ý với điều khoản sử dụng Davel Trace.</div>
          ${submit('Đồng ý và tiếp tục')}${jump('back','Quay lại','dt-link')}`;
        case login:return `${title('Chào bạn trở lại','Đăng nhập để mở lịch trình của bạn.')}
          ${email}${password('Mật khẩu')}${jump(24,'Quên mật khẩu?','dt-reset')}
          ${submit('Đăng nhập')}${googleButton}
          <div class="dt-foot">Chưa có tài khoản? ${jump(23,'Tạo tài khoản')}</div>`;
      }
    }
    const form=entry?'':`<form class="dt-form" autocomplete="off">${fields()}</form>`;
    const demo=jump(7,icon('map')+'Xem thử chuyến đi mẫu','dt-demo');
    return `<div class="${desktop?'desktop':'phone'} dt-auth ${entry?'dt-entry':''}">
      ${desktop?'':status}
      ${entry?demo:desktop?back:`<div class="dt-top">${back}${mark}${art}</div>`}
      ${entry||desktop?hero:''}
      ${entry?actions:form}
    </div>`;
  }
  function frame(s,desktop,preview=false){
    if(authScreens.includes(s))return authFrame(desktop,s);
    const navigation=[0,1,2,3,5].map(i=>`<div class="${i===s.f||(s.f===4&&i===1)?'active':''}" data-dest="${i}">${icon(i===2?(s===screens[0]?'sparkle':'plus'):symbols[i])}${['Bản đồ','Lịch trình','Lập lịch','Chi tiêu','','Hồ sơ'][i]}</div>`).join('');
    const page=screens.indexOf(s);
    const bar=`<div class="page-title">${page<6?'':icon('left')}${s.title}${page===1?faces:icon(page===2?'info':'more')}</div>`;
    const primary=page===0?`<div class="map">${liveMap(desktop,preview)}</div>`:
      `${bar}<div class="content">${s.body}</div>${s.cta?action(s.cta,page===3?'plus':'arrow'):''}`;
    if(!desktop)return `<div class="phone page-${page}">${status}${primary}<footer>${navigation}</footer></div>`;
    const pan=s.side.startsWith('<div class="map-print');
    return `<div class="desktop page-${page}"><aside><strong class="brand">${$('.brand').innerHTML}</strong>${navigation}<div data-dest="4">${icon('users')}Nhóm</div></aside>
      <section>${primary}</section><article class="${pan?'pan':''}">${s.side}</article></div>`;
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
    tone:valid('tone',['a','b']),mode:valid('mode',states),zoom:100,
  };
  if(query.has('tone'))state.theme=state.tone==='b'?'dark':'light';
  else state.tone=state.theme==='dark'?'b':'a';
  const btn=(key,value,label,title='')=>`<button data-key="${key}" data-value="${value}" ${title?`aria-label="${title}" title="${title}"`:''} ${key in state?`aria-pressed="${state[key]===String(value)}"`:''}>${label}</button>`;
  const numbered=(f)=>`<i class="tag">F${f+1}</i>`;
  let boards=[],current,trigger;
  const dialog=$('dialog');
  function draw(){
    for(const k in state) if(k!=='zoom') query.set(k,state[k]);
    history.replaceState(null,'','?'+query);
    document.documentElement.dataset.theme=state.theme;
    const library=state.view==='components';
    document.documentElement.dataset.tone=state.tone;
    $('#palette').innerHTML=btn('tone','a','Cát sáng')+btn('tone','b','Xanh vịnh');
    $('#live').href='mvp3/map.html?tone='+state.tone+'&theme='+state.theme;
    $('.map-tools').hidden=library;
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
      return `<div class="group">${icon(wide?'desktop':'phone')}${wide?'Desktop':'Mobile'} <span>${wide?1280:390} × 844</span></div><div class="grid ${d}">${(state.filter==='5'?accountFirst:canvasOrder).filter(s=>state.filter==='all'||s.f===Number(state.filter)).map(s=>{
        const id=boards.push([s,wide])-1;
        return `<div class="board"><div class="label">${numbered(s.f)}${s.title}${icon('expand')}</div>
          <div class="frame" inert>${frame(s,wide,true)}</div>${btn('open',id,'','Phóng to '+s.title+' '+d)}</div>`;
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
  function navigate(target){
    if(!target)return;
    const wide=boards[current][1];
    let index=boards.findIndex(([s,w])=>s===target && w===wide);
    if(index<0){
      // Keep the filtered canvas intact while following a cross-feature action.
      index=boards.push([target,wide])-1;
    }
    review(index);
  }
  function review(id){
    fullSize=false;
    current=(id+boards.length)%boards.length;
    const [s,wide]=boards[current];
    $('#name').innerHTML=numbered(s.f)+s.caption+' · '+(wide?'Desktop':'Mobile');
    noteKey='F'+(s.f+1)+' · '+s.title+' · '+(wide?'Desktop':'Mobile')+' · '+state.theme;
    if(authScreens.includes(s)&&s!==welcome)$('#name').append(' · Chỉ dùng dữ liệu mẫu');
    $('#note').value=notes.get(noteKey)||'';
    $('#notes button').textContent='Sao chép';
    $('#review').innerHTML=btn('actual',1,icon('expand'),'Kích thước gốc / Vừa khung')+btn('next',-1,icon('left'),'Trước')+(current+1)+' / '+boards.length+btn('next',1,icon('right'),'Sau')+btn('close',0,icon('close'),'Đóng');
    $('#stage').innerHTML=`<div class="frame">${frame(s,wide)}</div>`;
    const holder=$('#stage article .map-print') || $('#stage .map-print');
    if(holder){
      const live=document.createElement('iframe');
      live.title='Bản đồ tương tác Đà Nẵng';
      live.src='mvp3/map.html?tone='+state.tone+'&theme='+state.theme;
      if(holder.closest('article'))holder.replaceWith(live);
      else{holder.onclick=()=>window.open(live.src,'_blank','noopener');}
    }
    for(const node of document.querySelectorAll('#stage [data-dest],#stage .action,#stage .faces,#stage .option')){
      node.tabIndex=0;
      node.setAttribute('role','button');
      if(node.matches('.faces'))node.setAttribute('aria-label','Xem nhóm');
    }
    if(!dialog.open) dialog.showModal();
    size();
    $('#stage').scrollTop=0;
  }
  dialog.addEventListener('submit',e=>{
    if(!e.target.matches('.dt-form'))return;
    e.preventDefault();
    const screen=boards[current][0];
    const inputs=e.target.querySelectorAll('input');
    if(screen===register && inputs[1].value!==inputs[2].value){
      inputs[2].setCustomValidity('Hai mật khẩu chưa khớp.');
      inputs[2].reportValidity();
      return;
    }
    if(screen===register || screen===recovery){
      const address=inputs[0].value;
      navigate(screen===register?verify:reset);
      $('#stage .dt-form strong+div').textContent=address;
    }else if(screen===verify || screen===reset){
      navigate(login);
      $('#stage .dt-form strong+div').textContent=screen===verify?'Đã xác nhận email mẫu. Hãy đăng nhập.':'Đã đổi mật khẩu mẫu. Hãy đăng nhập lại.';
    }else if(screen===login || screen===google)navigate(interests);
    else navigate(screen===interests?details:screens[7]);
  });
  dialog.addEventListener('input',e=>{
    if(e.target.closest('.dt-form')){
      for(const field of e.target.form.querySelectorAll('input'))field.setCustomValidity('');
    }
  });
  document.addEventListener('click',async e=>{
    const auth=e.target.closest('#stage .dt-auth button');
    if(auth){
      const to=auth.dataset.auth;
      if(to==='pick'){
        const name=auth.textContent;
        if(!picked.delete(name))picked.add(name);
        auth.setAttribute('aria-pressed',String(picked.has(name)));
        $('#stage .dt-main').textContent=picked.size?'Tiếp tục · '+picked.size+' đã chọn':'Tiếp tục';
      }else if(to==='single'){
        for(const option of auth.parentElement.children)option.setAttribute('aria-pressed',String(option===auth));
      }else if(to==='eye'){
        const input=auth.previousElementSibling;
        const show=input.type==='password';
        input.type=show?'text':'password';
        auth.setAttribute('aria-label',show?'Ẩn mật khẩu':'Hiện mật khẩu');
      }else if(to==='resend'){
        $('#stage output').textContent='Đã mô phỏng gửi lại mã. Không có email thật được gửi.';
      }else if(to){
        const from=boards[current][0];
        if(to==='32')googleOrigin=from;
        if(to==='23')registerOrigin=from;
        const previous=from===google?googleOrigin:from===register?registerOrigin:from===reset?recovery:from===recovery?login:welcome;
        navigate(to==='back'?previous:screens[Number(to)]);
      }
      return;
    }
    if(e.target===dialog)return dialog.close();
    const option=e.target.closest('#stage .option,.sample.Default .option');
    if(option){
      for(const item of option.closest('.vote').querySelectorAll('.option')){
        const selected=item===option;
        const count=Number(item.querySelector('b').textContent)+(selected?1:0)-(item.querySelector('svg')?1:0);
        item.querySelector('svg')?.remove();
        item.querySelector('b').textContent=count;
        if(selected)item.querySelector('b').insertAdjacentHTML('beforebegin',icon('check'));
        item.style.setProperty('--votes',count*25+'%');
      }
      return;
    }
    const cta=e.target.closest('#stage .action');
    if(cta){
      const [screen]=boards[current];
      const flow={2:14,3:9,4:10,5:30,6:0,7:13,8:18,9:3,10:4,11:7,12:1,13:2,14:8,15:3,16:4,18:26,19:1,20:8,21:3,22:26,23:31,24:11,25:6,27:2,28:3,29:4,30:5,31:7,32:7};
      const target=screens[flow[screens.indexOf(screen)]];
      navigate(target);
      return;
    }
    const dest=e.target.closest('#stage [data-dest],#stage .faces');
    if(dest){
      const f=Number(dest.dataset.dest??4);
      navigate(screens[f]);
      return;
    }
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
    if(key==='open'){googleOrigin=login;registerOrigin=welcome;trigger=button;return review(+value);}
    if(key==='close')return dialog.close();
    if(key==='actual'){fullSize=!fullSize;size();return;}
    if(key==='next')return review(current+Number(value));
    if(key==='step') state.zoom=value==='0'?100:Math.min(180,Math.max(60,state.zoom+20*value));
    else if(key==='theme'||key==='tone'){
      state.theme=value==='b'||value==='dark'?'dark':'light';
      state.tone=state.theme==='dark'?'b':'a';
    }else state[key]=value;
    draw();
    document.querySelector(`[data-key="${key}"][data-value="${value}"]`)?.focus({preventScroll:true});
    window.scrollTo(0,0);
  });
  dialog.addEventListener('close',()=>{
    boards.length=document.querySelectorAll('.board').length;
    $('#stage').replaceChildren();
    trigger?.focus({preventScroll:true});
  });
  dialog.addEventListener('keydown',e=>{
    if(e.target.matches('input,textarea'))return;
    if(e.target.matches('[role=button]') && ['Enter',' '].includes(e.key)){
      e.preventDefault();
      e.target.click();
      return;
    }
    if(['ArrowLeft','ArrowRight'].includes(e.key))review(current+(e.key==='ArrowLeft'?-1:1));
  });
  window.addEventListener('resize',size);
  draw();
})();
