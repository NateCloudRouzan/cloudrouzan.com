import { useState } from "react";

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
  "Lorraine Clarke": ["1935–2005", obituary],
  "Raymond A. Rouzan Sr.": ["obituary 1996", anchorage],
};

function Person({ name }: { name: string }) {
  const dates = years[name];
  return (
    <span className="tree-person">
      <span>{name}</span>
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
          <a href="https://www.davismortuaryservice.com/obituaries/5967773">
            Thyra Clarke Allen’s obituary
          </a>{" "}
          also lists Lorraine as her sister and names the same parents. The
          cookbook and marriage record supply Thelma’s maiden name, spelled
          Lallande and Lalande respectively.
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
        names={["Jacob Clarke", "Relia Collins"]}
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
          names={["Jeff Clarke", "Adele Beards"]}
          married="July 18, 1906"
          record={marriages + "K-391"}
        />
        <Children
          title="Jeff’s siblings"
          names={[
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
          ]}
        />
      </>
    ),
  },
  {
    title: "Jeff & Adele’s children",
    content: (
      <>
        <h3>Rouzan branch · likely the younger Jeff</h3>
        <Couple
          names={["Joseph J. Clarke Sr.", "Thelma Lallande"]}
          married="1931"
          record={marriages + "U-42"}
        />
        <h3>Benoit branch · Clothilde</h3>
        <Couple
          names={["Clothilde Clarke", "Edgar Benoit"]}
          married="August 20, 1935"
          record={marriages + "U-198"}
        />
        <Children
          title="Joseph and Clothilde’s siblings"
          names={["Genevieve", "Thomas Clarke"]}
        />
      </>
    ),
  },
  {
    title: "Lorraine & Joycelyn",
    content: (
      <>
        <h3>Daughter of Joseph and Thelma</h3>
        <Couple
          names={["Lorraine Clarke", "Raymond A. Rouzan Sr."]}
          married="December 29, 1955"
          record={obituary}
        />
        <RouzanHistory />
        <h3>Daughter of Clothilde and Edgar</h3>
        <Couple
          names={["Joycelyn Benoit", "Ernest McNair"]}
          married="November 17, 1962"
          record={joycelyn}
        />
        <Children
          title="Joycelyn’s siblings"
          names={["Edgar", "Alton", "Tyrone", "Walter T."]}
        />
      </>
    ),
  },
  {
    title: "Rouzan & McNair children",
    content: (
      <>
        <Children
          title="Lorraine and Raymond’s children"
          names={rouzanChildren}
        />
        <Children
          title="Joycelyn and Ernest’s children"
          names={["Tonique", "Delanie", "Michelle"]}
        />
      </>
    ),
  },
];

export function FamilyTree() {
  const [expanded, setExpanded] = useState(() =>
    generations.map((_, i) => i < 2),
  );
  return (
    <main className="family-tree">
      <aside>
        <a href="#4">← Back to the book</a>
        <h1>Clarke family tree</h1>
        <p>
          Explore five generations, from Jacob and Relia to the Rouzan and
          McNair families. Select a date to see its source.
        </p>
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
            A handwritten note on the same page names <b>Tracy Bell Joseph</b>{" "}
            and her daughter <b>Imani Joseph</b>. It doesn’t specify their
            connection to this branch.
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
    </main>
  );
}
