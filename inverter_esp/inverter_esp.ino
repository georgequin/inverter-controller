/*
 * inverter_esp.ino
 * ------------------------------------------------------------------
 * Solar Inverter Monitor - ESP8266 firmware
 *
 * Board   : NodeMCU 1.0 (ESP-12E Module)
 * Inverter: Exulted EXLD6248 (Infini ERA+ / Voltronic platform)
 * Protocol: Voltronic PI30  (QPIGS = live data, QMOD = mode)
 * Link    : RS232 @ 2400 baud via MAX3232 level shifter
 *
 * WIRING (per project handoff)
 *   Inverter RJ45 RS232  ->  MAX3232 (RS232 side)  ->  MAX3232 (TTL side)  ->  ESP8266
 *     RJ45 pin 3 (TX, white/green) -> R1IN
 *     RJ45 pin 6 (RX, green)       -> T1OUT
 *     RJ45 pin 4 (GND, blue)       -> GND
 *   MAX3232 TTL side:
 *     VCC -> ESP 3V3
 *     GND -> ESP GND
 *     TXD -> ESP RX (GPIO3)   <-- inverter data comes IN here
 *     RXD -> ESP TX (GPIO1)   <-- commands go OUT here
 *
 * IMPORTANT: The inverter uses ESP8266 hardware UART0 (GPIO1/GPIO3),
 * which is the same UART as the USB programming port. So:
 *   - Debug logs are printed on Serial1 (GPIO2 / D4, TX-only).
 *     Connect a USB-TTL adapter's RX to D4 to watch logs, OR just
 *     rely on the backend to see the data.
 *   - Unplug the inverter TX line from GPIO3 while flashing over USB,
 *     then reconnect it. (RS232 signals can interfere with upload.)
 *
 * LIBRARIES REQUIRED (Library Manager):
 *   - ArduinoJson  (by Benoit Blanchon)   v6.x or v7.x
 *   - WiFiManager  (by tzapu)             v2.x
 *   ESP8266 core (esp8266 by ESP8266 Community) provides the rest.
 *
 * WIFI SETUP: credentials are NOT hardcoded. On first boot (or whenever
 * it can't reach the last saved network) the device opens its own AP -
 * see WIFI_PORTAL_NAME/PASSWORD below. Connect a phone to that AP, a
 * captive portal pops up, pick the real WiFi network and enter its
 * password there. WiFiManager saves it to flash and reconnects. Moving
 * the device to a new network later just means powering it up out of
 * range of the old one - it'll fail to reconnect and reopen the portal
 * automatically, no reflashing needed.
 * ------------------------------------------------------------------
 */

#include <ESP8266WiFi.h>
#include <ESP8266HTTPClient.h>
#include <WiFiClientSecureBearSSL.h>
#include <WiFiManager.h>
#include <ArduinoJson.h>
#include "secrets.h"  // defines SECRET_DEVICE_TOKEN — copy from secrets.h.example, gitignored

// ================= USER CONFIG =====================================
// Name/password of the setup AP the device opens when it needs (re)config.
// WPA2 requires 8+ chars for WIFI_PORTAL_PASSWORD.
const char* WIFI_PORTAL_NAME     = "InverterSetup";
const char* WIFI_PORTAL_PASSWORD = "solar1234";

// Base URL of the backend inverter API (NO trailing slash).
const char* API_BASE      = "https://inverter.echobitsone.com/api/inverter";
// Must match the backend's DEVICE_TOKEN (sent as the x-device-token header).
// Real value lives in secrets.h, which is gitignored — this repo is public,
// so the token never gets committed. See secrets.h.example for the format.
const char* DEVICE_TOKEN  = SECRET_DEVICE_TOKEN;

const unsigned long POLL_INTERVAL_MS = 10000;   // post every 10 s
const long          INVERTER_BAUD    = 2400;    // PI30 default
// ==================================================================

// Serial1 (GPIO2 / D4) is TX-only – used for human-readable logs.
#define LOG(x)    Serial1.print(x)
#define LOGLN(x)  Serial1.println(x)

