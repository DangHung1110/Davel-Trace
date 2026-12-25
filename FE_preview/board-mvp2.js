/* Davel-Trace MVP 2 — Forest Tactile board: View 1 (6 feats) + View 2 (component kit) */
(() => {
  "use strict";
  const svg = (p, s = 17, w = 1.9) =>
    `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
  const IC = {
    search: svg('<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>', 14, 2),
    map: svg('<polygon points="3 6 9 3 15 6 21 3 21 18 15 21 9 18 3 21"/><line x1="9" y1="3" x2="9" y2="18"/><line x1="15" y1="6" x2="15" y2="21"/>'),
    calendar: svg('<rect width="18" height="18" x="3" y="4" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/>'),
    wallet: svg('<path d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1"/><path d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4"/>'),
    user: svg('<circle cx="12" cy="8" r="4"/><path d="M20 21a8 8 0 0 0-16 0"/>'),
    sparkle: svg('<path d="M12 3l1.9 5.8L20 11l-6.1 2.2L12 19l-1.9-5.8L4 11l6.1-2.2z"/>', 18, 2),
    play: `<svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><polygon points="6 4 20 12 6 20 6 4"/></svg>`,
    locate: svg('<polygon points="3 11 22 2 13 21 11 13 3 11"/>', 15, 2),
    info: svg('<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>', 14, 2),
    more: svg('<circle cx="12" cy="12" r="1"/><circle cx="12" cy="5" r="1"/><circle cx="12" cy="19" r="1"/>', 15, 2),
    plus: svg('<path d="M12 5v14M5 12h14"/>', 14, 2.2),
    check: svg('<polyline points="20 6 9 17 4 12"/>', 13, 2.4),
    logout: svg('<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/>', 14, 2),
    alert: svg('<circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/>', 16, 2),
    refresh: svg('<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/>', 14, 2),
  };

  const bldg = (x, y, w, h) =>
    `<polygon points="${x},${y} ${x + w},${y - 4} ${x + w},${y + h - 4} ${x},${y + h}" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/><polygon points="${x},${y + h} ${x + w},${y + h - 4} ${x + w},${y + h + 8} ${x},${y + h + 12}" fill="var(--map-building-side)"/>`;

  function mapSVG() {
    const b = [[28,72,52,48],[108,58,40,64],[36,174,46,58],[106,184,40,56],[246,78,42,50],[248,176,40,54],[246,294,48,62],[318,284,34,64]];
    return `<svg viewBox="0 0 420 520" preserveAspectRatio="xMidYMid slice" style="width:100%;height:100%;display:block" role="img" aria-label="Bản đồ 3D Đà Nẵng">
      <rect width="420" height="520" fill="var(--map-ground)"/>
      <path d="M165 -10 C158 110,182 220,174 340 C168 420,152 470,148 530 L218 530 C222 470,232 420,236 340 C244 220,224 110,232 -10Z" fill="var(--map-water)"/>
      <path d="M365 -10 C355 150,372 320,360 530 L430 530 L430 -10Z" fill="var(--map-water)"/>
      <path d="M320 60 L358 60 L354 205 L322 198Z" fill="var(--map-park)"/>
      <path d="M24 310 L118 320 L110 385 L22 375Z" fill="var(--map-park)"/>
      <g stroke="var(--map-road)" stroke-width="9" stroke-linecap="round" fill="none"><path d="M-10 140 L430 150"/><path d="M-10 265 L430 258"/><path d="M-10 390 L430 402"/><path d="M90 -10 L105 530"/><path d="M295 -10 L310 530"/></g>
      <path d="M150 262 L252 260" stroke="var(--map-road-major)" stroke-width="14" stroke-linecap="round"/>
      <path d="M155 144 L245 146" stroke="var(--map-road-major)" stroke-width="11" stroke-linecap="round"/>
      ${b.map((x) => bldg(...x)).join("")}
      <path d="M332 152 L298 152 L298 260 L196 261 L130 261 L126 334" fill="none" stroke="var(--surface)" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="M332 152 L298 152 L298 260 L196 261 L130 261 L126 334" fill="none" stroke="var(--primary)" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
      <g font-family="Plus Jakarta Sans,Be Vietnam Pro,sans-serif" font-weight="700" font-size="11">
        <text x="196" y="196" text-anchor="middle" fill="var(--ink-subtle)">Sông Hàn</text>
        <text x="200" y="246" text-anchor="middle" fill="var(--poi-checkin)">Cầu Rồng</text>
        <text x="322" y="132" text-anchor="end" fill="var(--poi-beach)">Mỹ Khê</text>
        <text x="122" y="362" text-anchor="middle" fill="var(--poi-culture)">Bảo tàng Chăm</text>
      </g>
      <g font-family="JetBrains Mono,monospace" font-weight="700" font-size="11" text-anchor="middle">
        <circle cx="332" cy="152" r="12" fill="var(--poi-beach)" stroke="var(--border-tactile)" stroke-width="2"/><text x="332" y="156" fill="#fff">1</text>
        <circle cx="298" cy="212" r="12" fill="var(--poi-food)" stroke="var(--border-tactile)" stroke-width="2"/><text x="298" y="216" fill="#fff">2</text>
        <circle cx="204" cy="261" r="12" fill="var(--poi-checkin)" stroke="var(--border-tactile)" stroke-width="2"/><text x="204" y="265" fill="#fff">3</text>
        <circle cx="126" cy="334" r="12" fill="var(--poi-culture)" stroke="var(--border-tactile)" stroke-width="2"/><text x="126" y="338" fill="#fff">4</text>
      </g>
      <circle cx="256" cy="260" r="8" fill="var(--primary)" stroke="#fff" stroke-width="3"/></svg>`;
  }

  const nav = (active) => {
    const it = [["map", IC.map, "Bản đồ"], ["trips", IC.calendar, "Lịch trình"], ["plan", IC.sparkle, "Lập lịch AI", 1], ["expenses", IC.wallet, "Chi tiêu"], ["account", IC.user, "Tài khoản"]];
    return `<nav class="forest-nav" aria-label="Điều hướng chính">${it
      .map((i) => (i[3] ? `<span class="forest-fab" title="${i[2]}">${i[1]}</span>` : `<span class="forest-nav-item ${i[0] === active ? "is-active" : ""}" title="${i[2]}">${i[1]}</span>`))
      .join("")}</nav>`;
  };
  const phone = (content, active, floatStatus) => `<div class="phone-frame"><div class="phone-statusbar" style="${floatStatus ? "position:absolute;top:0;left:0;right:0" : "background:var(--surface)"}"><span>09:41</span><span>5G · 100%</span></div><div class="phone-body">${content}${nav(active)}</div><div class="home-indicator"></div></div>`;
  const dot = (c) => `<i class="poi-dot" style="background:var(--poi-${c})"></i>`;
  const stop = (n, name, time, cat, label, cost, desc, active) => `<div class="stop-row ${active ? "is-active" : ""}"><span class="stop-num">${n}</span><div style="flex:1"><div style="display:flex;justify-content:space-between"><h3 class="stop-title">${name}</h3><span class="mono" style="font-size:11.5px;font-weight:600">${cost}</span></div><div class="stop-meta"><span class="mono">${time}</span><span>${dot(cat)} ${label}</span></div>${desc ? `<p class="stop-desc">${desc}</p>` : ""}</div></div>`;
  const hud = (compact) => `<div class="hud-pill"><span class="hud-play">${IC.play} Phát tuyến</span><div style="flex:1;min-width:0"><div style="display:flex;justify-content:space-between;font-size:${compact ? 10.5 : 11}px;font-weight:600;margin-bottom:3px"><span>Mỹ Khê → Cầu Rồng</span><span class="mono" style="color:var(--ink-subtle)">42%</span></div><div class="progress-track"><div style="width:42%;background:var(--primary)"></div></div></div><span class="mono" style="font-size:11px;font-weight:700">1x</span></div>`;
  const tabs = (arr, pad = 18) => `<div style="display:flex;gap:${pad}px;padding:10px 18px 0;background:var(--surface);border-bottom:1px solid var(--border);font-size:13px;font-weight:700">${arr.map((t, i) => `<span style="${i === 0 ? "color:var(--primary);border-bottom:2.5px solid var(--primary)" : "color:var(--ink-subtle)"};padding-bottom:8px">${t}</span>`).join("")}</div>`;

  const ARTBOARDS = [
    { feat: "f1", device: "mobile", badge: "F1", title: "Bản đồ 3D & Lộ trình", dim: "Mobile 390×844",
      html: phone(`<div style="position:relative;flex:1;overflow:hidden">${mapSVG()}
        <div style="position:absolute;top:36px;left:12px;right:12px;display:flex;flex-direction:column;gap:8px">
          <div class="t-search">${IC.search}<span style="flex:1">Tìm điểm Đà Nẵng (Mỹ Khê, Cầu Rồng…)</span><span class="mono" style="font-size:10.5px;padding:2px 6px;border-radius:99px;background:var(--primary-soft);color:var(--primary);font-weight:700">GPS</span></div>
          <div class="t-chips"><span class="t-chip is-active">Tất cả</span><span class="t-chip">${dot("beach")}Biển</span><span class="t-chip">${dot("food")}Ẩm thực</span><span class="t-chip">${dot("checkin")}Check-in</span></div></div>
        <div style="position:absolute;right:12px;bottom:212px;display:flex;flex-direction:column;gap:8px">
          <div class="map-pill-group"><span class="map-pill-btn">${IC.info}</span><span class="map-pill-btn">3D</span></div>
          <div class="map-pill-group"><span class="map-pill-btn">${IC.refresh}</span><span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span></div></div>
        <div style="position:absolute;left:12px;right:12px;bottom:84px;display:flex;flex-direction:column;gap:8px">${hud()}
          <div class="trip-card" style="padding:10px 14px;display:flex;align-items:center;justify-content:space-between"><div><div style="font-family:var(--font-display);font-weight:800;font-size:13px">Ngày 1 · Biển Mỹ Khê &amp; Sông Hàn</div><div class="mono" style="font-size:11px;color:var(--ink-subtle);margin-top:2px">5 điểm dừng · 11,4 km · 530k</div></div><span style="font-size:11.5px;font-weight:700;color:var(--primary)">Mở danh sách</span></div></div></div>`, "map", true) },

    { feat: "f1", device: "desktop", badge: "F1", title: "Bản đồ 3D & Lịch trình (Desktop)", dim: "Desktop 1280×800",
      html: `<div class="desktop-frame"><div class="browser-chrome"><div class="chrome-dots"><i></i><i></i><i></i></div><span class="chrome-url">davel-trace.app / danang / map</span></div>
        <div style="flex:1;display:grid;grid-template-columns:300px 1fr;min-height:0">
          <div style="background:var(--surface);border-right:1.5px solid var(--border);display:flex;flex-direction:column;overflow:hidden">
            <div style="padding:14px 16px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between"><strong style="font-family:var(--font-display);font-size:15px;font-weight:800">Davel-Trace</strong><span class="t-chip" style="height:26px;font-size:11px">Tinh chỉnh</span></div>
            <div style="padding:12px 16px;background:var(--surface-muted);border-bottom:1px solid var(--border)"><div style="font-family:var(--font-display);font-weight:800;font-size:14px">Đà Nẵng 3 ngày: Biển &amp; Sông Hàn</div><div class="mono" style="display:flex;gap:12px;margin-top:6px;font-size:11.5px;color:var(--ink-muted)"><span>14 điểm</span><span>1,70 tr</span><span>28,4 km</span></div></div>
            ${tabs(["Ngày 1", "Ngày 2", "Ngày 3"], 14)}
            <div style="flex:1;overflow:hidden">${stop(1, "Bãi biển Mỹ Khê", "08:00", "beach", "Biển", "Miễn phí", "", 1)}${stop(2, "Hải sản Năm Đảnh", "12:30", "food", "Ẩm thực", "320k")}${stop(3, "Cầu Rồng · Bạch Đằng", "19:30", "checkin", "Check-in", "150k")}${stop(4, "Bảo tàng Điêu khắc Chăm", "15:30", "culture", "Văn hóa", "60k")}</div></div>
          <div style="position:relative;overflow:hidden">${mapSVG()}
            <div style="position:absolute;top:14px;left:14px;right:64px;display:flex;align-items:center;gap:8px"><div class="t-search" style="flex:1;max-width:290px;height:36px">${IC.search}<span>Tìm địa điểm Đà Nẵng…</span></div><span class="t-chip is-active">Tất cả</span><span class="t-chip">${dot("beach")}Biển</span><span class="t-chip">${dot("food")}Ẩm thực</span></div>
            <div style="position:absolute;top:14px;right:14px"><div class="map-pill-group"><span class="map-pill-btn">3D</span><span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span></div></div>
            <div style="position:absolute;bottom:16px;left:50%;transform:translateX(-50%);width:340px">${hud(1)}</div></div></div></div>` },

    { feat: "f2", device: "mobile", badge: "F2", title: "Chuyến đi & Lịch trình ngày", dim: "Mobile 390×844",
      html: phone(`<div class="screen-header"><div><h1 class="screen-h1">Đà Nẵng 3 ngày</h1><div class="screen-sub">12–14/06 · 2 người · Xe máy</div></div><span class="t-btn t-btn-outline" style="height:32px;padding:0 11px;font-size:12px">Đổi chuyến</span></div>
        <div class="screen-scroll">
          <div style="padding:12px 18px;background:var(--surface-muted);border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between;gap:8px"><div><div style="font-size:11px;color:var(--ink-subtle);font-weight:600">Điểm xuất phát (Khách sạn)</div><div style="font-size:13px;font-weight:700;margin-top:1px">Sala Danang Beach Hotel · Mỹ Khê</div></div><span style="font-size:11.5px;font-weight:700;color:var(--primary)">Đổi</span></div>
          ${tabs(["Ngày 1", "Ngày 2", "Ngày 3"])}
          <div class="section-bar"><span>Buổi sáng &amp; trưa</span><span class="mono">3 điểm · 8,6 km</span></div>
          ${stop(1, "Bãi biển Mỹ Khê", "08:00 – 09:45", "beach", "Biển", "Miễn phí", "Tắm biển sớm, cà phê dọc bờ cát Võ Nguyên Giáp.", 1)}
          ${stop(2, "Chùa Linh Ứng · Sơn Trà", "10:15 – 11:45", "culture", "Văn hóa", "Miễn phí", "Ngắm toàn cảnh vịnh Đà Nẵng từ bán đảo Sơn Trà.")}
          ${stop(3, "Hải sản Năm Đảnh", "12:30 – 14:00", "food", "Ẩm thực", "320k", "Ốc hương, hàu nướng mỡ hành và lẩu hải sản.")}
          <div style="padding:14px 18px;display:flex;gap:8px"><span class="t-btn t-btn-outline" style="flex:1;height:36px;font-size:12px">${IC.refresh} Tối ưu lại phần còn lại</span><span class="t-btn t-btn-primary" style="height:36px;padding:0 12px;font-size:12px">${IC.plus} Thêm</span></div></div>`, "trips") },

    { feat: "f3", device: "mobile", badge: "F3", title: "Lập lịch AI & So sánh phương án", dim: "Mobile 390×844",
      html: phone(`<div class="screen-header"><div><h1 class="screen-h1">Lập lịch thông minh</h1><div class="screen-sub">Xem trước lộ trình trước khi chấp nhận</div></div></div>
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:14px">
          <div class="trip-card" style="display:flex;flex-direction:column;gap:10px"><div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle)">Mong muốn của bạn</div><div style="font-size:13px;line-height:1.45">“Đi Đà Nẵng 3 ngày bằng xe máy, thích tắm biển sáng, ăn hải sản ngon và ngắm cầu Rồng tối. Ngân sách khoảng 4 triệu.”</div><div style="display:flex;flex-wrap:wrap;gap:6px"><span class="t-chip is-active" style="height:24px">3 ngày</span><span class="t-chip" style="height:24px">4,00 tr</span><span class="t-chip" style="height:24px">Xe máy</span><span class="t-chip" style="height:24px">Biển · Ẩm thực</span></div></div>
          <div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle);padding:0 2px">So sánh 2 phương án đề xuất</div>
          <div class="trip-card" style="border-color:var(--primary);background:var(--primary-soft)"><div style="display:flex;justify-content:space-between;align-items:center"><strong style="font-family:var(--font-display);font-size:14px">Phương án A · Nhịp thư thả</strong><span class="mono" style="font-size:11px;font-weight:700;padding:2px 8px;border-radius:99px;background:var(--primary);color:var(--primary-ink)">Khuyên dùng</span></div><div class="mono" style="display:flex;gap:12px;margin:8px 0;font-size:12px;font-weight:600"><span>12 điểm</span><span>·</span><span>24,2 km</span><span>·</span><span>3,45 tr</span></div><p style="margin:0 0 12px;font-size:12px;color:var(--ink-muted)">Gom cụm Mỹ Khê – Sơn Trà ngày 1, ít quay đầu, có khoảng nghỉ trưa 90 phút.</p><div style="display:flex;gap:8px"><span class="t-btn t-btn-outline" style="flex:1;height:34px;font-size:12px">Xem bản đồ</span><span class="t-btn t-btn-primary" style="flex:1;height:34px;font-size:12px">${IC.check} Chấp nhận</span></div></div>
          <div class="vote-card"><div style="display:flex;justify-content:space-between;align-items:center"><strong style="font-family:var(--font-display);font-size:14px">Phương án B · Khám phá sâu</strong><span class="mono" style="font-size:11px;color:var(--ink-subtle)">16 điểm</span></div><div class="mono" style="display:flex;gap:12px;font-size:12px;color:var(--ink-muted)"><span>38,5 km</span><span>·</span><span>3,90 tr</span></div><p style="margin:0;font-size:12px;color:var(--ink-muted)">Thêm Ngũ Hành Sơn và chùa Quan Âm, di chuyển dày hơn.</p></div></div>`, "plan") },

    { feat: "f4", device: "mobile", badge: "F4", title: "Quản lý chi tiêu chuyến đi", dim: "Mobile 390×844",
      html: phone(`<div class="screen-header"><div><h1 class="screen-h1">Chi tiêu · Đà Nẵng</h1><div class="screen-sub">Đã đồng bộ với chuyến đi hiện tại</div></div><span class="t-btn t-btn-primary" style="height:32px;padding:0 12px;font-size:12px">${IC.plus} Ghi chi</span></div>
        <div class="screen-scroll"><div style="padding:16px 18px;background:var(--surface);border-bottom:1px solid var(--border)">
          <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:12px"><div><div style="font-size:11px;color:var(--ink-subtle)">Ngân sách</div><div class="mono" style="font-size:15px;font-weight:700">4,00 tr</div></div><div><div style="font-size:11px;color:var(--ink-subtle)">Đã chi</div><div class="mono" style="font-size:15px;font-weight:700;color:var(--poi-food)">1,70 tr</div></div><div><div style="font-size:11px;color:var(--ink-subtle)">Còn lại</div><div class="mono" style="font-size:15px;font-weight:700;color:var(--primary)">2,30 tr</div></div></div>
          <div class="progress-track" style="height:8px;gap:2px"><div style="width:24%;background:var(--poi-food)"></div><div style="width:11%;background:var(--poi-checkin)"></div><div style="width:8%;background:var(--poi-culture)"></div></div>
          <div style="display:flex;gap:12px;margin-top:8px;font-size:11px;color:var(--ink-muted)"><span>${dot("food")} Ẩm thực 960k</span><span>${dot("checkin")} Di chuyển 440k</span><span>${dot("culture")} Vé 300k</span></div></div>
          <div class="section-bar"><span>Ngày 1 · 12/06</span><span class="mono">530.000đ</span></div>
          ${[["food", "Hải sản Năm Đảnh", "Ẩm thực", "13:40", "320.000đ"], ["checkin", "Thuê xe máy 2 ngày + xăng", "Di chuyển", "07:50", "150.000đ"], ["culture", "Vé Bảo tàng Điêu khắc Chăm", "Tham quan", "15:35", "60.000đ"]]
            .map((r) => `<div class="stop-row" style="align-items:center"><span class="poi-dot" style="width:10px;height:10px;background:var(--poi-${r[0]})"></span><div style="flex:1"><div class="stop-title">${r[1]}</div><div class="stop-meta"><span>${r[2]}</span><span>·</span><span class="mono">${r[3]}</span></div></div><span class="mono" style="font-weight:700;font-size:13px">${r[4]}</span><span style="color:var(--ink-subtle)">${IC.more}</span></div>`).join("")}</div>`, "expenses") },

    { feat: "f5", device: "mobile", badge: "F5", title: "Du lịch nhóm & Bình chọn", dim: "Mobile 390×844",
      html: phone(`<div class="screen-header"><div><h1 class="screen-h1">Team Đà Nẵng</h1><div class="screen-sub">4 thành viên · Quỹ chung 3,40 tr</div></div><div class="avatar-stack"><span class="avatar-dot">AN</span><span class="avatar-dot">MI</span><span class="avatar-dot">KH</span><span class="avatar-dot">VY</span></div></div>
        ${tabs(["Gợi ý &amp; Vote", "Quỹ nhóm", "Chat (3)"], 16)}
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:12px">
          <div class="vote-card" style="border-color:var(--border-tactile)"><div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px"><div><strong style="font-family:var(--font-display);font-size:14px">Hải sản Năm Đảnh · Sơn Trà</strong><div style="font-size:11.5px;color:var(--ink-subtle);margin-top:2px">Minh đề xuất cho trưa Ngày 1 · ~160k/người</div></div><span class="mono" style="font-size:11.5px;font-weight:700;color:var(--primary)">3/4</span></div><div class="progress-track"><div style="width:75%;background:var(--primary)"></div></div><div style="display:flex;justify-content:space-between;align-items:center"><span style="font-size:11.5px;color:var(--ink-muted)">An, Minh, Vy đã đồng ý</span><span class="t-btn t-btn-primary" style="height:28px;padding:0 11px;font-size:11.5px">${IC.check} Đã vote</span></div></div>
          <div class="vote-card"><div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px"><div><strong style="font-family:var(--font-display);font-size:14px">Chèo SUP bình minh Mân Thái</strong><div style="font-size:11.5px;color:var(--ink-subtle);margin-top:2px">Khánh đề xuất cho 05:30 Ngày 2 · ~200k/người</div></div><span class="mono" style="font-size:11.5px;font-weight:700;color:var(--ink-muted)">2/4</span></div><div class="progress-track"><div style="width:50%;background:var(--poi-checkin)"></div></div><div style="display:flex;justify-content:space-between;align-items:center"><span style="font-size:11.5px;color:var(--ink-muted)">Cần thêm 1 phiếu để chốt</span><span class="t-btn t-btn-outline" style="height:28px;padding:0 11px;font-size:11.5px">Bình chọn</span></div></div>
          <div class="trip-card" style="background:var(--surface-muted);display:flex;justify-content:space-between;align-items:center"><div><div style="font-size:11px;color:var(--ink-subtle);font-weight:600">Chia đều tạm tính</div><div class="mono" style="font-size:15px;font-weight:800;margin-top:2px">850.000đ / người</div></div><span style="font-size:12px;font-weight:700;color:var(--primary)">Xem quyết toán</span></div></div>`, "trips") },

    { feat: "f6", device: "mobile", badge: "F6", title: "Tài khoản & Hồ sơ gu du lịch", dim: "Mobile 390×844",
      html: phone(`<div class="screen-header"><div><h1 class="screen-h1">Tài khoản</h1><div class="screen-sub">Đăng nhập tách riêng với gu du lịch</div></div></div>
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:14px">
          <div class="trip-card" style="display:flex;flex-direction:column;gap:12px"><div style="display:flex;align-items:center;gap:12px"><span class="avatar-dot" style="width:42px;height:42px;font-size:14px;margin:0;border:1.5px solid var(--border-tactile)">AN</span><div style="flex:1;min-width:0"><strong style="font-family:var(--font-display);font-size:14.5px;display:block">an.nguyen@gmail.com</strong><span style="font-size:11.5px;color:var(--primary);font-weight:600">Đã xác thực · Liên kết Google</span></div></div><div style="display:flex;justify-content:space-between;padding-top:10px;border-top:1px solid var(--border);font-size:12.5px"><span>Thiết bị &amp; bảo mật (2 phiên)</span><span style="color:var(--ink-subtle)">Quản lý</span></div><span class="t-btn t-btn-danger" style="width:100%;height:36px;font-size:12.5px">${IC.logout} Đăng xuất khỏi thiết bị này</span></div>
          <div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle);padding:0 2px">Hồ sơ gu du lịch mặc định</div>
          <div class="vote-card"><div style="display:flex;justify-content:space-between;font-size:12.5px"><span style="color:var(--ink-muted)">Nhịp độ di chuyển</span><strong>Vừa phải (4–5 điểm/ngày)</strong></div><div style="display:flex;justify-content:space-between;font-size:12.5px;padding-top:8px;border-top:1px solid var(--border)"><span style="color:var(--ink-muted)">Phương tiện ưu tiên</span><strong>Xe máy tự lái</strong></div><div style="display:flex;flex-wrap:wrap;gap:6px;padding-top:8px;border-top:1px solid var(--border)"><span class="t-chip is-active" style="height:24px">Biển</span><span class="t-chip is-active" style="height:24px">Ẩm thực địa phương</span><span class="t-chip" style="height:24px">Văn hóa</span></div></div>
          <div style="display:flex;justify-content:space-between;padding:4px;font-size:12px;color:var(--ink-subtle)"><span>Xuất dữ liệu cá nhân</span><span style="color:var(--danger)">Xóa tài khoản</span></div></div>`, "account") },
  ];

  const sw = (c, n, v) => `<div class="swatch"><div class="swatch-color" style="background:var(${c})"></div><div class="swatch-info"><strong>${n}</strong><span>${v}</span></div></div>`;
  const sec = (h, s, body) => `<section class="kit-section"><div class="kit-head"><h2>${h}</h2><span>${s}</span></div>${body}</section>`;

  function renderKit() {
    document.getElementById("kit-container").innerHTML =
      sec("1. Bảng màu & Typography", "Plus Jakarta Sans · Be Vietnam Pro · JetBrains Mono",
        `<div class="swatch-grid">${sw("--primary", "Sơn Trà Emerald", "#009966 / #10B981")}${sw("--bg", "Warm Paper BG", "#F6F5F0 / #0F1412")}${sw("--surface", "Surface", "#FFFFFF / #171E1B")}${sw("--border-tactile", "Tactile Ink", "#18181B / #455950")}${sw("--map-building", "3D Building Sand", "#F7F3EA / #24302B")}${sw("--poi-food", "POI Ẩm thực", "#D97706 / #F59E0B")}${sw("--poi-checkin", "POI Check-in", "#2563EB / #60A5FA")}${sw("--poi-culture", "POI Văn hóa", "#BE185D / #F472B6")}</div>`) +
      sec("2. Buttons & Map Controls", "Viền 1.5px · bóng bấm 2px · không glow",
        `<div class="kit-row"><button class="t-btn t-btn-primary">${IC.play} Phát lộ trình</button><button class="t-btn t-btn-outline">${IC.refresh} Tối ưu lại</button><button class="t-btn t-btn-ghost">Hủy thay đổi</button><button class="t-btn t-btn-danger">${IC.logout} Đăng xuất</button><button class="t-btn t-btn-primary" disabled>Chưa có GPS</button><span class="forest-fab" style="margin-top:0">${IC.sparkle}</span><div class="map-pill-group"><span class="map-pill-btn">3D</span><span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span></div></div>`) +
      sec("3. Search & Chips", "Dùng chung trên bản đồ và danh sách",
        `<div style="max-width:440px;display:flex;flex-direction:column;gap:10px"><div class="t-search">${IC.search}<span>Tìm địa điểm Đà Nẵng (Cầu Rồng, Mỹ Khê, Mì Quảng…)</span></div><div class="t-chips" style="flex-wrap:wrap"><span class="t-chip is-active">Tất cả</span><span class="t-chip">${dot("beach")}Biển</span><span class="t-chip">${dot("food")}Ẩm thực</span><span class="t-chip">${dot("checkin")}Check-in</span><span class="t-chip">${dot("culture")}Văn hóa</span></div></div>`) +
      sec("4. Trip Card & Stop Row", "Không lồng card · phân tách hairline 1px",
        `<div class="kit-grid-2"><div class="trip-card"><div style="display:flex;justify-content:space-between;align-items:center"><strong style="font-family:var(--font-display);font-size:15px">Đà Nẵng 3 ngày: Biển &amp; Sông Hàn</strong><span class="t-chip is-active" style="height:24px">Đang mở</span></div><div class="mono" style="display:flex;gap:14px;margin-top:8px;font-size:12px;color:var(--ink-muted)"><span>12–14/06</span><span>14 điểm</span><span>1,70 tr</span><span>28,4 km</span></div></div><div style="border:1px solid var(--border);border-radius:var(--r-md);overflow:hidden">${stop(1, "Bãi biển Mỹ Khê", "08:00", "beach", "Biển", "Miễn phí", "", 1)}${stop(2, "Hải sản Năm Đảnh", "12:30", "food", "Ẩm thực", "320k", "")}</div></div>`) +
      sec("5. Playback HUD, Expense Bar, Group Vote Card", "Component lõi của F1, F4, F5",
        `<div class="kit-grid-2"><div style="display:flex;flex-direction:column;gap:14px">${hud()}<div class="vote-card"><div style="display:flex;justify-content:space-between;font-size:12.5px;font-weight:700"><span>Ngân sách chuyến đi</span><span class="mono" style="color:var(--primary)">Còn 2,30 tr / 4,00 tr</span></div><div class="progress-track" style="height:8px;gap:2px"><div style="width:24%;background:var(--poi-food)"></div><div style="width:11%;background:var(--poi-checkin)"></div><div style="width:8%;background:var(--poi-culture)"></div></div></div></div><div class="vote-card" style="border-color:var(--border-tactile)"><div style="display:flex;justify-content:space-between;align-items:center"><strong style="font-family:var(--font-display);font-size:14px">Hải sản Năm Đảnh · Sơn Trà</strong><span class="mono" style="font-size:12px;font-weight:700;color:var(--primary)">3/4 đồng ý</span></div><div class="progress-track"><div style="width:75%;background:var(--primary)"></div></div><div style="display:flex;justify-content:space-between;align-items:center"><div class="avatar-stack"><span class="avatar-dot">AN</span><span class="avatar-dot">MI</span><span class="avatar-dot">VY</span></div><span class="t-btn t-btn-primary" style="height:30px;padding:0 12px;font-size:12px">${IC.check} Đã bình chọn</span></div></div></div>`) +
      sec("6. Trạng thái: Hover · Empty · Loading · Error", "Văn phong hướng hành động, trung thực",
        `<div class="kit-grid-4"><div class="state-box"><span class="state-label">HOVER / SELECTED</span><div class="stop-row is-active" style="padding:10px 12px;border-radius:8px;border:1.5px solid var(--primary)"><span class="stop-num">1</span><div><div class="stop-title">Cầu Rồng Đà Nẵng</div><div class="stop-meta">Đang chọn trên bản đồ 3D</div></div></div></div><div class="state-box"><span class="state-label">EMPTY</span><div style="font-size:12.5px;color:var(--ink-muted)">Chưa có điểm dừng nào trong chuyến đi này.</div><button class="t-btn t-btn-outline" style="height:32px;font-size:12px;align-self:flex-start">Mở Chuyến đi để thêm điểm</button></div><div class="state-box"><span class="state-label">LOADING</span><div class="skeleton-line" style="width:70%"></div><div class="skeleton-line" style="width:92%"></div><div class="skeleton-line" style="width:54%"></div></div><div class="state-box" style="border-color:var(--danger);background:var(--danger-soft)"><span class="state-label" style="color:var(--danger)">ERROR</span><div style="display:flex;align-items:flex-start;gap:7px;font-size:12.5px;color:var(--danger)">${IC.alert}<span>Không thể tải tuyến đường từ máy chủ định tuyến.</span></div><button class="t-btn t-btn-outline" style="height:30px;font-size:11.5px;align-self:flex-start">Thử lại</button></div></div>`);
  }

  let feat = "all", dev = "both";
  function renderScreens() {
    const grid = document.getElementById("artboard-grid");
    ARTBOARDS.forEach((ab) => {
      const c = document.createElement("article");
      c.className = "artboard-card";
      c.dataset.feat = ab.feat;
      c.dataset.device = ab.device;
      c.tabIndex = 0;
      c.setAttribute("role", "button");
      c.setAttribute("aria-label", `Phóng to ${ab.title}`);
      c.innerHTML = `<div class="artboard-label"><div class="artboard-label-left"><span class="feat-tag">${ab.badge}</span><span class="artboard-title">${ab.title}</span></div><span class="artboard-dim">${ab.dim}</span></div>${ab.html}`;
      const open = () => openLB(ab);
      c.addEventListener("click", open);
      c.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); open(); } });
      grid.appendChild(c);
    });
  }
  const applyFilters = () =>
    document.querySelectorAll(".artboard-card").forEach((c) => {
      c.hidden = !((feat === "all" || c.dataset.feat === feat) && (dev === "both" || c.dataset.device === dev));
    });
  function openLB(ab) {
    document.getElementById("lb-badge").textContent = ab.badge;
    document.getElementById("lb-title").textContent = ab.title;
    document.getElementById("lb-meta").textContent = ab.dim;
    document.getElementById("lb-body").innerHTML = ab.html;
    document.getElementById("lightbox").hidden = false;
  }
  const closeLB = () => (document.getElementById("lightbox").hidden = true);

  function wire() {
    document.querySelectorAll("[data-set-view]").forEach((b) => b.addEventListener("click", () => {
      const v = b.dataset.setView;
      document.documentElement.dataset.view = v;
      document.getElementById("view-screens").hidden = v !== "screens";
      document.getElementById("view-components").hidden = v !== "components";
      document.querySelectorAll("[data-set-view]").forEach((x) => { const a = x.dataset.setView === v; x.classList.toggle("is-active", a); x.setAttribute("aria-selected", String(a)); });
    }));
    document.querySelectorAll("[data-feat-filter]").forEach((b) => b.addEventListener("click", () => {
      feat = b.dataset.featFilter;
      document.querySelectorAll("[data-feat-filter]").forEach((x) => x.classList.toggle("is-active", x === b));
      applyFilters();
    }));
    document.querySelectorAll("[data-set-device]").forEach((b) => b.addEventListener("click", () => {
      dev = b.dataset.setDevice;
      document.querySelectorAll("[data-set-device]").forEach((x) => x.classList.toggle("is-active", x === b));
      applyFilters();
    }));
    document.getElementById("zoom-toggle").addEventListener("click", () => {
      const n = document.documentElement.dataset.zoom === "100" ? "75" : "100";
      document.documentElement.dataset.zoom = n;
      document.getElementById("zoom-label").textContent = n + "%";
    });
    document.getElementById("theme-toggle").addEventListener("click", () => {
      const n = document.documentElement.dataset.theme === "light" ? "dark" : "light";
      document.documentElement.dataset.theme = n;
      document.getElementById("theme-label").textContent = n === "light" ? "Light" : "Dark";
    });
    document.querySelectorAll("[data-close-lightbox]").forEach((e) => e.addEventListener("click", closeLB));
    window.addEventListener("keydown", (e) => { if (e.key === "Escape") closeLB(); });
  }

  renderScreens();
  renderKit();
  wire();
  applyFilters();
})();
