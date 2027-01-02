import { workoutAlerts, type WorkoutPushEnvironment } from "./workout-alerts.ts";

type Value = string | number;
type Statement = {
  bind: (...values: Value[]) => Statement;
  first: <T>() => Promise<T | null>;
  all: <T>() => Promise<{ results: T[] }>;
  run: () => Promise<{ meta: { changes: number } }>;
};
export type LeaderboardDatabase = {
  prepare(sql: string): Statement;
  batch(statements: Statement[]): Promise<unknown>;
};

export const leaderboardPrefix = "/api/outwork/";
const runningDistances = { "1K": 1000, Mile: 1609.344, "5K": 5000, "10K": 10000, "Half Marathon": 21097.5, Marathon: 42195 };
const fastest = new Set(Object.keys(runningDistances));
function estimatedRunMinimum(metric: string) {
  const distance = runningDistances[metric as keyof typeof runningDistances];
  return fastest.has(metric) ? Math.floor(distance / 8 * 100) / 100 : 0;
}
const currentMoveRings = new Set(["move-rings-current-month", "move-rings-current-year"]);
const recordMoveRings = new Set(["move-rings-record-month", "move-rings-record-year"]);
const periodic = new Set(["week-calories", "month-calories", "year-calories", ...currentMoveRings]);
const weightLoss = new Set(["weight-loss-week", "weight-loss-month", "weight-loss-quarter"]);
const workoutActivities = ["stairmaster", "elliptical", "basketball", "tennis", "hiit", "indoor-rowing", "yoga"];
const timedWorkoutMetrics = new Set([
  ...workoutActivities.map(activity => `workout-${activity}-heart-rate`),
  "workout-cycling-heart-rate", "workout-indoor-rowing-speed", "workout-elliptical-steps-per-minute",
]);
const workoutMetrics = new Set([
  ...timedWorkoutMetrics,
  ...workoutActivities.flatMap(activity => ["duration", "calories"].map(metric => `workout-${activity}-${metric}`)),
  "workout-stairmaster-floors", "workout-stairmaster-floors-per-minute",
  "workout-indoor-rowing-distance", "workout-elliptical-distance",
]);
const stepLimits = new Map([
  ["steps-day", 250_000], ["steps-week", 1_750_000],
  ["steps-month", 7_750_000], ["steps-year", 91_500_000],
]);
const metrics = new Set([
  ...stepLimits.keys(),
  ...workoutMetrics, ...recordMoveRings,
  ...fastest, ...periodic, ...weightLoss, "Farthest Run", "Longest Run",
  "Farthest Ride", "Longest Ride", "Most Calories on a Ride",
  "Most in an hour", "Most in a day", "Most in a week", "Most in a month",
]);
const recordEvidenceMetrics = new Set([
  ...fastest, "Farthest Run", "Longest Run", "Farthest Ride", "Longest Ride",
  "Most Calories on a Ride", "workout-cycling-heart-rate",
]);
const sources = new Set(["health", "gps", "screenshot", "whole-run", "walk-gps", "walk-health"]);
const reply = (value: unknown, status = 200) => Response.json(value, {
  status, headers: { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
});

function hex(bytes: Uint8Array) {
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function hash(value: string) {
  return hex(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value))));
}

const pacific = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" });
function periods(now = new Date()) {
  const today = pacific.format(now);
  const date = new Date(today + "T00:00:00Z");
  date.setUTCDate(date.getUTCDate() - (date.getUTCDay() + 6) % 7);
  return { today, week: date.toISOString().slice(0, 10), month: today.slice(0, 7) + "-01", year: today.slice(0, 4) + "-01-01" };
}

function periodFor(metric: string, current: ReturnType<typeof periods>) {
  if (metric === "week-calories") return current.week;
  if (metric === "month-calories" || metric === "move-rings-current-month") return current.month;
  if (metric === "year-calories" || metric === "move-rings-current-year") return current.year;
  return "all";
}

async function readPayload(request: Request, limit = 4096): Promise<Record<string, unknown>> {
  const reader = request.body?.getReader();
  if (!reader || request.headers.get("Content-Type")?.split(";")[0] !== "application/json") throw new Error();
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let size = 0;
  let body = "";
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > limit) {
        await reader.cancel();
        throw new Error();
      }
      body += decoder.decode(value, { stream: true });
    }
    const data = JSON.parse(body + decoder.decode()) as unknown;
    if (!data || typeof data !== "object" || Array.isArray(data)) throw new Error();
    return data as Record<string, unknown>;
  } finally {
    reader.releaseLock();
  }
}

function validEvidenceData(data: unknown): data is string {
  return typeof data === "string" && data.length >= 16 && data.length <= 5_592_408 &&
    data.length % 4 === 0 && /^[A-Za-z0-9+/]+={0,2}$/.test(data);
}

function evidenceByteCount(data: string) {
  return data.length / 4 * 3 - (data.endsWith("==") ? 2 : data.endsWith("=") ? 1 : 0);
}

function isEvidenceJPEG(data: string) {
  return atob(data.slice(0, 4)).startsWith("\xff\xd8\xff") &&
    atob(data.slice(-8)).endsWith("\xff\xd9");
}

type Member = { id: string; name: string; group_id: string; group_name: string; group_description: string | null; avatar: string | null };
const rowingRecordMinimumSeconds = 15 * 60;

function minimumWorkoutSeconds(metric: string) {
  return metric === "workout-indoor-rowing-speed" || metric === "workout-indoor-rowing-heart-rate"
    ? rowingRecordMinimumSeconds : 30 * 60;
}

type Score = { metric: string; value: number; achieved: string; source: string };

function scoreFrom(raw: unknown, current: ReturnType<typeof periods>): Score {
  if (!raw || typeof raw !== "object") throw new Error();
  const { metric, value, achieved, source } = raw as Partial<Score>;
  if (typeof metric !== "string" || !metrics.has(metric)
      || typeof value !== "number" || !Number.isFinite(value) || value < 0.01 || value > (stepLimits.get(metric) ?? 1_700_000)
      || typeof achieved !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(achieved)
      || !Number.isFinite(Date.parse(achieved)) || new Date(achieved).toISOString().slice(0, 10) !== achieved
      || achieved < "1900-01-01" || achieved > current.today
      || typeof source !== "string" || !sources.has(source)) throw new Error();
  if (source !== "screenshot" && value < estimatedRunMinimum(metric)) throw new Error();
  if ((source === "walk-gps" || source === "walk-health") &&
      !fastest.has(metric) && metric !== "Farthest Run" && metric !== "Longest Run") throw new Error();
  if (weightLoss.has(metric) && (source !== "health" || value > 1_000
      || Object.keys(raw).some((key) => !["metric", "value", "achieved", "source"].includes(key)))) throw new Error();
  if (periodic.has(metric) && (source !== "health" || achieved !== periodFor(metric, current))) throw new Error();
  if (stepLimits.has(metric)) {
    const start = new Date(achieved + "T00:00:00Z");
    if (source !== "health" || !Number.isInteger(value) ||
        (metric === "steps-week" && start.getUTCDay() !== 1) ||
        (metric === "steps-month" && start.getUTCDate() !== 1) ||
        (metric === "steps-year" && !achieved.endsWith("-01-01"))) throw new Error();
  }
  if (currentMoveRings.has(metric) || recordMoveRings.has(metric)) {
    const monthly = metric.endsWith("-month");
    const boundary = monthly ? current.month : current.year;
    const start = new Date(achieved + "T00:00:00Z");
    if (source !== "health" || !Number.isInteger(value) || start.getUTCDate() !== 1 ||
        (!monthly && start.getUTCMonth() !== 0) || (recordMoveRings.has(metric) && achieved >= boundary)) throw new Error();
    const end = new Date(start);
    if (monthly) end.setUTCMonth(end.getUTCMonth() + 1);
    else end.setUTCFullYear(end.getUTCFullYear() + 1);
    const limit = currentMoveRings.has(metric)
      ? Math.floor((Date.parse(current.today) - +start) / 86_400_000) + 1
      : (+end - +start) / 86_400_000;
    if (value > limit) throw new Error();
  }
  if (workoutMetrics.has(metric)) {
    if (source !== "health") throw new Error();
    const duration = (raw as { workoutDuration?: unknown }).workoutDuration;
    if (timedWorkoutMetrics.has(metric) &&
        (typeof duration !== "number" || !Number.isFinite(duration) || duration < minimumWorkoutSeconds(metric))) throw new Error();
  }
  return { metric, value: Math.round(value * 100) / 100, achieved, source };
}

const challenges = new Set(["sisyphus", "weak-link", "round-robin", "calorie-standings", "army-navy", "group-weight", "cardio-points", "daily-steps"]);
type ChallengeDates = {
  start: string; end: string; goal?: number; balanceByCalories?: boolean;
  climber?: { id: string; name: string }; isClimber?: boolean; cardioFormat?: string; archivedOn?: string;
};
const cardioFormats = ["individual", "teams", "partners"];
const weightGoals = new Set([50, 75, 100]);

function validDay(value: unknown): value is string {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value) &&
    Number.isFinite(Date.parse(value)) && new Date(value).toISOString().slice(0, 10) === value;
}

function addDays(day: string, count: number) {
  const value = new Date(day + "T00:00:00Z");
  value.setUTCDate(value.getUTCDate() + count);
  return value.toISOString().slice(0, 10);
}

function lastChallengeDay(dates: ChallengeDates) {
  return dates.archivedOn && dates.archivedOn < dates.end ? dates.archivedOn : dates.end;
}

function insideChallenge(day: string, dates: ChallengeDates | null) {
  return !dates || (!dates.archivedOn && dates.start <= day && day <= dates.end);
}

function challengePhase(today: string, dates: ChallengeDates | null) {
  if (!dates) return "available";
  if (dates.archivedOn) return "completed";
  if (today < dates.start) return "proposed";
  return today <= dates.end ? "in-progress" : "completed";
}

function challengeKey(dates: ChallengeDates) {
  return dates.start + "/" + dates.end + (dates.goal ? "/" + dates.goal :
    dates.cardioFormat ? "/" + dates.cardioFormat : "");
}

