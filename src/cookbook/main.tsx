import { FamilyTree } from "./FamilyTree";
import { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import "./style.css";
import { FamilyHome, ArchiveSection, home, pdf } from "./FamilyHome";
import { recipes } from "./recipes";
import { Discussion } from "./Discussion";

const total = 143;
const sections: [number, string][] = [
  [1, "Inscription"],
  [2, "Dedication"],
  [3, "Acknowledgments"],
  [4, "Cover"],
  [5, "Table of contents"],
  [6, "Introduction"],
  [7, "Our way of cooking"],
  [9, "Appetizers"],
  [13, "Game"],
  [17, "Meats"],
  [18, "About pork"],
  [28, "Seafood"],
  [37, "Vegetables"],
  [53, "Rice"],
  [60, "Chilean dishes"],
  [61, "A tribute to Christopher"],
  [64, "Gumbo, soup and sauce"],
  [71, "Salads"],
  [75, "Eggs, pancakes and bread"],
  [77, "Sweets"],
  [98, "Hints, remedies and recycling"],
  [109, "Lagniappe"],
  [129, "Names and relationships"],
  [130, "Family tree (original scan)"],
  [131, "Glossary"],
  [132, "References"],
  [133, "The working woman’s recipes"],
  [139, "Index"],
];

const routes: Record<string, string> = {
  "/ClarkeFamily": "#family",
  "/ClarkeFamily/Recipes": "#recipes",
  "/ClarkeFamily/Tree": "#tree",
  "/ClarkeFamily/Stories": "#stories",
  "/ClarkeFamily/Remedies": "#remedies",
};
function currentRoute() {
  return location.hash || routes[location.pathname.replace(/\/$/, "")] || "#4";
}

function readPage() {
  const value = Number(location.hash.slice(1));
  return Number.isInteger(value) && value >= 1 && value <= total ? value : 4;
}

function isTree(hash: string) {
  return hash === "#tree" || hash.startsWith("#tree/");
}

function Cookbook() {
  const [hash, setHash] = useState(currentRoute);
  const [page, setPage] = useState(readPage);
  const [zoom, setZoom] = useState(false);
  const section = sections.filter(([start]) => start <= page).pop()!;
  useEffect(() => {
    function change() {
      setHash(currentRoute());
      setPage(readPage());
      setZoom(false);
      if (!(isTree(hash) && isTree(currentRoute()))) window.scrollTo(0, 0);
    }
    function key(event: KeyboardEvent) {
      if (
        !/^#\d+$/.test(currentRoute()) ||
        event.altKey ||
        event.metaKey ||
        event.ctrlKey ||
        event.target instanceof HTMLInputElement ||
        event.target instanceof HTMLSelectElement
      )
        return;
      if (event.key === "ArrowLeft" && page > 1)
        location.hash = String(page - 1);
      if (event.key === "ArrowRight" && page < total)
        location.hash = String(page + 1);
    }
    window.addEventListener("hashchange", change);
    window.addEventListener("keydown", key);
    return () => {
      window.removeEventListener("hashchange", change);
      window.removeEventListener("keydown", key);
    };
  }, [page, hash]);

  const recipe = recipes.find((r) => hash === "#recipe/" + r.id);
  useEffect(() => {
    document.title =
      (hash === "#family"
        ? "Clarke Family"
        : hash === "#remedies"
          ? "Home remedies"
          : hash.startsWith("#stor")
            ? "Stories from the book"
            : recipe?.title ||
              (isTree(hash)
                ? "Clarke family tree"
                : hash === "#recipes"
                  ? "Recipes"
                  : "Clarke Family Cook Book")) + " · Cloud-Rouzan";
  }, [hash, recipe]);
  if (hash === "#family") return <FamilyHome />;
  if (hash === "#remedies" || hash === "#stories" || hash.startsWith("#story/"))
    return <ArchiveSection hash={hash} key={hash} />;
  if (isTree(hash)) return <FamilyTree slug={hash.slice(6)} />;
  if (hash === "#recipes") return <Directory />;
  if (recipe)
    return (
      <main className="detail">
        <aside>
          <a href="#recipes">← All recipes</a>
          <h1>{recipe.title}</h1>
          <a href={"#" + recipe.scan}>View full scan {recipe.scan}</a>
          {recipe.id === "okra-gumbo" && (
            <p>
              Start with <a href="#recipe/stewed-okra">Stewed Okra</a> for the
              base.
            </p>
          )}
          {recipe.id === "meal-in-a-dish" && (
            <p>
              Use the seasoning in{" "}
              <a href="#recipe/broiled-halibut">Broiled Halibut</a>.
            </p>
          )}
          {recipe.scan === 80 && (
            <p>
              <a href="#79">See the witch illustration</a>
            </p>
          )}
          {recipe.scan === 16 && (
            <p>
              <a href="#15">See serving instructions</a>
            </p>
          )}
        </aside>
        <article>
          <button onClick={() => setZoom(!zoom)}>
            {zoom ? "Fit recipe" : "Zoom +"}
          </button>
          <div className={zoom ? "paper zoom" : "paper"}>
            <svg
              role="img"
              aria-label={recipe.title + " · original recipe scan"}
              viewBox={`125 ${recipe.top} 1140 ${recipe.bottom - recipe.top}`}
            >
              <image
                href={
                  "/Cookbook/pages/page-" +
                  String(recipe.scan).padStart(3, "0") +
                  ".jpg"
                }
                width="1391"
                height="1800"
              />
            </svg>
          </div>
          <Discussion key={recipe.id} recipe={recipe.id} />
        </article>
      </main>
    );

  return (
    <main>
      <aside>
        <a href={home}>← Clarke Family</a>
        <h1>Clarke Family Cook Book</h1>
        <em>&amp; A Little Bit More</em>
        <p>
          From our family kitchen, in the original scans. Start with the{" "}
          <a href="#1">handwritten inscription</a> or jump to a section.
        </p>
        <a className="tree-link" href={pdf}>
          Download original PDF · 97 MB ↓
        </a>
        <a className="browse" href="#recipes">
          Browse {recipes.length} recipes →
        </a>
        <a className="tree-link" href="#tree">
          View the family tree →
        </a>
        <label>
          Browse the book
          <select value="" onChange={(e) => (location.hash = e.target.value)}>
            <option disabled value="">
              {section[1]}
            </option>
            {sections.map(([start, title]) => (
              <option key={start} value={start}>
                {title}
              </option>
            ))}
          </select>
        </label>
        <small>Scan numbers differ from printed page numbers.</small>
      </aside>
      <article>
        <nav aria-label="Scan navigation">
          <a
            aria-label="Previous scan"
            href={page > 1 ? "#" + (page - 1) : undefined}
          >
            ←
          </a>
          <form
            onSubmit={(e) => {
              e.preventDefault();
              location.hash = String(new FormData(e.currentTarget).get("scan"));
            }}
          >
            Scan{" "}
            <input
              aria-label="Scan number"
              key={page}
              name="scan"
              type="number"
              required
              min="1"
              max={total}
              defaultValue={page}
            />{" "}
            of {total}
          </form>
          <button onClick={() => setZoom(!zoom)}>
            {zoom ? "Fit" : "Zoom +"}
          </button>
          <a
            aria-label="Next scan"
            href={page < total ? "#" + (page + 1) : undefined}
          >
            →
          </a>
        </nav>
        {(page === 103 || page === 104) && (
          <p className="archive-warning">
            Historical remedies. Some treatments may be harmful. Please don’t
            use them as medical advice.
          </p>
        )}
        <div className="onpage">
          {recipes
            .filter((r) => r.scan === page)
            .map((r) => (
              <a key={r.id} href={"#recipe/" + r.id}>
                {r.title} →
              </a>
            ))}
        </div>
        <div
          key={page}
          className={zoom ? "paper zoom" : "paper"}
          aria-live="polite"
        >
          <img
            src={
              "/Cookbook/pages/page-" + String(page).padStart(3, "0") + ".jpg"
            }
            alt={
              section[1] + ", scan " + page + " of the Clarke Family Cook Book"
            }
          />
        </div>
      </article>
    </main>
  );
}

function Directory() {
  const [query, setQuery] = useState("");
  const normalize = (s: string) =>
    s
      .normalize("NFD")
      .replace(/[\u0300-\u036f’']/g, "")
      .toLowerCase();
  const matches = recipes.filter((r) =>
    normalize(r.title).includes(normalize(query.trim())),
  );
  return (
    <main className="directory">
      <aside>
        <a href={home}>← Clarke Family</a>
        <h1>Family recipes</h1>
        <a className="tree-link" href="#tree">
          View the family tree →
        </a>
        <label>
          Search by recipe name
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Try gumbo"
          />
        </label>
        <small role="status">{matches.length} recipes</small>
      </aside>
      <article>
        {sections.map(([start, title], i) => {
          const group = matches.filter(
            (r) =>
              r.scan >= start && r.scan < (sections[i + 1]?.[0] ?? total + 1),
          );
          return group.length ? (
            <section key={start}>
              <h2>{title}</h2>
              {group.map((r) => (
                <a key={r.id} href={"#recipe/" + r.id}>
                  {r.title} →
                </a>
              ))}
            </section>
          ) : null;
        })}
        {!matches.length && <p>No recipes found. Try a shorter name.</p>}
      </article>
    </main>
  );
}

createRoot(document.getElementById("root")!).render(<Cookbook />);
