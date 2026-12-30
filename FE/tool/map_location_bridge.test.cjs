const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const html = fs.readFileSync(path.join(__dirname, '../web/map_embed.html'), 'utf8');
const script = [...html.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script>/g)]
  .map(match => match[1]).find(text => text.includes('function setUserLocation'));

function fixture() {
  const maps = [], markers = [], listeners = {}, messages = [], errors = [], frames = [];
  let now = 0;
  class Map {
    constructor(options = {}) {
      this.options = options;
      this.handlers = {};
      this.cameras = [];
      this.sources = {};
      this.addedLayers = [];
      this.zoom = options.zoom ?? 15.4;
      maps.push(this);
    }
    on(event, handler) { (this.handlers[event] ??= []).push(handler); }
    emit(event, payload = {}) { for (const handler of this.handlers[event] ?? []) handler(payload); }
    addControl() {}
    getLayer(id) { return id === 'buildings' || this.addedLayers.some(l => l.layer.id === id); }
    getSource(id) { return this.sources[id]; }
    addSource(id, source) { this.sources[id] = { ...source, setData(data) { this.data = data; } }; }
    addLayer(layer, beforeId) { this.addedLayers.push({ layer, beforeId }); }
    setPaintProperty() {}
    setLayoutProperty() {}
    setLight() {}
    getZoom() { return this.zoom; }
    fitBounds() { this.zoom = 13.5; }
    easeTo(camera) { this.cameras.push(camera); if (camera.zoom !== undefined) this.zoom = camera.zoom; }
  }
  class Marker {
    constructor(options = {}) {
      markers.push(this);
      this.options = options;
      this.element = options.element;
      this.removed = false;
      this.rotation = 0;
    }
    setLngLat(point) { this.point = [...point]; return this; }
    setRotation(angle) { this.rotation = angle; return this; }
    addTo() { return this; }
    remove() { this.removed = true; }
  }
  class LngLatBounds {
    extend() { return this; }
  }
  function makeElement() {
    const classes = new Set();
    const handlers = {};
    const children = [];
    return {
      style: {},
      children,
      classList: {
        toggle(name, force) {
          if (force === undefined) {
            if (classes.has(name)) { classes.delete(name); return false; }
            classes.add(name); return true;
          }
          if (force) classes.add(name); else classes.delete(name);
          return Boolean(force);
        },
        contains(name) { return classes.has(name); },
      },
      addEventListener(event, fn) { (handlers[event] ??= []).push(fn); },
      trigger(event, payload = { stopPropagation() {} }) {
        for (const fn of handlers[event] ?? []) fn(payload);
      },
      append(...nodes) { children.push(...nodes); },
    };
  }
  const parent = { postMessage: message => messages.push(JSON.parse(message)) };
  const window = { location: { origin: 'http://localhost:5501', search: '' }, parent,
    addEventListener: (event, handler) => { listeners[event] = handler; } };
  const context = vm.createContext({ window, document: {
    baseURI: 'http://localhost:5501/map_embed.html',
    documentElement: { classList: { toggle() {} } },
    body: { style: {} },
    getElementById: () => ({ style: {}, hidden: false }),
    createElement: () => makeElement(),
  }, maplibregl: { Map, Marker, LngLatBounds, addProtocol() {}, NavigationControl: class {}, FullscreenControl: class {} },
  pmtiles: { Protocol: class { tile() {} } }, basemaps: { layers: () => [], namedFlavor: () => ({}) },
  URL, URLSearchParams, performance: { now: () => now }, cancelAnimationFrame() {},
  requestAnimationFrame: fn => { frames.push(fn); return frames.length; },
  console: { error: (...args) => errors.push(args) },
  });
  vm.runInContext(script, context);
  const send = (data, extra = {}) => listeners.message({ data: JSON.stringify(data),
    origin: window.location.origin, source: parent, ...extra });
  const advanceTo = ms => { now = ms; const fn = frames.pop(); if (fn) fn(now); };
  return { map: maps[0], markers, messages, errors, send, advanceTo };
}

