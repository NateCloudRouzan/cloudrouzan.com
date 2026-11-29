export type Kind = "Movie" | "TV show";
export type Plan = "Streaming" | "Theaters";

export type Release = {
  title: string;
  kind: Kind;
  date: string;
  venue: string;
  trailer: string;
  summary: string;
};

export const releases: Release[] = [
  {
    title: "Avengers: Doomsday",
    kind: "Movie",
    date: "2026-12-18",
    venue: "Theaters",
    trailer: "irVNGjRFZGk",
    summary: "Heroes from across the Marvel universe face Doctor Doom.",
  },
  {
    title: "Pride and Prejudice",
    kind: "TV show",
    date: "2026-12-03",
    venue: "Netflix",
    trailer: "KuRYRhP6kag",
    summary: "Emma Corrin and Jack Lowden play Elizabeth Bennet and Mr. Darcy in a six-part Jane Austen adaptation.",
  },
  {
    title: "Frisco King",
    kind: "TV show",
    date: "2026-12-18",
    venue: "Paramount+",
    trailer: "wAFHBHXUzWE",
    summary: "Samuel L. Jackson takes Russell Lee Washington Jr. to Texas in this Tulsa King spinoff.",
  },
];
