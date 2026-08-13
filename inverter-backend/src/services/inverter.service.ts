// Read-pipeline data access: store readings, fetch latest/history/stats.
import { prisma } from '../db';

type ReadingBody = Record<string, unknown>;

// Fields we accept from the device (everything else is ignored).
const READING_FIELDS = [
  'gridVoltage', 'gridFrequency', 'outputVoltage', 'outputFrequency',
  'outputApparentPower', 'outputActivePower', 'outputLoadPercent',
  'busVoltage', 'batteryVoltage', 'batteryChargingCurrent',
  'batteryCapacity', 'inverterHeatSinkTemp', 'pvInputCurrent',
  'pvInputVoltage', 'pvInputPower', 'batteryDischargeCurrent',
  'deviceStatus', 'mode', 'modeName', 'rawResponse', 'linkOk',
] as const;

function pickReading(body: ReadingBody): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const f of READING_FIELDS) {
    if (body[f] !== undefined && body[f] !== null) out[f] = body[f];
  }
  return out;
}

export async function saveReading(body: ReadingBody) {
  const data = pickReading(body);
  return prisma.inverterReading.create({ data: data as any });
}

export async function getLatest() {
  return prisma.inverterReading.findFirst({ orderBy: { timestamp: 'desc' } });
}

interface HistoryQuery {
  from?: string;
  to?: string;
  limit?: string | number;
}

export async function getHistory({ from, to, limit = 1000 }: HistoryQuery) {
  const where: any = {};
  if (from || to) {
    where.timestamp = {};
    if (from) where.timestamp.gte = new Date(from);
    if (to) where.timestamp.lte = new Date(to);
  }
  return prisma.inverterReading.findMany({
    where,
    orderBy: { timestamp: 'asc' },
    take: Math.min(Number(limit) || 1000, 10000),
  });
}

// Aggregate stats for a given day (defaults to today, server local time).
export async function getStatsForDay(dateStr?: string) {
  const day = dateStr ? new Date(dateStr) : new Date();
  const start = new Date(day); start.setHours(0, 0, 0, 0);
  const end = new Date(start); end.setDate(end.getDate() + 1);

  const rows = await prisma.inverterReading.findMany({
    where: { timestamp: { gte: start, lt: end } },
    orderBy: { timestamp: 'asc' },
  });

  if (rows.length === 0) {
    return { date: start.toISOString().slice(0, 10), samples: 0 };
  }

  const nums = (key: keyof (typeof rows)[number]): number[] =>
    rows.map((r) => r[key]).filter((v): v is number => typeof v === 'number');
  const avg = (a: number[]) => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : null);
  const max = (a: number[]) => (a.length ? Math.max(...a) : null);
  const min = (a: number[]) => (a.length ? Math.min(...a) : null);

  // Rough PV energy (kWh): integrate pvInputPower over sample intervals.
  let pvWh = 0;
  for (let i = 1; i < rows.length; i++) {
    const p = rows[i].pvInputPower;
    const dtH = (rows[i].timestamp.getTime() - rows[i - 1].timestamp.getTime()) / 3600000;
    if (typeof p === 'number' && dtH > 0 && dtH < 1) pvWh += p * dtH;
  }

  return {
    date: start.toISOString().slice(0, 10),
    samples: rows.length,
    battery: {
      socMin: min(nums('batteryCapacity')),
      socMax: max(nums('batteryCapacity')),
      socAvg: avg(nums('batteryCapacity')),
      voltageMin: min(nums('batteryVoltage')),
      voltageMax: max(nums('batteryVoltage')),
    },
    load: {
      activePowerAvg: avg(nums('outputActivePower')),
      activePowerPeak: max(nums('outputActivePower')),
      loadPercentPeak: max(nums('outputLoadPercent')),
    },
    pv: {
      powerPeak: max(nums('pvInputPower')),
      energyKwh: Math.round((pvWh / 1000) * 100) / 100,
    },
    temperature: {
      heatSinkMax: max(nums('inverterHeatSinkTemp')),
    },
    firstSample: rows[0].timestamp,
    lastSample: rows[rows.length - 1].timestamp,
  };
}
