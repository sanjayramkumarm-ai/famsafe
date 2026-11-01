const svc = require('./journey.service');

let timer = null;

// Checks for overdue journeys once a minute. Disabled in tests.
function start() {
  if (process.env.NODE_ENV === 'test' || timer) return timer;
  timer = setInterval(() => {
    svc.tick().catch((e) => console.warn('journey scheduler error:', e.message));
  }, 60 * 1000);
  if (timer.unref) timer.unref();
  console.log('journey scheduler started');
  return timer;
}

module.exports = { start };