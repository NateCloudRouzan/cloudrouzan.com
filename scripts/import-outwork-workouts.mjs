import { readFile, rename, writeFile } from "node:fs/promises";
import { randomUUID } from "node:crypto";

const [input, flag, ...extra] = process.argv.slice(2);
if (!input || (flag && flag !== "--write") || extra.length) {
  throw new Error("Usage: node scripts/import-outwork-workouts.mjs FILE [--write]");
}

const currentDate = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" }).format(new Date());
const source = JSON.parse(await readFile(input, "utf8"));
if (!source || typeof source !== "object" || Array.isArray(source) || !Object.keys(source).length) {
  throw new Error("Expected a nonempty export keyed by workout date.");
}

function validateMetric(value, min, optional = false) {
  if (optional && value === null) return null;
  if (!Number.isFinite(value) || value < min) throw new Error("Invalid or missing workout metric.");
  return Math.round(value * 10) / 10;
}

const summaries = Object.fromEntries(Object.entries(source).sort(([a], [b]) => a.localeCompare(b)).map(([date, day]) => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !Number.isFinite(Date.parse(date)) ||
      new Date(date).toISOString().slice(0, 10) !== date || date < "2026-08-10" || date > currentDate) {
    throw new Error("Invalid workout date.");
  }
  const types = day.workoutTypes;
  if (types !== undefined && (!Array.isArray(types) || types.length === 0 ||
      types.some((id) => !Number.isSafeInteger(id) || id <= 0))) {
    throw new Error("Invalid workout types.");
  }
  const { workoutCount, heartRateMinutes } = day;
  if (workoutCount !== undefined && (!Number.isSafeInteger(workoutCount) || workoutCount < 1)) {
    throw new Error("Invalid workout count.");
  }
  if (heartRateMinutes !== undefined && (
    !Number.isFinite(heartRateMinutes) || heartRateMinutes < 0 || heartRateMinutes > day.duration ||
    ((heartRateMinutes === 0) !== (day.averageHeartRate === null))
  )) throw new Error("Invalid heart-rate coverage.");
  const duration = validateMetric(day.duration, 0.05);
  return [date, {
    duration,
    activeCalories: validateMetric(day.activeCalories, 0, true),
    averageHeartRate: validateMetric(day.averageHeartRate, 1, true),
    ...(workoutCount !== undefined && { workoutCount }),
    ...(heartRateMinutes !== undefined && { heartRateMinutes: Math.min(heartRateMinutes, duration) }),
    ...(types && { workoutTypes: [...new Set(types)].sort((a, b) => a - b) }),
  }];
}));

const count = Object.keys(summaries).length;
if (flag === "--write") {
  const destination = new URL("../src/outwork-nate/workouts.json", import.meta.url);
  const content = JSON.stringify(summaries, null, 2) + "\n";
  if (content !== await readFile(destination, "utf8")) {
    const temporary = new URL(`./workouts.${randomUUID()}.tmp`, destination);
    await writeFile(temporary, content, { flag: "wx" });
    await rename(temporary, destination);
  }
}
console.log(flag === "--write" ? `Prepared ${count} workout days locally.` : `Validated ${count} workout days.`);
