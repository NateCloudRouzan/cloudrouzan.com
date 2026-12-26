const families = [
  {
    parents: ["Jacob Clarke", "Relia Collins"],
    married: "May 1, 1875",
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
    children: ["Jeff", "Genevieve", "Thomas", "Clothilde"],
    next: "Clothilde",
  },
  {
    parents: ["Clothilde Clarke", "Edgar Benoit"],
    married: "August 20, 1935",
    children: ["Joycelyn", "Edgar", "Alton", "Tyrone", "Walter T."],
    next: "Joycelyn",
  },
  {
    parents: ["Joycelyn Benoit", "Ernest McNair"],
    married: "November 17, 1962",
    children: ["Tonique", "Delanie", "Michelle"],
  },
];

export function FamilyTree() {
  return (
    <main className="family-tree">
      <aside>
        <a href="#4">← Back to the book</a>
        <h1>Clarke family tree</h1>
        <em>Five generations</em>
        <p>
          Follow the highlighted names from Jacob and Relia to the cookbook’s
          author, Joycelyn, and her daughters.
        </p>
        <p>
          The family remembers Relia as Grandma Clarke. The cookbook records
          that she was enslaved as a child and lived to be 105.
        </p>
        <a href="#130">Original family tree · p. 161</a>
        <a href="#129">Names and relationships · p. 160</a>
        <a href="#recipes">Browse family recipes →</a>
      </aside>
      <article>
        {families.map(({ parents, married, children, next }) => (
          <section className="branch" key={married}>
            <h2>
              {parents[0]} <i>&amp;</i> {parents[1]}
            </h2>
            <div>Married {married}</div>
            <h3>Children</h3>
            <ul>
              {children.map((name) => (
                <li key={name}>
                  {name === next ? <strong>{name} ↓</strong> : name}
                </li>
              ))}
            </ul>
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
