import { useState } from "react";
import { movies } from "./movies";

export type MovieChoice = "Theater" | "At home" | "Skip";
const choices: MovieChoice[] = ["Theater", "At home", "Skip"];
const genres = [...new Set(movies.flatMap((movie) => movie.genres))].sort();
const studios = [...new Set(movies.flatMap((movie) => movie.companies))].sort();
const releaseMonth = new Intl.DateTimeFormat("en-US", {
  month: "long", year: "numeric", timeZone: "UTC",
});
const views = ["Trailers", "Release schedule", "My picks"] as const;

type Props = {
  today: string;
  dateLabel: (date: string) => string;
  decisions: Record<string, MovieChoice>;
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

export default function MoviePlanner({ today, dateLabel, decisions, onChoose, onTrailer }: Props) {
  const [view, setView] = useState<(typeof views)[number]>("Trailers");
  const [genre, setGenre] = useState("");
  const [studio, setStudio] = useState("");
  const [showSkipped, setShowSkipped] = useState(false);
  const ordered = [...movies].sort((first, second) =>
    (first.date ?? "9999").localeCompare(second.date ?? "9999"));
  const upcoming = ordered.filter((movie) => (!movie.date || movie.date >= today.slice(0, movie.date.length))
    && (showSkipped || decisions[movie.id] !== "Skip"));
  const visible = view === "Trailers"
    ? upcoming.filter((movie) => movie.video || movie.studioTrailer)
    : upcoming.filter((movie) => (!genre || movie.genres.includes(genre))
      && (!studio || movie.companies.includes(studio)));
  const scheduleTitle = ["Upcoming", studio, genre, "movies"].filter(Boolean).join(" ");

  function renderMovie(movie: (typeof movies)[number]) {
    const theatricalDate = !movie.date ? "Date TBD"
      : movie.date.length === 7 ? releaseMonth.format(new Date(movie.date + "-01T00:00:00Z"))
      : dateLabel(movie.date);
    const MovieItem = view === "My picks" ? "li" : "article";
    return <MovieItem className={view === "My picks" ? "pick-row" : "release"} key={movie.id}>
      {view === "Trailers" && movie.video && <button className="thumbnail" aria-label={`Watch trailer for ${movie.title}`} onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>
        <img src={`https://i.ytimg.com/vi/${movie.video}/hqdefault.jpg`} alt="" loading="lazy" />
        <span aria-hidden="true">▶</span>
      </button>}
      <div className="release-copy">
        <p className="meta">{view === "My picks" && decisions[movie.id] === "At home"
          ? `At home · ${movie.homeDate ? dateLabel(movie.homeDate) : "Date TBD"}`
          : `U.S. theaters · ${theatricalDate}`}</p>
        <h3>{movie.title}</h3>
        <p className="meta">{movie.companies.join(" · ")} / {movie.genres.join(" · ")}</p>
        <p className="movie-summary">{movie.summary}</p>
        <div className="actions">
          {movie.video ? <button onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>Watch trailer</button>
            : movie.studioTrailer ? <a href={movie.studioTrailer} target="_blank" rel="noreferrer">Trailer on studio site</a>
            : <span className="meta">Trailer unavailable here</span>}
          {movie.source !== movie.studioTrailer && <a href={movie.source} target="_blank" rel="noreferrer">Release source</a>}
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
      <label className="check"><input type="checkbox" checked={showSkipped} onChange={(event) => setShowSkipped(event.target.checked)} /> Show skipped movies</label>
    </div>}
    {view === "Release schedule" && <div className="planner-filters">
      <fieldset>
        <legend>Genre</legend>
        <div className="actions">
          {["", ...genres].map((name) => <button key={name} aria-pressed={genre === name} onClick={() => setGenre(name)}>{name || "All genres"}</button>)}
        </div>
      </fieldset>
      <fieldset>
        <legend>Studio or production company</legend>
        <div className="actions">
          {["", ...studios].map((name) => <button key={name} aria-pressed={studio === name} onClick={() => setStudio(name)}>{name || "All studios"}</button>)}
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
      {visible.length ? <div className="release-grid">{visible.map(renderMovie)}</div> : <p className="empty">No upcoming movies match this view.</p>}
    </section>}
  </section>;
}
