const { jcfg } = require('../config/journey');

const cache = new Map();
const TTL = 10 * 60 * 1000;
let chain = Promise.resolve();
let lastCall = 0;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const inR = (v, lo, hi) => typeof v === 'number' && Number.isFinite(v) && v >= lo && v <= hi;

function cached(key) {
  const h = cache.get(key);
  if (h && h.exp > Date.now()) return h.val;
  cache.delete(key);
  return null;
}
function remember(key, val, ttl = TTL) {
  if (cache.size > 500) cache.delete(cache.keys().next().value);
  cache.set(key, { val, exp: Date.now() + ttl });
}

// The public Nominatim server allows at most 1 request per second, so upstream calls are queued.
function throttled(fn) {
  const gap = jcfg().geocoderGapMs;
  const run = chain.then(async () => {
    const wait = lastCall + gap - Date.now();
    if (wait > 0) await sleep(wait);
    lastCall = Date.now();
    return fn();
  });
  chain = run.catch(() => {});
  return run;
}

async function getJson(url, headers) {
  const res = await fetch(url, { headers: { Accept: 'application/json', ...headers }, signal: AbortSignal.timeout(8000) });
  let body = null;
  try { body = await res.json(); } catch (_) { /* non-JSON body */ }
  return { ok: res.ok, status: res.status, body };
}

async function search(q) {
  const query = String(q || '').trim().replace(/\s+/g, ' ');
  if (query.length < 3 || query.length > 120) return { invalid: true };
  const key = 's:' + query.toLowerCase();
  const hit = cached(key);
  if (hit) return { ok: true, results: hit };
  const c = jcfg();
  try {
    const r = await throttled(() => getJson(
      `${c.geocoderUrl}/search?format=jsonv2&limit=6&addressdetails=0&q=${encodeURIComponent(query)}`,
      { 'User-Agent': c.userAgent }
    ));
    if (r.status === 429) return { rateLimited: true };
    if (!r.ok || !Array.isArray(r.body)) return { unavailable: true };
    const results = r.body.map((p, i) => ({
      id: String(p.place_id !== undefined ? p.place_id : i),
      name: String(p.name || String(p.display_name || '').split(',')[0] || '').trim(),
      address: String(p.display_name || ''),
      latitude: Number(p.lat),
      longitude: Number(p.lon),
    })).filter((p) => p.name && inR(p.latitude, -90, 90) && inR(p.longitude, -180, 180));
    remember(key, results);
    return { ok: true, results };
  } catch (_) {
    return { unavailable: true };
  }
}

async function reverse(lat, lon) {
  if (!inR(lat, -90, 90) || !inR(lon, -180, 180)) return { invalid: true };
  const key = `v:${lat.toFixed(4)},${lon.toFixed(4)}`;
  const hit = cached(key);
  if (hit) return { ok: true, name: hit };
  const c = jcfg();
  try {
    const r = await throttled(() => getJson(
      `${c.geocoderUrl}/reverse?format=jsonv2&zoom=18&lat=${lat}&lon=${lon}`,
      { 'User-Agent': c.userAgent }
    ));
    if (r.status === 429) return { rateLimited: true };
    if (!r.ok || !r.body || typeof r.body.display_name !== 'string') return { unavailable: true };
    remember(key, r.body.display_name);
    return { ok: true, name: r.body.display_name };
  } catch (_) {
    return { unavailable: true };
  }
}

function decimate(coords, max = 800) {
  const pts = coords
    .filter((c) => Array.isArray(c) && inR(c[0], -180, 180) && inR(c[1], -90, 90))
    .map((c) => [c[1], c[0]]); // OSRM gives [lon, lat]; the app wants [lat, lon]
  if (pts.length <= max) return pts;
  const step = Math.ceil(pts.length / max);
  const out = pts.filter((_, i) => i % step === 0);
  if (out[out.length - 1] !== pts[pts.length - 1]) out.push(pts[pts.length - 1]);
  return out;
}

const PROFILES = ['driving', 'walking', 'cycling'];

async function route(from, to, profile = 'driving') {
  if (!PROFILES.includes(profile)) return { invalid: true };
  if (!inR(from.latitude, -90, 90) || !inR(from.longitude, -180, 180) || !inR(to.latitude, -90, 90) || !inR(to.longitude, -180, 180)) {
    return { invalid: true };
  }
  const key = `r:${profile}:${from.latitude.toFixed(4)},${from.longitude.toFixed(4)}:${to.latitude.toFixed(5)},${to.longitude.toFixed(5)}`;
  const hit = cached(key);
  if (hit) return { ok: true, routes: hit };
  const c = jcfg();
  const url = `${c.routerUrl}/route/v1/${profile}/${from.longitude},${from.latitude};${to.longitude},${to.latitude}` +
    '?overview=full&geometries=geojson&alternatives=true&steps=false';
  try {
    const r = await getJson(url, { 'User-Agent': c.userAgent });
    if (r.status === 429) return { rateLimited: true };
    if (r.body && r.body.code === 'NoRoute') return { noRoute: true };
    if (!r.ok || !r.body || r.body.code !== 'Ok' || !Array.isArray(r.body.routes)) return { unavailable: true };
    const routes = r.body.routes.slice(0, 3).map((rt) => ({
      distanceM: Number(rt.distance),
      durationS: Number(rt.duration),
      points: decimate((rt.geometry && rt.geometry.coordinates) || []),
    })).filter((rt) => Number.isFinite(rt.distanceM) && Number.isFinite(rt.durationS) && rt.points.length >= 2);
    if (!routes.length) return { noRoute: true };
    remember(key, routes, 2 * 60 * 1000);
    return { ok: true, routes };
  } catch (_) {
    return { unavailable: true };
  }
}

module.exports = { search, reverse, route };