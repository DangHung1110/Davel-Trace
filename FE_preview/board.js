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

  // Forest-inspired 3D Isometric Da Nang Map SVG (reacts to Light/Dark CSS tokens)
  function daNang3DMapSVG(compact = false) {
    return `
      <svg viewBox="0 0 420 520" preserveAspectRatio="xMidYMid slice" style="width:100%;height:100%;display:block;">
        <rect width="420" height="520" fill="var(--map-ground)"/>
        <!-- Han River & My Khe Coast -->
        <path d="M165 -10 C158 110, 182 220, 174 340 C168 420, 152 470, 148 530 L218 530 C222 470, 232 420, 236 340 C244 220, 224 110, 232 -10 Z" fill="var(--map-water)"/>
        <path d="M365 -10 C355 150, 372 320, 360 530 L430 530 L430 -10 Z" fill="var(--map-water)"/>
        <!-- Green coastal parks -->
        <path d="M320 60 L358 60 L354 205 L322 198 Z" fill="var(--map-park)" rx="8"/>
        <path d="M24 310 L118 320 L110 385 L22 375 Z" fill="var(--map-park)"/>
        <!-- Road Grid -->
        <g stroke="var(--map-road)" stroke-width="9" stroke-linecap="round" fill="none">
          <path d="M-10 140 L430 150"/>
          <path d="M-10 265 L430 258"/>
          <path d="M-10 390 L430 402"/>
          <path d="M90 -10 L105 530"/>
          <path d="M295 -10 L310 530"/>
        </g>
        <!-- Dragon Bridge & Han River Bridge -->
        <path d="M150 262 L252 260" stroke="var(--map-road-major)" stroke-width="14" stroke-linecap="round"/>
        <path d="M155 144 L245 146" stroke="var(--map-road-major)" stroke-width="11" stroke-linecap="round"/>
        <!-- 3D Extruded Sandstone Buildings (Forest Daylight Aesthetic) -->
        <g>
          <!-- West bank buildings -->
          <polygon points="28,72 80,66 80,114 28,120" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="28,120 80,114 80,126 28,132" fill="var(--map-building-side)"/>
          <polygon points="108,58 148,54 148,118 108,122" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="108,122 148,118 148,131 108,135" fill="var(--map-building-side)"/>
          <polygon points="36,174 82,170 82,228 36,232" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="36,232 82,228 82,242 36,246" fill="var(--map-building-side)"/>
          <polygon points="106,184 146,180 146,236 106,240" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="106,240 146,236 146,249 106,253" fill="var(--map-building-side)"/>
          <!-- East bank buildings -->
          <polygon points="246,78 288,74 288,124 246,128" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="246,128 288,124 288,136 246,140" fill="var(--map-building-side)"/>
          <polygon points="248,176 288,172 288,226 248,230" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="248,230 288,226 288,240 248,244" fill="var(--map-building-side)"/>
          <polygon points="246,294 294,290 294,352 246,356" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="246,356 294,352 294,366 246,370" fill="var(--map-building-side)"/>
          <polygon points="318,284 352,280 352,344 318,348" fill="var(--map-building)" stroke="var(--map-building-side)" stroke-width="1.2"/>
          <polygon points="318,348 352,344 352,356 318,360" fill="var(--map-building-side)"/>
        </g>
        <!-- Crisp Emerald Route Polyline -->
        <path d="M332 152 L298 152 L298 260 L196 261 L130 261 L126 334" fill="none" stroke="var(--surface)" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
        <path d="M332 152 L298 152 L298 260 L196 261 L130 261 L126 334" fill="none" stroke="var(--primary)" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
        <!-- Map Labels -->
        <g font-family="Plus Jakarta Sans, Be Vietnam Pro, sans-serif" font-weight="700" font-size="11">
          <text x="196" y="196" text-anchor="middle" fill="var(--ink-subtle)" opacity="0.85">Sông Hàn</text>
          <text x="200" y="246" text-anchor="middle" fill="var(--poi-checkin)">Cầu Rồng</text>
          <text x="326" y="134" text-anchor="end" fill="var(--poi-beach)">Mỹ Khê</text>
          ${compact ? "" : `<text x="122" y="362" text-anchor="middle" fill="var(--poi-culture)">Bảo tàng Chăm</text>`}
        </g>
        <!-- Numbered Route Pins -->
        <g font-family="JetBrains Mono, monospace" font-weight="700" font-size="11" text-anchor="middle">
          <circle cx="332" cy="152" r="12" fill="var(--poi-beach)" stroke="var(--border-tactile)" stroke-width="2"/>
          <text x="332" y="156" fill="#fff">1</text>
          <circle cx="298" cy="212" r="12" fill="var(--poi-food)" stroke="var(--border-tactile)" stroke-width="2"/>
          <text x="298" y="216" fill="#fff">2</text>
          <circle cx="204" cy="261" r="12" fill="var(--poi-checkin)" stroke="var(--border-tactile)" stroke-width="2"/>
          <text x="204" y="265" fill="#fff">3</text>
          <circle cx="126" cy="334" r="12" fill="var(--poi-culture)" stroke="var(--border-tactile)" stroke-width="2"/>
          <text x="126" y="338" fill="#fff">4</text>
        </g>
        <!-- Live Vehicle Dot -->
        <circle cx="256" cy="260" r="8" fill="var(--primary)" stroke="#fff" stroke-width="3"/>
      </svg>
    `;
  }

  function forestBottomNav(activeKey) {
    const items = [
      { key: "map", icon: IC.map, label: "Bản đồ" },
      { key: "trips", icon: IC.calendar, label: "Lịch trình" },
      { key: "plan", fab: true, icon: IC.sparkle, label: "Lập lịch AI" },
      { key: "expenses", icon: IC.wallet, label: "Chi tiêu" },
      { key: "account", icon: IC.user, label: "Tài khoản" },
    ];
    return `
      <nav class="forest-nav" aria-label="Điều hướng chính">
        ${items
          .map((it) =>
            it.fab
              ? `<span class="forest-fab" title="${it.label}">${it.icon}</span>`
              : `<span class="forest-nav-item ${it.key === activeKey ? "is-active" : ""}" title="${it.label}">${it.icon}</span>`
          )
          .join("")}
      </nav>
    `;
  }

  function phoneShell(content, activeNav = "map", transparentStatus = false) {
    return `
      <div class="phone-frame">
        <div class="phone-statusbar" style="${transparentStatus ? "position:absolute;top:0;left:0;right:0;" : "background:var(--surface);"}">
          <span>09:41</span>
          <span>5G · 100%</span>
        </div>
        <div class="phone-body">
          ${content}
          ${activeNav ? forestBottomNav(activeNav) : ""}
        </div>
        <div class="home-indicator"></div>
      </div>
    `;
  }

  // =========================================================================
  // ALL 6 FEAT ARTBOARDS (View 1)
  // =========================================================================
  const ARTBOARDS = [
    // F1 MOBILE — 3D Map & Route
    {
      id: "f1-mobile",
      feat: "f1",
      device: "mobile",
      badge: "F1",
      title: "Bản đồ 3D & Lộ trình",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div style="position:relative;flex:1;overflow:hidden;">
          ${daNang3DMapSVG(false)}

          <!-- Top Search & Category Chips -->
          <div style="position:absolute;top:36px;left:12px;right:12px;display:flex;flex-direction:column;gap:8px;">
            <div class="t-search">
              ${IC.search}
              <span style="flex:1;">Tìm điểm Đà Nẵng (Mỹ Khê, Cầu Rồng…)</span>
              <span class="mono" style="font-size:10.5px;padding:2px 6px;border-radius:99px;background:var(--primary-soft);color:var(--primary);font-weight:700;">GPS</span>
            </div>
            <div class="t-chips">
              <span class="t-chip is-active">Tất cả</span>
              <span class="t-chip"><i class="poi-dot" style="background:var(--poi-beach)"></i>Biển</span>
              <span class="t-chip"><i class="poi-dot" style="background:var(--poi-food)"></i>Ẩm thực</span>
              <span class="t-chip"><i class="poi-dot" style="background:var(--poi-checkin)"></i>Check-in</span>
            </div>
          </div>

          <!-- Forest Stacked Pill Controls on Right -->
          <div style="position:absolute;right:12px;bottom:212px;display:flex;flex-direction:column;gap:8px;">
            <div class="map-pill-group">
              <span class="map-pill-btn">${IC.info}</span>
              <span class="map-pill-btn">3D</span>
            </div>
            <div class="map-pill-group">
              <span class="map-pill-btn">${IC.refresh}</span>
              <span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span>
            </div>
          </div>

          <!-- Compact Playback Pill & Peek Sheet -->
          <div style="position:absolute;left:12px;right:12px;bottom:84px;display:flex;flex-direction:column;gap:8px;">
            <div class="hud-pill">
              <span class="hud-play">${IC.play} Phát tuyến</span>
              <div style="flex:1;min-width:0;">
                <div style="display:flex;justify-content:space-between;font-size:11px;font-weight:600;margin-bottom:3px;">
                  <span>Mỹ Khê → Cầu Rồng</span>
                  <span class="mono" style="color:var(--ink-subtle);">42%</span>
                </div>
                <div class="progress-track"><div style="width:42%;background:var(--primary);"></div></div>
              </div>
              <span class="mono" style="font-size:11px;font-weight:700;padding:0 4px;">1x</span>
            </div>
            <div class="trip-card" style="padding:10px 14px;display:flex;align-items:center;justify-content:space-between;">
              <div>
                <div style="font-family:var(--font-display);font-weight:800;font-size:13px;">Ngày 1 · Biển Mỹ Khê &amp; Sông Hàn</div>
                <div class="mono" style="font-size:11px;color:var(--ink-subtle);margin-top:2px;">5 điểm dừng · 11,4 km · 530k</div>
              </div>
              <span style="font-size:11.5px;font-weight:700;color:var(--primary);">Mở danh sách</span>
            </div>
          </div>
        </div>
      `,
        "map",
        true
      ),
    },

    // F1 DESKTOP — Map-First Split/Floating
    {
      id: "f1-desktop",
      feat: "f1",
      device: "desktop",
      badge: "F1",
      title: "Bản đồ 3D & Lịch trình (Desktop)",
      dim: "Desktop 1280×800",
      html: `
        <div class="desktop-frame">
          <div class="browser-chrome">
            <div class="chrome-dots"><i></i><i></i><i></i></div>
            <span class="chrome-url">davel-trace.app / danang / map</span>
          </div>
          <div style="flex:1;display:grid;grid-template-columns:300px 1fr;min-height:0;">
            <!-- Left Panel -->
            <div style="background:var(--surface);border-right:1.5px solid var(--border);display:flex;flex-direction:column;overflow:hidden;">
              <div style="padding:14px 16px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between;">
                <strong style="font-family:var(--font-display);font-size:15px;font-weight:800;">Davel-Trace</strong>
                <span class="t-chip" style="height:26px;font-size:11px;">Tinh chỉnh</span>
              </div>
              <div style="padding:12px 16px;background:var(--surface-muted);border-bottom:1px solid var(--border);">
                <div style="font-family:var(--font-display);font-weight:800;font-size:14px;">Đà Nẵng 3 ngày: Biển &amp; Sông Hàn</div>
                <div class="mono" style="display:flex;gap:12px;margin-top:6px;font-size:11.5px;color:var(--ink-muted);">
                  <span>14 điểm</span><span>1,70 tr</span><span>28,4 km</span>
                </div>
              </div>
              <div style="display:flex;gap:14px;padding:8px 16px;border-bottom:1px solid var(--border);font-size:12px;font-weight:700;">
                <span style="color:var(--primary);border-bottom:2px solid var(--primary);padding-bottom:4px;">Ngày 1</span>
                <span style="color:var(--ink-subtle);">Ngày 2</span>
                <span style="color:var(--ink-subtle);">Ngày 3</span>
              </div>
              <div style="flex:1;overflow:hidden;">
                <div class="stop-row is-active" style="padding:10px 14px;">
                  <span class="stop-num">1</span>
                  <div style="flex:1;"><div class="stop-title" style="font-size:12.5px;">Bãi biển Mỹ Khê</div><div class="stop-meta"><span class="mono">08:00</span><span>Biển · Miễn phí</span></div></div>
                </div>
                <div class="stop-row" style="padding:10px 14px;">
                  <span class="stop-num">2</span>
                  <div style="flex:1;"><div class="stop-title" style="font-size:12.5px;">Hải sản Năm Đảnh</div><div class="stop-meta"><span class="mono">12:30</span><span>Ẩm thực · 320k</span></div></div>
                </div>
                <div class="stop-row" style="padding:10px 14px;">
                  <span class="stop-num">3</span>
                  <div style="flex:1;"><div class="stop-title" style="font-size:12.5px;">Cầu Rồng · Bạch Đằng</div><div class="stop-meta"><span class="mono">19:30</span><span>Check-in · 150k</span></div></div>
                </div>
                <div class="stop-row" style="padding:10px 14px;">
                  <span class="stop-num">4</span>
                  <div style="flex:1;"><div class="stop-title" style="font-size:12.5px;">Bảo tàng Điêu khắc Chăm</div><div class="stop-meta"><span class="mono">15:30</span><span>Văn hóa · 60k</span></div></div>
                </div>
              </div>
            </div>
            <!-- Right 3D Map -->
            <div style="position:relative;overflow:hidden;">
              ${daNang3DMapSVG(false)}
              <div style="position:absolute;top:14px;left:14px;right:64px;display:flex;align-items:center;gap:8px;">
                <div class="t-search" style="flex:1;max-width:290px;height:36px;">${IC.search}<span>Tìm địa điểm Đà Nẵng…</span></div>
                <span class="t-chip is-active">Tất cả</span>
                <span class="t-chip"><i class="poi-dot" style="background:var(--poi-beach)"></i>Biển</span>
                <span class="t-chip"><i class="poi-dot" style="background:var(--poi-food)"></i>Ẩm thực</span>
              </div>
              <div style="position:absolute;top:14px;right:14px;display:flex;flex-direction:column;gap:8px;">
                <div class="map-pill-group">
                  <span class="map-pill-btn">3D</span>
                  <span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span>
                </div>
              </div>
              <div style="position:absolute;bottom:16px;left:50%;transform:translateX(-50%);width:340px;">
                <div class="hud-pill">
                  <span class="hud-play">${IC.play} Phát tuyến</span>
                  <div style="flex:1;">
                    <div style="display:flex;justify-content:space-between;font-size:10.5px;font-weight:600;margin-bottom:3px;"><span>Mỹ Khê → Cầu Rồng</span><span class="mono">42%</span></div>
                    <div class="progress-track"><div style="width:42%;background:var(--primary);"></div></div>
                  </div>
                  <span class="mono" style="font-size:11px;font-weight:700;">1x</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      `,
    },

    // F2 MOBILE — Trips & Daily Itinerary
    {
      id: "f2-mobile",
      feat: "f2",
      device: "mobile",
      badge: "F2",
      title: "Chuyến đi & Lịch trình ngày",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div class="screen-header">
          <div>
            <h1 class="screen-h1">Đà Nẵng 3 ngày</h1>
            <div class="screen-sub">12–14/06 · 2 người · Xe máy</div>
          </div>
          <span class="t-btn t-btn-outline" style="height:32px;padding:0 11px;font-size:12px;">Đổi chuyến</span>
        </div>
        <div class="screen-scroll">
          <!-- Hotel / Origin Anchor -->
          <div style="padding:12px 18px;background:var(--surface-muted);border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between;gap:8px;">
            <div>
              <div style="font-size:11px;color:var(--ink-subtle);font-weight:600;">Điểm xuất phát (Khách sạn)</div>
              <div style="font-size:13px;font-weight:700;margin-top:1px;">Sala Danang Beach Hotel · Mỹ Khê</div>
            </div>
            <span style="font-size:11.5px;font-weight:700;color:var(--primary);">Đổi</span>
          </div>

          <!-- Day Tabs -->
          <div style="display:flex;gap:18px;padding:10px 18px 0;background:var(--surface);border-bottom:1px solid var(--border);font-size:13px;font-weight:700;">
            <span style="color:var(--primary);border-bottom:2.5px solid var(--primary);padding-bottom:8px;">Ngày 1</span>
            <span style="color:var(--ink-subtle);padding-bottom:8px;">Ngày 2</span>
            <span style="color:var(--ink-subtle);padding-bottom:8px;">Ngày 3</span>
          </div>

          <div class="section-bar">
            <span>BUỔI SÁNG &amp; TRƯA</span>
            <span class="mono">3 điểm · 8,6 km</span>
          </div>

          <div class="stop-row is-active">
            <span class="stop-num">1</span>
            <div style="flex:1;">
              <div style="display:flex;justify-content:space-between;"><h3 class="stop-title">Bãi biển Mỹ Khê</h3><span class="mono" style="font-size:11.5px;font-weight:600;">Miễn phí</span></div>
              <div class="stop-meta"><span class="mono">08:00 – 09:45</span><span><i class="poi-dot" style="background:var(--poi-beach)"></i> Biển</span></div>
              <p class="stop-desc">Tắm biển sớm, cà phê dọc bờ cát Võ Nguyên Giáp.</p>
            </div>
          </div>

          <div class="stop-row">
            <span class="stop-num">2</span>
            <div style="flex:1;">
              <div style="display:flex;justify-content:space-between;"><h3 class="stop-title">Chùa Linh Ứng · Sơn Trà</h3><span class="mono" style="font-size:11.5px;font-weight:600;">Miễn phí</span></div>
              <div class="stop-meta"><span class="mono">10:15 – 11:45</span><span><i class="poi-dot" style="background:var(--poi-culture)"></i> Văn hóa</span></div>
              <p class="stop-desc">Ngắm toàn cảnh vịnh Đà Nẵng từ bán đảo Sơn Trà.</p>
            </div>
          </div>

          <div class="stop-row">
            <span class="stop-num">3</span>
            <div style="flex:1;">
              <div style="display:flex;justify-content:space-between;"><h3 class="stop-title">Hải sản Năm Đảnh</h3><span class="mono" style="font-size:11.5px;font-weight:600;">320k</span></div>
              <div class="stop-meta"><span class="mono">12:30 – 14:00</span><span><i class="poi-dot" style="background:var(--poi-food)"></i> Ẩm thực</span></div>
              <p class="stop-desc">Ốc hương, hàu nướng mỡ hành và lẩu hải sản.</p>
            </div>
          </div>

          <!-- Replan Remaining Action -->
          <div style="padding:14px 18px;display:flex;gap:8px;">
            <span class="t-btn t-btn-outline" style="flex:1;height:36px;font-size:12px;">${IC.refresh} Tối ưu lại phần còn lại</span>
            <span class="t-btn t-btn-primary" style="height:36px;padding:0 12px;font-size:12px;">${IC.plus} Thêm</span>
          </div>
        </div>
      `,
        "trips"
      ),
    },

    // F3 MOBILE — Smart AI Planning & Plan Comparison
    {
      id: "f3-mobile",
      feat: "f3",
      device: "mobile",
      badge: "F3",
      title: "Lập lịch AI & So sánh phương án",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div class="screen-header">
          <div>
            <h1 class="screen-h1">Lập lịch thông minh</h1>
            <div class="screen-sub">Xem trước lộ trình trước khi chấp nhận</div>
          </div>
        </div>
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:14px;">
          <!-- Natural Vietnamese Prompt Box -->
          <div class="trip-card" style="display:flex;flex-direction:column;gap:10px;">
            <div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle);">MONG MUỐN CỦA BẠN</div>
            <div style="font-size:13px;line-height:1.45;">“Đi Đà Nẵng 3 ngày bằng xe máy, thích tắm biển sáng, ăn hải sản ngon và ngắm cầu Rồng tối. Ngân sách khoảng 4 triệu.”</div>
            <div style="display:flex;flex-wrap:wrap;gap:6px;">
              <span class="t-chip is-active" style="height:24px;font-size:11px;">3 ngày</span>
              <span class="t-chip" style="height:24px;font-size:11px;">4,00 tr</span>
              <span class="t-chip" style="height:24px;font-size:11px;">Xe máy</span>
              <span class="t-chip" style="height:24px;font-size:11px;">Biển · Ẩm thực</span>
            </div>
          </div>

          <div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle);padding:0 2px;">SO SÁNH 2 PHƯƠNG ÁN ĐỀ XUẤT</div>

          <!-- Alternative A (Selected) -->
          <div class="trip-card" style="border-color:var(--primary);background:var(--primary-soft);">
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <strong style="font-family:var(--font-display);font-size:14px;">Phương án A · Nhịp thư thả</strong>
              <span class="mono" style="font-size:11px;font-weight:700;padding:2px 8px;border-radius:99px;background:var(--primary);color:var(--primary-ink);">Khuyên dùng</span>
            </div>
            <div class="mono" style="display:flex;gap:12px;margin:8px 0;font-size:12px;font-weight:600;">
              <span>12 điểm</span><span>·</span><span>24,2 km</span><span>·</span><span>3,45 tr</span>
            </div>
            <p style="margin:0 0 12px;font-size:12px;color:var(--ink-muted);">Gom cụm Mỹ Khê – Sơn Trà ngày 1, ít quay đầu, có khoảng nghỉ trưa 90 phút.</p>
            <div style="display:flex;gap:8px;">
              <span class="t-btn t-btn-outline" style="flex:1;height:34px;font-size:12px;">Xem bản đồ</span>
              <span class="t-btn t-btn-primary" style="flex:1;height:34px;font-size:12px;">${IC.check} Chấp nhận</span>
            </div>
          </div>

          <!-- Alternative B -->
          <div class="vote-card">
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <strong style="font-family:var(--font-display);font-size:14px;">Phương án B · Khám phá sâu</strong>
              <span class="mono" style="font-size:11px;color:var(--ink-subtle);">16 điểm</span>
            </div>
            <div class="mono" style="display:flex;gap:12px;font-size:12px;color:var(--ink-muted);">
              <span>38,5 km</span><span>·</span><span>3,90 tr</span>
            </div>
            <p style="margin:0;font-size:12px;color:var(--ink-muted);">Thêm Ngũ Hành Sơn và chùa Quan Âm, di chuyển dày hơn.</p>
          </div>
        </div>
      `,
        "plan"
      ),
    },

    // F4 MOBILE — Expenses Management
    {
      id: "f4-mobile",
      feat: "f4",
      device: "mobile",
      badge: "F4",
      title: "Quản lý chi tiêu chuyến đi",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div class="screen-header">
          <div>
            <h1 class="screen-h1">Chi tiêu · Đà Nẵng</h1>
            <div class="screen-sub">Đã đồng bộ với chuyến đi hiện tại</div>
          </div>
          <span class="t-btn t-btn-primary" style="height:32px;padding:0 12px;font-size:12px;">${IC.plus} Ghi chi</span>
        </div>
        <div class="screen-scroll">
          <!-- Budget Summary -->
          <div style="padding:16px 18px;background:var(--surface);border-bottom:1px solid var(--border);">
            <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:12px;">
              <div>
                <div style="font-size:11px;color:var(--ink-subtle);">Ngân sách</div>
                <div class="mono" style="font-size:15px;font-weight:700;">4,00 tr</div>
              </div>
              <div>
                <div style="font-size:11px;color:var(--ink-subtle);">Đã chi</div>
                <div class="mono" style="font-size:15px;font-weight:700;color:var(--poi-food);">1,70 tr</div>
              </div>
              <div>
                <div style="font-size:11px;color:var(--ink-subtle);">Còn lại</div>
                <div class="mono" style="font-size:15px;font-weight:700;color:var(--primary);">2,30 tr</div>
              </div>
            </div>
            <!-- Segmented Bar -->
            <div class="progress-track" style="height:8px;gap:2px;">
              <div style="width:24%;background:var(--poi-food);"></div>
              <div style="width:11%;background:var(--poi-checkin);"></div>
              <div style="width:8%;background:var(--poi-culture);"></div>
            </div>
            <div style="display:flex;gap:12px;margin-top:8px;font-size:11px;color:var(--ink-muted);">
              <span><i class="poi-dot" style="background:var(--poi-food)"></i> Ẩm thực 960k</span>
              <span><i class="poi-dot" style="background:var(--poi-checkin)"></i> Di chuyển 440k</span>
              <span><i class="poi-dot" style="background:var(--poi-culture)"></i> Vé 300k</span>
            </div>
          </div>

          <div class="section-bar"><span>NGÀY 1 · 12/06</span><span class="mono">530.000đ</span></div>

          <div class="stop-row" style="align-items:center;">
            <span class="poi-dot" style="width:10px;height:10px;background:var(--poi-food);margin-top:2px;"></span>
            <div style="flex:1;">
              <div class="stop-title">Hải sản Năm Đảnh</div>
              <div class="stop-meta"><span>Ẩm thực</span><span>·</span><span class="mono">13:40</span></div>
            </div>
            <span class="mono" style="font-weight:700;font-size:13px;">320.000đ</span>
            <span style="color:var(--ink-subtle);">${IC.more}</span>
          </div>

          <div class="stop-row" style="align-items:center;">
            <span class="poi-dot" style="width:10px;height:10px;background:var(--poi-checkin);margin-top:2px;"></span>
            <div style="flex:1;">
              <div class="stop-title">Thuê xe máy 2 ngày + xăng</div>
              <div class="stop-meta"><span>Di chuyển</span><span>·</span><span class="mono">07:50</span></div>
            </div>
            <span class="mono" style="font-weight:700;font-size:13px;">150.000đ</span>
            <span style="color:var(--ink-subtle);">${IC.more}</span>
          </div>

          <div class="stop-row" style="align-items:center;">
            <span class="poi-dot" style="width:10px;height:10px;background:var(--poi-culture);margin-top:2px;"></span>
            <div style="flex:1;">
              <div class="stop-title">Vé Bảo tàng Điêu khắc Chăm</div>
              <div class="stop-meta"><span>Tham quan</span><span>·</span><span class="mono">15:35</span></div>
            </div>
            <span class="mono" style="font-weight:700;font-size:13px;">60.000đ</span>
            <span style="color:var(--ink-subtle);">${IC.more}</span>
          </div>
        </div>
      `,
        "expenses"
      ),
    },

    // F5 MOBILE — Group Travel (Vote, Fund Split, Chat)
    {
      id: "f5-mobile",
      feat: "f5",
      device: "mobile",
      badge: "F5",
      title: "Du lịch nhóm & Bình chọn",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div class="screen-header">
          <div>
            <h1 class="screen-h1">Team Đà Nẵng</h1>
            <div class="screen-sub">4 thành viên · Quỹ chung 3,40 tr</div>
          </div>
          <div class="avatar-stack">
            <span class="avatar-dot">AN</span>
            <span class="avatar-dot">MI</span>
            <span class="avatar-dot">KH</span>
            <span class="avatar-dot">VY</span>
          </div>
        </div>
        <div style="display:flex;gap:16px;padding:10px 18px 0;background:var(--surface);border-bottom:1px solid var(--border);font-size:12.5px;font-weight:700;">
          <span style="color:var(--primary);border-bottom:2.5px solid var(--primary);padding-bottom:8px;">Gợi ý &amp; Vote</span>
          <span style="color:var(--ink-subtle);padding-bottom:8px;">Quỹ nhóm</span>
          <span style="color:var(--ink-subtle);padding-bottom:8px;">Chat (3)</span>
        </div>
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:12px;">
          <!-- Vote Card 1 -->
          <div class="vote-card" style="border-color:var(--border-tactile);">
            <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;">
              <div>
                <strong style="font-family:var(--font-display);font-size:14px;">Hải sản Năm Đảnh · Sơn Trà</strong>
                <div style="font-size:11.5px;color:var(--ink-subtle);margin-top:2px;">Minh đề xuất cho trưa Ngày 1 · ~160k/người</div>
              </div>
              <span class="mono" style="font-size:11.5px;font-weight:700;color:var(--primary);">3/4</span>
            </div>
            <div class="progress-track"><div style="width:75%;background:var(--primary);"></div></div>
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <span style="font-size:11.5px;color:var(--ink-muted);">An, Minh, Vy đã đồng ý</span>
              <span class="t-btn t-btn-primary" style="height:28px;padding:0 11px;font-size:11.5px;">${IC.check} Đã vote</span>
            </div>
          </div>

          <!-- Vote Card 2 -->
          <div class="vote-card">
            <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;">
              <div>
                <strong style="font-family:var(--font-display);font-size:14px;">Chèo SUP bình minh Mân Thái</strong>
                <div style="font-size:11.5px;color:var(--ink-subtle);margin-top:2px;">Khánh đề xuất cho 05:30 Ngày 2 · ~200k/người</div>
              </div>
              <span class="mono" style="font-size:11.5px;font-weight:700;color:var(--ink-muted);">2/4</span>
            </div>
            <div class="progress-track"><div style="width:50%;background:var(--poi-checkin);"></div></div>
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <span style="font-size:11.5px;color:var(--ink-muted);">Cần thêm 1 phiếu để chốt</span>
              <span class="t-btn t-btn-outline" style="height:28px;padding:0 11px;font-size:11.5px;">Bình chọn</span>
            </div>
          </div>

          <!-- Group Fund Quick Strip -->
          <div class="trip-card" style="background:var(--surface-muted);display:flex;justify-content:space-between;align-items:center;">
            <div>
              <div style="font-size:11px;color:var(--ink-subtle);font-weight:600;">CHIA ĐỀU TẠM TÍNH</div>
              <div class="mono" style="font-size:15px;font-weight:800;margin-top:2px;">850.000đ / người</div>
            </div>
            <span style="font-size:12px;font-weight:700;color:var(--primary);">Xem quyết toán</span>
          </div>
        </div>
      `,
        "trips"
      ),
    },

    // F6 MOBILE — Account, Security & Travel Profile (Clearly Separated!)
    {
      id: "f6-mobile",
      feat: "f6",
      device: "mobile",
      badge: "F6",
      title: "Tài khoản & Hồ sơ gu du lịch",
      dim: "Mobile 390×844",
      html: phoneShell(
        `
        <div class="screen-header">
          <div>
            <h1 class="screen-h1">Tài khoản</h1>
            <div class="screen-sub">Đăng nhập tách riêng với gu du lịch</div>
          </div>
        </div>
        <div class="screen-scroll" style="padding:14px 16px 88px;display:flex;flex-direction:column;gap:14px;">
          <!-- Block 1: Authentication Identity -->
          <div class="trip-card" style="display:flex;flex-direction:column;gap:12px;">
            <div style="display:flex;align-items:center;gap:12px;">
              <span class="avatar-dot" style="width:42px;height:42px;font-size:14px;border:1.5px solid var(--border-tactile);">AN</span>
              <div style="flex:1;min-width:0;">
                <strong style="font-family:var(--font-display);font-size:14.5px;display:block;">an.nguyen@gmail.com</strong>
                <span style="font-size:11.5px;color:var(--primary);font-weight:600;">Đã xác thực · Liên kết Google</span>
              </div>
            </div>
            <div style="display:flex;justify-content:space-between;padding-top:10px;border-top:1px solid var(--border);font-size:12.5px;">
              <span>Thiết bị &amp; Bảo mật (2 phiên)</span>
              <span style="color:var(--ink-subtle);">Quản lý</span>
            </div>
            <button type="button" class="t-btn t-btn-danger" style="width:100%;height:36px;font-size:12.5px;">
              ${IC.logout} Đăng xuất khỏi thiết bị này
            </button>
          </div>

          <!-- Block 2: Travel Profile Defaults (Clearly Labeled) -->
          <div style="font-size:11.5px;font-weight:700;color:var(--ink-subtle);padding:0 2px;">HỒ SƠ GU DU LỊCH MẶC ĐỊNH</div>
          <div class="vote-card">
            <div style="display:flex;justify-content:space-between;font-size:12.5px;">
              <span style="color:var(--ink-muted);">Nhịp độ di chuyển</span>
              <strong>Vừa phải (4–5 điểm/ngày)</strong>
            </div>
            <div style="display:flex;justify-content:space-between;font-size:12.5px;padding-top:8px;border-top:1px solid var(--border);">
              <span style="color:var(--ink-muted);">Phương tiện ưu tiên</span>
              <strong>Xe máy tự lái</strong>
            </div>
            <div style="display:flex;flex-wrap:wrap;gap:6px;padding-top:8px;border-top:1px solid var(--border);">
              <span class="t-chip is-active" style="height:24px;font-size:11px;">Biển</span>
              <span class="t-chip is-active" style="height:24px;font-size:11px;">Ẩm thực địa phương</span>
              <span class="t-chip" style="height:24px;font-size:11px;">Văn hóa</span>
            </div>
          </div>

          <div style="display:flex;justify-content:space-between;padding:4px 4px;font-size:12px;color:var(--ink-subtle);">
            <span>Xuất dữ liệu cá nhân</span>
            <span style="color:var(--danger);">Xóa tài khoản</span>
          </div>
        </div>
      `,
        "account"
      ),
    },
  ];

  // =========================================================================
  // RENDER VIEW 1 — ALL SCREENS CANVAS
  // =========================================================================
  function renderScreens() {
    const grid = document.getElementById("artboard-grid");
    grid.innerHTML = "";

    ARTBOARDS.forEach((ab) => {
      const card = document.createElement("article");
      card.className = "artboard-card";
      card.dataset.feat = ab.feat;
      card.dataset.device = ab.device;
      card.innerHTML = `
        <div class="artboard-label">
          <div class="artboard-label-left">
            <span class="feat-tag">${ab.badge}</span>
            <span class="artboard-title">${ab.title}</span>
          </div>
          <span class="artboard-dim">${ab.dim}</span>
        </div>
        ${ab.html}
      `;
      card.addEventListener("click", () => openLightbox(ab));
      grid.appendChild(card);
    });
  }

  // =========================================================================
  // RENDER VIEW 2 — COMPONENT KIT & SYSTEM STATES
  // =========================================================================
  function renderComponentKit() {
    const kit = document.getElementById("kit-container");
    kit.innerHTML = `
      <!-- 1. Palette & Typography -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>1. Bảng màu &amp; Typography (Forest Tactile Daylight)</h2>
          <span>Plus Jakarta Sans · Be Vietnam Pro · JetBrains Mono</span>
        </div>
        <div class="swatch-grid">
          <div class="swatch"><div class="swatch-color" style="background:var(--primary)"></div><div class="swatch-info"><strong>Sơn Trà Emerald</strong><span>#009966 / #10B981</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--bg)"></div><div class="swatch-info"><strong>Warm Paper BG</strong><span>#F6F5F0 / #0F1412</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--surface)"></div><div class="swatch-info"><strong>Surface Pure</strong><span>#FFFFFF / #171E1B</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--border-tactile)"></div><div class="swatch-info"><strong>Tactile Ink Line</strong><span>#18181B / #455950</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--map-building)"></div><div class="swatch-info"><strong>3D Building Sand</strong><span>#F7F3EA / #24302B</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--poi-food)"></div><div class="swatch-info"><strong>POI Ẩm thực</strong><span>#D97706 / #F59E0B</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--poi-checkin)"></div><div class="swatch-info"><strong>POI Check-in</strong><span>#2563EB / #60A5FA</span></div></div>
          <div class="swatch"><div class="swatch-color" style="background:var(--poi-culture)"></div><div class="swatch-info"><strong>POI Văn hóa</strong><span>#BE185D / #F472B6</span></div></div>
        </div>
      </section>

      <!-- 2. Buttons & Tactile Controls -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>2. Buttons &amp; Forest Tactile Map Controls</h2>
          <span>Viền 1.5px sắc nét · Bóng bấm tactile 2px · Không glow</span>
        </div>
        <div class="kit-row">
          <button type="button" class="t-btn t-btn-primary">${IC.play} Phát lộ trình</button>
          <button type="button" class="t-btn t-btn-outline">${IC.refresh} Tối ưu lại</button>
          <button type="button" class="t-btn t-btn-ghost">Hủy thay đổi</button>
          <button type="button" class="t-btn t-btn-danger">${IC.logout} Đăng xuất</button>
          <button type="button" class="t-btn t-btn-primary" disabled>Chưa có GPS</button>
          <span class="forest-fab" style="margin-top:0;" title="Centered FAB">${IC.sparkle}</span>
          <div class="map-pill-group">
            <span class="map-pill-btn">3D</span>
            <span class="map-pill-btn" style="color:var(--primary)">${IC.locate}</span>
          </div>
        </div>
      </section>

      <!-- 3. Search & Filter Chips -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>3. Search Bar &amp; Category Filter Chips</h2>
          <span>Dùng chung trên Map 3D và danh sách điểm dừng</span>
        </div>
        <div style="max-width:440px;display:flex;flex-direction:column;gap:10px;">
          <div class="t-search">${IC.search}<span>Tìm địa điểm Đà Nẵng (Cầu Rồng, Mỹ Khê, Mì Quảng…)</span></div>
          <div class="t-chips" style="flex-wrap:wrap;">
            <span class="t-chip is-active">Tất cả</span>
            <span class="t-chip"><i class="poi-dot" style="background:var(--poi-beach)"></i>Biển</span>
            <span class="t-chip"><i class="poi-dot" style="background:var(--poi-food)"></i>Ẩm thực</span>
            <span class="t-chip"><i class="poi-dot" style="background:var(--poi-checkin)"></i>Check-in</span>
            <span class="t-chip"><i class="poi-dot" style="background:var(--poi-culture)"></i>Văn hóa</span>
          </div>
        </div>
      </section>

      <!-- 4. Trip Card & Stop Row -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>4. Trip Card &amp; Itinerary Stop Row</h2>
          <span>Không lồng card trong card · Phân tách bằng hairline 1px</span>
        </div>
        <div class="kit-grid-2">
          <div class="trip-card">
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <strong style="font-family:var(--font-display);font-size:15px;">Đà Nẵng 3 ngày: Biển &amp; Sông Hàn</strong>
              <span class="t-chip is-active" style="height:24px;font-size:11px;">Đang mở</span>
            </div>
            <div class="mono" style="display:flex;gap:14px;margin-top:8px;font-size:12px;color:var(--ink-muted);">
              <span>12–14/06</span><span>14 điểm</span><span>1,70 tr</span><span>28,4 km</span>
            </div>
          </div>
          <div style="border:1px solid var(--border);border-radius:var(--r-md);overflow:hidden;">
            <div class="stop-row is-active">
              <span class="stop-num">1</span>
              <div style="flex:1;">
                <div style="display:flex;justify-content:space-between;"><h3 class="stop-title">Bãi biển Mỹ Khê</h3><span class="mono" style="font-size:12px;font-weight:600;">Miễn phí</span></div>
                <div class="stop-meta"><span class="mono">08:00</span><span><i class="poi-dot" style="background:var(--poi-beach)"></i> Biển</span></div>
              </div>
            </div>
            <div class="stop-row" style="border-bottom:none;">
              <span class="stop-num">2</span>
              <div style="flex:1;">
                <div style="display:flex;justify-content:space-between;"><h3 class="stop-title">Hải sản Năm Đảnh</h3><span class="mono" style="font-size:12px;font-weight:600;">320k</span></div>
                <div class="stop-meta"><span class="mono">12:30</span><span><i class="poi-dot" style="background:var(--poi-food)"></i> Ẩm thực</span></div>
              </div>
            </div>
          </div>
        </div>
      </section>

      <!-- 5. Route Playback HUD & Expense Bar & Group Vote Card -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>5. Route Playback HUD, Expense Bar &amp; Group Vote Card</h2>
          <span>Các component lõi của F1, F4 và F5</span>
        </div>
        <div class="kit-grid-2">
          <div style="display:flex;flex-direction:column;gap:14px;">
            <div class="hud-pill">
              <span class="hud-play">${IC.play} Phát tuyến</span>
              <div style="flex:1;">
                <div style="display:flex;justify-content:space-between;font-size:11px;font-weight:600;margin-bottom:4px;"><span>Mỹ Khê → Chùa Linh Ứng</span><span class="mono">42%</span></div>
                <div class="progress-track"><div style="width:42%;background:var(--primary);"></div></div>
              </div>
              <span class="mono" style="font-size:11.5px;font-weight:700;">1x</span>
              <span class="mono" style="font-size:11.5px;font-weight:700;padding:2px 6px;border-radius:6px;background:var(--surface-muted);">3D</span>
            </div>

            <div class="vote-card">
              <div style="display:flex;justify-content:space-between;font-size:12.5px;font-weight:700;">
                <span>Ngân sách chuyến đi</span>
                <span class="mono" style="color:var(--primary);">Còn 2,30 tr / 4,00 tr</span>
              </div>
              <div class="progress-track" style="height:8px;gap:2px;">
                <div style="width:24%;background:var(--poi-food);"></div>
                <div style="width:11%;background:var(--poi-checkin);"></div>
                <div style="width:8%;background:var(--poi-culture);"></div>
              </div>
            </div>
          </div>

          <div class="vote-card" style="border-color:var(--border-tactile);">
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <strong style="font-family:var(--font-display);font-size:14px;">Hải sản Năm Đảnh · Sơn Trà</strong>
              <span class="mono" style="font-size:12px;font-weight:700;color:var(--primary);">3/4 đồng ý</span>
            </div>
            <div class="progress-track"><div style="width:75%;background:var(--primary);"></div></div>
            <div style="display:flex;justify-content:space-between;align-items:center;">
              <div class="avatar-stack">
                <span class="avatar-dot">AN</span><span class="avatar-dot">MI</span><span class="avatar-dot">VY</span>
              </div>
              <span class="t-btn t-btn-primary" style="height:30px;padding:0 12px;font-size:12px;">${IC.check} Đã bình chọn</span>
            </div>
          </div>
        </div>
      </section>

      <!-- 6. System States: Hover / Empty / Loading / Error -->
      <section class="kit-section">
        <div class="kit-head">
          <h2>6. Trạng thái hệ thống (Hover · Empty · Loading · Error)</h2>
          <span>Ngôn ngữ hướng hành động, trung thực, không viết chung chung</span>
        </div>
        <div class="kit-grid-4">
          <div class="state-box">
            <span class="state-label">HOVER / SELECTED</span>
            <div class="stop-row is-active" style="padding:10px 12px;border-radius:8px;border:1.5px solid var(--primary);">
              <span class="stop-num">1</span>
              <div><div class="stop-title" style="font-size:13px;">Cầu Rồng Đà Nẵng</div><div class="stop-meta">Đang chọn trên bản đồ 3D</div></div>
            </div>
          </div>

          <div class="state-box">
            <span class="state-label">EMPTY STATE</span>
            <div style="font-size:12.5px;color:var(--ink-muted);">Chưa có điểm dừng nào trong chuyến đi này.</div>
            <button type="button" class="t-btn t-btn-outline" style="height:32px;font-size:12px;align-self:flex-start;">Mở Chuyến đi để thêm điểm</button>
          </div>

          <div class="state-box">
            <span class="state-label">LOADING (SKELETON)</span>
            <div class="skeleton-line" style="width:70%;"></div>
            <div class="skeleton-line" style="width:92%;"></div>
            <div class="skeleton-line" style="width:54%;"></div>
          </div>

          <div class="state-box" style="border-color:var(--danger);background:var(--danger-soft);">
            <span class="state-label" style="color:var(--danger);">ERROR STATE</span>
            <div style="display:flex;align-items:flex-start;gap:7px;font-size:12.5px;color:var(--danger);">
              ${IC.alert}
              <span>Không thể tải tuyến đường từ máy chủ định tuyến.</span>
            </div>
            <button type="button" class="t-btn t-btn-outline" style="height:30px;font-size:11.5px;align-self:flex-start;">Thử lại</button>
          </div>
        </div>
      </section>
    `;
  }

  // =========================================================================
  // INTERACTIONS (View Tabs, Feat Filter, Device Filter, Theme, Zoom, Lightbox)
  // =========================================================================
  let activeFeat = "all";
  let activeDevice = "both";

  function applyFilters() {
    document.querySelectorAll(".artboard-card").forEach((card) => {
      const matchFeat = activeFeat === "all" || card.dataset.feat === activeFeat;
      const matchDev = activeDevice === "both" || card.dataset.device === activeDevice;
      card.hidden = !(matchFeat && matchDev);
    });
  }

  function openLightbox(ab) {
    const lb = document.getElementById("lightbox");
    document.getElementById("lb-badge").textContent = ab.badge;
    document.getElementById("lb-title").textContent = ab.title;
    document.getElementById("lb-meta").textContent = ab.dim;
    document.getElementById("lb-body").innerHTML = ab.html;
    lb.hidden = false;
  }

  function closeLightbox() {
    document.getElementById("lightbox").hidden = true;
  }

  function wireStudio() {
    // View 1 / View 2 tabs
    document.querySelectorAll("[data-set-view]").forEach((btn) => {
      btn.addEventListener("click", () => {
        const view = btn.dataset.setView;
        document.documentElement.dataset.view = view;
        document.getElementById("view-screens").hidden = view !== "screens";
        document.getElementById("view-components").hidden = view !== "components";
        document.querySelectorAll("[data-set-view]").forEach((b) => {
          const active = b.dataset.setView === view;
          b.classList.toggle("is-active", active);
          b.setAttribute("aria-selected", String(active));
        });
      });
    });

    // Feat filter pills
    document.querySelectorAll("[data-feat-filter]").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeFeat = btn.dataset.featFilter;
        document.querySelectorAll("[data-feat-filter]").forEach((b) => {
          b.classList.toggle("is-active", b.dataset.featFilter === activeFeat);
        });
        applyFilters();
      });
    });

    // Device filter
    document.querySelectorAll("[data-set-device]").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeDevice = btn.dataset.setDevice;
        document.querySelectorAll("[data-set-device]").forEach((b) => {
          b.classList.toggle("is-active", b.dataset.setDevice === activeDevice);
        });
        applyFilters();
      });
    });

    // Zoom toggle
    document.getElementById("zoom-toggle").addEventListener("click", () => {
      const next = document.documentElement.dataset.zoom === "100" ? "75" : "100";
      document.documentElement.dataset.zoom = next;
      document.getElementById("zoom-label").textContent = `${next}%`;
    });

    // Global Light/Dark toggle
    document.getElementById("theme-toggle").addEventListener("click", () => {
      const next = document.documentElement.dataset.theme === "light" ? "dark" : "light";
      document.documentElement.dataset.theme = next;
      document.getElementById("theme-label").textContent = next === "light" ? "Light" : "Dark";
    });

    // Lightbox close
    document.querySelectorAll("[data-close-lightbox]").forEach((el) => {
      el.addEventListener("click", closeLightbox);
    });
    window.addEventListener("keydown", (e) => {
      if (e.key === "Escape") closeLightbox();
    });
  }

  renderScreens();
  renderComponentKit();
  wireStudio();
  applyFilters();
})();
