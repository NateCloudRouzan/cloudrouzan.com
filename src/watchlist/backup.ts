import type { Kind, Plan } from "./releases";
import type { MovieChoice } from "./MoviePlanner";

export type Entry = {
  id: string;
  title: string;
  kind: Kind;
  service: string;
  plan: Plan;
  watched: boolean;
  premiere?: string;
  trailer?: string;
  waiting?: boolean;
};

export type Backup = {
  version: 1;
  entries: Entry[];
  decisions: Record<string, MovieChoice>;
  watchedMovies?: Record<string, boolean>;
};

export const backupLimit = 512 * 1024;
const idPattern = /^[a-z0-9][a-z0-9_-]{0,119}$/i;

function validEntry(value: unknown): value is Entry {
  if (!value || typeof value !== "object") return false;
  const entry = value as Record<string, unknown>;
  const date = entry.premiere;
  return typeof entry.id === "string" && idPattern.test(entry.id)
    && typeof entry.title === "string" && entry.title.trim().length > 0
    && (entry.kind === "Movie" || entry.kind === "TV show")
    && typeof entry.service === "string"
    && (entry.plan === "Streaming" || entry.plan === "Theaters")
    && typeof entry.watched === "boolean"
    && (entry.waiting === undefined || typeof entry.waiting === "boolean")
    && (entry.trailer === undefined || (typeof entry.trailer === "string" && /^[\w-]{11}$/.test(entry.trailer)))
    && (date === undefined || (typeof date === "string" && /^\d{4}-\d{2}-\d{2}$/.test(date)
      && Number.isFinite(Date.parse(date)) && new Date(date).toISOString().slice(0, 10) === date));
}

export function parseBackup(text: string): Backup {
  if (new TextEncoder().encode(text).length > backupLimit) throw new Error("Backup exceeds 512 KB.");
  const data = JSON.parse(text);
  if (data?.version !== 1 || !Array.isArray(data.entries) || !data.entries.every(validEntry)
    || new Set(data.entries.map((entry: Entry) => entry.id)).size !== data.entries.length
    || !data.decisions || typeof data.decisions !== "object" || Array.isArray(data.decisions)
    || !Object.entries(data.decisions).every(([id, choice]) =>
      idPattern.test(id) && (choice === "Theater" || choice === "At home" || choice === "Skip"))) {
    throw new Error("This file is not a supported Watchlist backup.");
  }
  return { version: 1, entries: data.entries, decisions: data.decisions,
    watchedMovies: parseWatchedMovies(data.watchedMovies) };
}

export function parseWatchedMovies(value: unknown): Record<string, boolean> {
  if (value === undefined) return {};
  if (!value || typeof value !== "object" || Array.isArray(value)
    || !Object.entries(value).every(([id, watched]) => idPattern.test(id) && typeof watched === "boolean")) {
    throw new Error("Invalid movie watch status.");
  }
  return value as Record<string, boolean>;
}

export function fillMissing(current: Backup, incoming: Backup): Backup {
  const titleKey = (entry: Entry) => `${entry.kind}:${entry.title.trim().toLowerCase()}`;
  const ids = new Set(current.entries.map((entry) => entry.id));
  const titles = new Set(current.entries.map(titleKey));
  const entries = [...current.entries];
  for (const entry of incoming.entries) {
    const title = titleKey(entry);
    if (ids.has(entry.id) || titles.has(title)) continue;
    ids.add(entry.id);
    titles.add(title);
    entries.push(entry);
  }
  return { version: 1, entries, decisions: { ...incoming.decisions, ...current.decisions },
    watchedMovies: { ...incoming.watchedMovies, ...current.watchedMovies } };
}