test('latest location waits for map readiness and then moves on every fix', () => {
  const f = fixture();
  f.send({ type: 'setUserLocation', latitude: 16.05, longitude: 108.2, follow: true });
  f.send({ type: 'setUserLocation', latitude: 16.0502, longitude: 108.2002, follow: true });
  assert.equal(f.markers.length, 0);
  f.map.emit('load');
  assert.deepEqual(f.markers[0].point, [108.2002, 16.0502]);
  assert.equal(f.map.cameras.at(-1).zoom, 16);
  f.send({ type: 'setUserLocation', latitude: 16.0504, longitude: 108.2004, follow: true });
  assert.equal(f.markers.length, 1);
  assert.deepEqual(f.markers[0].point, [108.2004, 16.0504]);
  assert.equal(f.map.cameras.at(-1).zoom, undefined);
  assert.deepEqual(f.errors, []);
});

test('manual pan releases camera while marker keeps moving; recenter restores it', () => {
  const f = fixture(); f.map.emit('load');
  f.send({ type: 'setUserLocation', latitude: 16.05, longitude: 108.2, follow: true });
  f.map.emit('dragstart', { originalEvent: {} });
  assert.equal(f.messages.at(-1).type, 'mapUserPan');
  const calls = f.map.cameras.length;
  f.send({ type: 'setUserLocation', latitude: 16.06, longitude: 108.21, follow: false });
  assert.deepEqual(f.markers[0].point, [108.21, 16.06]);
  assert.equal(f.map.cameras.length, calls);
  f.send({ type: 'setUserLocation', latitude: 16.06, longitude: 108.21, follow: true, recenter: true });
  assert.equal(f.map.cameras.at(-1).zoom, 16);
});

test('clear removes live marker and clears a fix pending before map load', () => {
  const f = fixture();
  f.send({ type: 'setUserLocation', latitude: 16.05, longitude: 108.2 });
  f.send({ type: 'clearUserLocation' }); f.map.emit('load');
  assert.equal(f.markers.length, 0);
  f.send({ type: 'setUserLocation', latitude: 16.05, longitude: 108.2 });
  f.send({ type: 'clearUserLocation' });
  assert.equal(f.markers[0].removed, true);
});

test('wrong origin/source and invalid coordinates cannot create or move a marker', () => {
  const f = fixture(); f.map.emit('load');
  const data = { type: 'setUserLocation', latitude: 16.05, longitude: 108.2 };
  f.send(data, { origin: 'https://other.example' });
  f.send(data, { source: {} });
  f.send({ ...data, latitude: 91 }); f.send({ ...data, longitude: null });
  assert.equal(f.markers.length, 0);
  f.send(data); assert.equal(f.markers.length, 1);
});

test('GPS outside the local archive does not move the camera to a blank region', () => {
  const f = fixture(); f.map.emit('load');
  f.send({ type: 'setUserLocation', latitude: 21.03, longitude: 105.85, follow: true, recenter: true });
  assert.equal(f.map.cameras.length, 0);
  assert.equal(f.messages.at(-1).type, 'mapCoverage');
  assert.equal(f.messages.at(-1).inside, false);
  f.send({ type: 'setUserLocation', latitude: 16.06, longitude: 108.22, follow: true });
  assert.equal(f.messages.at(-1).inside, true);
  assert.equal(f.map.cameras.length, 1);
});

test('frame reports actual map readiness and load failure separately from GPS', () => {
  const f = fixture();
  assert.equal(f.messages.length, 0);
  f.map.emit('error', { error: new Error('tile source unavailable') });
  assert.equal(f.messages.at(-1).type, 'mapError');
  f.map.emit('load');
  assert.equal(f.messages.at(-1).type, 'mapError');
  const healthy = fixture();
  healthy.map.emit('load');
  assert.equal(healthy.messages.at(-1).type, 'mapReady');
});

