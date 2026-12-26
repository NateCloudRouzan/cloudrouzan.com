import { useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import "./style.css";

const total = 143;
const sections: [number, string][] = [
  [1, "Inscription"], [2, "Dedication"], [3, "Acknowledgments"],
  [4, "Cover"], [5, "Table of contents"], [6, "Introduction"],
  [7, "Our way of cooking"], [9, "Appetizers"], [13, "Game"],
  [17, "Meats"], [18, "About pork"], [28, "Seafood"], [37, "Vegetables"],
  [53, "Rice"], [60, "Chilean dishes"], [61, "A tribute to Christopher"],
  [64, "Gumbo, soup and sauce"], [71, "Salads"], [75, "Eggs, pancakes and bread"],
  [77, "Sweets"], [98, "Hints, remedies and recycling"], [109, "Lagniappe"],
  [129, "Names and relationships"], [130, "Family tree"], [131, "Glossary"],
  [132, "References"], [133, "The working woman’s recipes"], [139, "Index"],
];

function readPage() {
  const value = Number(location.hash.slice(1));
  return Number.isInteger(value) && value >= 1 && value <= total ? value : 4;
}

function Cookbook() {
  const [page, setPage] = useState(readPage);
  const [zoom, setZoom] = useState(false);
  const section = sections.filter(([start]) => start <= page).pop()!;
  useEffect(() => {
    function change() {
      setPage(readPage());
      setZoom(false);
      window.scrollTo(0, 0);
    }
    function key(event: KeyboardEvent) {
      if (event.altKey || event.metaKey || event.ctrlKey ||
          event.target instanceof HTMLInputElement || event.target instanceof HTMLSelectElement) return;
      if (event.key === "ArrowLeft" && page > 1) location.hash = String(page - 1);
      if (event.key === "ArrowRight" && page < total) location.hash = String(page + 1);
    }
    window.addEventListener("hashchange", change);
    window.addEventListener("keydown", key);
    return () => {
      window.removeEventListener("hashchange", change);
      window.removeEventListener("keydown", key);
    };
  }, [page]);

  return <main>
    <aside>
      <a href="/#projects">← All projects</a>
      <h1>Clarke Family Reunion Cook Book</h1>
      <em>&amp; A Little Bit More</em>
      <p>From our family kitchen, in the original scans. Start with the <a href="#1">handwritten inscription</a> or jump to a section.</p>
      <label>Browse the book
        <select value="" onChange={e => location.hash = e.target.value}>
          <option disabled value="">{section[1]}</option>
          {sections.map(([start, title]) => <option key={start} value={start}>{title}</option>)}
        </select>
      </label>
      <small>Scan numbers differ from printed page numbers.</small>
    </aside>
    <article>
      <nav aria-label="Scan navigation">
        <a aria-label="Previous scan" href={page > 1 ? "#" + (page - 1) : undefined}>←</a>
        <form onSubmit={e => {
          e.preventDefault();
          location.hash = String(new FormData(e.currentTarget).get("scan"));
        }}>
          Scan <input aria-label="Scan number" key={page} name="scan" type="number" required min="1" max={total} defaultValue={page}/> of {total}
        </form>
        <button onClick={() => setZoom(!zoom)}>{zoom ? "Fit" : "Zoom +"}</button>
        <a aria-label="Next scan" href={page < total ? "#" + (page + 1) : undefined}>→</a>
      </nav>
      <div key={page} className={zoom ? "paper zoom" : "paper"} aria-live="polite">
        <img src={"/Cookbook/pages/page-" + String(page).padStart(3,"0") + ".jpg"}
          alt={section[1] + ", scan " + page + " of the Clarke Family Reunion Cook Book"}/>
      </div>
    </article>
  </main>;
}

createRoot(document.getElementById("root")!).render(<Cookbook/>);