function assignArmyNavy(db: LeaderboardDatabase, member: Member, eventKey: string, updated: string) {
  return db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
    SELECT ?, 'army-navy-team', ?, 1, CASE
      WHEN army < navy THEN 'army'
      WHEN navy < army THEN 'navy'
      WHEN (random() & 1) = 0 THEN 'army' ELSE 'navy' END, 'health', ?
    FROM (SELECT count(CASE WHEN s.achieved = 'army' THEN 1 END) AS army,
                 count(CASE WHEN s.achieved = 'navy' THEN 1 END) AS navy
          FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
          WHERE m.group_id = ? AND s.metric = 'army-navy-team' AND s.period = ?)`)
    .bind(member.id, eventKey, updated, member.group_id, eventKey);
}

async function challengeDates(db: LeaderboardDatabase, group: string, challenge: string) {
  const row = await db.prepare(`SELECT s.achieved AS start, s.source AS end, s.value AS goal FROM outwork_scores s
    JOIN outwork_members m ON m.id = s.member_id
    WHERE m.group_id = ? AND s.metric = ? AND s.period = 'schedule' LIMIT 1`)
    .bind(group, "challenge-dates:" + challenge).first<{ start: string; end: string; goal: number }>();
  if (!row) return null;
  const dates: ChallengeDates = { start: row.start, end: row.end };
  if (challenge === "group-weight" || challenge === "daily-steps") dates.goal = row.goal;
  if (challenge === "cardio-points") dates.cardioFormat = cardioFormats[row.goal - 1] ?? "individual";
  if (challenge === "army-navy" && row.goal === 2) dates.balanceByCalories = true;
  const archive = await db.prepare(`SELECT s.achieved AS day FROM outwork_scores s
    JOIN outwork_members m ON m.id = s.member_id WHERE m.group_id = ? AND s.metric = ? AND s.period = ?
    ORDER BY s.achieved LIMIT 1`)
    .bind(group, "challenge-archive:" + challenge, challengeKey(dates)).first<{ day: string }>();
  if (archive) dates.archivedOn = archive.day;
  if (challenge === "sisyphus") {
    const climber = await db.prepare(`SELECT selected.id, selected.name
      FROM outwork_scores role JOIN outwork_members owner ON owner.id = role.member_id
      JOIN outwork_members selected ON selected.id = role.achieved AND selected.group_id = owner.group_id
      WHERE owner.group_id = ? AND role.metric = 'sisyphus-climber' AND role.period = ? LIMIT 1`)
      .bind(group, challengeKey(dates)).first<{ id: string; name: string }>();
    if (climber) dates.climber = climber;
  }
  return dates;
}

async function dieselMember(db: LeaderboardDatabase, group: string) {
  return db.prepare(`SELECT m.id FROM outwork_members m
    LEFT JOIN outwork_scores role ON role.member_id = m.id AND role.metric = 'diesel-profile' AND role.period = 'all'
    WHERE m.group_id = ? AND (role.member_id IS NOT NULL OR m.name = 'Diesel' COLLATE NOCASE)
    ORDER BY role.member_id IS NULL LIMIT 1`).bind(group).first<{ id: string }>();
}

const evidenceMeasures: Record<string, [string, string]> = {
  "workout-stairmaster-floors": ["stairmaster", "e.amount"],
  "workout-stairmaster-floors-per-minute": ["stairmaster", "e.amount * 60 / e.duration"],
  "workout-indoor-rowing-distance": ["indoor-rowing", "e.amount"],
  "workout-indoor-rowing-speed": ["indoor-rowing", "e.amount / e.duration"],
};

async function recordMedals(db: LeaderboardDatabase, member: Member, global: boolean) {
  const records = [...metrics].filter(metric => !periodic.has(metric)).map(metric => ({
    metric, key: global ? "all-users:" + metric : metric,
    direction: fastest.has(metric) ? 1 : -1, minimum: estimatedRunMinimum(metric),
    activity: evidenceMeasures[metric]?.[0] ?? (recordEvidenceMetrics.has(metric) ? metric : null),
  }));
  // D1 limits compound SELECT terms. Join all evidence to the metric definitions once.
  const evidence = global ? "" : `UNION ALL
      SELECT d.metric, e.member_id, round(CASE d.metric
          WHEN 'workout-stairmaster-floors-per-minute' THEN e.amount * 60 / e.duration
          WHEN 'workout-indoor-rowing-speed' THEN e.amount / e.duration
          ELSE e.amount END, 2), e.achieved
      FROM outwork_workout_evidence e JOIN outwork_members m ON m.id = e.member_id
      JOIN definitions d ON d.activity = e.activity
      WHERE m.group_id = ?2 AND (d.metric != 'workout-indoor-rowing-speed' OR e.duration >= ${rowingRecordMinimumSeconds})`;
  const { results } = await db.prepare(`WITH definitions AS (
      SELECT json_extract(value, '$.metric') AS metric, json_extract(value, '$.key') AS key,
             json_extract(value, '$.direction') AS direction, json_extract(value, '$.minimum') AS minimum,
             json_extract(value, '$.activity') AS activity
      FROM json_each(?1)
    ), scores AS (
      SELECT d.metric, s.member_id, s.value, s.achieved
      FROM definitions d JOIN outwork_scores s ON s.metric = d.key
      JOIN outwork_members m ON m.id = s.member_id
      WHERE (?2 = '' OR m.group_id = ?2) AND (s.period = 'all' OR s.period = s.achieved)
        AND (s.source = 'screenshot' OR s.value >= d.minimum)
      ${evidence}
    ), best AS (
      SELECT s.*, d.direction * s.value AS ordering,
        row_number() OVER (PARTITION BY s.metric, s.member_id ORDER BY d.direction * s.value, s.achieved) AS entry
      FROM scores s JOIN definitions d ON d.metric = s.metric
    ), ranked AS (
      SELECT *, row_number() OVER (PARTITION BY metric ORDER BY ordering, achieved, member_id) AS rank
      FROM best WHERE entry = 1
    )
    SELECT metric, value, achieved, rank FROM ranked WHERE member_id = ?3 AND rank <= 3 ORDER BY rank, metric`)
    .bind(JSON.stringify(records), global ? "" : member.group_id, member.id)
    .all<{ metric: string; value: number; achieved: string; rank: number }>();
  return results;
}

async function challengeBadges(db: LeaderboardDatabase, member: Member, current: ReturnType<typeof periods>) {
  const { results } = await db.prepare(`WITH scores AS MATERIALIZED (
      SELECT s.* FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
      WHERE m.group_id = ?1 AND s.metric IN ('daily-steps-score','calorie-event','cardio-score','cardio-roster',
        'army-navy-calories','army-navy-team','group-weight-pounds','group-weight-goal-reached',
        'weak-link-partner','weak-link-calories','round-robin-match','round-robin-calories')
    ), teams AS (
      SELECT s.metric, s.period, coalesce(t.achieved, s.member_id) AS team, sum(s.value - 1) AS total,
             max(s.member_id = ?2) AS mine
      FROM scores s LEFT JOIN scores t ON t.member_id = s.member_id AND t.period = s.period
        AND t.metric = CASE s.metric WHEN 'cardio-score' THEN 'cardio-roster' WHEN 'army-navy-calories' THEN 'army-navy-team' END
      WHERE s.metric IN ('daily-steps-score','calorie-event','cardio-score','army-navy-calories')
        AND substr(s.period,12,10) < ?3 AND (t.achieved IS NULL OR t.achieved != 'bye')
      GROUP BY s.metric, s.period, team
    ), winners AS (
      SELECT *, rank() OVER (PARTITION BY metric, period ORDER BY total DESC) AS place,
        count(*) OVER (PARTITION BY metric, period) AS competitors FROM teams
    ), pairs AS (
      SELECT a.period, min(x.value, y.value) AS score, a.member_id = ?2 OR b.member_id = ?2 AS mine
      FROM scores a JOIN scores b ON a.achieved = b.member_id AND b.achieved = a.member_id
        AND a.period = b.period AND a.member_id < b.member_id AND b.metric = a.metric
      JOIN scores x ON x.metric = 'weak-link-calories' AND x.member_id = a.member_id AND x.period = a.period
      JOIN scores y ON y.metric = x.metric AND y.member_id = b.member_id AND y.period = a.period
      WHERE a.metric = 'weak-link-partner' AND a.period < ?3
    ), awards AS (
      SELECT CASE metric WHEN 'daily-steps-score' THEN 'daily-steps' WHEN 'calorie-event' THEN 'calorie-standings'
             WHEN 'cardio-score' THEN 'cardio-points' ELSE 'army-navy' END AS game, substr(period,12,10) AS date
      FROM winners WHERE mine AND place = 1 AND competitors >= 2 AND total > 0
      UNION ALL SELECT 'group-weight', reached.achieved FROM scores reached JOIN scores mine
        ON mine.metric = 'group-weight-pounds' AND mine.period = reached.period AND mine.member_id = ?2
        WHERE reached.metric = 'group-weight-goal-reached'
      UNION ALL SELECT 'weak-link', p.period FROM pairs p WHERE p.mine AND p.score > 1
        AND p.score = (SELECT max(score) FROM pairs WHERE period = p.period)
        AND (SELECT count(*) FROM pairs WHERE period = p.period) >= 2
      UNION ALL SELECT 'round-robin', a.period FROM scores a JOIN scores x ON x.member_id = a.member_id
        AND x.period = a.period AND x.metric = 'round-robin-calories'
        JOIN scores y ON y.member_id = a.achieved AND y.period = a.period AND y.metric = x.metric
        WHERE a.metric = 'round-robin-match' AND a.member_id = ?2 AND a.period < ?4 AND x.value > y.value
    ) SELECT game, max(date) AS date FROM awards GROUP BY game`)
    .bind(member.group_id, member.id, current.today, current.week).all<{ game: string; date: string }>();
  return results;
}

// Only the five fields already published in comparison-days.json belong in this feed.
function dieselSummary(value: unknown) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const { activeCalories, averageHeartRate, duration, workoutCount, heartRateMinutes } = value as Record<string, unknown>;
  const within = (n: unknown, max: number) => typeof n === "number" && Number.isFinite(n) && n >= 0 && n <= max;
  if (!within(duration, 2880) || !within(workoutCount, 500) || !Number.isInteger(workoutCount) || workoutCount === 0 ||
      !within(heartRateMinutes, Number(duration)) ||
      (activeCalories != null && !within(activeCalories, 50000)) ||
      (averageHeartRate != null && (!within(averageHeartRate, 300) || averageHeartRate === 0)) ||
      (averageHeartRate == null) !== (heartRateMinutes === 0)) return null;
  return { activeCalories: activeCalories ?? null, averageHeartRate: averageHeartRate ?? null, duration, workoutCount, heartRateMinutes };
}

async function publishDiesel(request: Request, db: LeaderboardDatabase, member: Member) {
  const admin = await db.prepare(`SELECT 1 FROM outwork_scores WHERE member_id = ?
    AND metric = 'platform-insights-admin' AND period = 'all'`).bind(member.id).first();
  if (!admin) return reply({ error: "Only the Outwrk administrator can publish Diesel’s workouts." }, 403);
  const payload = await readPayload(request).catch(() => null);
  const days = payload?.days;
  const today = periods().today;
  if (!days || typeof days !== "object" || Array.isArray(days) || Object.keys(days).length > 7) {
    return reply({ error: "Expected up to seven daily summaries." }, 400);
  }
  const updated = new Date().toISOString();
  const writes: Statement[] = [];
  for (const [date, value] of Object.entries(days)) {
    const summary = dieselSummary(value);
    if (!validDay(date) || date < addDays(today, -6) || date > today || !summary) {
      return reply({ error: "Invalid Diesel workout summary." }, 400);
    }
    writes.push(db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
      VALUES (?, 'diesel-comparison-day', ?, 1, ?, 'health', ?)
      ON CONFLICT(member_id, metric, period) DO UPDATE SET achieved = excluded.achieved, updated = excluded.updated`)
      .bind(member.id, date, JSON.stringify(summary), updated));
  }
  if (!writes.length) return reply({ error: "No workouts to publish." }, 400);
  await db.batch(writes);
  return reply({ updated });
}

