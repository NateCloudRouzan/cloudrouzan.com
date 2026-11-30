import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { readFile } from "node:fs/promises";

const workoutData = new URL("./src/outwork-nate/workouts.json", import.meta.url);


export default defineConfig({
  plugins: [
    react(),
    {
      name: "outwork-calorie-feed",
      async generateBundle() {
        const days = JSON.parse(await readFile(workoutData, "utf8")) as Record<
          string,
          { activeCalories: number | null }
        >;
        this.emitFile({
          type: "asset",
          fileName: "OutworkNate/active-calories.json",
          source: JSON.stringify(
            Object.fromEntries(Object.entries(days).map(([date, day]) => [date, day.activeCalories])),
          ),
        });
      },
    },
  ],
  build: {
    rollupOptions: {
      output: {
        manualChunks: {
          "barbuddy-recipes-a": ["src/barbuddy/data/recipes-a.json"],
          "barbuddy-recipes-b": ["src/barbuddy/data/recipes-b.json"],
        },
      },
      input: {
        main: "index.html",
        barbuddy: "BarBuddy/index.html",
        wineAdvent: "WineAdvent/index.html",
        watchlist: "Watchlist/index.html",
        chumani: "chumani/index.html",
        everest: "Everest/index.html",
        outworkNate: "OutworkNate/index.html",
      },
    },
  },
});
