import { cookbookApi, type CookbookDB } from "../cookbook/api";
import type { WorkoutPushEnvironment } from "../outwork-nate/workout-alerts";
import { leaderboardPrefix, outworkLeaderboard, type LeaderboardDatabase } from "../outwork-nate/leaderboard-worker";
import { backupLimit, parseBackup } from "./backup";

type Snapshot = { revision: string; backup: string };
type Env = WorkoutPushEnvironment & {
  ASSETS: { fetch: (request: Request) => Promise<Response> };
  COOKBOOK_DB?: CookbookDB;
  WATCHLIST_DB?: LeaderboardDatabase;
  WATCHLIST_ACCESS_ISSUER?: string;
  WATCHLIST_ACCESS_AUD?: string;
};

const api = "/api/watchlist/";
const headers = { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" };
const reply = (data: unknown, status = 200) => Response.json(data, { status, headers });

function decode(segment: string) {
  return Uint8Array.from(atob(segment.replace(/-/g, "+").replace(/_/g, "/")), (char) => char.charCodeAt(0));
}

async function authorized(request: Request, issuer: string, audience: string) {
  // Access also sends its signed application token in the browser session cookie.
  const token = request.headers.get("Cf-Access-Jwt-Assertion")
    || request.headers.get("Cookie")?.match(/(?:^|;\s*)CF_Authorization=([^;]+)/)?.[1]
    || "";
  if (token.length > 12000 || !/^[\w-]+\.[\w-]+\.[\w-]+$/.test(token)) return false;
  try {
    const [encodedHeader, encodedClaims, signature] = token.split(".");
    const decoder = new TextDecoder();
    const { alg, kid } = JSON.parse(decoder.decode(decode(encodedHeader)));
    const claims = JSON.parse(decoder.decode(decode(encodedClaims)));
    const now = Date.now() / 1000;
    if (alg !== "RS256" || typeof kid !== "string" || claims.iss !== issuer
      || !Array.isArray(claims.aud) || !claims.aud.includes(audience)
      || typeof claims.exp !== "number" || claims.exp <= now
      || (claims.nbf !== undefined && (typeof claims.nbf !== "number" || claims.nbf > now))
      || typeof claims.email !== "string" || !claims.email) return false;

    const response = await fetch(issuer + "/cdn-cgi/access/certs", { redirect: "manual" });
    if (!response.ok) return false;
    const document = await response.json() as { keys: (JsonWebKey & { kid: string })[] };
    const jwk = document.keys.find((key) => key.kid === kid && key.kty === "RSA");
    if (!jwk) return false;
    const key = await crypto.subtle.importKey("jwk", jwk, {
      name: "RSASSA-PKCS1-v1_5", hash: "SHA-256",
    }, false, ["verify"]);
    return await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, decode(signature),
      new TextEncoder().encode(encodedHeader + "." + encodedClaims));
  } catch {
    return false;
  }
}

async function readWrite(request: Request) {
  if (!request.body) throw new Error("Missing payload");
  const reader = request.body.getReader();
  let bytes = 0;
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let text = "";
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      bytes += value.length;
      if (bytes > backupLimit + 1024) {
        await reader.cancel();
        throw new Error("Payload too large");
      }
      text += decoder.decode(value, { stream: true });
    }
    const payload = JSON.parse(text + decoder.decode());
    if (payload.revision !== null && (typeof payload.revision !== "string"
      || !/^[a-f0-9-]{36}$/.test(payload.revision))) throw new Error("Invalid revision");
    return { revision: payload.revision as string | null, backup: parseBackup(JSON.stringify(payload.backup)) };
  } finally {
    reader.releaseLock();
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/api/cookbook/")) return cookbookApi(request, env.COOKBOOK_DB);
    if (url.pathname.startsWith(leaderboardPrefix)) return outworkLeaderboard(request, url, env.WATCHLIST_DB, env);
    if (!url.pathname.startsWith(api)) return env.ASSETS.fetch(request);
    if (url.hostname !== "cloudrouzan.com") return reply({ error: "Not found" }, 404);
    const issuer = env.WATCHLIST_ACCESS_ISSUER;
    const audience = env.WATCHLIST_ACCESS_AUD;
    const db = env.WATCHLIST_DB;
    if (!db || !audience || !issuer || !/^https:\/\/[a-z0-9-]+\.cloudflareaccess\.com$/.test(issuer)) {
      return reply({ error: "Cloud backup is unavailable" }, 503);
    }
    if (!await authorized(request, issuer, audience)) return reply({ error: "Sign-in required" }, 401);

    if (url.pathname === api + "sign-in" && request.method === "GET") {
      return new Response(null, { status: 303, headers: { ...headers, Location: "/Watchlist/" } });
    }
    if (url.pathname !== api + "snapshot") return reply({ error: "Not found" }, 404);
    try {
      if (request.method === "GET") {
        const row = await db.prepare("SELECT revision, backup FROM watchlist_backup WHERE id = 1").first<Snapshot>();
        return row ? reply({ revision: row.revision, backup: parseBackup(row.backup) })
          : reply({ revision: null, backup: { version: 1, entries: [], decisions: {} } });
      }
      if (request.method !== "PUT") return reply({ error: "Method not allowed" }, 405);
      if (request.headers.get("Origin") !== url.origin
        || request.headers.get("Content-Type")?.split(";")[0] !== "application/json") {
        return reply({ error: "Same-origin JSON request required" }, 403);
      }
      const incoming = await readWrite(request).catch(() => null);
      if (!incoming) return reply({ error: "Invalid backup" }, 400);
      const revision = crypto.randomUUID();
      const backup = JSON.stringify(incoming.backup);
      const result = incoming.revision === null
        ? await db.prepare("INSERT OR IGNORE INTO watchlist_backup (id, revision, backup) VALUES (1, ?, ?)").bind(revision, backup).run()
        : await db.prepare("UPDATE watchlist_backup SET revision = ?, backup = ? WHERE id = 1 AND revision = ?")
          .bind(revision, backup, incoming.revision).run();
      return result.meta.changes === 1 ? reply({ revision }) : reply({ error: "Backup changed" }, 409);
    } catch {
      return reply({ error: "Cloud backup could not be accessed" }, 503);
    }
  },
};
