import dailySummaries from "./workouts.json";

export type WorkoutSummary = {
  averageHeartRate: number | null;
  activeCalories: number | null;
  duration: number;
  workoutTypes?: number[];
};

// Add only the daily workout summaries Nate wants to share publicly.
export const workouts: Readonly<Partial<Record<string, WorkoutSummary>>> = dailySummaries;
