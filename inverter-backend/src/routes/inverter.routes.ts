import { Router } from 'express';
import * as c from '../controllers/inverter.controller';
import { requireAppKey, requireDeviceToken } from '../middleware/auth';

const router = Router();

// ---------- Device endpoints (ESP8266, x-device-token) ----------
router.post('/data', requireDeviceToken, c.ingest);
router.get('/commands/next', requireDeviceToken, c.pullNextCommand);
router.post('/commands/:id/result', requireDeviceToken, c.reportCommandResult);

// ---------- App endpoints: reads (x-api-key) ----------
router.get('/latest', requireAppKey, c.latest);
router.get('/history', requireAppKey, c.history);
router.get('/stats/today', requireAppKey, c.statsToday);

// ---------- App endpoints: control (x-api-key) ----------
router.get('/commands/catalog', requireAppKey, c.commandCatalog);
router.get('/commands', requireAppKey, c.listCommands);
router.get('/commands/:id', requireAppKey, c.getCommand);
router.post('/commands', requireAppKey, c.createCommand);

export default router;
