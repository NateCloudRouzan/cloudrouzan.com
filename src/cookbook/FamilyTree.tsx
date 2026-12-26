const archive = "https://www.hancockcountyhistoricalsociety.com/reference/";
const marriages = archive + "recordmarriage.htm?id=";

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
        Joseph J. Clarke Sr. <i>&amp;</i> Thelma Lallande
      </h2>
      <a href={marriages + "U-42"}>
        1931 marriage · Joseph Clark and Thelma Lalande
      </a>
      <div className="lineage">Their daughter and her husband</div>
      <h2>
        Lorraine Clarke <i>&amp;</i> Raymond A. Rouzan Sr.
      </h2>
      <p>Married December 29, 1955 · Ten children</p>
      <p>
        Lorraine was born in Bay St. Louis, Mississippi, on August 14, 1935. She
        and Raymond lived in Anchorage, Alaska, before returning to New Orleans.
        Lorraine died on February 26, 2005.
      </p>
      <a href="https://web.archive.org/web/20190817183337id_/http://files.usgwarchives.net/la/orleans/obits/2005/2005-03.txt#:~:text=Lorraine%20Clarke%20Rouzan">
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
              {parents[0]} <i>&amp;</i> {parents[1]}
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
                    <strong className="jeff">Jeff ↓</strong>
                  ) : name === next ? (
                    <strong>{name} ↓</strong>
                  ) : (
                    name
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
