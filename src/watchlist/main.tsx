import { useEffect, useRef, useState, type FormEvent } from "react";
import { createRoot } from "react-dom/client";
import { releases, type Kind, type Plan, type Release } from "./releases";
import MoviePlanner, { MovieDecision, type MovieChoice } from "./MoviePlanner";
import WatchlistBackup from "./WatchlistBackup";
import { parseWatchedMovies, type Entry } from "./backup";
import "./watchlist.css";

const storageKey = "cloudrouzan.watchlist.v1";
const decisionsKey = "cloudrouzan.movie-planner.v1";

const watchedMoviesKey = "cloudrouzan.movie-planner.watched.v1";
function readWatchedMovies() {
  try {
    return parseWatchedMovies(JSON.parse(localStorage.getItem(watchedMoviesKey) ?? "{}"));
  } catch {
    return {};
  }
}

function readDecisions(): Record<string, MovieChoice> {
  try {
    const data = JSON.parse(localStorage.getItem(decisionsKey) ?? "{}");
    return Object.fromEntries(Object.entries(data).filter(([, value]) =>
      value === "Theater" || value === "At home" || value === "Skip",
    )) as Record<string, MovieChoice>;
  } catch {
    return {};
  }
}
const services = ["Netflix", "Hulu", "Prime Video", "Disney+", "HBO Max", "Apple TV", "Paramount+", "Peacock"];
const dateLabel = (date: string) => new Intl.DateTimeFormat("en-US", {
  month: "short", day: "numeric", year: "numeric", timeZone: "UTC",
}).format(new Date(date + "T00:00:00Z"));

function readEntries(): Entry[] {
  try {
    const entries = JSON.parse(localStorage.getItem(storageKey) ?? "[]");
    return Array.isArray(entries) ? entries : [];
  } catch {
    return [];
  }
}

