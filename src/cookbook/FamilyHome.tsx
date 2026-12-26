import { people } from "./FamilyTree";
import { useState } from "react";
import { recipes } from "./recipes";
import "./family.css";

export const home = "/ClarkeFamily/";
export const pdf =
  "https://github.com/NateCloudRouzan/cloudrouzan.com/releases/download/clarke-cookbook-original/Clarke-Family-Cook-Book.pdf";
const scan = (page: number) =>
  "/Cookbook/pages/page-" + String(page).padStart(3, "0") + ".jpg";

const destinations = [
  [
    "Recipes",
    "Recipe book",
    `Search ${recipes.length} recipes, then share a kitchen note, photo or video.`,
    "M4 5h6a3 3 0 013 3v13a3 3 0 00-3-3H4zm18 0h-6a3 3 0 00-3 3v13a3 3 0 013-3h6z",
  ],
  [
    "Stories",
    "Stories from the book",
    "Read Joycelyn’s memories of BaMaw, the homestead and growing up in Bay St. Louis.",
    "M5 18L18 5a2.8 2.8 0 014 4L9 22H5zm11-11 4 4M5 22h16",
  ],
  [
    "Remedies",
    "Home remedies",
    "Visit the two pages of home remedies that family members contributed.",
    "M5 22Q7 13 17 8M8 17C3 6 14 4 22 4c0 10-3 17-14 13z",
  ],
  [
    "Tree",
    "Family tree",
    `Trace seven generations through ${people.length} family profiles and the records behind them.`,
    "M10 3h6v5h-6zM13 8v5M6 17v-4h14v4M3 17h6v5H3zm14 0h6v5h-6z",
  ],
];

export function FamilyHome() {
  return (
    <main className="family-home">
      <a href="/#projects">← All projects</a>
      <header>
        <div>
          <small>From the family archive</small>
          <h1>Clarke Family</h1>
          <p>
            Joycelyn Benoit McNair gathered recipes, stories and a little bit
            more into one family cookbook. Start with her original pages or
            explore a section below.
          </p>
          <div className="original-links">
            <a href={pdf}>Download original PDF ↓</a>
            <a href="/Cookbook/">Read online →</a>
          </div>
          <span>143 scanned pages · 97 MB PDF</span>
        </div>
        <a href="/Cookbook/" aria-label="Open the scanned cookbook">
          <img
            src={scan(4)}
            alt="Illustrated cover of the Clarke Family Reunion Cook Book"
          />
        </a>
      </header>
      <section aria-label="Explore the collection">
        {destinations.map(([path, title, description, icon]) => (
          <a href={home + path + "/"} key={path}>
            <svg
              aria-hidden="true"
              viewBox="0 0 26 26"
              fill="none"
              stroke="currentColor"
              strokeWidth="1.6"
              strokeLinejoin="round"
              strokeLinecap="round"
            >
              <path d={icon} />
            </svg>
            <div>
              <h2>{title}</h2>
              <p>{description}</p>
            </div>
            <span aria-hidden="true">→</span>
          </a>
        ))}
      </section>
    </main>
  );
}

const chapters: [string, string, number, number, string][] = [
  [
    "cooking",
    "Our Way of Cooking",
    7,
    8,
    "Friday egg stew, changing kitchens and the seasonings that made a dish taste like home.",
  ],
  [
    "pork",
    "About Pork",
    18,
    19,
    "What BaMaw kept and what she gave away when she raised a pig.",
  ],
  [
    "beans",
    "Beans",
    38,
    39,
    "A weekly staple, whether wash day fell on Monday or beans waited until Thursday.",
  ],
  [
    "rice",
    "Rice",
    56,
    57,
    "Mac’s method for cooking rice and the appeal of a scorched crust.",
  ],
  [
    "grits",
    "Grits",
    58,
    58,
    "A question for the breakfast table. Do you wash your grits?",
  ],
  [
    "christopher",
    "A Tribute to Christopher",
    61,
    61,
    "Edgar, Irma and Mike introduce the Chilean dishes in Christopher’s memory.",
  ],
  [
    "grandmother",
    "BaMaw, My Grandmother",
    110,
    113,
    "Coffee in the gravy, irons heated on the stove and train trips to New Orleans.",
  ],
  [
    "homestead",
    "Homestead",
    114,
    117,
    "The four-room house on Washington Street where there was always room for another guest.",
  ],
  [
    "then-and-now",
    "Then and Now",
    118,
    121,
    "Five-cent bread, peppermint sticks and homemade kites.",
  ],
  [
    "friend",
    "Friend",
    122,
    123,
    "Lucien brings a redfish big enough to feed a crowd.",
  ],
  [
    "value",
    "What Is of Value to You?",
    124,
    125,
    "After an earthquake and a firestorm, Joycelyn considers what she would carry away.",
  ],
  [
    "garden",
    "Making It Grow",
    126,
    128,
    "A sprig of basil and a rose cutting from Tante Eretta start a garden.",
  ],
  [
    "working-woman",
    "The Working Woman’s Recipes",
    133,
    133,
    "Wanda’s introduction to cooking on a busy schedule, with beef stew and corn bread.",
  ],
];

export function ArchiveSection({ hash }: { hash: string }) {
  const remedies = hash === "#remedies";
  const chapter = chapters.find(([slug]) => hash === "#story/" + slug);
  const [zoom, setZoom] = useState(false);
  const start = chapter?.[2] ?? 103;
  const end = chapter?.[3] ?? 104;
  return (
    <main className="archive-section">
      <aside>
        <a href={home}>← Clarke Family</a>
        <h1>
          {remedies
            ? "Home remedies"
            : (chapter?.[1] ?? "Stories from the book")}
        </h1>
        {remedies ? (
          <p className="archive-warning">
            <b>Historical material</b>
            <br />
            These are family recollections. Some treatments can be harmful.
            Please don’t use them as medical advice.
          </p>
        ) : chapter ? (
          <>
            <p>{chapter[4]}</p>
            <a href={home + "Stories/"}>← All stories</a>
          </>
        ) : (
          <>
            <p>
              Read the family’s essays and tributes. Choose a story to see every
              scan in order.
            </p>
            <a href={home + "Tree/"}>Explore family profiles →</a>
          </>
        )}
        {(chapter || remedies) && (
          <button onClick={() => setZoom(!zoom)}>
            {zoom ? "Fit pages" : "Zoom +"}
          </button>
        )}
      </aside>
      <article>
        {chapter || remedies
          ? Array.from({ length: end - start + 1 }, (_, i) => start + i).map(
              (page) => (
                <section key={page}>
                  <a href={"/Cookbook/#" + page}>
                    Scan {page} · Open in the book ↗
                  </a>
                  <div className={zoom ? "paper zoom" : "paper"}>
                    <img
                      src={scan(page)}
                      alt={(chapter?.[1] ?? "Home remedies") + ", scan " + page}
                      loading="lazy"
                    />
                  </div>
                </section>
              ),
            )
          : chapters.map(([slug, title, first, last, description]) => (
              <a className="story-entry" href={"#story/" + slug} key={slug}>
                <small>
                  {first === last
                    ? "Scan " + first
                    : "Scans " + first + "–" + last}
                </small>
                <h2>{title} →</h2>
                <p>{description}</p>
              </a>
            ))}
      </article>
    </main>
  );
}
