// Command queue: enqueue (from app), pull next (device), report result.
import { prisma } from '../db';
import { buildFromCatalog, validateRaw } from './pi30.commands';

function ttlSeconds(): number {
  return Number(process.env.COMMAND_TTL_SECONDS) || 120;
}

// Create a command from a catalog type (friendly settings).
export async function enqueueTyped(
  type: string,
  params: Record<string, unknown>,
  createdBy?: string,
) {
  const { rawCommand, params: normalized } = buildFromCatalog(type, params);
  return prisma.inverterCommand.create({
    data: { type, rawCommand, params: normalized as any, createdBy: createdBy || 'app' },
  });
}

// Create a command from a raw (allowlisted) PI30 string.
export async function enqueueRaw(rawCommand: unknown, createdBy?: string) {
  const cmd = validateRaw(rawCommand);
  return prisma.inverterCommand.create({
    data: { type: 'raw', rawCommand: cmd, createdBy: createdBy || 'app' },
  });
}

// Device pulls the oldest PENDING command and we mark it SENT atomically.
// Also expires stale PENDING commands first.
export async function pullNext() {
  const cutoff = new Date(Date.now() - ttlSeconds() * 1000);
  await prisma.inverterCommand.updateMany({
    where: { status: 'PENDING', createdAt: { lt: cutoff } },
    data: { status: 'EXPIRED', completedAt: new Date() },
  });

  const next = await prisma.inverterCommand.findFirst({
    where: { status: 'PENDING' },
    orderBy: { createdAt: 'asc' },
  });
  if (!next) return null;

  // Claim it. (Single-device deployment: no race; still guard on status.)
  const claimed = await prisma.inverterCommand.updateMany({
    where: { id: next.id, status: 'PENDING' },
    data: { status: 'SENT', sentAt: new Date() },
  });
  if (claimed.count === 0) return null; // someone else grabbed it
  return prisma.inverterCommand.findUnique({ where: { id: next.id } });
}

export async function countPending(): Promise<number> {
  return prisma.inverterCommand.count({ where: { status: 'PENDING' } });
}

type ReportStatus = 'ACK' | 'NAK' | 'FAILED';

// Device reports the inverter's reply. status in ACK | NAK | FAILED.
export async function reportResult(
  id: string | number,
  status: string,
  response?: string,
) {
  const allowed: ReportStatus[] = ['ACK', 'NAK', 'FAILED'];
  if (!allowed.includes(status as ReportStatus)) {
    throw new Error('status must be ACK, NAK or FAILED');
  }
  const existing = await prisma.inverterCommand.findUnique({ where: { id: Number(id) } });
  if (!existing) throw new Error('command not found');
  return prisma.inverterCommand.update({
    where: { id: Number(id) },
    data: { status: status as ReportStatus, response: response || null, completedAt: new Date() },
  });
}

export async function listCommands({ limit = 100 }: { limit?: string | number } = {}) {
  return prisma.inverterCommand.findMany({
    orderBy: { createdAt: 'desc' },
    take: Math.min(Number(limit) || 100, 1000),
  });
}

export async function getCommand(id: string | number) {
  return prisma.inverterCommand.findUnique({ where: { id: Number(id) } });
}
