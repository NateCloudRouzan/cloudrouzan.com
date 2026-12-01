import { useEffect, useState, type FormEvent } from "react";
import { createRoot } from "react-dom/client";
import { accessLog, ascent, mergeLog, openLog, parseLog, photoData, summit, type Climb } from "./log";
import "./style.css";
import publishedData from "./published-workouts.json";

type PublishedWorkout = {
  date: string;
  durationSeconds: number;
  activeCalories?: number;
  averageHeartRate?: number;
  floors?: number;
};
const feetPerFloor = 10;
const metersPerFoot = 0.3048;
const published: PublishedWorkout[] = publishedData;
const pacificDate = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" });
const publicDate = new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeZone: "UTC" });


const number = new Intl.NumberFormat(undefined, { maximumFractionDigits: 1 });
const stamp = new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" });
const day = new Intl.DateTimeFormat(undefined, { dateStyle: "medium" });
const durationLabel = (seconds: number) => {
  const rounded = Math.round(seconds);
  const hours = Math.floor(rounded / 3600);
  const minutes = Math.floor(rounded / 60) % 60;
  const remainder = rounded % 60;
  return hours ? `${hours}:${String(minutes).padStart(2, "0")}:${String(remainder).padStart(2, "0")}`
    : `${minutes}:${String(remainder).padStart(2, "0")}`;
};
const sessionLabel = (session: Climb) =>
  (session.id.startsWith("manual:") ? day : stamp).format(new Date(session.start));

function Mountain({ percent }: { percent: number }) {
  const progress = Math.max(0, Math.min(100, percent));
  // Each waypoint climbs the same vertical distance.
  const route = [19, 38, 36, 55, 52, 64, 63];
  const position = progress / 100 * (route.length - 1);
  const segment = Math.min(Math.floor(position), route.length - 2);
  const x = route[segment] + (route[segment + 1] - route[segment]) * (position - segment);

  return (
    <div className="mountain" aria-hidden="true">
      <div className="mountain-far" />
      <div className="mountain-face">
        <div className="mountain-shadow" />
        <div className="mountain-snow" />
      </div>
      <div className="mountain-foreground" />
      <div className="mountain-route">
        {route.slice(1).map((end, index) => {
          const start = route[index];
          const steps = 14;
          return (
            <div key={index}>
              {Array.from({ length: steps }, (_, step) => (
                <i key={step} style={{
                  left: `${start + (end - start) * step / steps}%`,
                  bottom: `${100 * (index + step / steps) / (route.length - 1)}%`,
                }} />
              ))}
            </div>
          );
        })}
        <span className="mountain-flag">⚑</span>
        <span className="mountain-marker" style={{ left: `${x}%`, bottom: `${progress}%` }} />
      </div>
    </div>
  );
}

type ExportFolder = { getFileHandle(name: string): Promise<{ getFile(): Promise<File> }> };
const chooseExportFolder = (window as Window & {
  showDirectoryPicker?: (options: { id: string; mode: "read" }) => Promise<ExportFolder>;
}).showDirectoryPicker?.bind(window);

