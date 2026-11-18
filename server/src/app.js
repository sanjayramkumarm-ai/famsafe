const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const rateLimit = require('express-rate-limit');
const { CLIENT_ORIGIN } = require('./config/env');

const app = express();
app.get('/health', (req, res) => res.status(200).send('ok'));
app.set('trust proxy', 2);
// FAMSAFE-CORS-START
app.use((req, res, next) => {
  const origin = req.headers.origin;
  if (origin) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
    res.setHeader('Access-Control-Allow-Methods', 'GET,POST,PATCH,PUT,DELETE,OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', req.headers['access-control-request-headers'] || 'Content-Type, Authorization');
  }
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});
// FAMSAFE-CORS-END
// famsafe-cors
app.use(require('cors')({ origin: true, methods: ['GET','POST','PATCH','PUT','DELETE','OPTIONS'], allowedHeaders: ['Content-Type','Authorization'] }));

app.use(helmet());
// duplicate cors({ origin: CLIENT_ORIGIN }) removed: the permissive cors() above already handles it
app.use(express.json({ limit: '1mb', verify: (req, res, buf) => { req.rawBody = buf; } })); // rawBody is needed for Razorpay webhook signatures
app.use(morgan('dev'));

app.get('/', (req, res) => res.json({ ok: true, service: 'famsafe' }));

app.use('/api/auth', rateLimit({ windowMs: 15 * 60 * 1000, max: 200 }));

function mount(path, file) {
  try {
    app.use(path, require(file));
    console.log('mounted', path);
  } catch (e) {
    console.warn('SKIPPED', path, '-', e.message);
  }
}

mount('/api/auth', './routes/auth.routes');
mount('/api/families', './routes/family.routes');
mount('/api/locations', './routes/location.routes');
mount('/api/journeys', './routes/journey.routes');
mount('/api/emergency', './routes/emergency.routes');
mount('/api/notifications', './routes/notification.routes');
mount('/api/places', './routes/place.routes');
mount('/api/account', './routes/account.routes');
mount('/api/account/photo', './routes/photo.routes');
mount('/api/trusted-contacts', './routes/trustedContacts.routes');
mount('/api/trusted-alerts', './routes/trustedAlert.routes');
mount('/api/webhooks', './routes/webhook.routes');
mount('/api/payment', './routes/payment.routes');
mount('/api/family', './routes/subscription.routes');
mount('/s', './routes/share.routes'); mount('/j', './routes/journeyShare.routes');
mount('/api/emergencies', './routes/emergency.routes'); // alias: the SOS screen calls /api/emergencies

mount('/api/admin', './routes/admin.routes');
mount('/api/app', './routes/app.public.routes');
mount('/api/support', './routes/app.support.routes');

app.use((req, res) => res.status(404).json({ error: 'Not found' }));
app.use((err, req, res, next) => {
  console.error(err);
  res.status(err.status || 500).json({ error: err.message || 'Server error' });
});

module.exports = app;
