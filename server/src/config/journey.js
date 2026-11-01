require('dotenv').config();

// Read at call time so tests can change process.env.
function jcfg() {
  const e = process.env;
  const test = e.NODE_ENV === 'test';
  return {
    geocoderUrl: String(e.FAMSAFE_GEOCODER_URL || 'https://nominatim.openstreetmap.org').replace(/\/+$/, ''),
    routerUrl: String(e.FAMSAFE_ROUTER_URL || 'https://router.project-osrm.org').replace(/\/+$/, ''),
    // Nominatim requires an identifying User-Agent. Set this to your own app name and contact email.
    userAgent: e.FAMSAFE_HTTP_USER_AGENT || 'FamSafe/1.0 (set FAMSAFE_HTTP_USER_AGENT to your contact email)',
    geocoderGapMs: test ? 0 : (Number(e.FAMSAFE_GEOCODER_GAP_MS) || 1100),
    retentionDays: Math.max(1, Number(e.FAMSAFE_JOURNEY_RETENTION_DAYS) || 7),
    timezone: e.FAMSAFE_TIMEZONE || 'Asia/Kolkata',
  };
}

module.exports = { jcfg };