import { Story, thyraChildren, thyraObituary } from "./stories";
import { useEffect, useState } from "react";

const archive = "https://www.hancockcountyhistoricalsociety.com/reference/";
const marriages = archive + "recordmarriage.htm?id=";

const cedar = archive + "cemetery.htm?cemetery=CED";
const adele =
  "https://ancestors.familysearch.org/en/LBTH-656/adele-beard-1882-1951";
const joycelyn =
  "https://ancestors.familysearch.org/en/LRVB-FV8/joycelyn-benoit-mcnair-1936-2009";
const relia = "https://ancestors.familysearch.org/en/L1SX-CNC";
const obituary =
  "https://web.archive.org/web/20190817183337id_/http://files.usgwarchives.net/la/orleans/obits/2005/2005-03.txt#:~:text=Lorraine%20Clarke%20Rouzan";
const anchorage =
  "https://www.anchoragelibrary.org/media/1241/anchorage-newspapers-obituary-index_1981to2001.pdf#page=229";

const years: Record<string, [string, string?]> = {
  "Ronald Rouzan": ["1964–2019"],
  "Jeremy Rouzan": ["born 1988"],
  "Nathaniel Cloud-Rouzan": ["born 1994"],
  "Chumani Cloud-Rouzan": ["born 1996"],
  "Caelen Cloud-Rouzan": ["born 1999"],
  "Jacob Clarke": ["born c. 1850", relia],
  "Relia Collins": ["died 1940", relia],
  Lucinda: ["died 1977", cedar],
  "Jeff Clarke": ["died 1922", cedar],
  "Adele Beards": ["1882–1951", adele],
  "Joseph J. Clarke Sr.": [
    "born 1909",
    archive + "recordchurch.htm?id=OB-4506",
  ],
  Genevieve: ["1907–1968", adele],
  "Thomas Clarke": ["1913–1999", adele],
  "Clothilde Clarke": ["1915–2010", adele],
  "Edgar Benoit": ["1914–1975", cedar],
  "Joycelyn Benoit": ["1936–2009", joycelyn],
  "Ernest McNair": ["1934–2006", joycelyn],
  "Thyra Clarke Allen": ["1932–2012", thyraObituary],
  "Lorraine Clarke": ["1935–2005", obituary],
  "Raymond A. Rouzan Sr.": ["obituary 1996", anchorage],
};

import "./explorer.css";
const rouzanChildren = [
  "Raymond Rouzan II",
  "Wanda Rouzan",
  "Lanette Rouzan",
  "Rene Rouzan",
  "Kim Rouzan",
  "Raoul Rouzan",
  "Danny Rouzan",
  "Ronald Rouzan",
  "Alvin Rouzan",
  "Michael Rouzan",
];

const jeffSiblings = [
  "Abraham",
  "Lucinda",
  "Laura",
  "Sallie",
  "Orelia",
  "Eugene",
  "Edwin",
  "James",
  "Thomas",
  "Norman Williams",
];
const josephSiblings = ["Genevieve", "Thomas Clarke"];
const joycelynSiblings = ["Edgar", "Alton", "Tyrone", "Walter T."];
const mcNairChildren = ["Tonique", "Delanie", "Michelle"];

type Parents = [string, string];
const jacob: Parents = ["Jacob Clarke", "Relia Collins"];
const jeff: Parents = ["Jeff Clarke", "Adele Beards"];
const joseph: Parents = ["Joseph J. Clarke Sr.", "Thelma Lallande"];
const clothilde: Parents = ["Clothilde Clarke", "Edgar Benoit"];
const lorraine: Parents = ["Lorraine Clarke", "Raymond A. Rouzan Sr."];
const joycelynPair: Parents = ["Joycelyn Benoit", "Ernest McNair"];

