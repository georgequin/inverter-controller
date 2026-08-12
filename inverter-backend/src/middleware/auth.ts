// Simple header-based auth. Two separate secrets:
//   - API_KEY      : the mobile/web app (control + settings + reads)
//   - DEVICE_TOKEN : the ESP8266 device (ingest data + pull commands)
//
// Constant-time compare to avoid timing leaks.
import type { Request, Response, NextFunction } from 'express';
import crypto from 'crypto';

function safeEqual(a: string | undefined, b: string | undefined): boolean {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const ab = Buffer.from(a);
  const bb = Buffer.from(b);
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

export function requireAppKey(req: Request, res: Response, next: NextFunction): void {
  const key = req.get('x-api-key');
  if (!process.env.API_KEY) {
    res.status(500).json({ error: 'Server API_KEY not configured' });
    return;
  }
  if (!safeEqual(key, process.env.API_KEY)) {
    res.status(401).json({ error: 'Invalid or missing x-api-key' });
    return;
  }
  next();
}

export function requireDeviceToken(req: Request, res: Response, next: NextFunction): void {
  const tok = req.get('x-device-token');
  if (!process.env.DEVICE_TOKEN) {
    res.status(500).json({ error: 'Server DEVICE_TOKEN not configured' });
    return;
  }
  if (!safeEqual(tok, process.env.DEVICE_TOKEN)) {
    res.status(401).json({ error: 'Invalid or missing x-device-token' });
    return;
  }
  next();
}
