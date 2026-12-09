// Source: https://ingoodtaste.com/pages/2026-wine-advent-experience
// Classic Mixed door labels and linked tasting pages, verified against the printed card.
export const calendarWineNames: Readonly<Partial<Record<number, string>>> = {
  1: "Balance of Powers Gruner Veltliner",
  2: "Fortune Favors Red Wine",
  3: "Andiamo Pinot Grigio",
  4: "Stealing Thunder Cabernet Sauvignon",
  5: "La Pluma Sauvignon Blanc",
  6: "Wild Child Spicy Rosé",
  7: "Blue Duck Syrah",
  8: "Eighteen Miles Zinfandel",
  9: "Wild Child Rosé",
  10: "Cascade Merlot",
  11: "Stealing Thunder Chardonnay",
  12: "Mr B Pinot Noir",
  13: "Balance of Powers Cesanese",
  14: "La Pluma Sparkling Brut Rosé",
  15: "Wild Child Chenin Blanc",
  16: "Sassoferrato Barbera",
  17: "Brown Kiwi Sauvignon Blanc",
  18: "Fortune Favors Merlot",
  19: "La Pluma Sparkling Brut",
  20: "Wild Child Valdiguié",
  21: "La Pluma Riesling",
  22: "Andiamo Sangiovese",
  23: "Mr B Albariño",
  24: "Cascade Cabernet Sauvignon",
};

// Full-size listings matched to the 2026 Winter Big Bottles catalog.
const bottlePaths: Readonly<Partial<Record<number, string>>> = {
  1: "balance-of-powers-gruner-veltliner-750ml",
  2: "balance-of-powers-gruner-veltliner-750ml-copy",
  3: "andiamo-pinot-grigio-750ml",
  4: "stealing-thunder-cabernet-sauvignon-2023-north-coast-750ml",
  5: "sauvignon-blanc-750ml",
  6: "spicy-rosz-750ml",
  7: "wild-child-spicy-rose-750ml-copy",
  8: "blue-duck-syrah-hawkes-bay-750ml-copy",
  9: "wild-child-rose-wine-2024-california-750ml",
  10: "eighteen-miles-zinfandel-dry-creek-valley-750ml-copy",
  11: "stealing-thunder-chardonnay-2023-russian-river-valley-750ml",
  12: "mr-b-pinot-noir-2023-central-coast-750ml",
  13: "cascade-merlot-750ml-copy",
  14: "sparkling-rosz-750ml",
  15: "wild-child-chenin-blanc-750ml",
  16: "sassoferrato-barbera-750ml",
  17: "brown-kiwi-sauvignon-blanc-750ml",
  18: "merlot-750ml",
  19: "sparkling-brut-750ml",
  20: "wild-child-valdiguie-750ml",
  21: "la-pluma-riesling-germany-750ml",
  22: "wild-child-mourvedre-copy",
  23: "mr-b-albarino-750ml",
  24: "cascade-cabernet-sauvignon-750ml",
};

export function calendarBottleLink(day: number): string {
  const path = bottlePaths[day];
  return path ? `https://ingoodtaste.com/products/${path}` : "";
}
