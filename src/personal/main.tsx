/// <reference types="vite/client" />
import { createRoot } from "react-dom/client";
import { lazy, Suspense, useState, type FormEvent } from "react";
import "../styles.css";
import "./personal.css";
import { categories } from "./categories";
import Progress from "./Progress";
import data from "./entries.json";

const sections = [
  { key: "BucketList", title: "Life bucket list", intro: "Things I want to do at least once." },
  { key: "2027", title: "2027 resolutions", intro: "What I’m working on in 2027." },
  { key: "Travel", title: "Travel", intro: "Photos and notes from my trips." },
];
const current = sections.find(s => s.key === location.pathname.split("/")[2]);
const bucket = current?.key === "BucketList";
const travel = current?.key === "Travel";
const TravelMap = lazy(() => import("./TravelMap"));
export type Entry = { category?: string; point?: [number, number]; id: string; section: string; title: string; notes: string; date: string; photo: string; done: boolean };
const entries: Entry[] = data;
const items = entries.filter(e => e.section === current?.key);
if (travel) items.sort((a,b) => b.date.localeCompare(a.date));

async function cover(file: File) {
  if (!file.size) return "";
  const image = await createImageBitmap(file);
  const scale = Math.min(1, 1440 / Math.max(image.width, image.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(image.width * scale));
  canvas.height = Math.max(1, Math.round(image.height * scale));
  canvas.getContext("2d")!.drawImage(image, 0, 0, canvas.width, canvas.height);
  image.close();
  return canvas.toDataURL("image/jpeg", 0.82);
}

function Journal() {
  const [point, setPoint] = useState<[number, number]>();
  const [picking, setPicking] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  async function save(change: object) {
    setBusy(true);
    try {
      const result = await fetch("/__personal", {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(change),
      });
      if (!result.ok) throw Error();
      location.reload();
    } catch {
      setError("Couldn’t save locally. Check the development server and try again.");
      setBusy(false);
    }
  }
  async function add(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    setBusy(true);
    try {
      const photo = travel ? await cover(form.get("photo") as File) : "";
      await save({ section: current?.key, category: form.get("category") ?? undefined, title: String(form.get("title")).trim(),
        notes: form.get("notes"), date: form.get("date") || "", photo, point });
    } catch {
      setError("Couldn’t read that photo. Try a JPEG or PNG.");
      setBusy(false);
    }
  }
  function entry(i: Entry) {
    const Heading = bucket ? "h3" : "h2";
    return <article key={i.id} id={"trip-" + i.id}>
        {i.photo && <img src={i.photo} alt={i.title} loading="lazy"/>}
        {travel && <time>{i.date}</time>}
        <Heading>{!travel && (i.done ? "✓ " : "○ ")}{i.title}</Heading>
        {i.notes && <p>{i.notes}</p>}
        {i.section === "2027" && <Progress goal={i.id} title={i.title} resize={cover}/>}
        {import.meta.env.DEV && !travel && <button disabled={busy} onClick={() => save({toggle:i.id})}>
          {i.done ? "Reopen" : "Mark complete"}</button>}
      </article>;
  }
  return <main className="page journal">
    <nav className="topline"><a href="/">cloudrouzan.com</a>
      {current && <a href="/Personal/">← Personal</a>}</nav>
    <header>
      <p className="eyebrow">Nate Cloud-Rouzan</p>
      <h1>{current?.title ?? "Personal"}</h1>
      <p className="intro">{current?.intro ?? "Things I want to do, goals for the year, and places I’ve been."}</p>
    </header>
    {!current ? sections.map(s => <a className="chapter" key={s.key} href={`/Personal/${s.key}/`}>
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d={({
        BucketList: "M5 22V3Q9 0 13 3T21 3V14Q17 17 13 14T5 14",
        "2027": "M4 5H20V21H4ZM8 3V7M16 3V7M4 10H20M9 15L11 17L15 13",
        Travel: "M2 6L9 3L15 6L22 3V18L15 21L9 18L2 21ZM9 3V18M15 6V21",
      })[s.key]}/></svg>
      <div><h2>{s.title}</h2><span>{s.intro}</span></div><b aria-hidden="true">→</b>
    </a>) : <>
      {travel && <Suspense fallback={<p>Loading map…</p>}>
        <TravelMap trips={items} point={point} picking={picking} onPick={setPoint}/>
      </Suspense>}
      {import.meta.env.DEV && <details onToggle={e => setPicking(travel && e.currentTarget.open)}>
        <summary>Add {travel ? "a trip" : "a goal"}</summary>
        <form onSubmit={add}>
          {travel && <span role="status">{point ? "Pin placed at " + point.join(", ") : "Select a location on the map above to save your trip."}</span>}
          {bucket && <label>Category
            <select name="category" required defaultValue="">
              <option value="" disabled>Choose a category</option>
              {categories.map(name => <option key={name}>{name}</option>)}
            </select>
          </label>}
          <label>{travel ? "Destination" : "Goal"}<input name="title" required maxLength={150}/></label>
          {travel && <><label>Trip date<input required type="date" name="date"/></label>
          <label>Cover photo<input type="file" name="photo" accept="image/jpeg,image/png,image/webp"/></label></>}
          <label>Notes<textarea name="notes" rows={4}/></label>
          <button disabled={busy || (travel && !point)}>Save locally</button>
          <small>Publish through GitHub when ready. Saved entries and photos will be public after deployment.</small>
        </form>
      </details>}
      {error && <p role="alert">{error}</p>}
      {!items.length ? bucket ? null : <p className="empty">{travel ? "No trips posted yet." : "No goals posted yet."}</p> :
        !travel && <p className="eyebrow">{items.filter(i => i.done).length} of {items.length} complete</p>}
      {bucket ? categories.map(name => {
        const goals = items.filter(i => i.category === name);
        return <section className="goal-group" key={name}>
          <div className="section-head">
            <h2>{name}</h2>
            <span>{goals.length ? goals.filter(i => i.done).length + " of " + goals.length + " complete" : "No goals yet"}</span>
          </div>
          {goals.map(entry)}
        </section>;
      }) : items.map(entry)}
      {bucket && items.filter(i => !categories.includes(i.category ?? "")).map(entry)}
    </>}
  </main>;
}
if (import.meta.hot) import.meta.hot.accept("./entries.json", () => location.reload());
createRoot(document.getElementById("root")!).render(<Journal/>);
