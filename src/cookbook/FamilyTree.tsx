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

function Person({ name, label = name }: { name: string; label?: string }) {
  const dates = years[name];
  return (
    <span className="tree-person">
      {label}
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

const families = [
  {
    parents: ["Jacob Clarke", "Relia Collins"],
    married: "May 1, 1875",
    record: archive + "indexmarriage.htm?l=C&page=4",
    children: [
      "Abraham",
      "Lucinda",
      "Jeff",
      "Laura",
      "Sallie",
      "Orelia",
      "Eugene",
      "Edwin",
      "James",
      "Thomas",
      "Norman Williams",
    ],
    next: "Jeff",
  },
  {
    parents: ["Jeff Clarke", "Adele Beards"],
    married: "July 18, 1906",
    record: marriages + "K-391",
    children: ["Jeff", "Genevieve", "Thomas", "Clothilde"],
    next: "Clothilde",
  },
  {
    parents: ["Clothilde Clarke", "Edgar Benoit"],
    married: "August 20, 1935",
    record: marriages + "U-198",
    children: ["Joycelyn", "Edgar", "Alton", "Tyrone", "Walter T."],
    next: "Joycelyn",
  },
  {
    parents: ["Joycelyn Benoit", "Ernest McNair"],
    married: "November 17, 1962",
    children: ["Tonique", "Delanie", "Michelle"],
  },
];

function RouzanBranch() {
  return (
    <section className="rouzan">
      <h3>Rouzan branch · likely the cookbook’s Jeff</h3>
      <h2>
        <Person name="Joseph J. Clarke Sr." /> <i>&amp;</i> Thelma Lallande
      </h2>
      <a href={marriages + "U-42"}>
        1931 marriage · Joseph Clark and Thelma Lalande
      </a>
      <div className="lineage">Their daughter and her husband</div>
      <h2>
        <Person name="Lorraine Clarke" /> <i>&amp;</i>{" "}
        <Person name="Raymond A. Rouzan Sr." />
      </h2>
      <p>Married December 29, 1955</p>
      <h3>Their ten children</h3>
      <ul className="rouzan-children">
        {rouzanChildren.map((name) => (
          <li key={name}>{name}</li>
        ))}
      </ul>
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
    </section>
  );
}

export function FamilyTree() {
  return (
    <main className="family-tree">
      <aside>
        <a href="#4">← Back to the book</a>
        <h1>Clarke family tree</h1>
        <em>Five generations</em>
        <p>
          Follow Jeff’s branch to Lorraine Rouzan and Clothilde’s branch to
          Joycelyn, the cookbook’s author. The records below explain why the
          younger Jeff appears to be Joseph J. Clarke Sr.
        </p>
        <p>
          The family remembers Relia as Grandma Clarke. The cookbook records
          that she was enslaved as a child and lived to be 105.
        </p>
        <p>
          The main line follows the cookbook. County records sometimes spell
          Clarke as Clark and Beards as Beard.
        </p>
        <p>Select a year to see its source. Missing years are unverified.</p>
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
        <a href="#130">Original family tree · p. 161</a>
        <a href="#129">Names and relationships · p. 160</a>
        <a href="#recipes">Browse family recipes →</a>
      </aside>
      <article>
        {families.map(({ parents, married, children, next, record }) => (
          <section
            className={next === "Joycelyn" ? "branch benoit" : "branch"}
            key={married}
          >
            {next === "Joycelyn" && (
              <h3>Clothilde’s branch · daughter of Jeff and Adele</h3>
            )}
            <h2>
              <Person name={parents[0]} /> <i>&amp;</i>{" "}
              <Person name={parents[1]} />
            </h2>
            <div>Married {married}</div>
            {record && (
              <a href={record}>
                Hancock County marriage{" "}
                {record.includes("indexmarriage") ? "index" : "record"}
              </a>
            )}
            <h3>Children</h3>
            <ul>
              {children.map((name) => (
                <li key={name}>
                  {name === "Jeff" && next === "Clothilde" ? (
                    <strong className="jeff">
                      <Person name="Joseph J. Clarke Sr." label="Jeff ↓" />
                    </strong>
                  ) : name === next ? (
                    <strong>
                      <Person
                        name={
                          name === "Joycelyn"
                            ? "Joycelyn Benoit"
                            : name + " Clarke"
                        }
                        label={name + " ↓"}
                      />
                    </strong>
                  ) : (
                    <Person
                      name={
                        name === "Thomas" && next === "Clothilde"
                          ? "Thomas Clarke"
                          : name
                      }
                      label={name}
                    />
                  )}
                </li>
              ))}
            </ul>
            {next === "Clothilde" && <RouzanBranch />}
          </section>
        ))}
        <p className="joseph">
          A handwritten note on the same page names <b>Tracy Bell Joseph</b> and
          her daughter <b>Imani Joseph</b>. It doesn’t specify their connection
          to this branch.
        </p>
      </article>
    </main>
  );
}
