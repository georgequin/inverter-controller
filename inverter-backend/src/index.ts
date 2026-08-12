import 'dotenv/config';
import http from 'http';
import express from 'express';
import cors from 'cors';

import routes from './routes/inverter.routes';
import { initWebSocket } from './websocket/ws.server';
import { getLatest } from './services/inverter.service';
import { prisma } from './db';

const app = express();
app.use(express.json({ limit: '64kb' }));

const origins = (process.env.CORS_ORIGINS || '*').split(',').map((s) => s.trim());
app.use(cors({ origin: origins.includes('*') ? true : origins }));

// Health check (no auth) - handy for load balancers / uptime pings.
app.get('/health', (_req, res) => res.json({ ok: true, ts: new Date().toISOString() }));

app.use('/api/inverter', routes);

// 404 fallthrough
app.use((_req, res) => res.status(404).json({ error: 'Not found' }));

const server = http.createServer(app);
initWebSocket(server, getLatest);

const PORT = Number(process.env.PORT) || 3000;
server.listen(PORT, () => {
  console.log(`Inverter backend listening on :${PORT}`);
  console.log(`WebSocket at ws://<host>:${PORT}/ws`);
});

// Graceful shutdown
async function shutdown(sig: string): Promise<void> {
  console.log(`\n${sig} received, shutting down...`);
  server.close();
  await prisma.$disconnect();
  process.exit(0);
}
process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
