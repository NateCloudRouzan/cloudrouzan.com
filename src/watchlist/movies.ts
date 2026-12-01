import releaseFeed from "./release-feed.json";

export type Movie = {
  id: string;
  title: string;
  date?: string; // U.S. theatrical date (YYYY-MM-DD) or announced month (YYYY-MM).
  homeDate?: string;
  homeService?: string;
  streaming?: { provider: string; date: string }[];
  justwatch?: string;
  originalYear?: number;
  companies: string[];
  genres: string[];
  summary: string;
  source: string;
  video?: string;
  studioTrailer?: string;
};

const curatedMovies: Movie[] = [
  {
    id: "man-of-tomorrow",
    title: "Man of Tomorrow",
    date: "2027-07-09",
    companies: ["DC Studios", "Warner Bros."],
    genres: ["Action", "Adventure", "Sci-fi"],
    summary: "James Gunn returns for the follow-up to Superman.",
    source: "https://www.dc.com/blog/2025-09-03/superman-sequel-coming-to-theaters-in-2027",
  },
  {
    id: "ice-age-boiling-point",
    title: "Ice Age: Boiling Point",
    date: "2027-02-05",
    companies: ["20th Century Studios"],
    genres: ["Adventure", "Animation", "Comedy"],
    summary: "Manny and the herd venture into new corners of the Lost World.",
    source: "https://movies.disney.com/ice-age-boiling-point",
    video: "3fjmjX0QOIg",
  },
  {
    id: "conjuring-first-communion",
    title: "The Conjuring: First Communion",
    date: "2027-09-10",
    companies: ["New Line Cinema", "Warner Bros."],
    genres: ["Horror"],
    summary: "A prequel follows Ed and Lorraine Warren in their younger years.",
    source: "https://www.productionlist.com/production/the-conjuring-first-communion",
  },
  {
    id: "games-we-play",
    title: "Games We Play",
    date: "2026-12-04",
    homeDate: "2026-12-04",
    homeService: "Digital rental",
    companies: ["Vertical"],
    genres: ["Thriller"],
    summary: "A weekend away with her boyfriend turns into a fight for survival when his friends' annual tournament turns deadly.",
    source: "https://www.youtube.com/watch?v=jnhZsU34bX0",
    video: "jnhZsU34bX0",
  },
  {
    id: "pendulum",
    title: "Pendulum",
    date: "2027-01-01",
    companies: ["Vertical", "Protozoa Pictures"],
    genres: ["Horror", "Thriller"],
    summary: "A couple seeking healing at a New Mexico retreat grows divided over its charismatic leader.",
    source: "https://www.youtube.com/watch?v=0z9o6EP6wvw",
    video: "0z9o6EP6wvw",
  },
  {
    id: "the-gallerist",
    title: "The Gallerist",
    date: "2026-12-04",
    companies: ["Roadside Attractions"],
    genres: ["Comedy", "Thriller"],
    summary: "An ambitious Miami art dealer scrambles to pass off an accidental death as part of her opening show.",
    source: "https://roadsideattractions.com/filmography/thegallerist/",
    video: "2ZW9QDB_PHA",
  },
  {
    id: "fatherland",
    title: "Fatherland",
    homeService: "MUBI",
    companies: ["MUBI"],
    genres: ["Drama"],
    summary: "Writer Thomas Mann and his daughter Erika travel through a divided Germany during the Cold War.",
    source: "https://mubi.com/en/us/showing",
    studioTrailer: "https://mubi.com/en/films/fatherland-2026/trailer",
  },
  {
    id: "remain",
    title: "Remain",
    date: "2027-02-05",
    companies: ["Warner Bros.", "Blinding Edge Pictures"],
    genres: ["Romance", "Thriller"],
    summary: "An architect takes on a project in a coastal town and meets a woman connected to a deadly mystery.",
    source: "https://www.remainthemovie.com/",
    video: "Fso81Ypg9T4",
  },
  {
    id: "by-any-means",
    title: "By Any Means",
    homeDate: "2026-12-03",
    homeService: "Paramount+",
    companies: [],
    genres: ["Crime", "Thriller"],
    summary: "Mark Wahlberg and Yahya Abdul-Mateen II star in this historical crime thriller.",
    source: "https://www.paramountplus.com/sneak-peak/new-movies-on-paramount-this-month",
    studioTrailer: "https://www.paramountplus.com/movies/video/ALVE01M5FZ4WCJET3TQ42BMEZYM2TY/",
  },
  {
    id: "the-caged",
    title: "The Caged",
    date: "2026-12-01",
    homeDate: "2027-01-05",
    companies: ["Saban Films"],
    genres: ["Horror"],
    summary: "A family moves into an English cottage linked to the Essex witch trials and discovers something sinister inside.",
    source: "https://bloody-disgusting.com/exclusives/3975730/the-caged-trailer-exclusive/",
    video: "_YejHSGQQ8M",
  },
  {
    id: "frostbite",
    title: "Frostbite",
    homeDate: "2026-12-18",
    companies: ["Saban Films"],
    genres: ["Horror", "Thriller"],
    summary: "An avalanche traps a family in a cable car beneath the ice.",
    source: "https://www.youtube.com/watch?v=hBIsnSuozHc",
    video: "hBIsnSuozHc",
  },
  {
    id: "the-debut",
    title: "The Debut",
    date: "2026-12-11",
    companies: ["A24"],
    genres: ["Comedy", "Musical"],
    summary: "A small part in a community theater production brings out a housewife’s fiercely competitive side.",
    source: "https://a24films.com/films/the-debut",
    video: "lF9n06SMDPU",
  },
  {
    id: "avengers-doomsday",
    title: "Avengers: Doomsday",
    date: "2026-12-18",
    companies: ["Marvel Studios", "Disney"],
    genres: ["Action", "Sci-fi"],
    summary: "Heroes from across the Marvel universe face Doctor Doom.",
    source: "https://www.youtube.com/watch?v=irVNGjRFZGk",
    video: "irVNGjRFZGk",
  },
  {
    id: "dune-part-three",
    title: "Dune: Part Three",
    date: "2026-12-18",
    companies: ["Warner Bros.", "Legendary"],
    genres: ["Adventure", "Sci-fi"],
    summary: "Paul Atreides faces the consequences of his rise to power in the final chapter of Denis Villeneuve’s trilogy.",
    source: "https://www.dunemovie.com/trailer/",
    video: "NdvqHc56lE0",
  },
  {
    id: "angry-birds-movie-3",
    title: "The Angry Birds Movie 3",
    date: "2026-12-23",
    companies: ["Paramount", "Rovio"],
    genres: ["Animation", "Comedy"],
    summary: "Red faces the challenges of fatherhood while trying to save the world.",
    source: "https://www.paramount.com/movies/the-angry-birds-movie-3",
    video: "a9DB_aUMzME",
  },
  {
    id: "artificial",
    title: "Artificial",
    date: "2026-12-25",
    companies: ["NEON"],
    genres: ["Drama"],
    summary: "Luca Guadagnino dramatizes the race to shape the future of artificial intelligence.",
    source: "https://www.neonrated.com/film/artificial",
    studioTrailer: "https://www.neonrated.com/film/artificial",
  },
  {
    id: "werwulf",
    title: "Werwulf",
    date: "2026-12-25",
    companies: ["Focus Features"],
    genres: ["Horror"],
    summary: "Robert Eggers brings werewolf folklore to medieval England.",
    source: "https://www.focusfeatures.com/werwulf",
    video: "cmjpadVj-Vk",
  },
  {
    id: "river",
    title: "River",
    date: "2027-01-15",
    companies: ["Universal Pictures", "Blumhouse", "Atomic Monster", "Independent Film Company", "Spooky Pictures", "Shudder"],
    genres: ["Horror", "Thriller"],
    summary: "Three siblings return home to scatter their father’s ashes and encounter a masked stranger.",
    source: "https://www.universalpictures.com/movies/river/",
    video: "ox8lEnsxDag",
  },
  {
    id: "slayground",
    title: "Slayground",
    date: "2027-01-29",
    companies: ["A24"],
    genres: ["Horror", "Thriller"],
    summary: "A scare actor wakes up inside a haunted attraction with no memory of what happened to his coworkers.",
    source: "https://a24films.com/films/slayground",
    studioTrailer: "https://a24films.com/films/slayground",
  },
  {
    id: "exorcist-martyrs",
    title: "The Exorcist: Martyrs",
    date: "2027-03-12",
    companies: ["Universal Pictures", "Blumhouse"],
    genres: ["Horror"],
    summary: "Mike Flanagan directs Scarlett Johansson in a new chapter of The Exorcist.",
    source: "https://www.universalpictures.com/movies/the-exorcist-martyrs/",
  },
  {
    id: "how-to-train-your-dragon-2",
    title: "How to Train Your Dragon 2",
    date: "2027-06-11",
    companies: ["Universal Pictures", "DreamWorks"],
    genres: ["Adventure", "Fantasy"],
    summary: "The follow-up to the live-action How to Train Your Dragon.",
    source: "https://www.universalpictures.com/movies/",
  },
  {
    id: "above-the-below",
    title: "Above the Below",
    date: "2026-12-04",
    companies: ["Lionsgate"],
    genres: ["Sci-fi", "Thriller"],
    summary: "Three astronauts return to Earth off course and find themselves stranded beneath the ocean.",
    source: "https://www.lionsgate.com/",
    studioTrailer: "https://www.lionsgate.com/movies",
  },
  {
    id: "violent-night-2",
    title: "Violent Night 2",
    date: "2026-12-04",
    companies: ["Universal Pictures", "87North"],
    genres: ["Action", "Comedy"],
    summary: "David Harbour returns as Santa Claus in the Christmas action sequel.",
    source: "https://www.universalpictures.com/movies/violent-night-2/",
    studioTrailer: "https://www.universalpictures.com/movies/violent-night-2/",
  },
  {
    id: "children-of-blood-and-bone",
    title: "Children of Blood and Bone",
    date: "2027-01-15",
    companies: ["Paramount"],
    genres: ["Adventure", "Fantasy"],
    summary: "A young warrior fights to restore magic to Orïsha in Gina Prince-Bythewood’s adaptation.",
    source: "https://www.paramount.com/movies/children-of-blood-and-bone",
    video: "HnWvg90lQt8",
  },
  {
    id: "karoshi",
    title: "Karōshi",
    date: "2027-02-05",
    companies: ["Lionsgate", "87Eleven Entertainment", "True North"],
    genres: ["Action", "Thriller"],
    summary: "A new recruit infiltrates a powerful corporation and discovers the violence behind its polished image.",
    source: "https://www.karoshi.movie/",
    video: "jQHoAsDcjVU",
  },
  {
    id: "day-drinker",
    title: "Day Drinker",
    date: "2027-03-26",
    companies: ["Lionsgate"],
    genres: ["Thriller"],
    summary: "A yacht bartender and a guest are drawn into a criminal underworld.",
    source: "https://www.lionsgate.com/",
    studioTrailer: "https://www.lionsgate.com/movies",
  },
  {
    id: "play-house",
    title: "Play House",
    date: "2027-04-02",
    companies: ["Focus Features", "Blumhouse", "Atomic Monster", "Chroma", "Divide/Conquer"],
    genres: ["Horror"],
    summary: "A home renovation uncovers old VHS tapes of a children’s show that starts intruding on real life.",
    source: "https://www.focusfeatures.com/play-house",
  },
  {
    id: "monitor",
    title: "Monitor",
    date: "2027-04-16",
    companies: ["Searchlight Pictures"],
    genres: ["Horror"],
    summary: "Internet content moderators inadvertently unleash a presence through their screens.",
    source: "https://press.searchlightpictures.com/",
  },
  {
    id: "anything-but-ghosts",
    title: "Anything But Ghosts",
    date: "2027-05-07",
    companies: ["Focus Features", "Blumhouse", "Spooky Pictures", "Divide/Conquer"],
    genres: ["Horror"],
    summary: "A group of aspiring paranormal investigators find more than they bargained for.",
    source: "https://www.focusfeatures.com/article/focus-features-sets-may-7-2027-theatrical-release-for-curry-barker-s-anything-but-ghosts",
  },
  {
    id: "spider-verse-beyond",
    title: "Spider-Man: Beyond the Spider-Verse",
    date: "2027-06-18",
    companies: ["Sony Pictures", "Sony Pictures Animation"],
    genres: ["Action", "Adventure", "Animation"],
    summary: "Miles Morales searches for a way home and races to protect his family.",
    source: "https://www.sonypicturesanimation.com/index.php/projects/films/spider-man-beyond-spider-verse",
  },
  {
    id: "a-quiet-place-part-iii",
    title: "A Quiet Place Part III",
    date: "2027-07",
    companies: ["Paramount"],
    genres: ["Horror", "Sci-fi"],
    summary: "John Krasinski returns to direct the third numbered film in the A Quiet Place series.",
    source: "https://ir.paramount.com/static-files/af510edc-00d2-44ca-8e8c-b73466e99694",
  },
  {
    id: "mummy-book-of-the-dead",
    title: "The Mummy: Book of the Dead",
    date: "2027-10-15",
    companies: ["Universal Pictures"],
    genres: ["Adventure", "Fantasy"],
    summary: "A new entry in Universal’s The Mummy franchise.",
    source: "https://www.universalpictures.com/movies/the-mummy-book-of-the-dead/",
  },
  {
    id: "clarissa",
    title: "Clarissa",
    companies: ["NEON"],
    genres: ["Drama"],
    summary: "A party in Lagos brings the past back into focus in this adaptation of Mrs. Dalloway.",
    source: "https://www.neonrated.com/film/clarissa",
  },
];

