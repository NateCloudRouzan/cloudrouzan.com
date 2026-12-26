import { Story, thyraChildren, thyraObituary } from "./stories";
import { useEffect, useRef, useState } from "react";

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

const years: Record<string, [string, string]> = {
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

function Person({ name }: { name: string }) {
  const dates = years[name];
  return (
    <span className="tree-person">
      <a className="trace-name" href={linkFor(name)}>
        {name}
      </a>
      {dates && (
        <a href={dates[1]} aria-label={name + ", " + dates[0] + ", source"}>
          {dates[0]}
        </a>
      )}
    </span>
  );
}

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
const branches: [FamilyParents, string[]][] = [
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
  name.toLowerCase().replace(/\./g, "").replace(/ /g, "-");
const linkFor = (name: string) => "#tree/" + slugFor(name);

function Lineage({ name }: { name: string }) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [showLine, setShowLine] = useState(false);
  const family = branches.find(([pair]) => pair.includes(name));
  const dates = years[name];
  const path: FamilyParents[] = [];
  for (let pair = parentsOf.get(name); pair; pair = parentsOf.get(pair[0]))
    path.push(pair);
  const probable =
    path.includes(jeff) && (name === joseph[0] || path.includes(joseph));
  const close = () => location.replace("#tree");
  useEffect(() => {
    const el = dialog.current!;
    el.showModal();
    return () => el.close();
  }, []);
  return (
    <dialog
      className="lineage"
      ref={dialog}
      aria-labelledby="lineage-title"
      onCancel={(event) => {
        event.preventDefault();
        close();
      }}
    >
      <div className="lineage-head">
        <span>Clarke family stories</span>
        <button onClick={close}>Close ×</button>
      </div>
      <h2 id="lineage-title">{name}</h2>
      {dates && (
        <a className="story-date" href={dates[1]}>
          {dates[0]} · View record
        </a>
      )}
      <div className="profile-switch">
        <button aria-pressed={!showLine} onClick={() => setShowLine(false)}>
          Story
        </button>
        <button aria-pressed={showLine} onClick={() => setShowLine(true)}>
          Family line
        </button>
      </div>
      {!showLine ? (
        <Story
          name={name}
          rouzan={rouzanChildren.includes(name)}
          obituary={obituary}
        />
      ) : (
        <>
          <ol>
            {path.map(([parent, partner], i) => (
              <li key={parent}>
                <span>
                  {!partner
                    ? "Mother"
                    : [
                        "Parents",
                        "Grandparents",
                        "Great-grandparents",
                        "Great-great-grandparents",
                      ][i]}
                  {probable && path[i] === jeff && " · probable"}
                </span>
                <div>
                  <strong>
                    <a href={linkFor(parent)}>{parent}</a>
                  </strong>{" "}
                  {partner && (
                    <>
                      <i>&amp;</i> <a href={linkFor(partner)}>{partner}</a>
                    </>
                  )}
                </div>
              </li>
            ))}
          </ol>
          {probable && (
            <p className="lineage-note">
              The records suggest that Joseph J. Clarke Sr. was the younger Jeff
              in the cookbook. This link to Jeff and Adele is probable.
            </p>
          )}
          {family && (
            <section className="profile-family">
              {family[0].length === 2 && <h3>Married to</h3>}
              {family[0]
                .filter((person) => person !== name)
                .map((person) => (
                  <a key={person} href={linkFor(person)}>
                    {person}
                  </a>
                ))}
              <h3>Children in this tree</h3>
              {family[1].map((child) => (
                <a key={child} href={linkFor(child)}>
                  {child}
                </a>
              ))}
            </section>
          )}
          {name === "Imani Joseph" && (
            <p>
              Mother ·{" "}
              <a href={linkFor("Tracy Bell Joseph")}>Tracy Bell Joseph</a>
            </p>
          )}
          {name === "Tracy Bell Joseph" && (
            <p>
              Daughter · <a href={linkFor("Imani Joseph")}>Imani Joseph</a>
            </p>
          )}
        </>
      )}
      <label>
        Explore another person
        <select
          value={name}
          onChange={(e) => location.replace(linkFor(e.target.value))}
        >
          {people.map((person) => (
            <option key={person}>{person}</option>
          ))}
        </select>
      </label>
    </dialog>
  );
}

function Couple({
  names,
  married,
  record,
}: {
  names: [string, string];
  married: string;
  record?: string;
}) {
  const date = "Married " + married;
  return (
    <div className="couple">
      <div className="pair">
        <Person name={names[0]} />
        <i aria-hidden="true">&amp;</i>
        <Person name={names[1]} />
      </div>
      <div className="marriage">
        {record ? <a href={record}>{date}</a> : date}
      </div>
    </div>
  );
}

function Children({ title, names }: { title: string; names: string[] }) {
  return (
    <div className="children">
      <h3>{title}</h3>
      <ul>
        {names.map((name) => (
          <li key={name}>
            <Person name={name} />
          </li>
        ))}
      </ul>
    </div>
  );
}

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

const generations = [
  {
    title: "Jacob & Relia",
    content: (
      <Couple
        names={jacob}
        married="May 1, 1875"
        record={archive + "indexmarriage.htm?l=C&page=4"}
      />
    ),
  },
  {
    title: "Jeff & his siblings",
    content: (
      <>
        <h3>Son of Jacob and Relia</h3>
        <Couple
          names={jeff}
          married="July 18, 1906"
          record={marriages + "K-391"}
        />
        <Children title="Jeff’s siblings" names={jeffSiblings} />
      </>
    ),
  },
  {
    title: "Jeff & Adele’s children",
    content: (
      <>
        <h3>Rouzan branch · likely the younger Jeff</h3>
        <Couple names={joseph} married="1931" record={marriages + "U-42"} />
        <h3>Benoit branch · Clothilde</h3>
        <Couple
          names={clothilde}
          married="August 20, 1935"
          record={marriages + "U-198"}
        />
        <Children
          title="Joseph and Clothilde’s siblings"
          names={josephSiblings}
        />
      </>
    ),
  },
  {
    title: "Thyra, Lorraine & Joycelyn",
    content: (
      <>
        <h3>Daughters of Joseph and Thelma</h3>
        <div className="thyra-profile">
          <Person name={thyra[0]} />
        </div>
        <Couple
          names={lorraine}
          married="December 29, 1955"
          record={obituary}
        />
        <RouzanHistory />
        <h3>Daughter of Clothilde and Edgar</h3>
        <Couple
          names={joycelynPair}
          married="November 17, 1962"
          record={joycelyn}
        />
        <Children title="Joycelyn’s siblings" names={joycelynSiblings} />
      </>
    ),
  },
  {
    title: "Children of Thyra, Lorraine & Joycelyn",
    content: (
      <>
        <Children title="Thyra’s children" names={thyraChildren} />
        <Children
          title="Lorraine and Raymond’s children"
          names={rouzanChildren}
        />
        <Children
          title="Joycelyn and Ernest’s children"
          names={mcNairChildren}
        />
      </>
    ),
  },
];

export function FamilyTree({ slug }: { slug: string }) {
  const selected = people.find((person) => slugFor(person) === slug);
  const [expanded, setExpanded] = useState(() =>
    generations.map((_, i) => i < 2),
  );
  return (
    <main className="family-tree">
      <aside>
        <a href="/ClarkeFamily/">← Clarke Family</a>
        <h1>Clarke family tree</h1>
        <p>
          Select a name for family stories, recipes and ancestry. Select a date
          to see its source.
        </p>
        <label className="trace-picker">
          Find a family member
          <select
            value=""
            onChange={(e) => (location.hash = linkFor(e.target.value))}
          >
            <option disabled value="">
              Choose a name…
            </option>
            {people.map((person) => (
              <option key={person}>{person}</option>
            ))}
          </select>
        </label>
        <details className="tree-history">
          <summary>Family history and sources</summary>
          <p>
            The family remembers Relia as Grandma Clarke. The cookbook records
            that she was enslaved as a child and lived to be 105.
          </p>
          <p>
            The main line follows the cookbook. County records sometimes spell
            Clarke as Clark and Beards as Beard. Unverified years are left
            blank.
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
              matches Jacob and Relia’s wedding date. It gives Jacob’s birth
              year as 1850 and Relia’s as 1840. Her reported age of 105 in the
              cookbook conflicts with that birth year.{" "}
              <a href={cedar}>Cedar Rest Cemetery</a> lists Orelia’s death in
              1940 (N30-07) and Lucinda’s in 1977 (N30-10b).
            </p>
            <p>
              At Cedar Rest, Jefferson is listed beside Adele (S34-04). His age
              conflicts with the birth year in{" "}
              <a href={adele}>Adele’s family profile</a>. That profile gives
              Joseph’s death as 1943. The adjacent grave (S34-05) has his exact
              birth date but lists Joseph H. Clark and 1945. Neither disputed
              year is shown.
            </p>
            <p>
              The <a href={anchorage}>Anchorage newspaper index</a> lists
              Raymond A. Rouzan Sr.’s obituary on December 7, 1996. This is the
              publication date. His exact lifespan remains unverified.
            </p>
          </details>
        </details>
        <a href="#recipes">Browse family recipes →</a>
      </aside>
      <article aria-label="Five generations">
        <div className="tree-actions">
          <button
            disabled={expanded.every(Boolean)}
            onClick={() => setExpanded(generations.map(() => true))}
          >
            Expand all
          </button>
          <button
            disabled={!expanded.some(Boolean)}
            onClick={() => setExpanded(generations.map(() => false))}
          >
            Collapse all
          </button>
        </div>
        {generations.map(({ title, content }, i) => (
          <section className="generation" key={title}>
            <h2>
              <button
                aria-expanded={expanded[i]}
                aria-controls={"generation-" + i}
                onClick={() =>
                  setExpanded((current) =>
                    current.map((open, index) => (index === i ? !open : open)),
                  )
                }
              >
                <span className="generation-number">Generation {i + 1}</span>
                <span>{title}</span>
                <span aria-hidden="true" className="toggle-mark">
                  {expanded[i] ? "−" : "+"}
                </span>
              </button>
            </h2>
            <div
              className="generation-body"
              id={"generation-" + i}
              hidden={!expanded[i]}
            >
              {content}
            </div>
          </section>
        ))}
      </article>
      {selected && <Lineage key={selected} name={selected} />}
    </main>
  );
}
