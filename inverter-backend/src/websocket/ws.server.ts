// WebSocket hub. The mobile/web app connects to ws(s)://host/ws and
// receives real-time events:
//   { type: 'reading', data: {...} }        - new inverter snapshot
//   { type: 'command', data: {...} }        - command status change
//   { type: 'hello',   data: { latest } }   - sent once on connect
import { WebSocketServer, WebSocket } from 'ws';
import type { Server } from 'http';

type LiveWs = WebSocket & { isAlive?: boolean };

let wss: WebSocketServer | null = null;

export function initWebSocket(server: Server, getLatest: () => Promise<unknown>): WebSocketServer {
  wss = new WebSocketServer({ server, path: '/ws' });

  wss.on('connection', async (raw: WebSocket) => {
    const ws = raw as LiveWs;
    ws.isAlive = true;
    ws.on('pong', () => { ws.isAlive = true; });

    // Send the most recent reading immediately so the UI isn't blank.
    try {
      const latest = await getLatest();
      ws.send(JSON.stringify({ type: 'hello', data: { latest } }));
    } catch {
      ws.send(JSON.stringify({ type: 'hello', data: { latest: null } }));
    }
  });

  // Heartbeat: drop dead connections every 30 s.
  const interval = setInterval(() => {
    if (!wss) return;
    wss.clients.forEach((raw) => {
      const ws = raw as LiveWs;
      if (ws.isAlive === false) return ws.terminate();
      ws.isAlive = false;
      ws.ping();
    });
  }, 30000);

  wss.on('close', () => clearInterval(interval));
  return wss;
}

export function broadcast(type: string, data: unknown): void {
  if (!wss) return;
  const msg = JSON.stringify({ type, data });
  wss.clients.forEach((ws) => {
    if (ws.readyState === ws.OPEN) ws.send(msg);
  });
}
