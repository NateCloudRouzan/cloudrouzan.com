import type { LeaderboardDatabase } from "./leaderboard-worker";

export type WorkoutPushEnvironment = {
  OUTWRK_APNS_KEY?: string;
  OUTWRK_APNS_KEY_ID?: string;
  OUTWRK_APNS_TEAM_ID?: string;
};

type Member = { id: string; group_id: string; name: string };
type Preferences = { share_since: number | null; device_token: string | null };
const devicePattern = /^[a-f0-9]{64,256}$/;
const workoutKinds: Record<string, string> = {
  running: "Running", cycling: "Cycling", rowing: "Rowing", swimming: "Swimming",
  walking: "Walking", hiking: "Hiking", stairs: "Stair climbing", elliptical: "Elliptical",
  strength: "Strength training", yoga: "Yoga", hiit: "HIIT", workout: "Workout",
};
const reply = (body: unknown, status = 200) => Response.json(body, {
  status, headers: { "Cache-Control": "no-store" },
});

const encode = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes))
  .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const encoder = new TextEncoder();
let authorization: { keyId: string; team: string; created: number; value: Promise<string> } | undefined;

function providerToken(key: string, keyId: string, team: string, now: number) {
  if (authorization?.keyId === keyId && authorization.team === team &&
      now - authorization.created < 45 * 60) return authorization.value;
  const value = (async () => {
    const bytes = Uint8Array.from(atob(key.replace(/-----[^-]+-----|\s/g, "")), c => c.charCodeAt(0));
    const signingKey = await crypto.subtle.importKey("pkcs8", bytes,
      { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
    const data = encode(encoder.encode(JSON.stringify({ alg: "ES256", kid: keyId }))) + "." +
      encode(encoder.encode(JSON.stringify({ iss: team, iat: now })));
    const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, signingKey, encoder.encode(data));
    return data + "." + encode(new Uint8Array(signature));
  })();
  authorization = { keyId, team, created: now, value };
  void value.catch(() => { if (authorization?.value === value) authorization = undefined; });
  return value;
}

export async function workoutAlerts(route: string, request: Request, db: LeaderboardDatabase,
                                    member: Member, env: WorkoutPushEnvironment) {
  const { OUTWRK_APNS_KEY: key, OUTWRK_APNS_KEY_ID: keyId, OUTWRK_APNS_TEAM_ID: team } = env;
  if (!key || !keyId || !team) return reply({ error: "Workout alerts are not configured yet." }, 503);
  const now = Math.floor(Date.now() / 1000);

  if (route === "workout-alert-settings" && request.method === "GET") {
    const settings = await db.prepare(`SELECT share_since, device_token
      FROM outwork_workout_alert_preferences WHERE member_id = ?`).bind(member.id).first<Preferences>();
    return reply({ shareSince: settings?.share_since, receiving: !!settings?.device_token });
  }
  if (!((route === "workout-alert-settings" && request.method === "PUT") ||
        (route === "workout-alerts" && request.method === "POST"))) {
    return reply({ error: "Not found." }, 404);
  }
  // Both clients send three small scalar fields at most.
  const stream = request.body?.getReader();
  if (!stream) return reply({ error: "Missing workout alert data." }, 400);
  let json = "";
  const decoder = new TextDecoder();
  for (let length = 0;;) {
    const { done, value } = await stream.read();
    if (done) break;
    length += value.length;
    if (length > 1024) { await stream.cancel(); return reply({ error: "Workout alert data is too large." }, 413); }
    json += decoder.decode(value, { stream: true });
  }
  const data: unknown = await Promise.resolve(json + decoder.decode()).then(JSON.parse).catch(() => null);
  if (!data || typeof data !== "object" || Array.isArray(data)) return reply({ error: "Invalid workout alert data." }, 400);

  if (route === "workout-alert-settings") {
    if ("share" in data && typeof data.share === "boolean" && Object.keys(data).length === 1) {
      // No new announcement may include a workout completed before the member opted in.
      await db.prepare(`INSERT INTO outwork_workout_alert_preferences (member_id, share_since)
        VALUES (?, NULLIF(?, 0)) ON CONFLICT (member_id) DO UPDATE SET share_since =
        CASE WHEN excluded.share_since IS NULL THEN NULL
          ELSE coalesce(outwork_workout_alert_preferences.share_since, excluded.share_since) END`)
        .bind(member.id, data.share ? now : 0).run();
    } else if ("deviceToken" in data && Object.keys(data).length === 1 &&
        (data.deviceToken === null || (typeof data.deviceToken === "string" && devicePattern.test(data.deviceToken)))) {
      await db.prepare(`INSERT INTO outwork_workout_alert_preferences (member_id, device_token)
        VALUES (?, nullif(?, '')) ON CONFLICT (member_id) DO UPDATE SET device_token = excluded.device_token`)
        .bind(member.id, data.deviceToken ?? "").run();
    } else { return reply({ error: "Invalid workout alert settings." }, 400); }
    return reply({ saved: true });
  }

  const { id, endedAt, kind } = data as Record<string, unknown>;
  if (Object.keys(data).length !== 3 || typeof id !== "string" || !/^[a-f0-9]{64}$/.test(id) ||
      typeof endedAt !== "number" || !Number.isSafeInteger(endedAt) ||
      typeof kind !== "string" || !Object.prototype.hasOwnProperty.call(workoutKinds, kind)) {
    return reply({ error: "Invalid workout." }, 400);
  }
  if (endedAt > now || endedAt <= now - 86_400) return reply({ saved: false });
  const settings = await db.prepare("SELECT share_since FROM outwork_workout_alert_preferences WHERE member_id = ?")
    .bind(member.id).first<Preferences>();
  if (!settings?.share_since || endedAt <= settings.share_since) return reply({ saved: false });
  const token = await providerToken(key, keyId, team, now);
  // A single atomic claim prevents repeat pushes when a workout is synced again.
  const claim = await db.prepare(`INSERT OR IGNORE INTO outwork_workout_alert_events (member_id, workout_id, ended_at)
    SELECT member_id, ?, ? FROM outwork_workout_alert_preferences WHERE member_id = ? AND share_since < ?`)
    .bind(id, endedAt, member.id, endedAt).run();
  if (!claim.meta.changes) return reply({ saved: false });
  await db.prepare("DELETE FROM outwork_workout_alert_events WHERE ended_at <= ?").bind(now - 86_400).run();
  const { results } = await db.prepare(`SELECT DISTINCT p.device_token FROM outwork_workout_alert_preferences p
    JOIN outwork_members m ON m.id = p.member_id WHERE m.group_id = ? AND m.id != ? AND p.device_token IS NOT NULL`)
    .bind(member.group_id, member.id).all<{ device_token: string }>();
  for (let offset = 0; offset < results.length; offset += 6) {
    await Promise.allSettled(results.slice(offset, offset + 6).map(async ({ device_token }) => {
      const response = await fetch("https://api.push.apple.com/3/device/" + device_token, {
        method: "POST", redirect: "error", signal: AbortSignal.timeout(5000),
        headers: {
          authorization: "bearer " + token, "apns-topic": "com.cloudrouzan.outwrk", "apns-push-type": "alert",
          "apns-expiration": String(endedAt + 86_400), "content-type": "application/json",
        },
        body: JSON.stringify({ aps: { alert: { title: member.name + " finished a workout", body: workoutKinds[kind] }, sound: "default" } }),
      });
      if (response.status === 410) {
        await db.prepare("UPDATE outwork_workout_alert_preferences SET device_token = NULL WHERE device_token = ?")
          .bind(device_token).run();
      }
      await response.body?.cancel();
    }));
  }
  return reply({ saved: true });
}