export async function outworkLeaderboard(request: Request, url: URL, db?: LeaderboardDatabase, push: WorkoutPushEnvironment = {}): Promise<Response> {
  if (url.hostname !== "cloudrouzan.com" && url.hostname !== "localhost" && url.hostname !== "127.0.0.1") {
    return reply({ error: "Not found" }, 404);
  }
  if (!db) return reply({ error: "Leaderboard unavailable" }, 503);
  const route = url.pathname.slice(leaderboardPrefix.length);
  try {
    if (route === "diesel-days" && request.method === "GET") {
      const { results } = await db.prepare(`SELECT period, achieved, updated FROM outwork_scores
        WHERE metric = 'diesel-comparison-day' ORDER BY updated`).bind()
        .all<{ period: string; achieved: string; updated: string }>();
      const days = Object.fromEntries(results.map(row => [row.period, JSON.parse(row.achieved)]));
      return reply({ days, updated: results[results.length - 1]?.updated ?? null });
    }
    if (route === "groups" && request.method === "POST") {
      const payload = await readPayload(request).catch(() => null);
      const group = typeof payload?.group === "string" ? payload.group.trim() : "";
      const description = typeof payload?.description === "string" ? payload.description.trim() : "";
      const name = typeof payload?.name === "string" ? payload.name.trim() : "";
      const { id, token, code } = payload ?? {};
      if (!group || group.length > 50 || !name || name.length > 32 || description.length > 240 ||
          /[\p{Cc}\p{Cf}]/u.test(group + name) || /[\p{Cc}\p{Cf}]/u.test(description.replace(/\n/g, "")) ||
          (payload?.description !== undefined && typeof payload.description !== "string") ||
          typeof id !== "string" || !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id) ||
          typeof token !== "string" || !/^[a-f0-9]{64}$/.test(token) ||
          typeof code !== "string" || !/^[a-f0-9]{32}$/.test(code)) {
        return reply({ error: "Enter a group name up to 50 characters, a display name up to 32, and an optional description up to 240." }, 400);
      }
      const [inviteHash, tokenHash] = await Promise.all([hash(code), hash(token)]);
      const existing = await db.prepare(`SELECT g.name AS "group", g.description FROM outwork_groups g
        JOIN outwork_members m ON m.group_id = g.id
        WHERE g.id = ? AND g.invite_hash = ? AND m.token_hash = ?`)
        .bind(id, inviteHash, tokenHash).first<{ group: string; description: string | null }>();
      if (existing) return reply({ group: existing.group, description: existing.description || undefined, groupId: id, token }, 201);
      const today = periods().today;
      const origin = request.headers.get("CF-Connecting-IP") ?? "unknown";
      const bucket = await hash(today + "/" + origin);
      try {
        await db.batch([
          db.prepare("UPDATE outwork_groups SET creation_bucket = NULL WHERE created_on < ? AND creation_bucket IS NOT NULL").bind(today),
          db.prepare("INSERT INTO outwork_groups (id, name, invite_hash, description, created_on, creation_bucket) VALUES (?, ?, ?, ?, ?, ?)")
            .bind(id, group, inviteHash, description, today, bucket),
          db.prepare("INSERT INTO outwork_members (id, group_id, name, token_hash) VALUES (?, ?, ?, ?)")
            .bind(crypto.randomUUID(), id, name, tokenHash),
        ]);
      } catch (error) {
        if (String(error).includes("Outwrk group creation limit")) {
          return reply({ error: "Group creation is temporarily limited. Try again tomorrow." }, 429);
        }
        throw error;
      }
      return reply({ group, groupId: id, token, description: description || undefined }, 201);
    }

    if (route === "join" && request.method === "POST") {
      const payload = await readPayload(request).catch(() => null);
      const name = typeof payload?.name === "string" ? payload.name.trim() : "";
      const code = typeof payload?.code === "string" ? payload.code.trim().toLowerCase() : "";
      const validCode = /^[a-f0-9]{32}$/.test(code) ||
        (code.length >= 10 && code.length <= 64 && /^[a-z0-9]+(?:-[a-z0-9]+)+$/.test(code));
      if (!validCode || !name || name.length > 32 || /[\p{Cc}\p{Cf}]/u.test(name)) {
        return reply({ error: "Enter a valid invite code and display name." }, 400);
      }
      const group = await db.prepare("SELECT id, name, description FROM outwork_groups WHERE invite_hash = ?")
        .bind(await hash(code)).first<{ id: string; name: string; description: string | null }>();
      if (!group) return reply({ error: "Invite code was not recognized." }, 403);
      if (name.toLowerCase() === "diesel" && await dieselMember(db, group.id)) {
        return reply({ error: "That display name is taken." }, 409);
      }
      const id = crypto.randomUUID();
      const token = hex(crypto.getRandomValues(new Uint8Array(32)));
      const result = await db.prepare(`INSERT OR IGNORE INTO outwork_members (id, group_id, name, token_hash)
        SELECT ?, ?, ?, ? WHERE (SELECT count(*) FROM outwork_members WHERE group_id = ?) < 100`)
        .bind(id, group.id, name, await hash(token), group.id).run();
      return result.meta.changes === 1 ? reply({ token, group: group.name, groupId: group.id, description: group.description || undefined }, 201)
        : reply({ error: "That display name is taken or the group is full." }, 409);
    }

    const token = request.headers.get("Authorization")?.match(/^Bearer ([a-f0-9]{64})$/)?.[1];
    if (!token) return reply({ error: "Join a group first." }, 401);
    const member = await db.prepare(`SELECT m.id, m.name, m.group_id, g.name AS group_name, g.description AS group_description, m.avatar
      FROM outwork_members m JOIN outwork_groups g ON g.id = m.group_id WHERE m.token_hash = ?`)
      .bind(await hash(token)).first<Member>();
    if (!member) return reply({ error: "Group membership is unavailable." }, 401);

    if (route === "diesel-days" && request.method === "PUT") {
      return await publishDiesel(request, db, member);
    }
    if (route === "workout-alert-settings" || route === "workout-alerts") {
      return await workoutAlerts(route, request, db, member, push);
    }

    const current = periods();
    const evidenceID = /^workout-evidence\/([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12})$/.exec(route)?.[1];
    if (evidenceID && request.method === "GET") {
      const { results } = await db.prepare(`SELECT e.content_type AS type, p.data FROM outwork_workout_evidence e
        JOIN outwork_members m ON m.id = e.member_id
        JOIN outwork_workout_evidence_parts p ON p.member_id = e.member_id AND p.id = e.id
        WHERE e.id = ? AND m.group_id = ? ORDER BY p.part`)
        .bind(evidenceID, member.group_id).all<{ type: string; data: string }>();
      if (!results.length) return reply({ error: "Evidence is unavailable." }, 404);
      const [data, secondPhoto] = results.map(part => part.data).join("").split(".", 2);
      return reply({ type: results[0].type, data, secondPhoto });
    }

    if (evidenceID && request.method === "DELETE") {
      await db.prepare("DELETE FROM outwork_workout_evidence WHERE member_id = ? AND id = ?")
        .bind(member.id, evidenceID).run();
      return reply({ removed: true });
    }

    if (evidenceID && request.method === "PUT") {
      const payload = await readPayload(request, 5_600_000).catch(() => null);
      const { activity, achieved, amount, duration, type, data, secondPhoto } = payload ?? {};
      if (typeof activity !== "string" ||
          (activity !== "stairmaster" && activity !== "indoor-rowing" && !recordEvidenceMetrics.has(activity)) ||
          !validDay(achieved) || achieved < "1900-01-01" || achieved > current.today ||
          typeof amount !== "number" || !Number.isFinite(amount) || amount < 0.01 || amount > 1_700_000 ||
          (activity === "stairmaster" && !Number.isInteger(amount)) ||
          typeof duration !== "number" || !Number.isFinite(duration) ||
          duration < (activity === "workout-cycling-heart-rate" ? 1800 : recordEvidenceMetrics.has(activity) ? 0 : 0.01) ||
          duration > 604800 ||
          (type !== "image/jpeg" && type !== "video/mp4" && type !== "video/quicktime") ||
          !validEvidenceData(data) ||
          (secondPhoto !== undefined && (type !== "image/jpeg" || !validEvidenceData(secondPhoto) ||
            evidenceByteCount(data) + evidenceByteCount(secondPhoto) > 4 * 1024 * 1024))) {
        return reply({ error: "Enter a valid result and attach a photo or video up to 4 MB." }, 400);
      }
      const header = atob(data.slice(0, 16));
      const validMedia = type === "image/jpeg"
        ? isEvidenceJPEG(data) && (secondPhoto === undefined || isEvidenceJPEG(secondPhoto))
        : header.slice(4, 8) === "ftyp";
      if (!validMedia) {
        return reply({ error: "Choose a valid JPEG photo, MP4 video, or QuickTime clip." }, 400);
      }
      const count = await db.prepare(`SELECT count(*) AS count FROM outwork_workout_evidence
        WHERE member_id = ? AND id != ?`).bind(member.id, evidenceID).first<{ count: number }>();
      if ((count?.count ?? 0) >= 25) return reply({ error: "Remove an older shared attachment before sharing another." }, 409);
      const writes = [
        db.prepare(`INSERT INTO outwork_workout_evidence (member_id, id, activity, achieved, amount, duration, content_type, updated)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(member_id, id) DO UPDATE SET
          activity = excluded.activity, achieved = excluded.achieved, amount = excluded.amount,
          duration = excluded.duration, content_type = excluded.content_type, updated = excluded.updated`)
          .bind(member.id, evidenceID, activity, achieved, amount, duration, type, new Date().toISOString()),
        db.prepare("DELETE FROM outwork_workout_evidence_parts WHERE member_id = ? AND id = ?").bind(member.id, evidenceID),
      ];
      const storedMedia = secondPhoto === undefined ? data : data + "." + secondPhoto;
      for (let offset = 0; offset < storedMedia.length; offset += 90_000) {
        writes.push(db.prepare("INSERT INTO outwork_workout_evidence_parts VALUES (?, ?, ?, ?)")
          .bind(member.id, evidenceID, offset / 90_000, storedMedia.slice(offset, offset + 90_000)));
      }
      await db.batch(writes);
      return reply({ shared: true });
    }

    if (route === "group-invite" && request.method === "PUT") {
      const payload = await readPayload(request).catch(() => null);
      const code = typeof payload?.code === "string" ? payload.code.trim().toLowerCase() : "";
      if (!code || code.length > 64) return reply({ error: "Invite code was not recognized." }, 403);
      const group = await db.prepare(`SELECT id AS groupId, name AS "group", description FROM outwork_groups WHERE invite_hash = ?`)
        .bind(await hash(code)).first<{ groupId: string; group: string; description: string | null }>();
      return group ? reply({ ...group, description: group.description || undefined }) : reply({ error: "Invite code was not recognized." }, 403);
    }

    if (route === "invite-code" && request.method === "PUT") {
      const payload = await readPayload(request).catch(() => null);
      const code = typeof payload?.code === "string" ? payload.code.trim().toLowerCase() : "";
      if (!code || code.length > 64) return reply({ valid: false });
      const match = await db.prepare("SELECT 1 AS valid FROM outwork_groups WHERE id = ? AND invite_hash = ?")
        .bind(member.group_id, await hash(code)).first();
      return reply({ valid: !!match });
    }

    if (route === "group-participation" && request.method === "GET") {
      const privateMetrics = [...metrics];
      const result = await db.prepare(`SELECT 1 AS shared FROM outwork_scores
        WHERE member_id = ? AND metric IN (${privateMetrics.map(() => "?").join(",")}) LIMIT 1`)
        .bind(member.id, ...privateMetrics).first();
      return reply({ shared: !!result });
    }

    if (route === "profile" && request.method === "GET") {
      const diesel = await dieselMember(db, member.group_id);
      return reply({ name: member.name, group: member.group_name, groupId: member.group_id, description: member.group_description || undefined, avatar: member.avatar, isDiesel: diesel?.id === member.id });
    }

    if (route === "profile" && request.method === "PUT") {
      const payload = await readPayload(request, 17000).catch(() => null);
      if (payload && Object.keys(payload).length === 1 && "name" in payload) {
        const name = typeof payload.name === "string" ? payload.name.trim() : "";
        if (!name || name.length > 32 || /[\p{Cc}\p{Cf}]/u.test(name)) {
          return reply({ error: "Enter a display name of 1 to 32 characters." }, 400);
        }
        const diesel = await dieselMember(db, member.group_id);
        if (name.toLowerCase() === "diesel" && diesel && diesel.id !== member.id) {
          return reply({ error: "That display name is taken." }, 409);
        }
        const rename = db.prepare("UPDATE OR IGNORE outwork_members SET name = ? WHERE id = ?")
          .bind(name, member.id);
        if (diesel?.id === member.id) {
          await db.batch([
            db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
              VALUES (?, 'diesel-profile', 'all', 1, 'owner', 'health', ?)`).bind(member.id, new Date().toISOString()),
            rename,
          ]);
        } else {
          await rename.run();
        }
        const updated = await db.prepare("SELECT name FROM outwork_members WHERE id = ?")
          .bind(member.id).first<{ name: string }>();
        return updated?.name === name ? reply({ name }) : reply({ error: "That display name is taken." }, 409);
      }
      const avatar = payload?.avatar;
      if (avatar !== null) {
        if (typeof avatar !== "string" || avatar.length > 16000 || !/^[A-Za-z0-9+/]+={0,2}$/.test(avatar)) {
          return reply({ error: "Choose a smaller profile photo." }, 400);
        }
        let jpeg: string;
        try { jpeg = atob(avatar); } catch { return reply({ error: "Choose a valid JPEG photo." }, 400); }
        if (btoa(jpeg) !== avatar || !jpeg.startsWith("\xff\xd8\xff") || !jpeg.endsWith("\xff\xd9")) {
          return reply({ error: "Choose a valid JPEG photo." }, 400);
        }
      }
      if (avatar === null) {
        await db.prepare("UPDATE outwork_members SET avatar = NULL WHERE id = ?").bind(member.id).run();
      } else {
        await db.prepare("UPDATE outwork_members SET avatar = ? WHERE id = ?").bind(avatar, member.id).run();
      }
      return reply({ saved: true });
    }

    if ((route === "groups-insights" || route === "group-insights") && request.method === "GET") {
      const access = await db.prepare(`SELECT coalesce(max(metric = 'platform-insights-admin'), 0) AS admin,
          coalesce(max(metric = 'challenge-schedule-owner'), 0) AS organizer
        FROM outwork_scores WHERE member_id = ? AND period = 'all'
          AND metric IN ('platform-insights-admin', 'challenge-schedule-owner')`)
        .bind(member.id).first<{ admin: number; organizer: number }>();
      if (route === "groups-insights") {
        if (!access?.admin) {
          if (!access?.organizer) return reply({ error: "Only group organizers can view insights." }, 403);
          return reply({ groups: [{ id: member.group_id, name: member.group_name }] });
        }
        const groups = await db.prepare(`SELECT json_group_array(json_object('id', id, 'name', name)) AS items
          FROM (SELECT id, name FROM outwork_groups ORDER BY name COLLATE NOCASE, id)`).bind().first<{ items: string }>();
        return reply({ groups: JSON.parse(groups?.items ?? "[]") });
      }
      const groupId = url.searchParams.get("group") ?? member.group_id;
      if (!access?.admin && (!access?.organizer || groupId !== member.group_id)) {
        return reply({ error: "Only your group organizer can view insights." }, 403);
      }
      const group = await db.prepare("SELECT name FROM outwork_groups WHERE id = ?").bind(groupId).first<{ name: string }>();
      if (!group) return reply({ error: "Group not found." }, 404);
      const privateMetrics = [...metrics];
      const rows = await db.prepare(`SELECT json_group_array(json_object(
        'id', id, 'name', name, 'lastShared', lastShared, 'signups', signups)) AS members
        FROM (SELECT m.id, m.name, max(CASE WHEN s.metric IN (${privateMetrics.map(() => "?").join(",")})
          THEN s.updated END) AS lastShared,
          count(CASE WHEN s.metric LIKE 'challenge-signup:%' THEN 1 END) AS signups
          FROM outwork_members m LEFT JOIN outwork_scores s ON s.member_id = m.id
          WHERE m.group_id = ?
          GROUP BY m.id, m.name ORDER BY m.name COLLATE NOCASE, m.id)`)
        .bind(...privateMetrics, groupId).first<{ members: string }>();
      return reply({ group: group.name, members: JSON.parse(rows?.members ?? "[]") });
    }

    if (route === "challenge-dates" && (request.method === "GET" || request.method === "PUT")) {
      const owner = await db.prepare(`SELECT 1 AS allowed FROM outwork_scores
        WHERE member_id = ? AND metric = 'challenge-schedule-owner' AND period = 'all'`)
        .bind(member.id).first<{ allowed: number }>();
      if (request.method === "PUT") {
        if (!owner) return reply({ error: "Only your group’s organizer can set challenge dates." }, 403);
        const payload = await readPayload(request).catch(() => null);
        const { action, challenge, start, end, goal, climber, balanceByCalories, cardioFormat } = payload ?? {};
        if (action === "archive") {
          if (typeof challenge !== "string" || !challenges.has(challenge)) {
            return reply({ error: "Choose a valid challenge." }, 400);
          }
          const dates = await challengeDates(db, member.group_id, challenge);
          if (!dates || start !== dates.start || end !== dates.end || goal !== dates.goal || cardioFormat !== dates.cardioFormat) {
            return reply({ error: "The challenge changed. Refresh and try again." }, 409);
          }
          if (!dates.archivedOn) {
            await db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
              VALUES (?, ?, ?, 1, ?, 'health', ?)`)
              .bind(member.id, "challenge-archive:" + challenge, challengeKey(dates), current.today, new Date().toISOString()).run();
          }
          return reply({ saved: true });
        }
        if (typeof challenge !== "string" || !challenges.has(challenge) ||
            !validDay(start) || !validDay(end) || end < start ||
            (challenge === "group-weight" && (typeof goal !== "number" || !weightGoals.has(goal)))) {
          return reply({ error: "Enter a valid start and end date." }, 400);
        }
        if (challenge === "daily-steps" &&
            (typeof goal !== "number" || !Number.isSafeInteger(goal) || goal < 1 || goal > 100_000 ||
             end > addDays(start, 365))) {
          return reply({ error: "Enter a step goal from 1 to 100,000 and a challenge of at most 366 days." }, 400);
        }
        const formatIndex = typeof cardioFormat === "string" ? cardioFormats.indexOf(cardioFormat) : -1;
        if (challenge === "cardio-points" && formatIndex < 0) {
          return reply({ error: "Choose individuals, two teams, or partners." }, 400);
        }
        const settings: ChallengeDates = { start, end };
        const updated = new Date().toISOString();
        if (challenge === "sisyphus" && climber !== undefined) {
          if (typeof climber !== "string" || !await db.prepare("SELECT id FROM outwork_members WHERE id = ? AND group_id = ?")
            .bind(climber, member.group_id).first()) {
            return reply({ error: "Choose a Sisyphus climber from your group." }, 400);
          }
        }
        const previous = await challengeDates(db, member.group_id, challenge);
        if (previous?.archivedOn && previous.start === start && previous.end === end) {
          return reply({ error: "Choose new dates for a new challenge." }, 409);
        }
        if (challenge === "daily-steps" && start <= current.today &&
            (previous?.start !== start || previous.end !== end || previous.goal !== goal)) {
          return reply({ error: "Choose a future start date so members can sign up for Daily Steps." }, 400);
        }
        if (challenge === "cardio-points" &&
            (previous?.start !== start || previous.end !== end || previous.cardioFormat !== cardioFormat) &&
            start <= current.today) {
          return reply({ error: "Choose a future start date so members can sign up for Cardio Points." }, 400);
        }
        if (challenge === "army-navy" && previous?.start === start && previous.end === end
            && !!previous.balanceByCalories !== (balanceByCalories === true)) {
          const roster = await db.prepare(`SELECT 1 FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
            WHERE m.group_id = ? AND s.period = ? AND s.metric IN ('army-navy-team', 'challenge-signup:army-navy') LIMIT 1`)
            .bind(member.group_id, challengeKey(previous)).first();
          if (current.today >= start || roster) {
            return reply({ error: "Team assignment cannot change once someone signs up or the event starts." }, 409);
          }
        }
        const writes = [db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, ?, 'schedule', ?, ?, ?, ?) ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, source = excluded.source, updated = excluded.updated`)
          .bind(member.id, "challenge-dates:" + challenge, (challenge === "group-weight" || challenge === "daily-steps") && typeof goal === "number" ? goal :
            challenge === "cardio-points" ? formatIndex + 1 :
            challenge === "army-navy" && balanceByCalories === true ? 2 : 1, start, end, updated)];
        if (challenge === "sisyphus" && typeof climber === "string") {
          writes.push(db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
            VALUES (?, 'sisyphus-climber', ?, 1, ?, 'health', ?)
            ON CONFLICT (member_id, metric, period) DO UPDATE SET achieved = excluded.achieved, updated = excluded.updated`)
            .bind(member.id, challengeKey(settings), climber, updated));
        }
        await db.batch(writes);
        return reply({ saved: true });
      }
      const entries = await Promise.all([...challenges].map(async (challenge) =>
        [challenge, await challengeDates(db, member.group_id, challenge)] as const));
      const lifecycle = await Promise.all(entries.map(async ([challenge, dates]) => {
        const phase = challengePhase(current.today, dates);
        if (!dates) return [challenge, { phase, joined: false, members: 0 }] as const;
        const roster = await db.prepare(`SELECT count(*) AS members, max(CASE WHEN s.member_id = ? THEN s.achieved END) AS joinedOn
          FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
          WHERE m.group_id = ? AND s.metric = ? AND s.period = ?`)
          .bind(member.id, member.group_id, "challenge-signup:" + challenge, challengeKey(dates))
          .first<{ joinedOn: string | null; members: number }>();
        return [challenge, { phase, joined: !!roster?.joinedOn, members: roster?.members ?? 0,
          ...(challenge === "sisyphus" && roster?.joinedOn ? { joinedOn: roster.joinedOn } : {}) }] as const;
      }));
      const group = owner ? await db.prepare(`SELECT json_group_array(json_object('id', id, 'name', name)) AS members
        FROM (SELECT id, name FROM outwork_members WHERE group_id = ? ORDER BY name COLLATE NOCASE)`)
        .bind(member.group_id).first<{ members: string }>() : null;
      for (const [, dates] of entries) {
        if (dates?.climber) dates.isClimber = dates.climber.id === member.id;
      }
      return reply({ canEdit: !!owner, today: current.today, members: JSON.parse(group?.members ?? "[]"),
        lifecycle: Object.fromEntries(lifecycle),
        dates: Object.fromEntries(entries.filter(([, dates]) => dates !== null)) });
    }

    if (route === "challenge-signup" && request.method === "PUT") {
      const payload = await readPayload(request).catch(() => null);
      const { challenge, join, start, end, goal, averageCalories, cardioFormat } = payload ?? {};
      if (typeof challenge !== "string" || !challenges.has(challenge) || typeof join !== "boolean") {
        return reply({ error: "Choose a valid challenge." }, 400);
      }
      const dates = await challengeDates(db, member.group_id, challenge);
      const phase = challengePhase(current.today, dates);
      const signupOpen = phase === "proposed" || (challenge === "sisyphus" && phase === "in-progress");
      if (!dates || !signupOpen ||
          start !== dates.start || end !== dates.end || goal !== dates.goal || cardioFormat !== dates.cardioFormat) {
        return reply({ error: "Signup is closed for these challenge dates. Refresh and try again." }, 409);
      }
      const eventKey = challengeKey(dates);
      const metric = "challenge-signup:" + challenge;
      const updated = new Date().toISOString();
      if (join) {
        if (dates.balanceByCalories && averageCalories !== undefined &&
            (typeof averageCalories !== "number" || !Number.isFinite(averageCalories) ||
             averageCalories < 0 || averageCalories > 100_000)) {
          return reply({ error: "Invalid 30-day calorie average." }, 400);
        }
        const seed = dates.balanceByCalories && typeof averageCalories === "number"
          ? Math.round(averageCalories * 100) / 100 + 2 : 1;
        const updates = [db.prepare(`INSERT OR IGNORE INTO outwork_scores
          (member_id, metric, period, value, achieved, source, updated) VALUES (?, ?, ?, ?, ?, 'health', ?)`)
          .bind(member.id, metric, eventKey, seed, current.today, updated)];
        if (challenge === "army-navy" && !dates.balanceByCalories) updates.push(assignArmyNavy(db, member, eventKey, updated));
        await db.batch(updates);
      } else {
        await db.prepare(`DELETE FROM outwork_scores WHERE member_id = ? AND period = ?
          AND (metric = ? OR (? = 'army-navy' AND metric = 'army-navy-team'))`)
          .bind(member.id, eventKey, metric, challenge).run();
      }
      return reply({ saved: true });
    }

    if (route === "daily-steps" && (request.method === "GET" || request.method === "PUT")) {
      const dates = await challengeDates(db, member.group_id, "daily-steps");
      if (!dates?.goal) return reply({ dates: null, open: false, joined: false, rows: [] });
      const key = challengeKey(dates);
      const open = !dates.archivedOn && current.today >= dates.start && current.today <= addDays(dates.end, 1);
      const entry = await db.prepare(`SELECT 1 AS joined FROM outwork_scores
        WHERE member_id = ? AND metric = 'challenge-signup:daily-steps' AND period = ?`)
        .bind(member.id, key).first();
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        const points = payload?.points;
        const lastDay = current.today < dates.end ? current.today : dates.end;
        const availableDays = (Date.parse(lastDay) - Date.parse(dates.start)) / 86_400_000 + 1;
        if (!open || !entry || payload?.start !== dates.start || payload?.end !== dates.end ||
            payload?.goal !== dates.goal || typeof points !== "number" || !Number.isSafeInteger(points) ||
            points < 0 || points > availableDays) {
          return reply({ error: "An active signup and a valid Daily Steps score are required." }, 400);
        }
        await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'daily-steps-score', ?, ?, ?, 'health', ?) ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, updated = excluded.updated`)
          .bind(member.id, key, points + 1, current.today, new Date().toISOString()).run();
        return reply({ saved: true });
      }
      const board = await db.prepare(`SELECT json_group_array(json_object('id', id, 'name', name, 'points', points)) AS rows
        FROM (SELECT m.id, m.name, score.value - 1 AS points
          FROM outwork_members m JOIN outwork_scores entry ON entry.member_id = m.id
          LEFT JOIN outwork_scores score ON score.member_id = m.id AND score.period = entry.period AND score.metric = 'daily-steps-score'
          WHERE m.group_id = ? AND entry.metric = 'challenge-signup:daily-steps' AND entry.period = ?
          ORDER BY points IS NULL, points DESC, m.name COLLATE NOCASE, m.id)`)
        .bind(member.group_id, key).first<{ rows: string }>();
      return reply({ dates, open, joined: !!entry, rows: JSON.parse(board?.rows ?? "[]") });
    }

    if (route === "cardio-points" && (request.method === "GET" || request.method === "PUT")) {
      const dates = await challengeDates(db, member.group_id, "cardio-points");
      if (!dates) return reply({ dates: null, open: false, joined: false, bye: false, rows: [] });
      const key = challengeKey(dates);
      const open = insideChallenge(current.today, dates);

      if (!dates.archivedOn && current.today >= dates.start) {
        // The first request after the start freezes the draw without reshuffling after a retry.
        await db.prepare(`WITH field AS MATERIALIZED (
          SELECT e.member_id, row_number() OVER (ORDER BY random()) AS position, count(*) OVER () AS field_size
          FROM outwork_scores e JOIN outwork_members m ON m.id = e.member_id
          WHERE m.group_id = ? AND e.metric = 'challenge-signup:cardio-points' AND e.period = ?
        )
        INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
        SELECT member_id, 'cardio-roster', ?, 1,
          CASE ?
            WHEN 'teams' THEN CASE WHEN position % 2 = 1 THEN 'red' ELSE 'blue' END
            WHEN 'partners' THEN CASE WHEN field_size % 2 = 1 AND position = field_size THEN 'bye'
                                        ELSE 'pair-' || ((position + 1) / 2) END
            ELSE member_id
          END, 'health', ?
        FROM field WHERE NOT EXISTS (
          SELECT 1 FROM outwork_scores r JOIN outwork_members m ON m.id = r.member_id
          WHERE m.group_id = ? AND r.metric = 'cardio-roster' AND r.period = ?
        )`).bind(member.group_id, key, key, dates.cardioFormat ?? "individual",
                  new Date().toISOString(), member.group_id, key).run();
      }

      const roster = await db.prepare(`SELECT achieved AS team FROM outwork_scores
        WHERE member_id = ? AND metric = 'cardio-roster' AND period = ?`)
        .bind(member.id, key).first<{ team: string }>();
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        const value = payload?.points;
        if (!open || !roster || roster.team === "bye" || payload?.start !== dates.start ||
            payload?.end !== dates.end || payload?.format !== dates.cardioFormat ||
            typeof value !== "number" || !Number.isFinite(value) || value < 0 || value > 100_000) {
          return reply({ error: "An active entry and valid Cardio Points total are required." }, 400);
        }
        await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'cardio-score', ?, ?, ?, 'health', ?) ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, updated = excluded.updated`)
          .bind(member.id, key, Math.round(value * 100) / 100 + 1, current.today, new Date().toISOString()).run();
        return reply({ saved: true });
      }

      const board = await db.prepare(`WITH entries AS MATERIALIZED (
        SELECT r.achieved AS team, m.name, s.value - 1 AS points
        FROM outwork_scores r JOIN outwork_members m ON m.id = r.member_id
        LEFT JOIN outwork_scores s ON s.member_id = m.id AND s.metric = 'cardio-score' AND s.period = r.period
        WHERE m.group_id = ? AND r.metric = 'cardio-roster' AND r.period = ? AND r.achieved != 'bye'
        ORDER BY m.name COLLATE NOCASE, m.id
      )
      SELECT json_group_array(json_object('id', team, 'name', name, 'points', points, 'members', members, 'submitted', submitted)) AS rows
      FROM (SELECT team, CASE team WHEN 'red' THEN 'Red Team' WHEN 'blue' THEN 'Blue Team'
                              ELSE group_concat(name, ' & ') END AS name,
           coalesce(round(sum(points), 2), 0) AS points, count(*) AS members, count(points) AS submitted
        FROM entries GROUP BY team
        ORDER BY points DESC, name COLLATE NOCASE, team)`)
        .bind(member.group_id, key).first<{ rows: string }>();
      return reply({ dates, open, joined: !!roster, team: roster?.team ?? null, bye: roster?.team === "bye",
        rows: JSON.parse(board?.rows ?? "[]") });
    }

    if (route === "group-weight" && (request.method === "GET" || request.method === "PUT")) {
      const dates = await challengeDates(db, member.group_id, "group-weight");
      if (!dates?.goal) return reply({ dates: null, open: false, pounds: null, contributors: 0, yours: null, reached: null });
      const goal = dates.goal;
      const eventKey = dates.start + "/" + dates.end + "/" + goal;
      const open = insideChallenge(current.today, dates);
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        const pounds = payload?.pounds;
        const fields = new Set(["start", "end", "goal", "pounds"]);
        if (!open || !payload || Object.keys(payload).some((key) => !fields.has(key)) ||
            payload.start !== dates.start || payload.end !== dates.end || payload.goal !== goal ||
            typeof pounds !== "number" || !Number.isFinite(pounds) || pounds < 0 || pounds > 1_000) {
          return reply({ error: "The challenge must be open and your pounds-lost total valid." }, 400);
        }
        const updated = new Date().toISOString();
        await db.batch([
          db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
            VALUES (?, 'group-weight-pounds', ?, ?, ?, 'health', ?)
            ON CONFLICT (member_id, metric, period) DO UPDATE SET
            value = excluded.value, achieved = excluded.achieved, updated = excluded.updated`)
            .bind(member.id, eventKey, Math.round(pounds * 10) / 10 + 1, current.today, updated),
          db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
            SELECT schedule.member_id, 'group-weight-goal-reached', ?, 1, ?, 'health', ?
            FROM outwork_scores schedule JOIN outwork_members owner ON owner.id = schedule.member_id
            WHERE owner.group_id = ? AND schedule.metric = 'challenge-dates:group-weight' AND schedule.period = 'schedule'
              AND schedule.achieved = ? AND schedule.source = ? AND schedule.value = ?
              AND EXISTS (
                SELECT count(*) FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
                WHERE m.group_id = ? AND s.metric = 'group-weight-pounds' AND s.period = ?
                HAVING count(*) >= 2 AND round(sum(s.value - 1), 1) >= ?
              )`)
            .bind(eventKey, current.today, updated, member.group_id, dates.start, dates.end, goal,
                  member.group_id, eventKey, goal),
        ]);
        return reply({ saved: true });
      }

      const totals = await db.prepare(`SELECT
          count(*) AS contributors,
          CASE WHEN count(*) >= 2 THEN round(sum(s.value - 1), 1) END AS pounds,
          max(CASE WHEN s.member_id = ? THEN round(s.value - 1, 1) END) AS yours
        FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
        WHERE m.group_id = ? AND s.metric = 'group-weight-pounds' AND s.period = ?`)
        .bind(member.id, member.group_id, eventKey)
        .first<{ contributors: number; pounds: number | null; yours: number | null }>();
      const reached = await db.prepare(`SELECT s.achieved AS date FROM outwork_scores s
        JOIN outwork_members m ON m.id = s.member_id
        WHERE m.group_id = ? AND s.metric = 'group-weight-goal-reached' AND s.period = ? LIMIT 1`)
        .bind(member.group_id, eventKey).first<{ date: string }>();
      return reply({ dates, open, pounds: totals?.pounds ?? null, contributors: totals?.contributors ?? 0,
        yours: totals?.yours ?? null, reached: reached?.date ?? null });
    }

    if (route === "army-navy" && (request.method === "GET" || request.method === "PUT")) {
      const dates = await challengeDates(db, member.group_id, "army-navy");
      if (!dates) return reply({ dates: null, open: false, canJoin: false, team: null, teams: [] });
      const eventKey = dates.start + "/" + dates.end;
      const open = insideChallenge(current.today, dates);
      const canJoin = !dates.archivedOn && current.today <= dates.end && !dates.balanceByCalories;
      if (!dates.archivedOn && dates.balanceByCalories && current.today >= dates.start) {
        // Freeze the sorted roster on first access after the event begins.
        await db.prepare(`WITH seeded AS MATERIALIZED (
          SELECT e.member_id, row_number() OVER (ORDER BY e.value DESC, e.member_id) AS seed
          FROM outwork_scores e JOIN outwork_members m ON m.id = e.member_id
          WHERE m.group_id = ? AND e.metric = 'challenge-signup:army-navy' AND e.period = ?
        )
        INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
        SELECT member_id, 'army-navy-team', ?, 1,
               CASE WHEN seed % 2 = 1 THEN 'army' ELSE 'navy' END, 'health', ?
        FROM seeded WHERE NOT EXISTS (
          SELECT 1 FROM outwork_scores t JOIN outwork_members m ON m.id = t.member_id
          WHERE m.group_id = ? AND t.metric = 'army-navy-team' AND t.period = ?
        )`).bind(member.group_id, eventKey, eventKey, new Date().toISOString(), member.group_id, eventKey).run();
      }
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        if (payload?.start !== dates.start || payload?.end !== dates.end) {
          return reply({ error: "The challenge dates changed. Refresh and try again." }, 400);
        }
        const updated = new Date().toISOString();
        if (payload.action === "join" && canJoin) {
          await assignArmyNavy(db, member, eventKey, updated).run();
          return reply({ saved: true });
        }
        const value = payload.calories;
        if (payload.action !== "score" || !open || typeof value !== "number" ||
            !Number.isFinite(value) || value < 0 || value > 100_000_000) {
          return reply({ error: "Join before the event ends and share calories during its scheduled dates." }, 400);
        }
        const saved = await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          SELECT member_id, 'army-navy-calories', period, ?, ?, 'health', ?
          FROM outwork_scores WHERE member_id = ? AND metric = 'army-navy-team' AND period = ?
          ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, updated = excluded.updated`)
          .bind(Math.round(value * 100) / 100 + 1, current.today, updated, member.id, eventKey).run();
        if (!saved.meta.changes) return reply({ error: "Join a team before sharing calories." }, 409);
        return reply({ saved: true });
      }

      const board = await db.prepare(`WITH roster AS (
        SELECT t.member_id, t.achieved AS side, c.value - 1 AS calories
        FROM outwork_scores t JOIN outwork_members m ON m.id = t.member_id
        LEFT JOIN outwork_scores c ON c.member_id = t.member_id
          AND c.metric = 'army-navy-calories' AND c.period = t.period
        WHERE m.group_id = ? AND t.metric = 'army-navy-team' AND t.period = ?
      )
      SELECT (SELECT side FROM roster WHERE member_id = ?) AS team,
             (SELECT calories FROM roster WHERE member_id = ?) AS yours,
             (SELECT json_group_array(json_object('id', side, 'members', members, 'submitted', submitted, 'calories', calories))
              FROM (SELECT side, count(*) AS members, count(calories) AS submitted,
                           coalesce(round(sum(calories), 2), 0) AS calories
                    FROM roster GROUP BY side)) AS teams`)
        .bind(member.group_id, eventKey, member.id, member.id)
        .first<{ team: string | null; yours: number | null; teams: string }>();
      return reply({ dates, open, canJoin, team: board?.team ?? null,
        completed: current.today > dates.end, yours: board?.yours ?? null,
        teams: JSON.parse(board?.teams ?? "[]") });
    }

    if (route === "calorie-event" && (request.method === "GET" || request.method === "PUT")) {
      const dates = await challengeDates(db, member.group_id, "calorie-standings");
      if (!dates) return reply({ error: "Your group hasn’t scheduled this event yet." }, 404);
      const eventKey = dates.start + "/" + dates.end;
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        const value = payload?.calories;
        if (!insideChallenge(current.today, dates) || payload?.start !== dates.start ||
            payload?.end !== dates.end || typeof value !== "number" || !Number.isFinite(value) ||
            value < 0 || value > 100_000_000) {
          return reply({ error: "The event must be open and the calorie result valid." }, 400);
        }
        await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'calorie-event', ?, ?, ?, 'health', ?) ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, updated = excluded.updated`)
          .bind(member.id, eventKey, Math.round(value * 100) / 100 + 1, current.today, new Date().toISOString()).run();
        return reply({ saved: true });
      }
      const board = await db.prepare(`SELECT json_group_array(json_object('name', name, 'value', value)) AS rows
        FROM (
          SELECT m.name, s.value - 1 AS value FROM outwork_scores s
          JOIN outwork_members m ON m.id = s.member_id
          WHERE m.group_id = ? AND s.metric = 'calorie-event' AND s.period = ?
          ORDER BY s.value DESC, m.name COLLATE NOCASE, m.id LIMIT 25
        )`).bind(member.group_id, eventKey).first<{ rows: string }>();
      return reply({ dates, open: insideChallenge(current.today, dates), rows: JSON.parse(board?.rows ?? "[]") });
    }

    if (route === "round-robin") {
      const nextWeek = addDays(current.week, 7);
      const dates = await challengeDates(db, member.group_id, "round-robin");
      const canEnter = !dates || (!dates.archivedOn && nextWeek <= dates.end && addDays(nextWeek, 6) >= dates.start);
      const phase = challengePhase(current.today, dates);
      const finalWeek = dates && phase === "completed"
        ? addDays(lastChallengeDay(dates), -((new Date(lastChallengeDay(dates) + "T00:00:00Z").getUTCDay() + 6) % 7))
        : current.week;
      const scoreStart = dates && dates.start > finalWeek ? dates.start : finalWeek;
      if (request.method === "PUT") {
        const payload = await readPayload(request).catch(() => null);
        if (dates?.archivedOn || payload?.week !== nextWeek || typeof payload.join !== "boolean") {
          return reply({ error: "Refresh to get the next signup week." }, 400);
        }
        if (payload.join && !canEnter) return reply({ error: "Next week falls outside the challenge dates." }, 400);
        if (payload.join) {
          await db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
            VALUES (?, 'round-robin-entry', ?, 1, ?, 'health', ?)`)
            .bind(member.id, nextWeek, nextWeek, new Date().toISOString()).run();
        } else {
          await db.prepare(`DELETE FROM outwork_scores WHERE member_id = ? AND metric = 'round-robin-entry' AND period = ?`)
            .bind(member.id, nextWeek).run();
        }
        return reply({ saved: true });
      }

      if (request.method === "GET" || request.method === "POST") {
        // One atomic write draws and freezes the entire group's weekly slate.
        if (insideChallenge(current.today, dates)) await db.prepare(`WITH eligible AS (
          SELECT DISTINCT m.id FROM outwork_members m JOIN outwork_scores e ON e.member_id = m.id
          WHERE m.group_id = ? AND (
            (e.metric = 'round-robin-entry' AND e.period = ?) OR
            (e.metric = 'challenge-signup:round-robin' AND e.period = ?)
          )
        ), entrants AS MATERIALIZED (
          SELECT id, row_number() OVER (ORDER BY random()) AS slot FROM eligible
        )
        INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
        SELECT a.id, 'round-robin-match', ?, 1, coalesce(b.id, 'bye'), 'health', ?
        FROM entrants a LEFT JOIN entrants b ON b.slot = a.slot + CASE WHEN a.slot % 2 = 1 THEN 1 ELSE -1 END
        WHERE NOT EXISTS (
          SELECT 1 FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
          WHERE m.group_id = ? AND s.metric = 'round-robin-match' AND s.period = ?
        )`).bind(member.group_id, current.week, dates ? challengeKey(dates) : "", current.week,
                  new Date().toISOString(), member.group_id, current.week).run();

        const matchup = (week: string) => db.prepare(`SELECT p.achieved AS opponent, m.name,
            mine.value - 1 AS yours, theirs.value - 1 AS theirs
          FROM outwork_scores p
          LEFT JOIN outwork_members m ON m.id = p.achieved AND m.group_id = ?
          LEFT JOIN outwork_scores mine ON mine.member_id = p.member_id
            AND mine.metric = 'round-robin-calories' AND mine.period = p.period
          LEFT JOIN outwork_scores theirs ON theirs.member_id = m.id
            AND theirs.metric = 'round-robin-calories' AND theirs.period = p.period
          WHERE p.member_id = ? AND p.metric = 'round-robin-match' AND p.period = ?`)
          .bind(member.group_id, member.id, week)
          .first<{ opponent: string; name: string | null; yours: number | null; theirs: number | null }>();
        const match = await matchup(finalWeek);
        if (request.method === "POST") {
          const payload = await readPayload(request).catch(() => null);
          const calories = payload?.calories;
          if (payload?.week !== current.week || !insideChallenge(current.today, dates) || !match?.name || typeof calories !== "number" ||
              !Number.isFinite(calories) || calories < 0 || calories > 700_000) {
            return reply({ error: "A current matchup and valid weekly calorie total are required." }, 400);
          }
          await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
            VALUES (?, 'round-robin-calories', ?, ?, ?, 'health', ?)
            ON CONFLICT (member_id, metric, period) DO UPDATE SET value = excluded.value, updated = excluded.updated`)
            .bind(member.id, current.week, Math.round(calories * 100) / 100 + 1, current.week, new Date().toISOString()).run();
          return reply({ saved: true });
        }
        const entry = await db.prepare(`SELECT 1 AS joined FROM outwork_scores
          WHERE member_id = ? AND metric = 'round-robin-entry' AND period = ?`)
          .bind(member.id, nextWeek).first<{ joined: number }>();
        const previous = await matchup(addDays(finalWeek, -7));
        return reply({
          previous: previous?.name ? { opponent: previous.name, yours: previous.yours, theirs: previous.theirs } : null,
          week: finalWeek, nextWeek, scoreStart, canEnter, open: insideChallenge(current.today, dates), phase,
          enrolled: entry?.joined === 1, opponent: match?.name ?? null,
          bye: match?.opponent === "bye", opponentLeft: !!match && match.opponent !== "bye" && !match.name,
          yours: match?.yours ?? null, theirs: match?.theirs ?? null,
        });
      }
    }

    if (route === "weak-link" && request.method === "PUT") {
      const dates = await challengeDates(db, member.group_id, "weak-link");
      if (!insideChallenge(current.today, dates)) return reply({ error: "Weak Link is outside its scheduled dates." }, 400);
      const payload = await readPayload(request).catch(() => null);
      if (!payload || payload.date !== current.today) return reply({ error: "Refresh to get today’s challenge." }, 400);
      const { partner, calories } = payload;
      if (typeof partner !== "string" || partner.length > 64 || partner === member.id ||
          (calories !== undefined && (typeof calories !== "number" || !Number.isFinite(calories) || calories < 0 || calories > 100_000))) {
        return reply({ error: "Invalid partner or calorie total." }, 400);
      }
      const candidate = await db.prepare("SELECT id FROM outwork_members WHERE id = ? AND group_id = ?")
        .bind(partner, member.group_id).first<{ id: string }>();
      if (!candidate) return reply({ error: "Choose a member of your group." }, 400);
      const updated = new Date().toISOString();
      // A daily choice is immutable. A pair counts only when both members choose each other.
      await db.prepare(`INSERT OR IGNORE INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
        VALUES (?, 'weak-link-partner', ?, 1, ?, 'health', ?)`)
        .bind(member.id, current.today, partner, updated).run();
      const choice = await db.prepare(`SELECT achieved FROM outwork_scores
        WHERE member_id = ? AND metric = 'weak-link-partner' AND period = ?`)
        .bind(member.id, current.today).first<{ achieved: string }>();
      if (choice?.achieved !== partner) return reply({ error: "Your partner choice is locked for today." }, 409);
      if (typeof calories === "number") {
        await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'weak-link-calories', ?, ?, ?, 'health', ?)
          ON CONFLICT (member_id, metric, period) DO UPDATE SET value = excluded.value, updated = excluded.updated`)
          .bind(member.id, current.today, Math.round(calories * 100) / 100 + 1, current.today, updated).run();
      }
      return reply({ saved: true });
    }

    if (route === "weak-link" && request.method === "GET") {
      const dates = await challengeDates(db, member.group_id, "weak-link");
      const finalDay = dates && challengePhase(current.today, dates) === "completed" ? lastChallengeDay(dates) : current.today;
      const result = await db.prepare(`WITH members AS (
        SELECT m.id, m.name, p.achieved AS partner, c.value AS calories
        FROM outwork_members m
        LEFT JOIN outwork_scores p ON p.member_id = m.id AND p.metric = 'weak-link-partner' AND p.period = ?
        LEFT JOIN outwork_scores c ON c.member_id = m.id AND c.metric = 'weak-link-calories' AND c.period = ?
        WHERE m.group_id = ?
      )
      SELECT
        (SELECT partner FROM members WHERE id = ?) AS partner,
        (SELECT json_group_array(json_object('id', id, 'name', name))
          FROM (SELECT id, name FROM members WHERE id != ? ORDER BY name COLLATE NOCASE)) AS members,
        (SELECT json_group_array(json_object('id', id, 'first', first, 'second', second, 'score', score))
          FROM (
            SELECT a.id AS id, a.name AS first, b.name AS second, min(a.calories, b.calories) - 1 AS score
            FROM members a JOIN members b ON a.partner = b.id AND b.partner = a.id AND a.id < b.id
            ORDER BY score IS NULL, score DESC, first COLLATE NOCASE, second COLLATE NOCASE, a.id
          )) AS teams`)
        .bind(finalDay, finalDay, member.group_id, member.id, member.id)
        .first<{ partner: string | null; members: string; teams: string }>();
      return reply({
        date: finalDay, open: insideChallenge(current.today, dates), partner: result?.partner ?? null,
        members: JSON.parse(result?.members ?? "[]"), teams: JSON.parse(result?.teams ?? "[]"),
      });
    }

    if (route === "diesel-weight-loss" && (request.method === "GET" || request.method === "PUT")) {
      const date = url.searchParams.get("date") ?? "";
      if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !Number.isFinite(Date.parse(date)) ||
          new Date(date).toISOString().slice(0, 10) !== date || date < "1900-01-01" || date > current.today) {
        return reply({ error: "Invalid week ending date." }, 400);
      }
      const diesel = await dieselMember(db, member.group_id);
      if (request.method === "PUT") {
        if (diesel?.id !== member.id) return reply({ error: "Only Diesel can share this comparison." }, 403);
        const payload = await readPayload(request).catch(() => null);
        const pounds = payload?.pounds;
        if (!payload || Object.keys(payload).length !== 1 || typeof pounds !== "number" ||
            !Number.isFinite(pounds) || pounds < 0 || pounds > 1_000) {
          return reply({ error: "Invalid pounds lost." }, 400);
        }
        const rounded = Math.round(pounds * 10) / 10;
        // The score table requires positive values. Store zero loss as one.
        await db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'diesel-weight-loss', ?, ?, ?, 'health', ?)
          ON CONFLICT (member_id, metric, period) DO UPDATE SET value = excluded.value, updated = excluded.updated`)
          .bind(member.id, date, rounded + 1, date, new Date().toISOString()).run();
        return reply({ pounds: rounded });
      }
      if (!diesel) return reply({ pounds: null });
      const shared = await db.prepare(`SELECT value FROM outwork_scores
        WHERE member_id = ? AND metric = 'diesel-weight-loss' AND period = ?`)
        .bind(diesel.id, date).first<{ value: number }>();
      return reply({ pounds: shared ? Math.round((shared.value - 1) * 10) / 10 : null });
    }

    if (route === "sisyphus" && request.method === "PUT") {
      const payload = await readPayload(request).catch(() => null);
      const days = payload?.days;
      if (!Array.isArray(days) || days.length > 14) return reply({ error: "Invalid challenge days." }, 400);
      const today = Date.parse(current.today);
      const dates = await challengeDates(db, member.group_id, "sisyphus");
      if (dates?.archivedOn) return reply({ error: "This challenge is archived." }, 409);
      const seen = new Set<string>();
      const statements: Statement[] = [];
      for (const day of days) {
        const date = day?.date;
        const calories = day?.calories;
        if (typeof date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(date) ||
            typeof calories !== "number" || !Number.isFinite(calories) || calories < 0 || calories > 100_000) {
          return reply({ error: "Invalid challenge day." }, 400);
        }
        const timestamp = Date.parse(date);
        const weekday = new Date(timestamp).getUTCDay();
        if (!Number.isFinite(timestamp) || new Date(timestamp).toISOString().slice(0, 10) !== date ||
            weekday === 0 || weekday === 6 || timestamp >= today ||
            today - timestamp >= 14 * 86400000 || seen.has(date)) {
          return reply({ error: "Invalid or duplicate challenge date." }, 400);
        }
        seen.add(date);
        if (!insideChallenge(date, dates)) continue;
        // Encode zero as one to reuse the positive-value score table.
        statements.push(db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, 'sisyphus-calories', ?, ?, ?, 'health', ?)
          ON CONFLICT (member_id, metric, period) DO UPDATE SET value = excluded.value, updated = excluded.updated`)
          .bind(member.id, date, Math.round(calories * 100) / 100 + 1, date, new Date().toISOString()));
      }
      if (statements.length) await db.batch(statements);
      return reply({ saved: statements.length });
    }

    if (route === "sisyphus" && request.method === "GET") {
      const dates = await challengeDates(db, member.group_id, "sisyphus");
      const result = await db.prepare(`WITH losses AS (
        SELECT mine.period AS date, (
          SELECT opponent.name FROM outwork_scores other JOIN outwork_members opponent ON opponent.id = other.member_id
          WHERE opponent.group_id = ? AND other.member_id != mine.member_id
            AND other.metric = mine.metric AND other.period = mine.period AND other.value > mine.value
          ORDER BY other.value DESC, opponent.name COLLATE NOCASE, opponent.id LIMIT 1
        ) AS challenger
        FROM outwork_scores mine
        WHERE mine.member_id = ? AND mine.metric = 'sisyphus-calories' AND mine.period < ? AND mine.period BETWEEN ? AND ?
      )
      SELECT max(date) AS lastLoss, json_group_array(json_object('date', date, 'challenger', challenger)) AS entries
      FROM (SELECT date, challenger FROM losses WHERE challenger IS NOT NULL ORDER BY date DESC)`)
        .bind(member.group_id, dates?.climber?.id ?? member.id, current.today, dates?.start ?? "1900-01-01", dates ? lastChallengeDay(dates) : current.today).first<{ lastLoss: string | null; entries: string }>();
      return reply({ lastLoss: result?.lastLoss ?? null, restarts: JSON.parse(result?.entries ?? "[]") });
    }

    if (route === "activity-count" && request.method === "GET") {
      const after = Number(url.searchParams.get("after"));
      if (!Number.isSafeInteger(after) || after < 0) return reply({ error: "Invalid activity marker." }, 400);
      const result = await db.prepare("SELECT count(*) AS unread FROM outwork_record_activity WHERE recipient_id = ? AND id > ?")
        .bind(member.id, after).first<{ unread: number }>();
      return reply({ unread: result?.unread ?? 0 });
    }

    if (route === "activity" && request.method === "GET") {
      const activity = await db.prepare(`SELECT json_group_array(json_object(
        'id', id, 'name', name, 'metric', metric, 'value', value, 'achieved', achieved, 'source', source,
        'created', created)) AS items
        FROM (SELECT a.id, actor.name, a.metric, a.value, a.achieved, a.source, a.created
          FROM outwork_record_activity a JOIN outwork_members actor ON actor.id = a.actor_id
          WHERE a.recipient_id = ? ORDER BY a.created DESC, a.id DESC LIMIT 50)`)
        .bind(member.id).first<{ items: string }>();
      const reminders = await Promise.all([...challenges].map(async challenge => {
        const dates = await challengeDates(db, member.group_id, challenge);
        if (!dates || dates.archivedOn || dates.end < current.today) return null;
        const key = challengeKey(dates);
        const signup = await db.prepare(`SELECT 1 FROM outwork_scores WHERE member_id = ? AND metric = ? AND period = ?`)
          .bind(member.id, "challenge-signup:" + challenge, key).first();
        return signup ? { challenge, start: dates.start, end: dates.end } : null;
      }));
      return reply({ records: JSON.parse(activity?.items ?? "[]"), challenges: reminders.filter(Boolean) });
    }

    if (route === "scores" && request.method === "PUT") {
      const payload = await readPayload(request, 8192).catch(() => null);
      const history = payload?.history === true;
      if (!Array.isArray(payload?.scores) || payload.scores.length === 0 || payload.scores.length > (history ? 25 : metrics.size)) {
        return reply({ error: "Invalid scores." }, 400);
      }
      let scores: Score[];
      try {
        scores = payload.scores.map((score) => scoreFrom(score, current));
        if (history) {
          if (scores.some((score) => periodic.has(score.metric) || score.metric !== scores[0].metric) ||
              new Set(scores.map((score) => score.achieved)).size !== scores.length) throw new Error();
        } else if (new Set(scores.map((score) => score.metric)).size !== scores.length) {
          throw new Error();
        }
      } catch {
        return reply({ error: "Invalid score or a calorie period just ended. Refresh and try again." }, 400);
      }
      const global = payload.scope === "all-users";
      if (payload.scope !== undefined && !global) {
        return reply({ error: "Unknown score scope." }, 400);
      }
      const updated = new Date().toISOString();
      const best = new Map<string, Score>();
      for (const score of scores) {
        const previous = best.get(score.metric);
        const better = previous && (fastest.has(score.metric) ? score.value < previous.value : score.value > previous.value);
        if (!previous || better || (score.value === previous.value && score.achieved < previous.achieved)) best.set(score.metric, score);
      }
      const notices = [...best.values()].map(({ metric, value, achieved, source }) => {
        const direction = fastest.has(metric) ? "ASC" : "DESC";
        const comparison = fastest.has(metric) ? ">" : "<";
        const key = global ? "all-users:" + metric : metric;
        const period = periodFor(metric, current);
        const dateFilter = periodic.has(metric) ? "s.period = ?" : "(s.period = ? OR s.period = s.achieved)";
        return db.prepare(`INSERT OR IGNORE INTO outwork_record_activity
          (recipient_id, actor_id, metric, period, value, achieved, source, created)
          SELECT DISTINCT leader.member_id, ?, ?, ?, ?, ?, ?, ? FROM (
            SELECT s.member_id, s.value, dense_rank() OVER (ORDER BY s.value ${direction}) AS rank
            FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
            WHERE s.metric = ? AND ${dateFilter} AND (? = 1 OR m.group_id = ?)
            AND (s.source = 'screenshot' OR s.value >= ?)
          ) leader WHERE leader.rank = 1 AND leader.member_id != ? AND leader.value ${comparison} ?`)
          .bind(member.id, key, period, value, achieved, source, updated, key, period, global ? 1 : 0,
            member.group_id, estimatedRunMinimum(metric), member.id, value);
      });
      const writes = scores.map(({ metric, value, achieved, source }) => {
        const comparison = fastest.has(metric) ? "<" : ">";
        const update = periodic.has(metric) ? "1" : `excluded.value ${comparison} outwork_scores.value
          OR (excluded.value = outwork_scores.value AND excluded.achieved < outwork_scores.achieved)`;
        return db.prepare(`INSERT INTO outwork_scores (member_id, metric, period, value, achieved, source, updated)
          VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (member_id, metric, period) DO UPDATE SET
          value = excluded.value, achieved = excluded.achieved, source = excluded.source, updated = excluded.updated
          WHERE ${update} OR (outwork_scores.source != 'screenshot' AND outwork_scores.value < ?)`)
          .bind(member.id, global ? "all-users:" + metric : metric, history ? achieved : periodFor(metric, current),
            value, achieved, source, updated, estimatedRunMinimum(metric));
      });
      await db.batch([...notices, ...writes]);
      return reply({ saved: scores.length });
    }

    if (route === "badges" && request.method === "GET") {
      const scope = url.searchParams.get("scope");
      if (scope !== null && scope !== "all-users") return reply({ error: "Unknown board scope." }, 400);
      const global = scope === "all-users";
      const [medals, awards] = await Promise.all([
        recordMedals(db, member, global),
        global ? [] : challengeBadges(db, member, current),
      ]);
      return reply({ medals, awards });
    }

    if (route === "board" && request.method === "GET") {
      const metric = url.searchParams.get("metric") ?? "";
      if (!metrics.has(metric)) return reply({ error: "Unknown metric." }, 400);
      const scope = url.searchParams.get("scope");
      const global = scope === "all-users";
      if (scope !== null && !global) {
        return reply({ error: "Unknown board scope." }, 400);
      }
      const range = url.searchParams.get("range");
      if (range !== null && (global || periodic.has(metric) || !["week", "month", "year", "past-year"].includes(range))) {
        return reply({ error: "Unknown record range." }, 400);
      }
      const cutoff = range === "week" ? current.week : range === "month" ? current.month
        : range === "year" ? current.year
        : range === "past-year" ? addDays(current.today, -364) : null;
      const groupScope = global ? "" : "m.group_id = ? AND ";
      const filters = global ? ["all-users:" + metric] : [member.group_id, metric];
      const direction = fastest.has(metric) ? "ASC" : "DESC";
      const period = periodFor(metric, current);
      const dateCondition = periodic.has(metric) ? "s.period = ?" : "(s.period = ? OR s.period = s.achieved)";
      const evidenceMetric = !global && (evidenceMeasures[metric] ??
        (recordEvidenceMetrics.has(metric) ? [metric, "e.amount"] : null));
      const evidenceRows = evidenceMetric ? `UNION ALL
        SELECT m.id, m.name, m.avatar, round(${evidenceMetric[1]}, 2), e.achieved, 'manual-evidence', e.updated, e.id
        FROM outwork_workout_evidence e JOIN outwork_members m ON m.id = e.member_id
        WHERE m.group_id = ? AND e.activity = ?${metric.endsWith("-speed") ? ` AND e.duration >= ${rowingRecordMinimumSeconds}` : ""}
        ${cutoff ? " AND e.achieved BETWEEN ? AND ?" : ""}` : "";
      const board = await db.prepare(`WITH results AS (
        SELECT m.id, m.name, ${global ? "NULL" : "m.avatar"} AS avatar, s.value, s.achieved, s.source, s.updated, NULL AS evidence
        FROM outwork_scores s JOIN outwork_members m ON m.id = s.member_id
        WHERE ${groupScope}s.metric = ? AND ${dateCondition}
          AND (s.source = 'screenshot' OR s.value >= ?)${cutoff ? " AND s.achieved BETWEEN ? AND ?" : ""}
        ${evidenceRows}
      ), candidates AS (
        SELECT row_number() OVER (
          PARTITION BY id, achieved ORDER BY value ${direction}, (evidence IS NOT NULL) DESC, updated DESC
        ) AS day_rank, * FROM results
      ), standings AS (
        SELECT row_number() OVER (ORDER BY value ${direction}, achieved, id) AS rank,
          row_number() OVER (PARTITION BY id ORDER BY value ${direction}, achieved) AS athlete_entry, *
        FROM candidates WHERE day_rank = 1
      ), podium AS (
        SELECT *, CASE WHEN athlete_entry = 1 THEN
          sum(athlete_entry = 1) OVER (ORDER BY rank ROWS UNBOUNDED PRECEDING)
        END AS athlete_rank
        FROM standings
      )
      SELECT json_group_array(json_object('rank', rank, 'name', name, 'value', value,
        'medalRank', CASE WHEN athlete_rank <= 3 THEN athlete_rank END,
        'avatar', avatar, 'achieved', achieved, 'source', source, 'evidence', evidence, 'updated', updated, 'mine', id = ?)) AS rows
      FROM (SELECT * FROM podium WHERE rank <= 25 OR rank = (SELECT min(rank) FROM standings WHERE id = ?) ORDER BY rank)`)
        .bind(...filters, period, estimatedRunMinimum(metric), ...(cutoff ? [cutoff, current.today] : []),
          ...(evidenceMetric ? [member.group_id, evidenceMetric[0], ...(cutoff ? [cutoff, current.today] : [])] : []),
          member.id, member.id).first<{ rows: string }>();
      return reply({ group: global ? "All Outwrk Users" : member.group_name, period, avatar: member.avatar, rows: JSON.parse(board?.rows ?? "[]") });
    }

    if (route === "membership" && request.method === "DELETE") {
      await db.prepare("DELETE FROM outwork_members WHERE id = ?").bind(member.id).run();
      return reply({ removed: true });
    }
    return reply({ error: "Not found" }, 404);
  } catch {
    return reply({ error: "Leaderboard temporarily unavailable." }, 503);
  }
}
