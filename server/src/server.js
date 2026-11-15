const http = require('http');
const app = require('./app');
const connectDB = require('./config/db');
const { initSockets } = require('./sockets');
const { PORT } = require('./config/env');

(async () => {
  await connectDB();
  const server = http.createServer(app);
  initSockets(server); require('./services/journeyScheduler').start(); require('./services/membershipExpiry').start();
  server.listen(PORT, () => console.log(`FamSafe server running on http://localhost:${PORT}`));
})();
