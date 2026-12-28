import React from "react";
import { createRoot } from "react-dom/client";
import "./styles.css";
const BarBuddy = React.lazy(() => import("./barbuddy/BarBuddy"));

const WineAdvent = React.lazy(() => import("./wine-advent/WineAdvent"));

const OutworkNate = React.lazy(() => import("./outwork-nate/OutworkNate"));

function App() {
  return (
    <main className="page">
      <div className="topline">cloudrouzan.com</div>
      <section className="hero">
        <div className="hero-copy">
          <p className="eyebrow">Software Engineer · Personal Website</p>
          <h1>Hi, I'm Nate.</h1>
          <p className="intro">
            I build software for infrastructure and distributed systems. This is
            my corner of the internet for projects, experiments, and writing.
          </p>
          <div className="links">
            <a href="/Personal/">Personal →</a>
            <a
              href="https://github.com/NateCloudRouzan"
              target="_blank"
              rel="noreferrer"
            >
              GitHub ↗
            </a>
            <a
              href="https://www.linkedin.com/in/cloudrouzan"
              target="_blank"
              rel="noreferrer"
            >
              LinkedIn ↗
            </a>
          </div>
        </div>
        <img
          className="portrait"
          src="/images/nate-seattle.jpg"
          alt="Nate Cloud-Rouzan on a ferry with the Seattle skyline behind him"
          width="933"
          height="1000"
          fetchPriority="high"
        />
      </section>
      <section className="projects" id="projects">
        <div className="section-head">
          <h2>Projects</h2>
          <span>Tools & experiments</span>
        </div>
        <a className="project-card" href="/ClarkeFamily/">
          <h3>Clarke Family</h3>
          <p>Explore our cookbook, family stories, home remedies and seven generations of the Clarke family.</p>
          <span>Explore the family archive</span>
        </a>
        <a className="project-card" href="/Watchlist/">
          <h3>Watchlist</h3>
          <p>Browse upcoming movies by studio or genre, watch trailers, and decide between theaters and home.</p>
          <span>Open Watchlist</span>
        </a>
        <a className="project-card" href="/BarBuddy">
          <h3>BarBuddy ↗</h3>
          <p>
            A cocktail companion for what’s on your shelf. Find a drink,
            discover ingredient unlocks, and plan your next supply run.
          </p>
          <span>Explore BarBuddy</span>
        </a>
        <a className="project-card" href="/WineAdvent">
          <h3>Wine Advent</h3>
          <p>A two-player blind tasting game with 24 doors and a ranked bottle list.</p>
          <span>Play Wine Advent</span>
        </a>
        <a
          className="project-card"
          href="https://github.com/NateCloudRouzan/tidal-scripts"
          target="_blank"
          rel="noreferrer"
        >
          <h3>TIDAL Collection Repair</h3>
          <p>
            A Python command-line tool for finding unavailable saved tracks,
            proposing playable versions of the same recording, and auditing
            TIDAL playlists.
          </p>
          <span>View on GitHub</span>
        </a>
        <a className="project-card" href="/Outwrk/">
          <h3>Outwrk</h3>
          <p>Compare Apple Health workouts, set personal goals, and compete with friends on iPhone.</p>
          <span>Explore Outwrk</span>
        </a>
        <a className="project-card" href="/OutworkNate/">
          <h3>Did You Outwork Nate Today?</h3>
          <p>Compare workout duration, active calories, and average heart rate by date.</p>
          <span>Compare workouts</span>
        </a>
        <a className="project-card" href="/Everest/">
          <h3>Everest Stair Challenge</h3>
          <p>Log StairMaster sessions and see how far you’ve climbed toward the summit.</p>
          <span>Track your climb</span>
        </a>
      </section>
      <footer>© {new Date().getFullYear()} Nate Cloud-Rouzan</footer>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(
  <React.StrictMode>
    {/^\/outworknate\/?$/i.test(window.location.pathname) ? (
      <React.Suspense fallback={<main className="page"><p>Opening fitness comparison…</p></main>}>
        <OutworkNate />
      </React.Suspense>
    ) : /^\/wineadvent\/?$/i.test(window.location.pathname) ? (
      <React.Suspense fallback={<main className="page"><p>Opening Wine Advent…</p></main>}>
        <WineAdvent />
      </React.Suspense>
    ) : /^\/barbuddy\/?$/i.test(window.location.pathname) ? (
      <React.Suspense
        fallback={
          <main className="page">
            <p>Opening BarBuddy…</p>
          </main>
        }
      >
        <BarBuddy />
      </React.Suspense>
    ) : (
      <App />
    )}
  </React.StrictMode>,
);
