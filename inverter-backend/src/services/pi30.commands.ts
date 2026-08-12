// ------------------------------------------------------------------
// PI30 (Voltronic / Axpert / Infini) command catalog.
//
// Each entry turns a friendly, validated request from the app into the
// exact ASCII command the ESP8266 will send (CRC is added on-device).
//
// IMPORTANT SAFETY / COMPATIBILITY NOTES
//  - Command spellings vary slightly between firmware revisions. The
//    ones marked VERIFY should be confirmed against YOUR unit before
//    relying on them: query the valid ranges first
//      QMCHGCR  -> allowed total charge currents
//      QMUCHGCR -> allowed utility (AC) charge currents
//      QDI/QFLAG/QPIRI -> current settings & rated values
//  - Writing wrong battery voltages can damage the battery bank. These
//    endpoints are API-key gated and every command is logged (audit).
// ------------------------------------------------------------------

export interface BuiltCommand {
  rawCommand: string;
  params: Record<string, unknown>;
}

interface CatalogEntry {
  description: string;
  build: (params: Record<string, unknown>) => BuiltCommand;
}

// Helper: format a voltage as NN.N (PI30 expects one decimal here).
function v1(n: unknown): string { return Number(n).toFixed(1); }

const CATALOG: Record<string, CatalogEntry> = {
  // ---- Output source priority (who powers the loads) ----
  'output-priority': {
    description: 'Set output source priority',
    // value: UTILITY | SOLAR | SBU
    build({ value }) {
      const map: Record<string, string> = { UTILITY: 'POP00', SOLAR: 'POP01', SBU: 'POP02' };
      const cmd = map[String(value).toUpperCase()];
      if (!cmd) throw new Error('value must be one of UTILITY, SOLAR, SBU');
      return { rawCommand: cmd, params: { value } };
    },
  },

  // ---- Charger source priority (what charges the battery) ----
  'charger-priority': {
    description: 'Set charger source priority',
    // value: UTILITY_FIRST | SOLAR_FIRST | SOLAR_AND_UTILITY | SOLAR_ONLY
    build({ value }) {
      const map: Record<string, string> = {
        UTILITY_FIRST: 'PCP00',
        SOLAR_FIRST: 'PCP01',
        SOLAR_AND_UTILITY: 'PCP02',
        SOLAR_ONLY: 'PCP03',
      };
      const cmd = map[String(value).toUpperCase()];
      if (!cmd) throw new Error('value must be UTILITY_FIRST, SOLAR_FIRST, SOLAR_AND_UTILITY or SOLAR_ONLY');
      return { rawCommand: cmd, params: { value } };
    },
  },

  // ---- Max total charging current (A) [VERIFY range via QMCHGCR] ----
  'max-charge-current': {
    description: 'Set max total charging current (amps)',
    build({ amps }) {
      const a = Number(amps);
      if (!Number.isInteger(a) || a < 0 || a > 200) {
        throw new Error('amps must be an integer 0..200 (confirm allowed values via QMCHGCR)');
      }
      // Parallel index 0, 3-digit current. e.g. 060 -> "MNCHGC0060"
      const cmd = 'MNCHGC0' + String(a).padStart(3, '0');
      return { rawCommand: cmd, params: { amps: a } };
    },
  },

  // ---- Max utility (AC) charging current (A) [VERIFY via QMUCHGCR] ----
  'max-utility-charge-current': {
    description: 'Set max utility/AC charging current (amps)',
    build({ amps }) {
      const a = Number(amps);
      if (!Number.isInteger(a) || a < 0 || a > 100) {
        throw new Error('amps must be an integer 0..100 (confirm allowed values via QMUCHGCR)');
      }
      const cmd = 'MUCHGC0' + String(a).padStart(3, '0');
      return { rawCommand: cmd, params: { amps: a } };
    },
  },

  // ---- Battery cut-off (shutdown) voltage [DANGER: too low damages cells] ----
  'battery-cutoff-voltage': {
    description: 'Set battery cut-off (low-DC shutdown) voltage',
    build({ volts }) {
      const x = Number(volts);
      if (!(x >= 40 && x <= 48)) throw new Error('volts must be 40.0..48.0 for a 48V bank');
      return { rawCommand: 'PSDV' + v1(x), params: { volts: x } };
    },
  },

  // ---- Battery bulk / constant-voltage charge voltage ----
  'battery-bulk-voltage': {
    description: 'Set battery bulk/CV charge voltage',
    build({ volts }) {
      const x = Number(volts);
      if (!(x >= 48 && x <= 60)) throw new Error('volts must be 48.0..60.0 for a 48V bank');
      return { rawCommand: 'PCVV' + v1(x), params: { volts: x } };
    },
  },

  // ---- Battery float charge voltage ----
  'battery-float-voltage': {
    description: 'Set battery float charge voltage',
    build({ volts }) {
      const x = Number(volts);
      if (!(x >= 48 && x <= 58)) throw new Error('volts must be 48.0..58.0 for a 48V bank');
      return { rawCommand: 'PBFT' + v1(x), params: { volts: x } };
    },
  },

  // ---- Output frequency (Hz) ----
  'output-frequency': {
    description: 'Set output frequency',
    build({ hz }) {
      const h = Number(hz);
      if (h !== 50 && h !== 60) throw new Error('hz must be 50 or 60');
      return { rawCommand: h === 50 ? 'F50' : 'F60', params: { hz: h } };
    },
  },
};

// Raw passthrough allowlist prefixes. Anything the app sends via the
// generic /commands endpoint must start with one of these, so a
// compromised app key still can't send arbitrary bytes to the inverter.
const RAW_ALLOW_PREFIXES = [
  'Q',        // any query is safe (read-only)
  'POP', 'PCP', 'MNCHGC', 'MUCHGC',
  'PSDV', 'PCVV', 'PBFT', 'F', 'PE', 'PD', 'PBT', 'POPM',
];

export function buildFromCatalog(type: string, params: Record<string, unknown>): BuiltCommand {
  const entry = CATALOG[type];
  if (!entry) throw new Error(`Unknown command type '${type}'`);
  return entry.build(params || {});
}

export function validateRaw(rawCommand: unknown): string {
  if (typeof rawCommand !== 'string' || !rawCommand.length || rawCommand.length > 32) {
    throw new Error('rawCommand must be a 1..32 char ASCII PI30 command');
  }
  if (!/^[A-Za-z0-9.\-]+$/.test(rawCommand)) {
    throw new Error('rawCommand contains illegal characters');
  }
  const ok = RAW_ALLOW_PREFIXES.some((p) => rawCommand.toUpperCase().startsWith(p));
  if (!ok) throw new Error('rawCommand is not in the allowed prefix list');
  return rawCommand;
}

export function catalogList(): { type: string; description: string }[] {
  return Object.entries(CATALOG).map(([type, e]) => ({ type, description: e.description }));
}

export { CATALOG };