// Response buffer for a single command
static const size_t RESP_MAX = 256;
char respBuf[RESP_MAX];

unsigned long lastPoll = 0;

// Shared TLS client for HTTPS calls to API_BASE. setInsecure() skips
// certificate validation (no CA store / clock on this board to verify
// the Let's Encrypt chain) - acceptable here since DEVICE_TOKEN is the
// actual auth boundary, not the TLS cert. Reused across calls instead of
// constructed per-request to avoid repeated ~30KB BearSSL allocations.
BearSSL::WiFiClientSecure secureClient;

WiFiManager wifiManager;

// ------------------------------------------------------------------
// Voltronic / Axpert CRC-16 (XMODEM, poly 0x1021) with reserved-byte
// avoidance (0x28 '(', 0x0D CR, 0x0A LF). Taken from project handoff.
// ------------------------------------------------------------------
uint16_t calculateCRC(const char* data, int len) {
  uint16_t crc = 0;
  for (int i = 0; i < len; i++) {
    crc ^= (uint16_t)data[i] << 8;
    for (int j = 0; j < 8; j++) {
      if (crc & 0x8000) crc = (crc << 1) ^ 0x1021;
      else              crc <<= 1;
    }
  }
  crc &= 0xFFFF;
  uint8_t lo = crc & 0xFF;
  uint8_t hi = (crc >> 8) & 0xFF;
  if (lo == 0x28 || lo == 0x0D || lo == 0x0A) crc++;
  if (hi == 0x28 || hi == 0x0D || hi == 0x0A) crc += 0x100;
  return crc;
}

// ------------------------------------------------------------------
// Send a PI30 command (adds CRC + <CR>) and read the reply into
// respBuf. The reply CRC is VALIDATED against a locally computed CRC
// before the frame is accepted.
//
// Returns:
//    >0  number of payload chars (leading '(' and trailing 2 CRC
//        bytes stripped; respBuf null-terminated)
//    -1  timeout / malformed (too short)
//    -2  CRC mismatch (frame rejected)
//
// The response CRC is computed over the whole frame INCLUDING the
// leading '(' and EXCLUDING the two CRC bytes, so validation must
// happen before we strip anything. The reserved-byte avoidance in
// calculateCRC() guarantees the CRC bytes are never 0x0D, so ending
// the read on '\r' is unambiguous.
// ------------------------------------------------------------------
int sendCommand(const char* cmd) {
  uint16_t crc = calculateCRC(cmd, strlen(cmd));

  // Flush anything stale first
  while (Serial.available()) Serial.read();

  Serial.print(cmd);
  Serial.write((uint8_t)(crc >> 8));
  Serial.write((uint8_t)(crc & 0xFF));
  Serial.write((uint8_t)0x0D);          // carriage return
  Serial.flush();

  // Read until CR or timeout
  size_t idx = 0;
  unsigned long start = millis();
  while (millis() - start < 1500) {      // 1.5 s per-command timeout
    while (Serial.available()) {
      char c = (char)Serial.read();
      if (c == '\r') {                   // end of frame
        if (idx < 3) return -1;          // too short to hold CRC

        // --- Validate response CRC BEFORE stripping ---
        uint16_t rxCRC   = ((uint16_t)(uint8_t)respBuf[idx - 2] << 8) |
                            (uint8_t)respBuf[idx - 1];
        uint16_t calcCRC = calculateCRC(respBuf, idx - 2);  // incl. '('
        if (calcCRC != rxCRC) {
          // Drop-but-log during bring-up: makes bad wiring vs a
          // non-CRC unit obvious. Flip to a silent `return -2;`
          // once the link is proven.
          LOG(F("CRC mismatch: calc=0x")); Serial1.print(calcCRC, HEX);
          LOG(F(" rx=0x"));                Serial1.println(rxCRC, HEX);
          return -2;
        }

        // Strip leading '(' and trailing 2 CRC bytes
        size_t payloadLen = idx - 2;     // drop CRC bytes
        size_t startPos = (respBuf[0] == '(') ? 1 : 0;
        size_t outLen = payloadLen - startPos;
        memmove(respBuf, respBuf + startPos, outLen);
        respBuf[outLen] = '\0';
        return (int)outLen;
      }
      if (idx < RESP_MAX - 1) respBuf[idx++] = c;
    }
    yield();
  }
  return -1;                             // timeout
}

