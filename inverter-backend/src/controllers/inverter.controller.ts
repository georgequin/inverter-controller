// Request handlers. Thin layer over the services + WebSocket broadcast.
import type { Request, Response } from 'express';
import * as invSvc from '../services/inverter.service';
import * as cmdSvc from '../services/command.service';
import { catalogList } from '../services/pi30.commands';
import { broadcast } from '../websocket/ws.server';

type AsyncHandler = (req: Request, res: Response) => Promise<unknown>;

function wrap(fn: AsyncHandler) {
  return (req: Request, res: Response): void => {
    fn(req, res).catch((e: unknown) => {
      console.error(e);
      const message = e instanceof Error ? e.message : 'Bad request';
      res.status(400).json({ error: message });
    });
  };
}

// ---- Device: ingest a reading (also tells device if commands wait) ----
export const ingest = wrap(async (req, res) => {
  const reading = await invSvc.saveReading(req.body || {});
  broadcast('reading', reading);
  const pendingCommands = await cmdSvc.countPending();
  res.json({ ok: true, id: reading.id, pendingCommands });
});

// ---- App: reads ----
export const latest = wrap(async (_req, res) => {
  res.json(await invSvc.getLatest());
});

export const history = wrap(async (req, res) => {
  const { from, to, limit } = req.query as Record<string, string>;
  res.json(await invSvc.getHistory({ from, to, limit }));
});

export const statsToday = wrap(async (req, res) => {
  res.json(await invSvc.getStatsForDay((req.query.date as string) || undefined));
});

// ---- App: control ----
export const commandCatalog = wrap(async (_req, res) => {
  res.json(catalogList());
});

// POST /commands  { type, params }  OR  { rawCommand }
export const createCommand = wrap(async (req, res) => {
  const { type, params, rawCommand } = (req.body || {}) as {
    type?: string;
    params?: Record<string, unknown>;
    rawCommand?: string;
  };
  const createdBy = req.get('x-client-id') || 'app';
  let cmd;
  if (rawCommand) cmd = await cmdSvc.enqueueRaw(rawCommand, createdBy);
  else if (type) cmd = await cmdSvc.enqueueTyped(type, params || {}, createdBy);
  else throw new Error('Provide either { type, params } or { rawCommand }');
  broadcast('command', cmd);
  res.status(201).json(cmd);
});

export const listCommands = wrap(async (req, res) => {
  res.json(await cmdSvc.listCommands({ limit: req.query.limit as string }));
});

export const getCommand = wrap(async (req, res) => {
  const cmd = await cmdSvc.getCommand(req.params.id);
  if (!cmd) {
    res.status(404).json({ error: 'not found' });
    return;
  }
  res.json(cmd);
});

// ---- Device: command channel ----
export const pullNextCommand = wrap(async (_req, res) => {
  const cmd = await cmdSvc.pullNext();
  if (!cmd) {
    res.status(204).end(); // nothing pending
    return;
  }
  broadcast('command', cmd);
  res.json({ id: cmd.id, command: cmd.rawCommand });
});

export const reportCommandResult = wrap(async (req, res) => {
  const { status, response } = (req.body || {}) as { status?: string; response?: string };
  const cmd = await cmdSvc.reportResult(req.params.id, status || '', response);
  broadcast('command', cmd);
  res.json(cmd);
});
