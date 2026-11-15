# Request to the chuck-norris orchestrator: an air-raid alert service on Rancho

- **From:** the `bio-garmin` session, on Ivan's instruction (2026-11-14).
- **Ivan's words:** the orchestrator should build this service on Rancho; it will be used both by
  Chuck and by the watch service. It must be reachable online from any watch Ivan gives a token to
  (his own, a friend's Garmin), but as a first step it may be reachable only inside his tailnet: the
  watch talks through his iPhone, and the iPhone is in the tailnet.
- **Background and evidence:** `~/projects/bio-garmin/programs/2026-11-air-alert/BRIEF.md`
  (platform limits, data sources with URLs, boundary data).

## What the service does

1. Keeps the current air-raid alert state of every region of Ukraine, from **alerts.in.ua**
   (one request returns all regions; poll every 20–30 s with `If-Modified-Since`; limits: soft 8–10
   requests/min per IP, hard 12). The API token is being requested by Ivan; it arrives by email and
   is a secret (never in git, never in a client).
2. Answers "what is the state at this point" for a latitude/longitude: point-in-polygon to the
   oblast (and Kyiv city), later raion and hromada, because the upstream has no coordinate lookup.
   A partial alert (`P`) in an oblast has to be resolved through the smaller units that contain the point.
3. Serves that to two kinds of clients: Chuck on the host, and watches over HTTPS.

## Contract the watch needs

```
GET /v1/alert?lat=<deg, 2 decimals>&lon=<deg, 2 decimals>
Authorization: Bearer <device token>

200 application/json, body under 100 bytes:
{"s":"N","t":1794680000}
```

- `s`: `N` no alert · `Y` yellow level (Ivan shows it as "drone danger") · `R` red level (shown as
  "missile danger") · `U` the service does not know (upstream unreachable or its data is stale).
  How `Y`/`R` are derived (the upstream's `alert_level`, or its `threats[].threat_type` such as
  `drones`, `ballistic_missiles`, `cruise_missiles`) is the service's decision; Ivan's intent is
  drones → `Y`, missiles → `R`.
- `t`: unix seconds of the upstream data the answer is based on. The watch treats an answer older
  than 12 minutes as unknown.
- Wrong or missing token: 401 with an empty JSON object. Never a redirect or an HTML page.

Constraints that come from the watch platform (Connect IQ, Instinct 2X):
- **HTTPS with a publicly trusted certificate** is mandatory; plain HTTP and self-signed certificates are refused.
  A tailnet-only `tailscale serve --https` mount on the `*.ts.net` name satisfies this.
- The request is made by the Garmin Connect app on the iPhone, so in step 1 it arrives from the
  phone's tailnet address, and only while Tailscale is connected on the phone.
- The background process on the watch has 32 KB of memory: keep the body tiny and flat.
- Each watch asks at most once every 5 minutes (a platform limit), sometimes less often.

## Access model

- **Per-device tokens**, issued and revoked by Ivan, each with a label (whose watch). A token
  identifies a device, not a location. Revoking one must not disturb the others.
- **Step 1:** tailnet-only HTTPS. **Step 2 (Ivan's separate go):** public, for watches whose phones
  are not in the tailnet. That is a public exposure of Rancho (Funnel path, rate limiting).
- Coordinates are personal data: not logged, not stored.

## What bio-garmin needs back

- The base URL for step 1 and one device token for Ivan's watch (handed to Ivan, not written into a repo).
- Confirmation of the response shape above, or the changes to it.
- A test mode or a second token that returns a chosen state, so the face's four states can be
  checked on the wrist without waiting for a real alert.

## Not decided here

Which unit owns the code, the port, the launchd label, how Chuck consumes the state and whether Chuck
notifies anyone: all the orchestrator's and Ivan's to decide in `chuck-norris`.