// ------------------------------------------------------------------
// Split respBuf (space-separated) into token pointers. Returns count.
// Modifies respBuf in place (inserts nulls).
// ------------------------------------------------------------------
int tokenize(char* tokens[], int maxTokens) {
  int n = 0;
  char* p = strtok(respBuf, " ");
  while (p != nullptr && n < maxTokens) {
    tokens[n++] = p;
    p = strtok(nullptr, " ");
  }
  return n;
}

// Safe helpers
float tokF(char* t[], int n, int i)      { return (i < n) ? atof(t[i]) : 0.0f; }
long  tokI(char* t[], int n, int i)      { return (i < n) ? atol(t[i]) : 0L;   }
const char* tokS(char* t[], int n, int i){ return (i < n) ? t[i] : "";         }

// ------------------------------------------------------------------
// Query QMOD -> single operating-mode character (P/S/L/B/F/H...).
// Returns '?' on failure.
// ------------------------------------------------------------------
char queryMode() {
  int len = sendCommand("QMOD");
  if (len >= 1) return respBuf[0];
  return '?';
}

const char* modeName(char m) {
  switch (m) {
    case 'P': return "Power On";
    case 'S': return "Standby";
    case 'L': return "Line";      // grid
    case 'B': return "Battery";
    case 'F': return "Fault";
    case 'H': return "Power Saving";
    case 'D': return "Shutdown";
    case 'Y': return "Bypass";
    case 'G': return "Grid";
    default:  return "Unknown";
  }
}

// ------------------------------------------------------------------
// Query QPIGS, parse, build JSON into `out`. Returns true on success.
// QPIGS token order (Voltronic PI30):
//   0 grid V        1 grid Hz      2 out V        3 out Hz
//   4 out VA        5 out W        6 load %       7 bus V
//   8 batt V        9 batt chg A   10 batt SOC %  11 heatsink C
//   12 PV input A   13 PV input V  14 SCC batt V  15 batt dischg A
//   16 device flags 17 batt off    18 eeprom ver  19 PV power W (ext)
// ------------------------------------------------------------------
bool buildReadingJson(String& out) {
  int len = sendCommand("QPIGS");
  if (len <= 0) {
    LOGLN(F("QPIGS: no/invalid response"));
    return false;
  }
  LOG(F("QPIGS raw: ")); LOGLN(respBuf);

  // Snapshot the untouched response BEFORE strtok chops it up, so
  // rawResponse stays genuinely raw.
  char rawBuf[RESP_MAX];
  strncpy(rawBuf, respBuf, RESP_MAX - 1);
  rawBuf[RESP_MAX - 1] = '\0';

  char* t[24];
  int n = tokenize(t, 24);
  if (n < 16) {
    LOG(F("QPIGS: too few tokens: ")); LOGLN(n);
    return false;
  }

  float gridV    = tokF(t, n, 0);
  float gridHz   = tokF(t, n, 1);
  float outV     = tokF(t, n, 2);
  float outHz    = tokF(t, n, 3);
  long  outVA    = tokI(t, n, 4);
  long  outW     = tokI(t, n, 5);
  float loadPct  = tokF(t, n, 6);
  long  busV     = tokI(t, n, 7);
  float battV    = tokF(t, n, 8);
  long  battChgA = tokI(t, n, 9);
  long  battSOC  = tokI(t, n, 10);
  long  heatC    = tokI(t, n, 11);
  float pvA      = tokF(t, n, 12);
  float pvV      = tokF(t, n, 13);
  long  battDisA = tokI(t, n, 15);

  // Copy the flags token out of respBuf NOW. queryMode() below reuses
  // respBuf, and ArduinoJson stores a const char* by reference (no
  // copy) - so aliasing respBuf here would corrupt deviceStatus.
  char flagsBuf[16];
  strncpy(flagsBuf, tokS(t, n, 16), sizeof(flagsBuf) - 1);
  flagsBuf[sizeof(flagsBuf) - 1] = '\0';

  // PV power: use extended token 19 if present, else compute V*I.
  float pvW;
  if (n > 19 && atof(t[19]) > 0) pvW = atof(t[19]);
  else                          pvW = pvV * pvA;

  char mode = queryMode();   // NOTE: overwrites respBuf

  // Build JSON (keys match handoff Prisma schema, sec.9)
  // 768 leaves headroom for the copied rawResponse (~110 chars).
  StaticJsonDocument<768> doc;
  doc["gridVoltage"]             = gridV;
  doc["gridFrequency"]           = gridHz;
  doc["outputVoltage"]           = outV;
  doc["outputFrequency"]         = outHz;
  doc["outputApparentPower"]     = outVA;
  doc["outputActivePower"]       = outW;
  doc["outputLoadPercent"]       = loadPct;
  doc["busVoltage"]              = busV;
  doc["batteryVoltage"]          = battV;
  doc["batteryChargingCurrent"]  = battChgA;
  doc["batteryCapacity"]         = battSOC;
  doc["inverterHeatSinkTemp"]    = heatC;
  doc["pvInputCurrent"]          = pvA;
  doc["pvInputVoltage"]          = pvV;
  doc["pvInputPower"]            = pvW;
  doc["batteryDischargeCurrent"] = battDisA;
  doc["deviceStatus"]            = flagsBuf;  // copied, not aliased
  doc["mode"]                    = String(mode);
  doc["modeName"]                = modeName(mode);
  doc["rawResponse"]             = rawBuf;    // pre-tokenize snapshot
  doc["linkOk"]                  = true;

  out = "";
  serializeJson(doc, out);
  return true;
}