// The first parent in each pair is the one whose Clarke ancestry continues.
type FamilyParents = Parents | [string];
const thyra: [string] = ["Thyra Clarke Allen"];
const ronald = "Ronald Rouzan";
const jeremy = "Jeremy Rouzan";
const lenee = "Lenee Blum";
const ronKids = [
  jeremy,
  "Nathaniel Cloud-Rouzan",
  "Chumani Cloud-Rouzan",
  "Caelen Cloud-Rouzan",
];
const jeremyKids = ["Kimani Rouzan", "Jeremy “June” Rouzan"];
const branches: [FamilyParents, string[]][] = [
  [[ronald], ronKids],
  [[jeremy, lenee], jeremyKids],
  [["Tracy Bell Joseph"], ["Imani Joseph"]],
  [jacob, [jeff[0], ...jeffSiblings]],
  [jeff, [joseph[0], clothilde[0], ...josephSiblings]],
  [joseph, [thyra[0], lorraine[0]]],
  [thyra, thyraChildren],
  [clothilde, [joycelynPair[0], ...joycelynSiblings]],
  [lorraine, rouzanChildren],
  [joycelynPair, mcNairChildren],
];
const parentsOf = new Map(
  branches.flatMap(([parents, children]) =>
    children.map((child) => [child, parents] as const),
  ),
);
export const people = [
  ...new Set([
    ...parentsOf.keys(),
    ...branches.flatMap(([pair]) => pair),
    "Tracy Bell Joseph",
    "Imani Joseph",
  ]),
].sort((a, b) => a.localeCompare(b));
const slugFor = (name: string) =>
  name.toLowerCase().replace(/[.“”]/g, "").replace(/ /g, "-");
const linkFor = (name: string) => "#tree/" + slugFor(name);

function RouzanHistory() {
  return (
    <details className="rouzan">
      <summary>Lorraine’s story and family records</summary>
      <p>
        Lorraine was born in Bay St. Louis, Mississippi, on August 14, 1935. She
        and Raymond lived in Anchorage, Alaska, before returning to New Orleans.
        Lorraine died on February 26, 2005.
      </p>
      <a href={obituary}>
        Lorraine’s obituary · The Times-Picayune, March 4, 2005
      </a>
      <small>In the March archive, search for entry 000703.</small>
      <p>
        Joycelyn thanks Lorraine and Raymond for helping organize the{" "}
        <a href="#3">cookbook</a>. She also tells how they taught her to{" "}
        <a href="#49">bake a potato in the microwave</a>.
      </p>
      <details>
        <summary>How the records connect</summary>
        <p>
          Lorraine’s obituary names her parents as Joseph J. Clarke Sr. and
          Thelma Clarke Washington. It also names her stepfather, Richard
          Washington, and her sister Thyra Allen.
        </p>
        <p>
          The{" "}
          <a href={archive + "recordchurch.htm?id=OB-4506"}>
            1909 baptism of Joseph Jefferson Clarke
          </a>{" "}
          names Jeff Clarke and Adele Beears as his parents. The cookbook calls
          their son Jeff. His middle name may explain that nickname.
        </p>
        <p>
          In <a href="#116">“Homestead” (p. 147)</a>, Joycelyn recalls Thyra and
          Lorraine while describing summer visits by the children of Jeff and
          Thelma. She calls her aunt <a href="#129">Thelma Lallande Clarke</a>.
        </p>
        <p>
          <a href={thyraObituary}>Thyra Clarke Allen’s obituary</a> also lists
          Lorraine as her sister and names the same parents. The cookbook and
          marriage record supply Thelma’s maiden name, spelled Lallande and
          Lalande respectively.
        </p>
        <p>
          Taken together, these records suggest that Joseph Jefferson was the
          younger Jeff in the cookbook and that Lorraine and Joycelyn were first
          cousins. The <a href="#31">stuffed crabs recipe</a> credits Lorraine
          Clarke Rouzan.
        </p>
      </details>
    </details>
  );
}

