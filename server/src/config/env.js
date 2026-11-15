require('dotenv').config();

const required = ['FAMSAFE_JWT_SECRET', 'FAMSAFE_JWT_REFRESH_SECRET'];
for (const key of required) {
  if (!process.env[key]) {
    console.error(`Missing env var: ${key}. Copy .env.example to .env and fill it in.`);
    process.exit(1);
  }
}

module.exports = {
  MONGO_URI: process.env.FAMSAFE_MONGO_URI || 'mongodb://127.0.0.1:27017/famsafe',
  JWT_SECRET: process.env.FAMSAFE_JWT_SECRET,
  JWT_REFRESH_SECRET: process.env.FAMSAFE_JWT_REFRESH_SECRET,
  PORT: parseInt(process.env.PORT || '4000', 10),
  CLIENT_ORIGIN: process.env.CLIENT_ORIGIN || '*',
  MAX_MEMBERS: 12,
  RAZORPAY_KEY_ID: (process.env.FAMSAFE_RAZORPAY_KEY_ID || '').trim(),
  RAZORPAY_KEY_SECRET: (process.env.FAMSAFE_RAZORPAY_KEY_SECRET || '').trim(),
  RAZORPAY_WEBHOOK_SECRET: process.env.FAMSAFE_RAZORPAY_WEBHOOK_SECRET || '',
  ACCESS_TOKEN_TTL: '15m',
  REFRESH_TOKEN_TTL_SECONDS: 60 * 60 * 24 * 90, // 90 days
  LOCATION_TTL_HOURS: 24, // LocationUpdate auto-delete after 24h
};

console.log('[rzp-debug] id=' + (process.env.FAMSAFE_RAZORPAY_KEY_ID || '').slice(0,12) + ' idLen=' + (process.env.FAMSAFE_RAZORPAY_KEY_ID || '').length + ' secLen=' + (process.env.FAMSAFE_RAZORPAY_KEY_SECRET || '').length);
