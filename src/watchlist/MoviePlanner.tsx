import { useState } from "react";
import { movies, type Movie } from "./movies";
import { StudioName } from "./StudioName";

export type MovieChoice = "Theater" | "At home" | "Skip";
const choices: MovieChoice[] = ["Theater", "At home", "Skip"];
const trailerGroups = ["Undecided", "At home", "Theater", "Skip"] as const;
const genres = [...new Set(movies.flatMap((movie) => movie.genres))].sort();
// Keep these distributors selectable between release announcements.
const studios = [...new Set([
  "Independent Film Company",
  "Magnet Releasing",
  "RLJE Films",
  "Well Go USA",
  ...movies.flatMap((movie) => movie.companies),
])].sort();
const releaseMonth = new Intl.DateTimeFormat("en-US", {
  month: "long", year: "numeric", timeZone: "UTC",
});
function monthLabel(month: string) {
  return releaseMonth.format(new Date(month + "-01T00:00:00Z"));
}

const providers = [...new Set(movies.flatMap((movie) => [
  ...(movie.homeDate || movie.homeService ? [movie.homeService ?? "Digital"] : []),
  ...(movie.streaming ?? []).map((release) => release.provider),
]))].sort();

const views = ["Trailers", "Release schedule", "My picks"] as const;

type Props = {
  today: string;
  dateLabel: (date: string) => string;
  decisions: Record<string, MovieChoice>;
  watchedMovies: Record<string, boolean>;
  onToggleWatched: (id: string) => void;
  onChoose: (id: string, choice: MovieChoice) => void;
  onTrailer: (trailer: { title: string; video: string; movieId: string }) => void;
};

export function MovieDecision({ value, onChoose, title }: {
  value?: MovieChoice;
  onChoose: (choice: MovieChoice) => void;
  title: string;
}) {
  return <div className="actions decision" role="group" aria-label={`Watch plan for ${title}`}>
    {choices.map((choice) => <button key={choice} aria-pressed={value === choice} onClick={() => onChoose(choice)}>{choice}</button>)}
  </div>;
}