// ------------------------------------------------------------------
// POST the JSON reading to the backend.
// Returns the number of PENDING commands the backend is holding
// (from the response body), or -1 on any failure.
// ------------------------------------------------------------------
int postReading(const String& body) {
  if (WiFi.status() != WL_CONNECTED) return -1;

  HTTPClient http;
  String url = String(API_BASE) + "/data";
  if (!http.begin(secureClient, url)) {
    LOGLN(F("HTTP begin failed"));
    return -1;
  }
  http.addHeader("Content-Type", "application/json");
  http.addHeader("x-device-token", DEVICE_TOKEN);
  int code = http.POST(body);
  LOG(F("POST /data -> ")); LOGLN(code);

  int pending = -1;
  if (code == 200) {
    String resp = http.getString();
    StaticJsonDocument<128> doc;
    if (deserializeJson(doc, resp) == DeserializationError::Ok) {
      pending = doc["pendingCommands"] | 0;
    } else {
      pending = 0;
    }
  }
  http.end();
  return pending;
}

// ------------------------------------------------------------------
// Report a command's outcome back to the backend.
//   status: "ACK" | "NAK" | "FAILED"
// ------------------------------------------------------------------
void reportResult(long id, const char* status, const char* response) {
  if (WiFi.status() != WL_CONNECTED) return;

  HTTPClient http;
  String url = String(API_BASE) + "/commands/" + String(id) + "/result";
  if (!http.begin(secureClient, url)) return;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("x-device-token", DEVICE_TOKEN);

  StaticJsonDocument<128> doc;
  doc["status"]   = status;
  doc["response"] = response;
  String body;
  serializeJson(doc, body);

  int code = http.POST(body);
  LOG(F("result #")); LOG(id); LOG(F(" (")); LOG(status); LOG(F(") -> ")); LOGLN(code);
  http.end();
}

