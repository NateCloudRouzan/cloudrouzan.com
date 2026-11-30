import { useState } from "react";
import { movies, type Movie } from "./movies";
import { StudioName } from "./StudioName";

export type MovieChoice = "Theater" | "At home" | "Skip";
const choices: MovieChoice[] = ["Theater", "At home", "Skip"];
const trailerGroups = ["Undecided", "At home", "Theater", "Skip"] as const;
const genres = [...new Set(movies.flatMap((movie) => movie.genres))].sort();
const studios = [...new Set(movies.flatMap((movie) => movie.companies))].sort();
const releaseMonth = new Intl.DateTimeFormat("en-US", {
  month: "long", year: "numeric", timeZone: "UTC",
});
function monthLabel(month: string) {
  return releaseMonth.format(new Date(month + "-01T00:00:00Z"));
}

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
  const releaseDate = (movie: Movie) => {
    if (movie.date && movie.date >= today.slice(0, movie.date.length)) return movie.date;
    if (movie.homeDate && movie.homeDate >= today) return movie.homeDate;
    return movie.date ?? movie.homeDate;
  };
  const ordered = [...movies].sort((first, second) =>
    (releaseDate(first) ?? "9999").localeCompare(releaseDate(second) ?? "9999"));
  const upcoming = ordered.filter((movie) => {
    const date = releaseDate(movie);
    return (!date || date >= today.slice(0, date.length))
      && (view === "Trailers" || showSkipped || decisions[movie.id] !== "Skip");
  });
  const visible = view === "Trailers"
    ? upcoming.filter((movie) => movie.video || movie.studioTrailer)
    : upcoming.filter((movie) => (!genre || movie.genres.includes(genre))
      && (!studio || movie.companies.includes(studio)));
  const scheduleTitle = ["Upcoming", studio, genre, "movies"].filter(Boolean).join(" ");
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
    const homeDate = movie.homeDate && dateLabel(movie.homeDate);
    const homeRelease = homeDate && `${movie.homeService ?? "Digital"} · ${homeDate}`;
    const showHome = view === "My picks" && decisions[movie.id] === "At home";
    const MovieItem = view === "Trailers" ? "article" : "li";
    const MovieTitle = view === "My picks" ? "h3" : "h4";
    return <MovieItem className={view === "Trailers" ? "release" : "pick-row"} key={movie.id}>
      {view === "Trailers" && movie.video && <button className="thumbnail" aria-label={`Watch trailer for ${movie.title}`} onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>
        <img src={`https://i.ytimg.com/vi/${movie.video}/hqdefault.jpg`} alt="" loading="lazy" />
        <span aria-hidden="true">▶</span>
      </button>}
      <div className="release-copy">
        <p className="meta">{showHome ? `At home · ${homeRelease || "Date TBD"}`
          : [
            (movie.date || !homeDate) && `U.S. theaters · ${theatricalDate}`,
            homeRelease,
          ].filter(Boolean).join(" / ")}</p>
        <MovieTitle>{movie.title}</MovieTitle>
        {movie.companies.length > 0 && <div className="meta movie-companies">
          {movie.companies.map((company) => <StudioName key={company} name={company} />)}
        </div>}
        <p className="meta movie-genres">{movie.genres.join(" · ")}</p>
        <p className="movie-summary">{movie.summary}</p>
        <div className="actions">
          {movie.video ? <button onClick={() => onTrailer({ title: movie.title, video: movie.video!, movieId: movie.id })}>Watch trailer</button>
            : movie.studioTrailer ? <a href={movie.studioTrailer} target="_blank" rel="noreferrer">Trailer on {movie.homeService ?? "studio site"}</a>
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
      {view === "Release schedule" && <label className="check"><input type="checkbox" checked={showSkipped} onChange={(event) => setShowSkipped(event.target.checked)} /> Show skipped movies</label>}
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
      {!visible.length ? <p className="empty">No upcoming movies match this view.</p>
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