test('3D buildings use valid vector source at minzoom 12 and route draws beneath buildings', () => {
  const f = fixture();
  const style = f.map.options.style;
  assert.equal(style.sources.protomaps.tileSize, undefined);
  const buildings = style.layers.find(layer => layer.id === 'buildings');
  assert.equal(buildings.source, 'protomaps');
  assert.equal(buildings.minzoom, 12);

  f.map.emit('load');
  f.send({
    type: 'setRoute',
    stops: [
      { id: '1', title: 'A', latitude: 16.0603, longitude: 108.2235 },
      { id: '2', title: 'B', latitude: 16.0610, longitude: 108.2470 },
    ],
    route: {
      quality: 'road_route',
      geometry: {
        type: 'LineString',
        coordinates: [
          [108.2235, 16.0603],
          [108.2235, 16.0603],
          [108.2350, 16.0608],
          [108.2470, 16.0610],
        ],
      },
    },
  });
  assert.equal(f.map.addedLayers.find(l => l.layer.id === 'demo-route-line').beforeId, 'buildings');
  f.send({ type: 'playRoute' });
  assert.ok(f.map.cameras.at(-1).zoom >= 15.8);
  f.advanceTo(45000);
  assert.equal(f.messages.at(-1).type, 'routeFinished');

  f.send({ type: 'focusStop', latitude: 16.0610, longitude: 108.2470 });
  assert.deepEqual([...f.map.cameras.at(-1).center], [108.2470, 16.0610]);
  assert.ok(f.map.cameras.at(-1).zoom >= 16);
  assert.deepEqual(f.errors, []);
});

test('native mobile WebView bridge emits via DavelMapNative and receives via __davelMapReceive', () => {
  const nativeMessages = [];
  const maps = [], markers = [];
  class Map {
    constructor(options = {}) { this.options = options; this.handlers = {}; this.cameras = []; this.zoom = 15.5; maps.push(this); }
    on(event, handler) { (this.handlers[event] ??= []).push(handler); }
    emit(event, payload = {}) { for (const handler of this.handlers[event] ?? []) handler(payload); }
    getLayer() { return false; }
    getSource() { return null; }
    addSource() {}
    addLayer() {}
    setPaintProperty() {}
    setLayoutProperty() {}
    setLight() {}
    getZoom() { return this.zoom; }
    fitBounds() {}
    easeTo(camera) { this.cameras.push(camera); }
  }
  class Marker {
    constructor() { markers.push(this); }
    setLngLat(point) { this.point = [...point]; return this; }
    addTo() { return this; }
    remove() {}
  }
  const window = {
    location: { origin: 'https://api.example.com', search: '' },
    parent: null,
    DavelMapNative: { postMessage: payload => nativeMessages.push(JSON.parse(payload)) },
    addEventListener() {},
  };
  window.parent = window;
  const context = vm.createContext({
    window,
    document: {
      baseURI: 'https://api.example.com/v1/maps/embed',
      documentElement: { classList: { toggle() {} } },
      body: { style: {} },
      getElementById: () => ({ style: {}, hidden: false }),
      createElement: () => ({ style: {}, append() {} }),
    },
    maplibregl: { Map, Marker, LngLatBounds: class { extend() { return this; } }, addProtocol() {} },
    pmtiles: { Protocol: class { tile() {} } },
    URL, URLSearchParams, performance: { now: () => 0 }, cancelAnimationFrame() {},
    requestAnimationFrame: () => 1,
    console: { error() {} },
  });
  vm.runInContext(script, context);
  assert.equal(
    maps[0].options.style.sources.protomaps.url,
    'pmtiles://https://api.example.com/v1/maps/danang.pmtiles',
  );
  maps[0].emit('load');
  assert.equal(nativeMessages.at(-1).type, 'mapReady');

  window.__davelMapReceive(JSON.stringify({
    type: 'setUserLocation',
    latitude: 16.061,
    longitude: 108.227,
    follow: true,
    recenter: true,
  }));
  assert.deepEqual(markers[0].point, [108.227, 16.061]);
  maps[0].emit('dragstart', { originalEvent: {} });
  assert.equal(nativeMessages.at(-1).type, 'mapUserPan');
});

