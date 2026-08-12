# Inverter Monitor — Backend

Express + Prisma (PostgreSQL) + WebSocket service for the solar inverter
monitor. Ingests live readings from the ESP8266, serves history/stats to the
mobile app over REST, pushes real-time updates over WebSocket, and provides a
**command queue** so the app can change inverter settings via the PI30 protocol.

## What it can and can't control

| Capability | Supported? | How |
|---|---|---|
| Read live total load (W / VA / %) | ✅ | `QPIGS` fields, already ingested |
| Read battery / PV / grid / temp | ✅ | `QPIGS` |
| Change output source priority (Grid/Solar/SBU) | ✅ | `POST /commands` type `output-priority` |
| Change charger priority | ✅ | type `charger-priority` |
| Set max charge current, battery voltages, freq | ✅ | see command catalog (verify ranges per firmware) |
| Trigger 2nd-load / dry-contact relay | ⚠️ | via settings/thresholds only, model-specific |
| Turn individual appliances on/off | ❌ | inverter has no per-outlet control — needs external smart plugs |
| See which appliance uses the most | ❌ | inverter reports only the aggregate — needs external CT clamps / smart plugs |
| Remote master power off/on | ❌ | not safely supported by PI30 |

> Per-device visibility/control is a hardware add-on (smart plugs or CT clamps
> reporting into this same backend). The schema/endpoints can be extended for it.

## Requirements

- Node.js 18+
- PostgreSQL 13+

## Setup

```bash
cd inverter-backend
cp .env.example .env             # then edit .env (see below)
npm install
npx prisma migrate dev --name init   # first time (creates tables + client)
npm run dev                      # tsx watch, no build step needed

# or for production:
npm run build                    # compile TypeScript -> dist/
npm start                        # runs node dist/index.js
```

TypeScript project. `npm run dev` runs straight from source via `tsx`;
production uses `npm run build` then `npm start`. Type-check anytime with
`npm run typecheck`.

### `.env`

- `DATABASE_URL` — your PostgreSQL connection string.
- `API_KEY` — secret the **mobile app** sends as `x-api-key` (reads + control).
- `DEVICE_TOKEN` — secret the **ESP8266** sends as `x-device-token`.
- `CORS_ORIGINS` — comma-separated allowed origins (`*` for dev only).
- `COMMAND_TTL_SECONDS` — pending commands not pulled in this window expire.

Generate strong secrets: `node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"`

## Deploy on your VPS

```bash
# one-time
sudo apt install -y postgresql
sudo -u postgres createuser inverter --pwprompt
sudo -u postgres createdb inverter -O inverter

# app
git clone <your repo> && cd inverter-backend
cp .env.example .env && nano .env
npm ci
npx prisma migrate deploy && npx prisma generate
npm run build

# run the compiled app under pm2 so it restarts on boot/crash
npm i -g pm2
pm2 start dist/index.js --name inverter-backend
pm2 save && pm2 startup
```

Put Nginx in front for TLS (recommended) and proxy both HTTP and the
`/ws` WebSocket upgrade to `http://127.0.0.1:3000`. Your app then uses
`https://your-domain` and `wss://your-domain/ws`.

## API

All app endpoints require header `x-api-key: <API_KEY>`.
Device endpoints require header `x-device-token: <DEVICE_TOKEN>`.

### Device (ESP8266)

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `/api/inverter/data` | reading JSON | returns `{ ok, id, pendingCommands }` |
| GET | `/api/inverter/commands/next` | — | `200 {id, command}` or `204` if none |
| POST | `/api/inverter/commands/:id/result` | `{status, response}` | status = ACK\|NAK\|FAILED |

### App (mobile / web)

| Method | Path | Notes |
|---|---|---|
| GET | `/api/inverter/latest` | most recent reading |
| GET | `/api/inverter/history?from=&to=&limit=` | time-ranged readings |
| GET | `/api/inverter/stats/today?date=` | daily aggregates (SOC, load peak, PV kWh) |
| GET | `/api/inverter/commands/catalog` | list of friendly setting types |
| GET | `/api/inverter/commands?limit=` | command history / audit trail |
| GET | `/api/inverter/commands/:id` | one command's status |
| POST | `/api/inverter/commands` | enqueue a command (see below) |

### Sending a command

Friendly (validated) form:

```json
POST /api/inverter/commands
{ "type": "output-priority", "params": { "value": "SBU" } }
```

Raw (allowlisted PI30) form:

```json
POST /api/inverter/commands
{ "rawCommand": "POP02" }
```

The command is queued `PENDING`. The ESP8266 pulls it on its next cycle,
adds the CRC, sends it to the inverter, and reports `ACK`/`NAK` — which
you can watch live over WebSocket or via `GET /commands/:id`.

Catalog types: `output-priority`, `charger-priority`, `max-charge-current`,
`max-utility-charge-current`, `battery-cutoff-voltage`, `battery-bulk-voltage`,
`battery-float-voltage`, `output-frequency`.

> ⚠️ Battery voltage / charge-current commands can damage the bank if set
> wrong. Ranges are validated, but confirm the exact allowed values for your
> firmware first (`QMCHGCR`, `QMUCHGCR`, `QDI`, `QPIRI`).

### WebSocket

Connect to `/ws`. Messages:

```json
{ "type": "hello",   "data": { "latest": { ... } } }   // on connect
{ "type": "reading", "data": { ... } }                 // each new snapshot
{ "type": "command", "data": { ... } }                 // command status change
```

## Firmware note

`inverter_esp.ino` implements the full control loop: after each `POST /data` it
reads `pendingCommands`, and while any remain it calls `GET /commands/next`,
sends the PI30 string to the inverter (adding CRC, validating the reply CRC),
and reports the outcome via `POST /commands/:id/result` (ACK / NAK / FAILED).
The device authenticates with the `x-device-token` header, so set `DEVICE_TOKEN`
in both the firmware and the backend `.env` to the same value.
