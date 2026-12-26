import type { ReactNode } from "react";

const tree = <a href="#130">Original family tree</a>;
const thanks = <a href="#3">Joycelyn’s acknowledgments</a>;
const cedar = (
  <a href="https://www.hancockcountyhistoricalsociety.com/reference/cemetery.htm?cemetery=CED">
    Cedar Rest Cemetery register
  </a>
);
const history = (
  <a href="https://ancestors.familysearch.org/en/LRVB-FV8/joycelyn-benoit-mcnair-1936-2009">
    McNair family record
  </a>
);
const baptism = (
  <a href="https://www.hancockcountyhistoricalsociety.com/reference/recordchurch.htm?id=OB-4506">
    Our Lady of the Gulf baptismal record
  </a>
);
const names = <a href="#129">Names and relationships</a>;
const register = (
  <a href="https://www.hancockcountyhistoricalsociety.com/reference/recordmarriage.htm?id=U-42">
    1931 marriage record
  </a>
);

type Entry = [title: string, text: string, ...sources: ReactNode[]];
export const thyraObituary =
  "https://www.davismortuaryservice.com/obituaries/5967773";
export const thyraChildren = [
  "Jacquelyn Williams",
  "Monica Williams",
  "Shelia Williams",
  "Carla Williams",
  "George Williams Jr.",
  "Elaine Cordier",
  "Ronald Cordier",
  "Troy Allen Sr.",
  "Thaddeus Tally Williams Sr.",
  "Carl Williams Sr.",
];
const thyraSource = (
  <a href={thyraObituary}>Thyra’s obituary · Davis Mortuary Services</a>
);