// ------------------------------------------------------------------
// Pull ONE pending command, execute it on the inverter, report result.
// Returns true if a command was handled (more may remain), false when
// the queue is empty or on error.
// ------------------------------------------------------------------
bool runNextCommand() {
  if (WiFi.status() != WL_CONNECTED) return false;

  HTTPClient http;
  String url = String(API_BASE) + "/commands/next";
  if (!http.begin(secureClient, url)) return false;
  http.addHeader("x-device-token", DEVICE_TOKEN);

  int code = http.GET();
  if (code == 204) { http.end(); return false; }        // nothing pending
  if (code != 200) {
    LOG(F("commands/next -> ")); LOGLN(code);
    http.end();
    return false;
  }
  String resp = http.getString();
  http.end();

  StaticJsonDocument<192> doc;
  if (deserializeJson(doc, resp) != DeserializationError::Ok) return false;
  long id = doc["id"] | -1L;
  const char* command = doc["command"] | "";
  if (id < 0 || strlen(command) == 0) return false;

  LOG(F("Executing command #")); LOG(id); LOG(F(": ")); LOGLN(command);

  // Send to the inverter. sendCommand() adds the CRC and validates the
  // reply CRC; a setting command answers "(ACK" or "(NAK".
  int len = sendCommand(command);
  char reply[32] = "";
  const char* status;
  if (len > 0) {
    strncpy(reply, respBuf, sizeof(reply) - 1);
    if (strncmp(respBuf, "ACK", 3) == 0)      status = "ACK";
    else if (strncmp(respBuf, "NAK", 3) == 0) status = "NAK";
    else                                      status = "ACK"; // query returned data
  } else {
    status = "FAILED";                                        // timeout / CRC error
  }

  reportResult(id, status, reply);
  return true;
}

// ------------------------------------------------------------------
void connectWiFi() {
  if (WiFi.status() == WL_CONNECTED) return;
  LOGLN(F("WiFi: connecting (or opening setup portal if needed)..."));

  // Give the portal 3 min per attempt, then return control to loop() so
  // sensor polling isn't blocked forever if no one shows up to configure it.
  wifiManager.setConfigPortalTimeout(180);
  bool ok = wifiManager.autoConnect(WIFI_PORTAL_NAME, WIFI_PORTAL_PASSWORD);

  if (ok) {
    LOG(F("WiFi OK, IP=")); LOGLN(WiFi.localIP());
  } else {
    LOGLN(F("WiFi connect/portal timed out (will retry next cycle)"));
  }
}

// ------------------------------------------------------------------
void setup() {
  // UART0 -> inverter (RS232 via MAX3232). No console on USB while running.
  Serial.begin(INVERTER_BAUD);
  // UART1 (GPIO2 / D4) -> debug logs, TX only.
  Serial1.begin(115200);
  delay(200);

  LOGLN(F("\n=== Inverter Monitor ESP8266 boot ==="));
  // WiFiManager needs saved credentials to persist across reboots (unlike
  // the old hardcoded-creds setup, which turned persistence off to avoid
  // flash wear from rewriting the same values every boot).
  WiFi.setAutoReconnect(true);
  // CRITICAL: Serial (UART0) is the inverter link. WiFiManager prints its
  // debug to Serial by default, which would spray garbage onto the inverter
  // line at 2400 baud. Silence it so the RS232 channel stays clean.
  wifiManager.setDebugOutput(false);
  connectWiFi();
  secureClient.setInsecure();  // no CA store/RTC on this board to validate the chain
  lastPoll = millis() - POLL_INTERVAL_MS;   // poll immediately
}

// ------------------------------------------------------------------
void loop() {
  if (WiFi.status() != WL_CONNECTED) connectWiFi();

  if (millis() - lastPoll >= POLL_INTERVAL_MS) {
    lastPoll = millis();

    String body;
    // Post every cycle, success or not. A full reading (linkOk:true) or a
    // bare heartbeat (linkOk:false) when QPIGS failed - either way the
    // backend hears from us, so "device offline" and "device up but can't
    // reach the inverter" no longer look identical from the app's side.
    if (!buildReadingJson(body)) {
      body = "{\"linkOk\":false}";
    }
    LOG(F("JSON: ")); LOGLN(body);
    int pending = postReading(body);

    // Drain queued control commands. runNextCommand() returns false
    // once the queue is empty; the guard caps work per cycle so we
    // always get back to posting fresh readings promptly.
    if (pending > 0) {
      int guard = 0;
      while (guard < 8 && runNextCommand()) {
        guard++;
        yield();
      }
    }
  }

  yield();
}