const titleKey = (title: string) => title.normalize("NFKD").toLowerCase().replace(/[^a-z0-9]/g, "");
const merged = new Map(curatedMovies.map((movie) => [movie.id, movie]));
const universal: Movie[] = releaseFeed.universal;
const streaming: Movie[] = releaseFeed.justwatch;

for (const movie of universal) {
  const existing = [...merged.values()].find((candidate) =>
    candidate.companies.includes("Universal Pictures") && titleKey(candidate.title) === titleKey(movie.title));
  if (existing) {
    merged.set(existing.id, { ...existing, date: movie.date, video: movie.video ?? existing.video });
  } else {
    merged.set(movie.id, movie);
  }
}

for (const movie of streaming) {
  const matches = [...merged.values()].filter((candidate) => {
    const candidateYear = candidate.originalYear
      ?? Number(candidate.date?.slice(0, 4) ?? candidate.homeDate?.slice(0, 4));
    return titleKey(candidate.title) === titleKey(movie.title) && candidateYear === movie.originalYear;
  });
  const existing = matches.length === 1 ? matches[0] : undefined;
  if (existing) {
    merged.set(existing.id, {
      ...existing,
      originalYear: movie.originalYear,
      streaming: movie.streaming,
      justwatch: movie.source,
    });
  } else {
    merged.set(movie.id, { ...movie, justwatch: movie.source });
  }
}

export const movies = [...merged.values()];