const stories: Record<string, Entry> = {
  "Thyra Clarke Allen": [
    "Summers at BaMaw’s",
    "Thyra lived at her grandmother Adele’s house when she started school at St. Rose. Joycelyn remembers Thyra and her sister Lorraine coming back to Bay St. Louis for summer visits. Thyra also left her mark on the cookbook with a chilled shrimp mold seasoned with lemon and Tabasco.",
    <a href="#116">Homestead · page 147</a>,
    <a href="#10">Thyra’s recipe credit</a>,
    <a href="#recipe/shrimp-mold">Shrimp Mold</a>,
    thyraSource,
  ],
  "Jacob Clarke": [
    "A wedding in Hancock County",
    "The cookbook begins the tree with Jacob and Relia’s wedding on May 1, 1875. The county lists the couple in Book C, page 7. The family used another name for Jacob, too. Their daughter Lucinda’s cemetery entry identifies her father as James Jacob “Jake” Clark.",
    tree,
    <a href="https://www.hancockcountyhistoricalsociety.com/reference/indexmarriage.htm?l=C&page=4">
      Hancock County marriage index
    </a>,
    cedar,
  ],
  "Relia Collins": [
    "Grandma Clarke",
    "Joycelyn remembers Relia as Grandma Clarke and records that she was enslaved as a child. In her essay on cooking, Joycelyn wonders which of Grandma Clarke’s ways of seasoning and putting a meal together survived in her children’s kitchens.",
    <a href="#7">Our Way of Cooking</a>,
    tree,
  ],
  Lucinda: [
    "A name in the cemetery register",
    "The cookbook lists Lucinda immediately after Abraham. At Cedar Rest, entry N30-10b gives her married name as Lucinda Clark Butler. It names both of her parents and records that she lived to 104.",
    cedar,
    tree,
  ],
  Laura: [
    "The cousins at the homestead",
    "Joycelyn identifies Laura Clarke Perkins as Adele’s sister-in-law. In her account of the family home, she remembers several of Laura’s children and grandchildren staying there, including Verna Williams and Orelia Pittman, who went to St. Rose de Lima School.",
    names,
    <a href="#115">The homestead</a>,
  ],
  "Norman Williams": [
    "A familiar name at the baptism",
    "The last name in Jacob and Relia’s list of children appears again in a 1909 church register. A Norman Williams was a sponsor at Joseph Jefferson Clarke’s baptism. The register doesn’t say whether he was the same Norman.",
    tree,
    baptism,
  ],
  "Jeff Clarke": [
    "A railroad pass to New Orleans",
    "Jeff and Adele married in 1906. Joycelyn remembered that her grandfather’s railroad work gave Adele a train pass. A child could ride free, so Joycelyn often went along when Adele visited family in New Orleans.",
    <a href="#111">Joycelyn’s train rides</a>,
    <a href="https://www.hancockcountyhistoricalsociety.com/reference/recordmarriage.htm?id=K-391">
      Jefferson and Adele’s marriage
    </a>,
  ],
  "Adele Beards": [
    "Coffee in the gravy",
    "One day Joycelyn watched her grandmother BaMaw reach for the coffeepot and pour coffee straight into dinner. It puzzled her for years. Only later did she realize Adele had been darkening the gravy. The two also ironed side by side, heating their irons on the wood stove.",
    <a href="#110">My Grandmother</a>,
    <a href="#111">The secret of the gravy</a>,
    names,
  ],
  "Joseph J. Clarke Sr.": [
    "Summer visits to BaMaw",
    "Joycelyn remembered the children of Jeff and Thelma coming to stay every summer. Lorraine kept coming even when nobody else could make the trip. Lorraine’s obituary calls her father Joseph J. Clarke Sr. The baptismal name Joseph Jefferson may explain the cookbook’s Jeff.",
    <a href="#116">Summer at the homestead</a>,
    baptism,
    register,
  ],
  "Thelma Lallande": [
    "Other Mother",
    "Joycelyn spent so much time with Aunt Thelma that she called her Mother, just as Thelma’s children did. To tell her two mothers apart, she settled on Other Mother. On an early solo train trip to New Orleans, Joycelyn found Thelma and BaMaw waiting at the station.",
    names,
    <a href="#112">At the station</a>,
    register,
  ],
  Genevieve: [
    "Oyster soup, passed down",
    "Dorothy Raboteau contributed her mother Genevieve’s oyster soup. It calls for tiny Southern oysters, gently cooked in milk with butter, onions and parsley. Dorothy suggests crackers or croutons alongside.",
    <a href="#68">Dorothy’s credit to Genevieve</a>,
    <a href="#recipe/oyster-soup">Oyster Soup</a>,
  ],
  "Thomas Clarke": [
    "The uncle everyone called Paran",
    "Thomas was godfather to the oldest niece. The nickname stuck with the children who followed. Joycelyn traveled with BaMaw to his law-school graduation and later stayed with Thomas and Mary before their daughter Anne Marie was born. A likely match is attorney Thomas Phillip Clarke, named by his daughter Anne-Marie in The HistoryMakers archive.",
    names,
    <a href="#112">Graduation and a new baby</a>,
    <a href="https://www.thehistorymakers.org/biography/honorable-anne-marie-clarke">
      Anne-Marie Clarke’s oral history
    </a>,
  ],
  "Clothilde Clarke": [
    "Keeping the door open",
    "Joycelyn dedicated the cookbook to her mother, Clothilde. After BaMaw died, Clothilde carried on the tradition of welcoming whoever needed a meal or a place to stay. Her recipes include banana fritters, which the family ate with coffee in the morning.",
    <a href="#2">Dedication</a>,
    <a href="#117">The homestead tradition</a>,
    <a href="#76">Banana fritters</a>,
  ],
  "Edgar Benoit": [
    "A Bay St. Louis family",
    "Edgar Charlie Benoit married Clothilde Elmira Clark in 1935. The cookbook lists five children, beginning with Joycelyn. Cedar Rest’s entry for Edgar C. Benoit records his service as a technician fifth grade in the U.S. Army during World War II.",
    <a href="https://www.hancockcountyhistoricalsociety.com/reference/recordmarriage.htm?id=U-198">
      Marriage register
    </a>,
    cedar,
    tree,
  ],
  "Joycelyn Benoit": [
    "The taste she kept looking for",
    "Joycelyn and her husband Ernest tried one tea cake recipe after another. None tasted quite like the ones her mother and grandmother made. Joycelyn wondered if what she missed was the way things tasted to her as a child. She kept two versions in the book.",
    <a href="#94">Tea Cakes</a>,
    <a href="#6">Joycelyn’s introduction</a>,
    history,
  ],
  "Ernest McNair": [
    "Mac’s method for rice",
    "After they married, Ernest taught Joycelyn his method for rice. He used a cup and a half of water for each cup of rice, bringing it to a strong boil before covering the pot and lowering the heat. He also collected tea cake recipes from his clients.",
    <a href="#56">Rice</a>,
    <a href="#94">Tea Cakes</a>,
    history,
  ],
  Edgar: [
    "A tribute to Christopher",
    "Joycelyn thanks her brother Edgar, whom she calls Bro, for helping with the book. Edgar, Irma and Mike dedicated their contribution to Christopher, remembering his delight in good food. Their tribute opens the Chilean recipes.",
    thanks,
    <a href="#61">A Tribute to Christopher</a>,
    names,
  ],
  Alton: [
    "The eggplant that looked like fish",
    "BaMaw suggested that everyone try a small piece first. Alton insisted on a big one. The platter looked like fried fish, but one bite revealed fried eggplant. His grandmother smiled and reminded him he had asked for that helping.",
    <a href="#111">BaMaw’s kitchen</a>,
    thanks,
  ],
  "Walter T.": [
    "A trip with BaMaw",
    "Walter Thomas was three when BaMaw took him to St. Louis to visit a new grandchild. His older sister Joycelyn had been away helping their aunt. She was delighted to see them because she knew she could finally go home.",
    <a href="#112">Joycelyn remembers Walter’s visit</a>,
    tree,
  ],
  Tyrone: [
    "One of four brothers",
    "Tyrone appears between Alton and Walter T. in the family tree. In a story about the toys of her childhood, Joycelyn remembers her brothers making their own kites. She tells it as a memory of the group without naming individual kite makers.",
    tree,
    <a href="#120">Then and Now</a>,
    history,
  ],
  "Lorraine Clarke": [
    "Lo’s kitchen",
    "Joycelyn remembers Lorraine turning up at BaMaw’s house in summer even when nobody else came. Years later, when Joycelyn couldn’t get a potato to bake properly in the microwave, Lorraine and Raymond showed her how. The cookbook also preserves Lorraine’s stuffed crabs, made with lump crabmeat and a little dry sherry.",
    <a href="#116">Summers at BaMaw’s</a>,
    <a href="#49">The potato lesson</a>,
    <a href="#recipe/los-stuffed-crabs">Lo’s Stuffed Crabs</a>,
  ],
  "Raymond A. Rouzan Sr.": [
    "A layer of bacon",
    "Raymond’s variation on baked beans starts with molasses and finishes with bacon on top. He suggested adding chopped onion and bell pepper, too. He also contributed a barbecue marinade. Joycelyn thanked him and Lorraine for helping her organize the cookbook.",
    <a href="#41">Raymond’s baked beans</a>,
    <a href="#27">Barbecue marinade</a>,
    thanks,
  ],
  Michelle: [
    "Shellie’s Soul Spaghetti",
    "Michelle McNair’s family spaghetti sauce combines a jar of spaghetti sauce with ketchup and barbecue sauce. She called the dish Shellie’s Soul Spaghetti. Her mother thanked Michelle and her sisters for cheering the cookbook along.",
    <a href="#69">Michelle’s recipe credit</a>,
    <a href="#recipe/shellies-soul-spaghetti">Shellie’s Soul Spaghetti</a>,
    thanks,
  ],
  "Tracy Bell Joseph": [
    "A handwritten addition",
    "Someone added Tracy Bell Joseph and her daughter Imani beneath the typed tree. The handwriting preserves their relationship without identifying the branch they belong to.",
    tree,
  ],
  "Imani Joseph": [
    "A note below the tree",
    "The handwritten line below the family history names Imani Joseph as Tracy Bell Joseph’s daughter. The note is dated April 22, 1993, but doesn’t say what the date represents.",
    tree,
  ],
};