export default function MoviePlanner({ today, dateLabel, decisions, watchedMovies, onToggleWatched, onChoose, onTrailer }: Props) {
  const [view, setView] = useState<(typeof views)[number]>("Trailers");
  const [genre, setGenre] = useState("");
  const [studio, setStudio] = useState("");
  const [provider, setProvider] = useState("");
  const [pastReleases, setPastReleases] = useState(false);
  const [watchedFilter, setWatchedFilter] = useState("All movies");
  const [showSkipped, setShowSkipped] = useState(false);
  const homeReleases = (movie: Movie) => {
    const releases = [...(movie.streaming ?? [])];
    if (movie.homeDate) releases.push({ provider: movie.homeService ?? "Digital", date: movie.homeDate });
    return releases.filter((release, index) => releases.findIndex((item) =>
      item.provider === release.provider && item.date === release.date) === index)
      .sort((a, b) => a.date.localeCompare(b.date));
  };
  const isPast = (date: string) => date < today.slice(0, date.length);
  const releaseDate = (movie: Movie) => {
    if (view === "Release schedule" && pastReleases) {
      const dates = homeReleases(movie)
        .filter((release) => !provider || release.provider === provider)
        .map((release) => release.date);
      if (!provider && movie.date) dates.push(movie.date);
      return dates.filter(isPast).sort().pop();
    }
    const home = homeReleases(movie).find((release) =>
      release.date >= today && (view !== "Release schedule" || !provider || release.provider === provider));
    if (view === "Release schedule" && provider) return home?.date;
    if (movie.date && movie.date >= today.slice(0, movie.date.length)) return movie.date;
    if (home) return home.date;
    return movie.date ?? movie.homeDate ?? movie.streaming?.[0]?.date;
  };
  const ordered = [...movies].sort((first, second) =>
    (releaseDate(first) ?? "9999").localeCompare(releaseDate(second) ?? "9999"));
  const upcoming = ordered.filter((movie) => {
    const date = releaseDate(movie);
    const waitingForProvider = movie.homeService === provider && !movie.homeDate;
    return (date ? date >= today.slice(0, date.length)
      : view !== "Release schedule" || !provider || waitingForProvider)
      && (view === "Trailers" || showSkipped || decisions[movie.id] !== "Skip");
  });
  const scheduled = pastReleases
    ? ordered.filter((movie) => releaseDate(movie) && (showSkipped || decisions[movie.id] !== "Skip" || watchedMovies[movie.id])).reverse()
    : upcoming;
  const visible = view === "Trailers"
    ? upcoming.filter((movie) => movie.video || movie.studioTrailer)
    : scheduled.filter((movie) => (watchedFilter === "All movies"
      || Boolean(watchedMovies[movie.id]) === (watchedFilter === "Watched"))
      && (!genre || movie.genres.includes(genre))
      && (!studio || movie.companies.includes(studio)));
  const scheduleTitle = [pastReleases ? "Released" : "Upcoming", studio, genre, "movies"].filter(Boolean).join(" ");
  const months = new Map<string, Movie[]>();
  if (view === "Release schedule") {
    for (const movie of visible) {
      const month = releaseDate(movie)?.slice(0, 7) ?? "";
      const group = months.get(month) ?? [];
      group.push(movie);
      months.set(month, group);
    }
  }

  function renderMovie(movie: Movie) {
    const theatricalDate = !movie.date ? "Date TBD"
      : movie.date.length === 7 ? monthLabel(movie.date) : dateLabel(movie.date);
    const homeRelease = homeReleases(movie).map(({ provider: name, date }) =>
      `${name} · ${dateLabel(date)}`).join(" / ");
    const homeLabel = homeRelease || (movie.homeService ? `${movie.homeService} · Date TBD` : "");
    const showHome = view === "My picks" && decisions[movie.id] === "At home";
    const MovieItem = view === "Trailers" ? "article" : "li";
    const MovieTitle = view === "My picks" ? "h3" : "h4";
    return <MovieItem className={view === "Trailers" ? "release" : "pick-row"} key={movie.id}>
      {view === "Trailers" && movie.video && <button className="thumbnail" aria-label={`Watch trailer for ${movie.title}`} onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>
        <img src={`https://i.ytimg.com/vi/${movie.video}/hqdefault.jpg`} alt="" loading="lazy" />
        <span aria-hidden="true">▶</span>
      </button>}
      <div className="release-copy">
        <p className="meta">{showHome ? `At home · ${homeLabel || "Date TBD"}`
          : [
            (movie.date || !homeLabel) && `U.S. theaters · ${theatricalDate}`,
            homeLabel,
          ].filter(Boolean).join(" / ")}</p>
        <MovieTitle>{movie.title}</MovieTitle>
        {movie.companies.length > 0 && <div className="meta movie-companies">
          {movie.companies.map((company) => <StudioName key={company} name={company} />)}
        </div>}
        <p className="meta movie-genres">{movie.genres.join(" · ")}</p>
        {movie.summary && <p className="movie-summary">{movie.summary}</p>}
        <div className="actions">
          {movie.video ? <button onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>Watch trailer</button>
            : movie.studioTrailer ? <a href={movie.studioTrailer} target="_blank" rel="noreferrer">Trailer on {movie.homeService ?? "studio site"}</a>
            : <span className="meta">Trailer unavailable here</span>}
          {(view !== "Trailers" || watchedMovies[movie.id]) && <button aria-pressed={!!watchedMovies[movie.id]}
            onClick={() => onToggleWatched(movie.id)}>{watchedMovies[movie.id] ? "Watched" : "Mark watched"}</button>}
          {movie.justwatch && <a href={movie.justwatch} target="_blank" rel="noreferrer">JustWatch</a>}
          {movie.source !== movie.justwatch && movie.source !== movie.studioTrailer && <a href={movie.source} target="_blank" rel="noreferrer">Release source</a>}
        </div>
        <MovieDecision title={movie.title} value={decisions[movie.id]} onChoose={(choice) => onChoose(movie.id, choice)} />
      </div>
    </MovieItem>;
  }

  return <section className="planner" aria-labelledby="planner-title">
    <div className="list-intro">
      <h1 id="planner-title">Movie planner<span>.</span></h1>
      <p>Watch the trailer. Decide where to see it.</p>
    </div>
    <nav className="planner-tabs actions" aria-label="Movie planner views">
      {views.map((tab) => <button key={tab} aria-pressed={view === tab} onClick={() => setView(tab)}>{tab}</button>)}
    </nav>
    {view !== "My picks" && <div className="planner-tools">
      <p className="meta">Curated U.S. release dates</p>
      {view === "Release schedule" && <label className="check"><input type="checkbox" checked={showSkipped} onChange={(event) => setShowSkipped(event.target.checked)} /> Show skipped movies</label>}
    </div>}
    {view === "Release schedule" && <div className="planner-filters">
      <div className="actions" role="group" aria-label="Release period">
        <button aria-pressed={!pastReleases} onClick={() => setPastReleases(false)}>Upcoming</button>
        <button aria-pressed={pastReleases} onClick={() => setPastReleases(true)}>Past releases</button>
      </div>
      <label>Watch status
        <select value={watchedFilter} onChange={(event) => setWatchedFilter(event.target.value)}>
          <option>All movies</option>
          <option>Unwatched</option>
          <option>Watched</option>
        </select>
      </label>
      <label>At-home service
        <select value={provider} onChange={(event) => setProvider(event.target.value)}>
          <option value="">All release types</option>
          {providers.map((name) => <option key={name}>{name}</option>)}
        </select>
      </label>
      <fieldset>
        <legend>Genre</legend>
        <div className="actions">
          {["", ...genres].map((name) => <button key={name} aria-pressed={genre === name} onClick={() => setGenre(name)}>{name || "All genres"}</button>)}
        </div>
      </fieldset>
      <fieldset>
        <legend>Studio or production company</legend>
        <div className="actions">
          {["", ...studios].map((name) => <button key={name} aria-pressed={studio === name} onClick={() => setStudio(name)}>{name ? <StudioName name={name} /> : "All studios"}</button>)}
        </div>
      </fieldset>
    </div>}
    {view === "My picks" ? choices.map((choice) => {
      const picked = ordered.filter((movie) => decisions[movie.id] === choice);
      return <section key={choice} className="planner-results">
        <h2>{choice === "Skip" ? "Skipped" : choice}</h2>
        {picked.length ? <ul className="picks-list" role="list">{picked.map(renderMovie)}</ul> : <p className="empty">No movies here yet.</p>}
      </section>;
    }) : <section className="planner-results">
      <h2>{view === "Trailers" ? "Upcoming trailers" : scheduleTitle}</h2>
      {!visible.length ? <p className="empty">No movies match this view.</p>
        : view === "Trailers" ? trailerGroups.map((group) => {
          const trailers = visible.filter((movie) => (decisions[movie.id] ?? "Undecided") === group);
          return trailers.length > 0 && <section className="trailer-group" key={group}>
            <h3>{group === "Skip" ? "Skipped" : group}</h3>
            <div className="release-grid">{trailers.map(renderMovie)}</div>
          </section>;
        })
        : [...months].map(([month, group]) => <section className="schedule-month" key={month}>
          <h3>{month ? monthLabel(month) : "Date to be announced"}</h3>
          <ul className="picks-list" role="list">{group.map(renderMovie)}</ul>
        </section>)}
    </section>}
  </section>;
}