test('timed route playback pauses at scheduled stops, awaits departure confirmation (+20m flex), and shifts lighting from morning to night', () => {
  const f = fixture();
  f.map.emit('load');
  f.send({
    type: 'setRoute',
    stops: [
      { id: 's1', title: 'Bãi biển Mỹ Khê', time: '08:00', durationMinutes: 90, latitude: 16.0595, longitude: 108.2468 },
      { id: 's2', title: 'Cầu Rồng', time: '16:30', durationMinutes: 60, latitude: 16.0611, longitude: 108.2274 },
      { id: 's3', title: 'Chợ đêm Sơn Trà', time: '19:30', durationMinutes: 60, latitude: 16.0622, longitude: 108.2345 },
    ],
    route: {
      quality: 'road_route',
      geometry: {
        type: 'LineString',
        coordinates: [
          [108.2468, 16.0595],
          [108.2370, 16.0605],
          [108.2274, 16.0611],
          [108.2345, 16.0622],
        ],
      },
    },
  });
  f.send({ type: 'playRoute' });
  let clockMs = 0;
  const runUntil = (predicate, maxSteps = 80) => {
    for (let i = 0; i < maxSteps; i++) {
      if (predicate()) return true;
      clockMs += 500;
      f.advanceTo(clockMs);
    }
    return predicate();
  };

  // Stop 1 arrives and waits for confirmation instead of auto-departing
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 0)));
  const firstPrompt = f.messages.find(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 0);
  assert.equal(firstPrompt.title, 'Bãi biển Mỹ Khê');
  assert.equal(firstPrompt.nextTitle, 'Cầu Rồng');
  assert.equal(firstPrompt.flexWindowMinutes, 20);
  assert.equal(firstPrompt.isLastStop, false);

  // User taps "Ở lại +20 phút", clock shifts by +20m and prompts again
  f.send({ type: 'extendStop' });
  assert.ok(runUntil(() => f.messages.filter(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 0).length === 2));
  const extendedPrompt = f.messages.filter(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 0)[1];
  assert.equal(extendedPrompt.departMinutes, firstPrompt.departMinutes + 20);

  // User confirms departure -> drives calmly to Stop 2 -> waits for confirmation
  f.send({ type: 'continueRoute' });
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 1)));

  // Confirm Stop 2 -> drives calmly to Stop 3 (last stop) -> waits for final confirmation
  f.send({ type: 'continueRoute' });
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 2 && m.isLastStop === true)));

  // Confirm Stop 3 -> finishes cleanly
  f.send({ type: 'continueRoute' });
  assert.equal(f.messages.at(-1).type, 'routeFinished');

  const arrivals = f.messages.filter(m => m.type === 'routeStopArrived');
  assert.equal(arrivals.length, 3);
  const tones = new Set(f.messages.filter(m => m.type === 'routeTick').map(m => m.tone));
  assert.ok(tones.has('a') || tones.has('noon'), 'expected daytime tone');
  assert.ok(tones.has('dusk') || tones.has('b'), 'expected dusk/night tone');
  assert.deepEqual(f.errors, []);
});

test('overview shows all stops without route line; active playback shows only current 2-stop leg and restores all stops when finished', () => {
  const f = fixture();
  f.map.emit('load');
  f.send({
    type: 'setRoute',
    stops: [
      { id: 's1', title: 'Mỹ Khê', time: '08:00', durationMinutes: 60, latitude: 16.0595, longitude: 108.2468 },
      { id: 's2', title: 'Cầu Rồng', time: '10:00', durationMinutes: 60, latitude: 16.0611, longitude: 108.2274 },
      { id: 's3', title: 'Chợ Hàn', time: '12:00', durationMinutes: 60, latitude: 16.0680, longitude: 108.2242 },
    ],
    route: {
      quality: 'road_route',
      geometry: {
        type: 'LineString',
        coordinates: [
          [108.2468, 16.0595],
          [108.2370, 16.0605],
          [108.2274, 16.0611],
          [108.2258, 16.0645],
          [108.2242, 16.0680],
        ],
      },
    },
  });

  // Idle overview: all 3 stop markers visible, route line hidden, no demo car.
  const idleActiveMarkers = f.markers.filter(m => !m.removed);
  assert.equal(idleActiveMarkers.length, 3);
  assert.equal(f.map.sources['demo-route'].data.geometry.coordinates.length, 0);

  // Start playback: shows ONLY 2 consecutive leg stops (1 -> 2) + car marker + active leg route!
  f.send({ type: 'playRoute' });
  const leg1Markers = f.markers.filter(m => !m.removed);
  assert.equal(leg1Markers.length, 3); // 2 leg stops + 1 car marker
  assert.ok(f.map.sources['demo-route'].data.geometry.coordinates.length >= 2);

  let clockMs = 0;
  const runUntil = (predicate, maxSteps = 90) => {
    for (let i = 0; i < maxSteps; i++) {
      if (predicate()) return true;
      clockMs += 500;
      f.advanceTo(clockMs);
    }
    return predicate();
  };

  // Finish stop 1 -> confirm -> reach stop 2: stop 1 dropped, now only stops 2 -> 3 + car!
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 0)));
  f.send({ type: 'continueRoute' });
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 1)));
  const leg2Markers = f.markers.filter(m => !m.removed);
  assert.equal(leg2Markers.length, 3); // stops 2 & 3 + car (stop 1 removed!)
  assert.ok(!leg2Markers.some(m => Math.abs(m.point[0] - 108.2468) < 1e-4 && Math.abs(m.point[1] - 16.0595) < 1e-4));

  // Finish stop 2 -> stop 3 -> confirm finish: restores all 3 stop markers & clears route line!
  f.send({ type: 'continueRoute' });
  assert.ok(runUntil(() => f.messages.some(m => m.type === 'routeStopReadyToDepart' && m.stopIndex === 2)));
  f.send({ type: 'continueRoute' });
  assert.equal(f.messages.at(-1).type, 'routeFinished');
  const finishedMarkers = f.markers.filter(m => !m.removed);
  assert.equal(finishedMarkers.length, 3); // all 3 stops restored, car removed
  assert.equal(f.map.sources['demo-route'].data.geometry.coordinates.length, 0);
  assert.deepEqual(f.errors, []);
});

