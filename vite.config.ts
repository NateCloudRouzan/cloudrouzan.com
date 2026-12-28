import { defineConfig } from "vite";
import { personalEditor } from "./scripts/personal-editor";
import react from "@vitejs/plugin-react";
import { readFile } from "node:fs/promises";

const workoutData = new URL("./src/outwork-nate/workouts.json", import.meta.url);


export default defineConfig({
  plugins: [
    react(),
    personalEditor(),
    {
      name: "outwork-calorie-feed",
      async generateBundle() {
        const days = JSON.parse(await readFile(workoutData, "utf8")) as Record<
          string,
          {
            activeCalories: number | null;
            averageHeartRate: number | null;
            duration: number;
            workoutCount?: number;
            heartRateMinutes?: number;
          }
        >;
        this.emitFile({
          type: "asset",
          fileName: "OutworkNate/active-calories.json",
          source: JSON.stringify(
            Object.fromEntries(Object.entries(days).map(([date, day]) => [date, day.activeCalories])),
          ),
        });
        this.emitFile({
          type: "asset",
          fileName: "OutworkNate/comparison-days.json",
          source: JSON.stringify(Object.fromEntries(
            Object.entries(days).map(([date, day]) => [date, {
              activeCalories: day.activeCalories,
              averageHeartRate: day.averageHeartRate,
              duration: day.duration,
              workoutCount: day.workoutCount,
              heartRateMinutes: day.heartRateMinutes,
            }]),
          )),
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
        personal: "Personal/index.html",
        bucket: "Personal/BucketList/index.html",
        resolutions: "Personal/2027/index.html",
        travel: "Personal/Travel/index.html",
        main: "index.html",
        barbuddy: "BarBuddy/index.html",
        wineAdvent: "WineAdvent/index.html",
        family: "ClarkeFamily/index.html",
        familyRecipes: "ClarkeFamily/Recipes/index.html",
        familyStories: "ClarkeFamily/Stories/index.html",
        familyRemedies: "ClarkeFamily/Remedies/index.html",
        familyTree: "ClarkeFamily/Tree/index.html",
        cookbook: "Cookbook/index.html",
        watchlist: "Watchlist/index.html",
        chumani: "chumani/index.html",
        everest: "Everest/index.html",
        outwrk: "Outwrk/index.html",
        outworkNate: "OutworkNate/index.html",
      },
    },
  },
});