function Everest() {
  const [db, setDb] = useState<IDBDatabase>();
  const [sessions, setSessions] = useState<Climb[]>([]);
  const [selected, setSelected] = useState("");
  const [unit, setUnit] = useState<NonNullable<Climb["unit"]>>("meters");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  const [folder, setFolder] = useState<ExportFolder>();
  const [syncStatus, setSyncStatus] = useState("");

  useEffect(() => {
    if (!db || !folder) return;
    let active = true;
    let running = false;
    let lastText: string | undefined;
    async function sync() {
      if (!active || running || !db || !folder) return;
      running = true;
      try {
        const handle = await folder.getFileHandle("everest-sessions.json");
        const text = await (await handle.getFile()).text();
        if (!active) return;
        if (text !== lastText) {
          const { sessions, backup } = parseLog(text);
          if (backup) throw new Error("The export folder contains a backup in place of the session feed.");
          const next = await accessLog(db, (previous) => mergeLog(previous, sessions));
          if (!active) return;
          setSessions(next);
          lastText = text;
        }
        setSyncStatus("Automatic import is active while this page stays open.");
      } catch {
        if (active) setSyncStatus("Couldn’t read the session file. The tracker will retry.");
      } finally {
        running = false;
      }
    }
    void sync();
    const timer = window.setInterval(sync, 15_000);
    window.addEventListener("focus", sync);
    return () => {
      active = false;
      window.clearInterval(timer);
      window.removeEventListener("focus", sync);
    };
  }, [db, folder]);
  const current = sessions.find((session) => session.id === selected);
  const localOnly = sessions.filter((session) => !published.some((workout) => {
    if (workout.date !== pacificDate.format(new Date(session.start))) return false;
    const duration = session.durationSeconds;
    if (duration !== undefined) return Math.abs(workout.durationSeconds - duration) <= 2;
    return session.unit === "floors" && session.count === workout.floors;
  }));
  const workoutsInLog = published.length + localOnly.length;
  const measured = [
    ...published.map((workout) => (workout.floors ?? 0) * feetPerFloor * metersPerFoot),
    ...localOnly.map(ascent),
  ].filter((meters) => meters > 0);
  const total = measured.reduce((sum, meters) => sum + meters, 0);
  const percent = 100 * total / summit;
  const remaining = measured.length ? Math.max(0, Math.ceil((summit - total) * measured.length / total)) : null;

  useEffect(() => {
    let active = true;
    let database: IDBDatabase | undefined;
    void openLog().then(async (opened) => {
      database = opened;
      if (!active) return opened.close();
      const saved = await accessLog(opened);
      if (active) {
        setSessions(saved);
        setDb(opened);
      }
    }).catch(() => { if (active) setNotice("Browser storage is unavailable."); });
    return () => { active = false; database?.close(); };
  }, []);

  function choose(session?: Climb) {
    setSelected(session?.id ?? "");
    setUnit(session?.unit ?? (session?.flights ? "floors" : "meters"));
  }

  async function update(action: () => Promise<void>) {
    setBusy(true);
    setNotice("");
    try { await action(); }
    catch (error) { setNotice(error instanceof Error ? error.message : "Could not save the log."); }
    finally { setBusy(false); }
  }

  async function importFile(file: File) {
    if (!db) return;
    await update(async () => {
      const incoming = parseLog(await file.text());
      setSessions(await accessLog(db, (previous) => mergeLog(previous, incoming.sessions, incoming.backup)));
      choose();
      setNotice(incoming.backup ? "Backup merged." : "Workout sessions imported. Select a session to verify its console count.");
    });
  }

  function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!db) return;
    const formElement = event.currentTarget;
    const form = new FormData(formElement);
    const count = Number(form.get("count"));
    const metersPerUnit = unit === "meters" ? 1 : Number(form.get("conversion")) || undefined;
    const date = new Date(`${form.get("date")}T12:00:00`);
    const file = form.get("photo");
    const linkId = String(form.get("link") ?? "");
    if (!Number.isFinite(count) || count <= 0 || (metersPerUnit !== undefined && (!Number.isFinite(count * metersPerUnit) || metersPerUnit <= 0))) {
      setNotice("Enter a positive console count and conversion.");
      return;
    }
    void update(async () => {
      let photo = form.has("removePhoto") ? undefined : current?.photo;
      if (file instanceof File && file.size > 0) {
        try { photo = await photoData(file); }
        catch { throw new Error("This photo couldn’t be opened. Try a JPEG or PNG."); }
      }
      const manual = current ?? {
        id: `manual:${crypto.randomUUID()}`, start: date.toISOString(), end: date.toISOString(),
      };
      const entry = { ...manual, count, unit, metersPerUnit, photo };
      const next = await accessLog(db, (previous) => {
        const linked = previous.find((session) => session.id === linkId && !session.count);
        const saved = linked ? { ...linked, count, unit, metersPerUnit, photo, evidence: entry.evidence } : entry;
        return [...previous.filter((session) => session.id !== saved.id && session.id !== manual.id), saved];
      });
      setSessions(next);
      choose();
      formElement.reset();
      setNotice("Climb saved.");
    });
  }

  function backup() {
    const url = URL.createObjectURL(new Blob([JSON.stringify({ everestBackup: 1, sessions })], { type: "application/json" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "everest-backup.json";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  return (
    <main className="everest">
      <header>
        <a href="/">cloudrouzan.com</a>
        <a href="/OutworkNate/">Outwork Nate</a>
      </header>
      <section className="summit" aria-labelledby="summit-title">
        <p className="kicker">StairMaster log</p>
        <h1 id="summit-title">Everest Stair Challenge</h1>
        <p className="ascent">{number.format(total / metersPerFoot)} <span>ft climbed</span></p>
        <Mountain percent={percent} />
        <p className="scale"><span>{number.format(percent)}% climbed</span><span>{number.format(summit / metersPerFoot)} ft summit</span></p>
        <dl className="stats">
          <div><dt>Workouts in log</dt><dd>{workoutsInLog}</dd></div>
          <div><dt>Ascent left</dt><dd>{number.format(Math.max(0, summit - total) / metersPerFoot)} ft</dd></div>
          <div><dt>Est. sessions left</dt><dd>{remaining ?? "—"}</dd></div>
        </dl>
        <p>Estimated ascent uses {feetPerFloor} vertical feet per reported console floor.</p>
      </section>

      <div className="panels everest-panels">
        <section className="panel">
          <h2 id="editor" tabIndex={-1}>{current ? "Edit climb" : "Log a climb"}</h2>
          <form onSubmit={save} key={selected}>
            <fieldset disabled={busy || !db}>
              {current ? <p>{sessionLabel(current)}</p> : <label>Workout date<input type="date" name="date" required /></label>}
              {current?.flights ? <p>Exported flights: {number.format(current.flights)}. Use the console’s count and units.</p> : null}
              <div className="fields">
                <label>Console count<input name="count" type="number" min="0.01" step="any" inputMode="decimal" required defaultValue={current?.count ?? current?.flights} /></label>
                <label>Unit<select value={unit} onChange={(event) => setUnit(event.target.value as typeof unit)}>
                  <option value="meters">Vertical meters</option><option value="steps">Steps</option><option value="floors">Floors / flights</option>
                </select></label>
              </div>
              {unit !== "meters" && <label>Meters per {unit === "steps" ? "step" : "floor"}
                <input key={unit} name="conversion" type="number" min="0.001" step="any" inputMode="decimal" defaultValue={current?.unit === unit ? current.metersPerUnit : undefined} />
                <small>Add your machine’s conversion to credit vertical ascent.</small>
              </label>}
              {current?.id.startsWith("manual:") && sessions.some((s) => !s.count) && <label>Link to imported workout
                <select name="link"><option value="">Keep as manual entry</option>
                  {sessions.filter((s) => !s.count).map((s) => <option key={s.id} value={s.id}>{sessionLabel(s)}</option>)}
                </select>
              </label>}
              <label>Console photo <small>(optional)</small><input name="photo" type="file" accept="image/*" /></label>
              {current?.photo && <label className="check"><input name="removePhoto" type="checkbox" /> Remove saved photo</label>}
              <div className="actions">
                <button type="submit">Save climb</button>
                {current && <button type="button" className="secondary" onClick={() => choose()}>Cancel</button>}
              </div>
            </fieldset>
          </form>
          <p role="status">{notice}</p>
        </section>

        <section className="panel workout-log">
          <h2>Workout log</h2>
          <ul className="sessions">
            {published.map((workout, index) => (
              <li key={`${workout.date}-${index}`}>
                <div>
                  <strong>Stair Stepper · {publicDate.format(new Date(workout.date))}</strong>
                  <dl className="workout-metrics">
                    <div><dt>Duration</dt><dd>{durationLabel(workout.durationSeconds)}</dd></div>
                    <div><dt>Active calories</dt><dd>{workout.activeCalories === undefined ? "—" : `${number.format(workout.activeCalories)} kcal`}</dd></div>
                    <div><dt>Average heart rate</dt><dd>{workout.averageHeartRate === undefined ? "—" : `${number.format(workout.averageHeartRate)} bpm`}</dd></div>
                    <div><dt>Console floors</dt><dd>{workout.floors === undefined ? "Pending" : number.format(workout.floors)}</dd></div>
                    <div><dt>Est. vertical gain</dt><dd>{workout.floors === undefined ? "—" : `${number.format(workout.floors * feetPerFloor)} ft`}</dd></div>
                  </dl>
                </div>
              </li>
            ))}
          </ul>
          <details>
          <summary>Private notes and evidence</summary>
          <p>Import <code>everest-sessions.json</code> from the Outwork Export folder, or log a console count by date.</p>
          <p>Sessions and photos are saved in this browser. Download a backup to keep a copy or move them to another device.</p>
          <label>Import sessions or restore a backup
            <input type="file" accept=".json,application/json" disabled={!db || busy} onChange={(event) => {
              const file = event.target.files?.[0];
              event.target.value = "";
              if (file) void importFile(file);
            }} />
          </label>
          {chooseExportFolder && <>
            <div className="actions">
              {folder ? <button className="secondary" onClick={() => { setFolder(undefined); setSyncStatus(""); }}>Stop automatic import</button>
                : <button className="secondary" disabled={!db || busy} onClick={() => {
                  void chooseExportFolder({ id: "everest-export", mode: "read" }).then(setFolder).catch((error) => {
                    if (error?.name !== "AbortError") setSyncStatus("Couldn’t connect the export folder.");
                  });
                }}>Connect export folder</button>}
            </div>
            <p role="status">{syncStatus}</p>
          </>}
          <button className="secondary" onClick={backup} disabled={!sessions.length || busy}>Download backup</button>
          {sessions.length === 0 && <p>No sessions yet.</p>}
          <ul className="sessions">
            {[...sessions].sort((a, b) => Date.parse(b.start) - Date.parse(a.start)).map((session) => (
              <li key={session.id}>
                <div>
                  <strong>Stair Stepper · {sessionLabel(session)}</strong>
                  <dl className="workout-metrics">
                    <div><dt>Duration</dt><dd>{session.durationSeconds ? durationLabel(session.durationSeconds) : "—"}</dd></div>
                    <div><dt>Active calories</dt><dd>{session.activeCalories === undefined ? "—" : `${number.format(session.activeCalories)} kcal`}</dd></div>
                    <div><dt>Average heart rate</dt><dd>{session.averageHeartRate ? `${number.format(session.averageHeartRate)} bpm` : "—"}</dd></div>
                    <div><dt>Console count</dt><dd>{session.count ? `${number.format(session.count)} ${session.unit}` : "Pending"}</dd></div>
                    <div><dt>Apple Health flights</dt><dd>{session.flights ? number.format(session.flights) : "—"}</dd></div>
                    <div><dt>Vertical gain</dt><dd>{ascent(session) ? `${number.format(ascent(session))} m` : session.count ? "Needs conversion" : "—"}</dd></div>
                  </dl>
                  {session.evidence?.length ? <details><summary>Evidence photos</summary>{session.evidence.map((photo, index) => (
                    <img key={index} loading="lazy" src={photo} alt={`Workout evidence ${index + 1}`} />
                  ))}</details> : null}
                  {session.photo && <details><summary>Console photo</summary><img loading="lazy" src={session.photo} alt="StairMaster console after the session" /></details>}
                </div>
                <button className="secondary" disabled={busy} onClick={() => {
                  choose(session);
                  document.getElementById("editor")?.focus();
                }}>{session.count ? "Edit" : "Add count"}</button>
              </li>
            ))}
          </ul>
          </details>
        </section>
      </div>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(<Everest />);