function App() {
  const [entries, setEntries] = useState(readEntries);
  const [view, setView] = useState<"Movie planner" | "TV trailers" | "My watchlist">("Movie planner");
  const [decisions, setDecisions] = useState(readDecisions);
  const [watchedMovies, setWatchedMovies] = useState(readWatchedMovies);
  const [query, setQuery] = useState("");
  const [kind, setKind] = useState("");
  const [service, setService] = useState("");
  const [status, setStatus] = useState("Queued");
  const [plan, setPlan] = useState("");
  const [editing, setEditing] = useState<Entry | null>(null);
  const [bulk, setBulk] = useState(false);
  const [trailer, setTrailer] = useState<{title: string; video: string; movieId?: string} | null>(null);
  const [pick, setPick] = useState("");
  const [feedback, setFeedback] = useState("");
  const [storageError, setStorageError] = useState(false);
  const editorDialog = useRef<HTMLDialogElement>(null);
  const trailerDialog = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    try {
      localStorage.setItem(storageKey, JSON.stringify(entries));
      localStorage.setItem(decisionsKey, JSON.stringify(decisions));
      localStorage.setItem(watchedMoviesKey, JSON.stringify(watchedMovies));
      setStorageError(false);
    } catch {
      setStorageError(true);
    }
  }, [entries, decisions, watchedMovies]);

  useEffect(() => {
    if (editing || bulk) editorDialog.current?.showModal();
    else editorDialog.current?.close();
  }, [editing, bulk]);

  useEffect(() => {
    if (trailer) trailerDialog.current?.showModal();
    else trailerDialog.current?.close();
  }, [trailer]);

  const filtered = entries.filter((entry) =>
    entry.title.toLowerCase().includes(query.trim().toLowerCase())
    && (!kind || entry.kind === kind)
    && (!service || entry.service.toLowerCase() === service.toLowerCase())
    && (!plan || entry.plan === plan)
    && (status === "All statuses" || entry.watched === (status === "Watched")),
  );
  const now = new Date();
  const today = [now.getFullYear(), String(now.getMonth() + 1).padStart(2, "0"), String(now.getDate()).padStart(2, "0")].join("-");
  const eligible = filtered.filter((entry) =>
    !entry.watched && !entry.waiting && (!entry.premiere || entry.premiere <= today),
  );
  const selected = eligible.find((entry) => entry.id === pick);
  const usedServices = [...new Set(entries.map((entry) => entry.service).filter(Boolean))].sort();
  const tvReleases = releases.filter((release) => release.kind === "TV show");
  const featured = tvReleases.find((release) => release.date >= today) ?? tvReleases[0];

  function chooseMovie(id: string, choice: MovieChoice) {
    setDecisions((current) => ({ ...current, [id]: choice }));
  }

  function openWatchlist() {
    setView("My watchlist");
    setQuery("");
    setKind("");
    setService("");
    setPlan("");
    setStatus("Queued");
  }

  function saveEntries(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const titles = String(data.get("titles")).split(/\r?\n/).map((title) => title.trim()).filter(Boolean);
    if (!titles.length) return;
    const additions = titles.map((title): Entry => ({
      id: editing?.id || crypto.randomUUID(),
      title,
      kind: data.get("kind") as Kind,
      service: String(data.get("service")).trim(),
      plan: data.get("plan") as Plan,
      watched: editing?.watched ?? false,
      premiere: String(data.get("premiere") ?? "") || undefined,
      waiting: data.has("waiting"),
      trailer: editing?.trailer,
    }));
    const next = entries.filter((entry) => entry.id !== editing?.id);
    let added = 0;
    for (const entry of additions) {
      const duplicate = next.some((current) => current.kind === entry.kind
        && current.title.toLowerCase() === entry.title.toLowerCase());
      if (!duplicate) {
        next.push(entry);
        added++;
      }
    }
    if (!bulk && !added) {
      setFeedback("That title is already on your watchlist.");
      return;
    }
    setEntries(next);
    setEditing(null);
    setBulk(false);
    openWatchlist();
    setFeedback(added ? (bulk ? `Added ${added} of ${titles.length} titles.` : `Saved ${titles[0]}.`) : "Those titles are already on your watchlist.");
  }

  function addRelease(release: Release, watchPlan: Plan) {
    const existing = entries.find((entry) => entry.kind === release.kind
      && entry.title.toLowerCase() === release.title.toLowerCase());
    const entry: Entry = {
      id: existing?.id ?? crypto.randomUUID(),
      title: release.title,
      kind: release.kind,
      service: watchPlan === "Theaters" ? "Theaters"
        : release.venue === "Theaters" ? (existing?.plan === "Streaming" ? existing.service : "") : release.venue,
      plan: watchPlan,
      watched: existing?.watched ?? false,
      premiere: watchPlan === "Streaming" && release.venue === "Theaters" ? undefined : release.date,
      waiting: watchPlan === "Streaming" && release.venue === "Theaters",
      trailer: release.trailer,
    };
    setEntries((current) => existing
      ? current.map((item) => item.id === entry.id ? entry : item)
      : [...current, entry]);
    setFeedback(`Saved ${release.title} for ${watchPlan.toLowerCase()}.`);
  }

  function releaseActions(release: Release, featured = false) {
    return <div className="actions">
      {featured && <button className="primary" onClick={() => setTrailer({ title: release.title, video: release.trailer })}>▶ Watch trailer</button>}
      {release.kind === "Movie" && <button onClick={() => addRelease(release, "Theaters")}>+ Theaters</button>}
      <button onClick={() => addRelease(release, "Streaming")}>+ Streaming</button>
    </div>;
  }

  return (
    <div className="shell">
      <header>
        <a className="brand" href="/">cloudrouzan<span>.com</span></a>
        <nav aria-label="Watchlist views">
          <button aria-current={view === "Movie planner" ? "page" : undefined} onClick={() => { setView("Movie planner"); setFeedback(""); }}>Movie planner</button>
          <button aria-current={view === "TV trailers" ? "page" : undefined} onClick={() => { setView("TV trailers"); setFeedback(""); }}>TV trailers</button>
          <button aria-current={view === "My watchlist" ? "page" : undefined} onClick={() => { openWatchlist(); setFeedback(""); }}>My watchlist <span className="count">{entries.filter((entry) => !entry.watched).length}</span></button>
        </nav>
        <button className="primary" onClick={() => { setEditing({ id: "", title: "", kind: "Movie", service: "", plan: "Streaming", watched: false }); setFeedback(""); }}>+ Add title</button>
      </header>

      <main>
        <div className="backup-toolbar">
          <WatchlistBackup current={{ version: 1, entries, decisions, watchedMovies }} onRestore={(backup) => {
            setEntries(backup.entries);
            setDecisions(backup.decisions);
            setWatchedMovies(backup.watchedMovies ?? {});
          }} />
        </div>
        {storageError && <p role="alert">Browser storage is unavailable. Changes may be lost when you leave.</p>}
        <p className="feedback" role="status">{feedback}</p>
        {view === "Movie planner" ? <MoviePlanner today={today} dateLabel={dateLabel} decisions={decisions}
          watchedMovies={watchedMovies} onToggleWatched={(id) => setWatchedMovies((previous) => ({ ...previous, [id]: !previous[id] }))}
          onChoose={chooseMovie} onTrailer={setTrailer} /> : view === "TV trailers" ? <>
          <section className="hero" aria-labelledby="watchlist-title">
            <img src={`https://i.ytimg.com/vi/${featured.trailer}/maxresdefault.jpg`} alt="" />
            <div className="hero-copy">
              <h1 id="watchlist-title">TV trailers<span>.</span></h1>
              <p>Preview upcoming series and save them to your watchlist.</p>
              <div className="feature">
                <p className="meta">{featured.date >= today ? "Coming soon" : "Featured trailer"} · {dateLabel(featured.date)}</p>
                <h2>{featured.title}</h2>
                {releaseActions(featured, true)}
              </div>
            </div>
          </section>
          <section className="release-section" aria-labelledby="upcoming-title">
            <div className="section-heading">
              <h2 id="upcoming-title">Release radar</h2>
              <span>Curated U.S. releases · <a href="https://www.justwatch.com/us/upcoming" target="_blank" rel="noreferrer">Browse more upcoming releases</a></span>
            </div>
            <div className="release-grid">
              {[...tvReleases].sort((first, second) => first.date.localeCompare(second.date)).map((release) => (
                <article key={release.title} className="release">
                  <button className="thumbnail" aria-label={`Watch trailer for ${release.title}`} onClick={() => setTrailer({ title: release.title, video: release.trailer })}>
                    <img src={`https://i.ytimg.com/vi/${release.trailer}/hqdefault.jpg`} alt="" />
                    <span aria-hidden="true">▶</span>
                  </button>
                  <div className="release-copy">
                    <p className="meta">{release.kind} · {release.venue} · {dateLabel(release.date)}</p>
                    <h3>{release.title}</h3>
                    <p>{release.summary}</p>
                    {releaseActions(release)}
                  </div>
                </article>
              ))}
            </div>
          </section>
        </> : <>
          <section className="list-intro">
            <h1>My watchlist<span>.</span></h1>
            <p>Saved in this browser. Paste titles from any service to build your queue.</p>
            <div className="actions">
              <button onClick={() => { setBulk(true); setFeedback(""); }}>Paste a list</button>
              <button className="primary" disabled={!eligible.length} onClick={() => {
                const options = eligible.filter((entry) => entry.id !== pick);
                const pool = options.length ? options : eligible;
                setPick(pool[Math.floor(Math.random() * pool.length)].id);
              }}>Pick my next watch</button>
            </div>
          </section>
          <section aria-label="Saved titles">
            <div className="filters">
              <label>Find a title<input type="search" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Search watchlist" /></label>
              <label>Type<select value={kind} onChange={(event) => setKind(event.target.value)}><option value="">All types</option><option>Movie</option><option>TV show</option></select></label>
              <label>Service<select value={service} onChange={(event) => setService(event.target.value)}><option value="">All services</option>{usedServices.map((name) => <option key={name}>{name}</option>)}</select></label>
              <label>Plan<select value={plan} onChange={(event) => setPlan(event.target.value)}><option value="">All plans</option><option>Streaming</option><option>Theaters</option></select></label>
              <label>Status<select value={status} onChange={(event) => setStatus(event.target.value)}><option>Queued</option><option>Watched</option><option>All statuses</option></select></label>
            </div>
            {selected && <p className="pick" role="status">Up next <strong>{selected.title}</strong>{selected.service && ` · ${selected.service}`}</p>}
            {filtered.length ? <ul className="saved-list">
              {filtered.map((entry) => <li key={entry.id}>
                <div>
                  <h2>{entry.title}</h2>
                  <p className="meta">{entry.kind} · {entry.plan}{entry.service && entry.service !== entry.plan && ` · ${entry.service}`}</p>
                  {entry.waiting && <p className="meta">Waiting for release</p>}
                  {entry.premiere && <p className="meta">Premiere {dateLabel(entry.premiere)}</p>}
                </div>
                <div className="actions">
                  {entry.trailer && <button onClick={() => setTrailer({ title: entry.title, video: entry.trailer! })}>Trailer</button>}
                  {entry.plan === "Streaming" && <a href={`https://www.justwatch.com/us/search?q=${encodeURIComponent(entry.title)}`} target="_blank" rel="noreferrer">Where to watch</a>}
                  <button onClick={() => setEntries(entries.map((item) => item.id === entry.id ? { ...item, watched: !item.watched } : item))}>{entry.watched ? "Return to queue" : "Mark watched"}</button>
                  <button onClick={() => { setFeedback(""); setEditing(entry); }}>Edit</button>
                </div>
              </li>)}
            </ul> : <p className="empty">{entries.length ? "No titles match these filters." : "Your watchlist is empty. Add a title, paste a list, or save something from Discover."}</p>}
          </section>
        </>}
      </main>

      <dialog aria-labelledby="editor-title" ref={editorDialog} onClose={() => { setEditing(null); setBulk(false); }}>
        {(editing || bulk) && <form onSubmit={saveEntries}>
          <div className="section-heading"><h2 id="editor-title">{bulk ? "Paste a list" : editing?.id ? "Edit title" : "Add a title"}</h2><button type="button" onClick={() => editorDialog.current?.close()}>Close</button></div>
          {bulk ? <label>Titles, one per line<textarea name="titles" rows={6} required /></label>
            : <label>Title<input name="titles" defaultValue={editing?.title} maxLength={200} required /></label>}
          <label>Type<select name="kind" defaultValue={editing?.kind ?? "Movie"}><option>Movie</option><option>TV show</option></select></label>
          <label>Watch plan<select name="plan" defaultValue={editing?.plan ?? "Streaming"}><option>Streaming</option><option>Theaters</option></select></label>
          <label>Service (optional)<input name="service" list="services" defaultValue={editing?.service} maxLength={60} /></label>
          {!bulk && <>
            <label>Release date (optional)<input type="date" name="premiere" defaultValue={editing?.premiere} /></label>
            <label className="check"><input type="checkbox" name="waiting" defaultChecked={editing?.waiting} /> Waiting for release (exclude from picker)</label>
          </>}
          <datalist id="services">{services.map((name) => <option key={name} value={name} />)}</datalist>
          {feedback && <p role="status">{feedback}</p>}
          <div className="actions">
            <button className="primary" type="submit">{bulk ? "Import titles" : "Save title"}</button>
            {editing?.id && <button type="button" onClick={() => {
              setEntries(entries.filter((entry) => entry.id !== editing.id));
              setFeedback(`Removed ${editing.title}.`);
              setEditing(null);
            }}>Remove title</button>}
          </div>
        </form>}
      </dialog>

      <dialog aria-labelledby="trailer-title" className="video-dialog" ref={trailerDialog} onClose={() => setTrailer(null)}>
        {trailer && <>
          <div className="section-heading"><h2 id="trailer-title">{trailer.title}</h2><button onClick={() => trailerDialog.current?.close()}>Close</button></div>
          <iframe title={`Official trailer for ${trailer.title}`} src={`https://www.youtube-nocookie.com/embed/${trailer.video}`} allow="encrypted-media; picture-in-picture" allowFullScreen />
          <a href={`https://www.youtube.com/watch?v=${trailer.video}`} target="_blank" rel="noreferrer">Open on YouTube</a>
          {trailer.movieId && <MovieDecision title={trailer.title} value={decisions[trailer.movieId]}
            onChoose={(choice) => chooseMovie(trailer.movieId!, choice)} />}
        </>}
      </dialog>
    </div>
  );
}

createRoot(document.getElementById("root")!).render(<App />);
