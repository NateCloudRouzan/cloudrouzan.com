// These small brand marks come from the companies' official site icons.
const studioIcons: Record<string, string> = {
  "20th Century Studios": "20th-century",
  A24: "a24",
  Blumhouse: "blumhouse",
  Disney: "disney",
  DreamWorks: "dreamworks",
  "Focus Features": "focus",
  Legendary: "legendary",
  Lionsgate: "lionsgate",
  MUBI: "mubi",
  NEON: "neon",
  "Roadside Attractions": "roadside",
  "Saban Films": "saban",
  "Searchlight Pictures": "searchlight",
  Shudder: "shudder",
  "Sony Pictures": "sony",
  "Universal Pictures": "universal",
  Vertical: "vertical",
  "Warner Bros.": "warner",
};

export function StudioName({ name }: { name: string }) {
  const icon = studioIcons[name];
  return <span className="studio-name">
    {icon && <img src={`/images/watchlist-studios/${icon}.png`} alt="" width={20} height={20} />}
    {name}
  </span>;
}