const records = new Map<FamilyParents, [string, string]>([
  [jacob, ["May 1, 1875", archive + "indexmarriage.htm?l=C&page=4"]],
  [jeff, ["July 18, 1906", marriages + "K-391"]],
  [joseph, ["1931", marriages + "U-42"]],
  [clothilde, ["August 20, 1935", marriages + "U-198"]],
  [lorraine, ["December 29, 1955", obituary]],
  [joycelynPair, ["November 17, 1962", joycelyn]],
]);
function RecordLink({ pair }: { pair: FamilyParents }) {
  const record = records.get(pair);
  return record ? <a href={record[1]}>Marriage record · {record[0]}</a> : null;
}
function cards(names: string[], probable = false) {
  return (
    <div className="kin-grid">
      {names.map((person) => (
        <a key={person} href={linkFor(person)}>
          <span>
            {person}
            {probable && person === joseph[0] && " (probable)"}
            {years[person] && <small>{years[person][0]}</small>}
          </span>
          <span aria-hidden="true">›</span>
        </a>
      ))}
    </div>
  );
}
export function FamilyTree({ slug }: { slug: string }) {
  const name = people.find((p) => slugFor(p) === slug) ?? ronald;
  const [query, setQuery] = useState("");
  const matches = people.filter((p) =>
    p.toLowerCase().includes(query.trim().toLowerCase()),
  );
  const [trail, setTrail] = useState<string[]>([name]);
  useEffect(() => {
    setQuery("");
    window.scrollTo(0, 0);
    setTrail((old) =>
      old[old.length - 1] === name
        ? old
        : old[old.length - 2] === name
          ? old.slice(0, -1)
          : [...old, name],
    );
  }, [name]);
  const previous = trail[trail.length - 2];
  const dates = years[name];
  const parents = parentsOf.get(name);
  const siblings =
    branches
      .find(([pair]) => pair === parents)?.[1]
      .filter((p) => p !== name) ?? [];
  const family = branches.find(([pair]) => pair.includes(name));
  const other = family?.[0].find((p) => p !== name);
  const recent = [...ronKids, lenee, ...jeremyKids].includes(name);
  const path: FamilyParents[] = [];
  for (let pair = parents; pair; pair = parentsOf.get(pair[0])) path.push(pair);
  const uncertain =
    path.includes(jeff) && (name === joseph[0] || path.includes(joseph));
  return (
    <main className="kin">
      <div className="kin-row">
        <a href="/ClarkeFamily/">← Clarke Family</a>
        <a
          href="#tree"
          onClick={() => {
            setTrail([ronald]);
            setQuery("");
            window.scrollTo(0, 0);
          }}
        >
          Start over ↺
        </a>
      </div>
      <h1>Clarke family tree</h1>
      <input
        type="search"
        placeholder="Find a family member"
        aria-label="Find a family member"
        value={query}
        onChange={(e) => setQuery(e.target.value)}
      />
      {query.trim() && (
        <div className="kin-results" onClick={() => setQuery("")}>
          {matches.length ? cards(matches) : "No matching names"}
        </div>
      )}
      {previous ? (
        <a href={linkFor(previous)}>← Back to {previous}</a>
      ) : (
        <p>Choose a name to move up or down the tree.</p>
      )}
      <div key={name}>
        <h2>
          ↑ {parents?.length === 1 ? "Parent" : "Parents"}
          {name === joseph[0] && " · probable"}
        </h2>
        {parents ? cards(parents) : <p>No parents listed yet.</p>}
        <div className="kin-focus" aria-live="polite">
          <small>Viewing</small>
          <h3>{name}</h3>
          {dates &&
            (dates[1] ? (
              <a href={dates[1]}>{dates[0]} · View record</a>
            ) : (
              <div>{dates[0]} · Family account</div>
            ))}
          <button
            onClick={() => {
              const el =
                document.querySelector<HTMLDetailsElement>(".kin-story")!;
              el.open = true;
              el.scrollIntoView({ block: "start" });
              el.querySelector("summary")?.focus({ preventScroll: true });
            }}
          >
            Story &amp; sources ↓
          </button>
        </div>
        <h2>↓ Children {family && " · " + family[1].length}</h2>
        {other && (
          <a className="kin-other" href={linkFor(other)}>
            With {other} ›
          </a>
        )}
        {family ? (
          cards(family[1], family[0] === jeff)
        ) : (
          <p>No children listed yet.</p>
        )}
        {!!siblings.length && (
          <details>
            <summary>Siblings · {siblings.length}</summary>
            {cards(siblings, parents === jeff)}
            {parents === jeff && (
              <p>Joseph’s connection to this family is probable.</p>
            )}
          </details>
        )}
        <details className="kin-story">
          <summary>Story &amp; sources for {name}</summary>
          {recent ? (
            <>
              <p>
                {ronKids.includes(name)
                  ? name + " is one of Ronald Rouzan’s four children."
                  : name === lenee
                    ? "Lenee Blum and Jeremy Rouzan have two children, Kimani and Jeremy “June” Rouzan."
                    : name +
                      " is a child of Jeremy Rouzan and Lenee Blum, and a grandchild of Ronald Rouzan."}
              </p>
              <p>
                Source · Family account. No public record is linked for this
                relationship.
              </p>
              <a href={linkFor(ronald)}>Explore Ronald’s family</a>
            </>
          ) : (
            <Story
              name={name}
              rouzan={rouzanChildren.includes(name)}
              obituary={obituary}
            />
          )}
          {(name === ronald || name === jeremy) && (
            <p>Children listed from a family account.</p>
          )}
          {family && <RecordLink pair={family[0]} />}
          {parents && (
            <div>
              Parents · {parents.join(" & ")}{" "}
              {name === joseph[0] && "(probable)"} <RecordLink pair={parents} />
            </div>
          )}
          {lorraine.includes(name) && <RouzanHistory />}
        </details>
        {!!path.length && (
          <details>
            <summary>Trace the family line</summary>
            {path.map((pair, i) => (
              <div key={pair[0]}>
                <h2>
                  {i === 0
                    ? "Parents"
                    : i === 1
                      ? "Grandparents"
                      : "Great-".repeat(i - 1) + "grandparents"}
                  {uncertain && pair === jeff && " · probable"}
                </h2>
                {cards(pair)}
              </div>
            ))}
            {uncertain && (
              <p>
                Joseph’s identification as the younger Jeff in the cookbook is
                probable.{" "}
                <a href={archive + "recordchurch.htm?id=OB-4506"}>
                  View the church record
                </a>
              </p>
            )}
          </details>
        )}
      </div>
      <details className="tree-history">
        <summary>Family history and sources</summary>
        <p>
          The family remembers Relia as Grandma Clarke. The cookbook records
          that she was enslaved as a child and lived to be 105.
        </p>
        <p>
          The main line follows the cookbook. County records sometimes spell
          Clarke as Clark and Beards as Beard. Unverified years are left blank.
        </p>
        <a href="#130">Original family tree · p. 161</a>
        <a href="#129">Names and relationships · p. 160</a>
        <p className="joseph">
          A handwritten note on the same page names{" "}
          <a href={linkFor("Tracy Bell Joseph")}>Tracy Bell Joseph</a> and her
          daughter <a href={linkFor("Imani Joseph")}>Imani Joseph</a>. It
          doesn’t specify their connection to this branch.
        </p>
        <details className="date-notes">
          <summary>Notes on the dates</summary>
          <p>
            The <a href={relia}>FamilySearch profile for Orelia Thompson</a>{" "}
            matches Jacob and Relia’s wedding date. It gives Jacob’s birth year
            as 1850 and Relia’s as 1840. Her reported age of 105 in the cookbook
            conflicts with that birth year.{" "}
            <a href={cedar}>Cedar Rest Cemetery</a> lists Orelia’s death in 1940
            (N30-07) and Lucinda’s in 1977 (N30-10b).
          </p>
          <p>
            At Cedar Rest, Jefferson is listed beside Adele (S34-04). His age
            conflicts with the birth year in{" "}
            <a href={adele}>Adele’s family profile</a>. That profile gives
            Joseph’s death as 1943. The adjacent grave (S34-05) has his exact
            birth date but lists Joseph H. Clark and 1945. Neither disputed year
            is shown.
          </p>
          <p>
            The <a href={anchorage}>Anchorage newspaper index</a> lists Raymond
            A. Rouzan Sr.’s obituary on December 7, 1996. This is the
            publication date. His exact lifespan remains unverified.
          </p>
        </details>
      </details>
      <a href="#recipes">Browse family recipes →</a>
    </main>
  );
}
