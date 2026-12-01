import { readFile, rename, writeFile } from "node:fs/promises";
import { randomUUID } from "node:crypto";

const [input, flag, ...extra] = process.argv.slice(2);
if (!input || (flag && flag !== "--write") || extra.length) {
  throw new Error("Usage: node scripts/import-everest-workouts.mjs FILE [--write]");
}

const pacific = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" });
const today = pacific.format(new Date());
const source = JSON.parse(await readFile(input, "utf8"));
if (!Array.isArray(source?.sessions)) throw new Error("Expected an Everest session export.");

function metric(value, minimum) {
  if (value === undefined || value === null) return undefined;
  if (!Number.isFinite(value) || value < minimum) throw new Error("Invalid workout metric.");
  return Math.round(value);
}

const incoming = [];
const seen = new Set();
for (const session of source.sessions) {
  if (!session || typeof session.id !== "string" || !session.id ||
      typeof session.start !== "string" || !Number.isFinite(Date.parse(session.start))) {
    throw new Error("Invalid workout session.");
  }
  if (seen.has(session.id)) continue;
  seen.add(session.id);
  const date = pacific.format(new Date(session.start));
  if (date < "2026-08-10" || date > today) throw new Error("Invalid workout date.");
  const durationSeconds = metric(session.durationSeconds, 1);
  if (durationSeconds === undefined) continue; // Old exports lack active workout duration.
  incoming.push({
    date,
    durationSeconds,
    activeCalories: metric(session.activeCalories, 0),
    averageHeartRate: metric(session.averageHeartRate, 1),
    floors: metric(session.consoleFloors, 1),
  });
}

const destination = new URL("../src/everest/published-workouts.json", import.meta.url);
const prior = await readFile(destination, "utf8");
const existing = JSON.parse(prior);
const claimed = new Set();
const workouts = incoming.map((session) => {
  const matches = existing.map((workout, index) => ({ workout, index })).filter(({ workout, index }) =>
    !claimed.has(index) && workout.date === session.date &&
    Math.abs(workout.durationSeconds - session.durationSeconds) <= 2
  );
  if (matches.length !== 1) return session;
  const { workout, index } = matches[0];
  claimed.add(index);
  return Object.fromEntries(Object.keys(session).map((key) => [key, session[key] ?? workout[key]]));
});
workouts.push(...existing.filter((_, index) => !claimed.has(index)));
workouts.sort((a, b) => b.date.localeCompare(a.date) || b.durationSeconds - a.durationSeconds);
const content = JSON.stringify(workouts, null, 2) + "\n";
if (flag === "--write" && content !== prior) {
  const temporary = new URL(`./workouts.${randomUUID()}.tmp`, destination);
  await writeFile(temporary, content, { flag: "wx" });
  await rename(temporary, destination);
}
console.log(`Found ${incoming.length} publishable sessions. The public log has ${workouts.length} workouts.`);