test('stop and car marker roots never override MapLibre positioning, support single-stop trips, and click-to-focus emits stopSelected', () => {
  // CSS guard: .stop-marker-root and .car-marker-root must not declare position:relative or transform
  const styleBlock = html.match(/<style>([\s\S]*?)<\/style>/)[1];
  const rootRule = styleBlock.match(/\.stop-marker-root\s*\{([^}]*)\}/)[1];
  const carRootRule = styleBlock.match(/\.car-marker-root\s*\{([^}]*)\}/)[1];
  assert.ok(!/position\s*:/.test(rootRule), '.stop-marker-root must not set CSS position');
  assert.ok(!/transform\s*:/.test(rootRule), '.stop-marker-root must not set CSS transform');
  assert.ok(!/position\s*:/.test(carRootRule), '.car-marker-root must not set CSS position');
  assert.ok(!/transform\s*:/.test(carRootRule), '.car-marker-root must not set CSS transform');

  const f = fixture();
  f.map.emit('load');
  // Single-stop trip renders its marker and centers cleanly on that exact coordinate
  f.send({
    type: 'setRoute',
    stops: [
      { id: 'only', title: 'Cầu Rồng', time: '09:00', durationMinutes: 45, latitude: 16.0611, longitude: 108.2274 },
    ],
    route: null,
  });
  let active = f.markers.filter(m => !m.removed);
  assert.equal(active.length, 1);
  assert.equal(active[0].element.className, 'stop-marker-root');
  assert.deepEqual(active[0].point, [108.2274, 16.0611]);
  assert.deepEqual([...f.map.cameras.at(-1).center], [108.2274, 16.0611]);

  // Multi-stop trip: clicking marker 2 focuses exact coordinate and emits stopSelected(1)
  f.send({
    type: 'setRoute',
    stops: [
      { id: 's1', title: 'Bãi biển Mỹ Khê', time: '08:00', latitude: 16.0595, longitude: 108.2468 },
      { id: 's2', title: 'Chợ Hàn', time: '11:00', latitude: 16.0680, longitude: 108.2242 },
    ],
    route: null,
  });
  active = f.markers.filter(m => !m.removed);
  assert.equal(active.length, 2);
  active[1].element.trigger('click');
  assert.equal(active[1].element.classList.contains('is-selected'), true);
  assert.equal(active[0].element.classList.contains('is-selected'), false);
  assert.deepEqual([...f.map.cameras.at(-1).center], [108.2242, 16.0680]);
  assert.deepEqual(f.messages.at(-1), { type: 'stopSelected', stopIndex: 1 });
  assert.deepEqual(f.errors, []);
});
