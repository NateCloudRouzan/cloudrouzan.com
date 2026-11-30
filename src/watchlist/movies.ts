export type Movie = {
  id: string;
  title: string;
  date: string;
  homeDate?: string;
  companies: string[];
  genres: string[];
  summary: string;
  source: string;
  video?: string;
  studioTrailer?: string;
};

export const movies: Movie[] = [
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
    companies: ["Universal Pictures", "Blumhouse"],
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
];
