// These small brand marks come from the companies' official site icons.
const studioIcons: Record<string, string> = {
  A24: "a24",
  Blumhouse: "blumhouse",
  Disney: "disney",
  DreamWorks: "dreamworks",
  "Focus Features": "focus",
  Legendary: "legendary",
  Lionsgate: "lionsgate",
  NEON: "neon",
  "Saban Films": "saban",
  "Searchlight Pictures": "searchlight",
  Shudder: "shudder",
  "Sony Pictures": "sony",
  "Universal Pictures": "universal",
  "Warner Bros.": "warner",
};

export function StudioName({ name }: { name: string }) {
  const icon = studioIcons[name];
  return <span className="studio-name">
    {icon && <img src={`/images/watchlist-studios/${icon}.png`} alt="" width={20} height={20} />}
    {name}
  </span>;
}