export function Story({
  name,
  rouzan,
  obituary,
}: {
  name: string;
  rouzan: boolean;
  obituary: string;
}) {
  let entry = stories[name];
  if (thyraChildren.includes(name)) {
    const remembered =
      name === "Thaddeus Tally Williams Sr." || name === "Carl Williams Sr.";
    entry = [
      "Thyra’s family",
      name +
        " is one of the ten children named in Thyra Clarke Allen’s obituary." +
        (remembered
          ? " The notice records that he died before his mother."
          : "") +
        " In the cookbook, Joycelyn remembers Thyra’s summers at BaMaw’s home in Bay St. Louis.",
      thyraSource,
      <a href="#tree/thyra-clarke-allen">Read Thyra’s story</a>,
      <a href="#116">The family homestead</a>,
    ];
  }
  if (rouzan) {
    const first = name.split(" ")[0];
    const school = first === "Raoul" || first === "Danny";
    entry = [
      "The Rouzan family",
      first +
        " is one of Lorraine and Raymond’s ten children. Lorraine’s obituary remembers a family that moved with Raymond’s military career and settled in Anchorage. After Lorraine retired from Humana Hospital in 1986, she and Raymond returned to New Orleans.",
      <a href={obituary}>Lorraine’s obituary · entry 000703</a>,
      <a href="#1">The inscription to Lorraine and Raymond</a>,
    ];
    if (school) {
      entry[1] +=
        " East Anchorage’s Class of 1981 directory lists Danny and Raoul Rouzan together. The directory doesn’t identify their parents, so this match is tentative.";
      entry.push(
        <a href="https://www.classcreator.com/Anchorage-AK-East-1981/class_classmates.cfm">
          East Anchorage class directory
        </a>,
      );
    }
  }
  if (name === "Tonique" || name === "Delanie")
    entry = [
      "A cookbook in the making",
      "In the opening pages, Joycelyn thanks " +
        name +
        " and her two sisters for their patience and enthusiasm while she worked on the book. The three daughters also appear together at the end of Joycelyn’s typed family tree.",
      thanks,
      tree,
    ];
  if (!entry)
    entry = [
      "In the family register",
      "Joycelyn lists " +
        name +
        " among Jacob and Relia’s eleven children. The book follows their son Jeff’s branch in more detail. No individual account for " +
        name +
        " has been verified yet.",
      tree,
      <a href="#7">The family’s cooking traditions</a>,
    ];
  const [title, text, ...sources] = entry;
  return (
    <section className="person-story">
      <h3>{title}</h3>
      <p>{text}</p>
      {name === "Thyra Clarke Allen" && (
        <p>
          Thyra was born on February 14, 1932, and lived in New Orleans for many
          years. She was married to Richard Allen Jr. When she died on May 25,
          2012, her obituary listed ten children, 31 grandchildren, 57
          great-grandchildren and one great-great-grandchild.
        </p>
      )}
      {name === "Lorraine Clarke" && (
        <p>
          Lorraine graduated from Joseph S. Clark in 1953 and married Raymond in
          1955. They raised ten children. After years in Anchorage, she retired
          from Humana Hospital in 1986 and returned with Raymond to New Orleans.
        </p>
      )}
      <div>
        {sources.map((source, i) => (
          <div key={i}>{source}</div>
        ))}
      </div>
      {[
        "Lorraine Clarke",
        "Raymond A. Rouzan Sr.",
        "Joseph J. Clarke Sr.",
        "Thelma Lallande",
      ].includes(name) && (
        <a href={obituary}>Lorraine’s obituary · entry 000703</a>
      )}
    </section>
  );
}
