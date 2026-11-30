export type Session = {
  id: string;
  start: string;
  end: string;
  flights?: number;
  durationSeconds?: number;
  activeCalories?: number;
  averageHeartRate?: number;
};
export type Climb = Session & {
  count?: number;
  unit?: "meters" | "steps" | "floors";
  metersPerUnit?: number;
  photo?: string;
  evidence?: string[];
};

export const summit = 8848.86;
export const ascent = (climb: Climb) => (climb.count ?? 0) * (climb.metersPerUnit ?? 0);
const positive = (value: unknown): value is number =>
  typeof value === "number" && Number.isFinite(value) && value > 0;

export function parseLog(text: string): { sessions: Climb[]; backup: boolean } {
  const data = JSON.parse(text);
  const backup = data?.everestBackup === 1;
  if (!Array.isArray(data?.sessions)) throw new Error("Choose an Everest session export or backup.");
  const sessions = (data.sessions as Climb[]).map((item) => {
    if (
      !item || typeof item.id !== "string" || !item.id ||
      typeof item.start !== "string" || typeof item.end !== "string" ||
      !Number.isFinite(Date.parse(item.start)) || !Number.isFinite(Date.parse(item.end)) ||
      Date.parse(item.start) > Date.parse(item.end)
    ) throw new Error("The file contains an invalid session.");
    const { id, start, end, flights } = item;
    const session: Climb = { id, start, end, flights: positive(flights) ? flights : undefined };
    if (positive(item.durationSeconds)) session.durationSeconds = item.durationSeconds;
    if (typeof item.activeCalories === "number" && Number.isFinite(item.activeCalories) && item.activeCalories >= 0) {
      session.activeCalories = item.activeCalories;
    }
    if (positive(item.averageHeartRate)) session.averageHeartRate = item.averageHeartRate;
    if (backup && Array.isArray(item.evidence)) {
      session.evidence = item.evidence.filter((photo) => typeof photo === "string" && /^data:image\/jpeg;base64,[a-z0-9+/=]+$/i.test(photo));
    }
    const consoleFloors = (item as Climb & { consoleFloors?: number }).consoleFloors;
    if (!backup && positive(consoleFloors)) {
      session.count = consoleFloors;
      session.unit = "floors";
    }
    if (backup && item.count !== undefined) {
      if (
        !positive(item.count) ||
        (item.metersPerUnit !== undefined && (!positive(item.metersPerUnit) || !Number.isFinite(item.count * item.metersPerUnit))) ||
        !["meters", "steps", "floors"].includes(item.unit ?? "")
      ) throw new Error("The backup contains an invalid climb.");
      Object.assign(session, { count: item.count, unit: item.unit, metersPerUnit: item.metersPerUnit });
    }
    if (backup && typeof item.photo === "string" && /^data:image\/jpeg;base64,[a-z0-9+/=]+$/i.test(item.photo)) {
      session.photo = item.photo;
    }
    return session;
  });
  return { sessions, backup };
}

export function mergeLog(previous: Climb[], incoming: Climb[], backup = false): Climb[] {
  const byId = new Map(previous.map((session) => [session.id, session]));
  for (const session of incoming) {
    function merge(existing: Climb) {
      if (!backup && session.count && existing.count) {
        return { ...existing, ...session, count: existing.count, unit: existing.unit };
      }
      return { ...existing, ...session };
    }
    const existing = byId.get(session.id);
    if (existing) {
      byId.set(session.id, merge(existing));
      continue;
    }
    // Date-only entries still need an explicit link. A timed entry can match an imported workout.
    const matches = session.start === session.end ? [] : [...byId.values()].filter((candidate) =>
      candidate.start !== candidate.end &&
      Math.abs(Date.parse(candidate.start) - Date.parse(session.start)) <= 60_000 &&
      Math.abs(Date.parse(candidate.end) - Date.parse(session.end)) <= 60_000
    );
    if (matches.length === 1) {
      const match = matches[0];
      byId.delete(match.id);
      const id = session.id.startsWith("manual:") ? match.id : session.id;
      byId.set(id, { ...merge(match), id, ...(backup && match.count ? {
        count: match.count, unit: match.unit, metersPerUnit: match.metersPerUnit,
        photo: match.photo ?? session.photo, evidence: match.evidence ?? session.evidence,
      } : {}) });
    } else {
      byId.set(session.id, session);
    }
  }
  return [...byId.values()];
}

export async function photoData(file: File) {
  const url = URL.createObjectURL(file);
  try {
    const img = new Image();
    img.src = url;
    await img.decode();
    const scale = Math.min(1, 1600 / Math.max(img.width, img.height));
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(img.width * scale));
    canvas.height = Math.max(1, Math.round(img.height * scale));
    const context = canvas.getContext("2d");
    if (!context) throw new Error("Image conversion is unavailable.");
    context.drawImage(img, 0, 0, canvas.width, canvas.height);
    return canvas.toDataURL("image/jpeg", 0.8);
  } finally {
    URL.revokeObjectURL(url);
  }
}

export function openLog(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open("everest-stair-challenge", 1);
    request.onupgradeneeded = () => request.result.createObjectStore("log");
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

export function accessLog(db: IDBDatabase, update?: (current: Climb[]) => Climb[]): Promise<Climb[]> {
  return new Promise((resolve, reject) => {
    const transaction = db.transaction("log", update ? "readwrite" : "readonly");
    const store = transaction.objectStore("log");
    const request = store.get("sessions");
    let sessions: Climb[];
    request.onsuccess = () => {
      sessions = request.result ?? [];
      if (update) {
        sessions = update(sessions);
        store.put(sessions, "sessions");
      }
    };
    transaction.oncomplete = () => resolve(sessions);
    transaction.onabort = () => reject(transaction.error);
  });
}
