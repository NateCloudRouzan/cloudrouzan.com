import { useState, type FormEvent } from "react";
import { workouts, type WorkoutSummary } from "./workouts";
import "./outwork-nate.css";
import { workoutTypeLabels } from "./workout-types";

const firstDate = "2026-08-10";
const metrics = [
  { key: "averageHeartRate", label: "Average heart rate", unit: "bpm", min: 1 },
  { key: "activeCalories", label: "Active calories burned", unit: "kcal", min: 0 },
  { key: "duration", label: "Workout duration", unit: "min", min: 0.1 },
] as const;

const sample: WorkoutSummary = { averageHeartRate: 142, activeCalories: 380, duration: 45, workoutTypes: [37] };
const number = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1 });

export default function OutworkNate() {
  const today = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" }).format(new Date());
  const [date, setDate] = useState(() => Object.keys(workouts).sort().pop() ?? today);
  const [demo, setDemo] = useState(false);
  const [entry, setEntry] = useState<WorkoutSummary | null>(null);
  const reference = demo ? sample : workouts[date];
  const types = reference?.workoutTypes?.map((id) => workoutTypeLabels[id] ?? "Other");

  function compare(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const values = new FormData(event.currentTarget);
    const heartRate = values.get("averageHeartRate");
    setEntry({
      averageHeartRate: heartRate ? Number(heartRate) : null,
      activeCalories: values.get("activeCalories") ? Number(values.get("activeCalories")) : null,
      duration: Number(values.get("duration")),
    });
  }

  return (
    <main className="outwork">
      <a className="outwork-home" href="/">cloudrouzan.com</a>
      <header>
        <h1>Did you outwork<br /> Nate today?</h1>
        <p>Pick a date and compare your workout totals with Nate’s.</p>
      </header>
      <div className="outwork-controls">
        <label>
          Nate’s workout date (Pacific time)
          <input type="date" min={firstDate} max={today} value={date}
            onChange={(event) => { setDate(event.target.value); setDemo(false); }} />
        </label>
        <button type="button" className="outwork-secondary" aria-pressed={demo} onClick={() => setDemo(!demo)}>
          {demo ? "Exit sample workout" : "Try a sample workout"}
        </button>
      </div>
      <div className="outwork-panels">
        <form className="outwork-panel" onSubmit={compare} onChange={() => setEntry(null)}>
          <h2>Your workout</h2>
          {metrics.map(({ key, label, unit, min }) => (
            <label key={key}>
              {label} ({unit})
              <input name={key} type="number" min={min} step="any" required={key === "duration"}
                placeholder={key === "duration" ? "e.g. 45" : "Optional"} />
            </label>
          ))}
          <button type="submit">Compare workouts</button>
          <small>Your entries stay in this browser.</small>
        </form>
        <section className="outwork-panel" aria-live="polite">
          <h2>{demo ? "Sample workout" : "Nate’s workouts"}</h2>
          {demo && <p>Illustrative numbers for trying the comparison.</p>}
          {reference && <p>Workout types · {types ? [...new Set(types)].join(", ") : "Unavailable"}</p>}
          {reference ? (
            <dl>
              {metrics.map(({ key, label, unit }) => {
                const baseline = reference[key];
                const value = entry?.[key];
                const difference = value == null || baseline == null ? null : value - baseline;
                return (
                  <div className="outwork-metric" key={key}>
                    <dt>{label}</dt>
                    <dd>
                      <strong>{baseline == null ? "Unavailable" : `${number.format(baseline)} ${unit}`}</strong>
                      {entry && <span>You {value == null ? "—" : `${number.format(value)} ${unit}`}</span>}
                      {difference != null && (
                        <small>{Math.abs(difference) < 0.05 ? "Even" : `${number.format(Math.abs(difference))} ${unit} ${difference > 0 ? "higher" : "lower"}`}</small>
                      )}
                    </dd>
                  </div>
                );
              })}
            </dl>
          ) : (
            <p>{date ? "No workout data is available for this date." : "Choose a workout date."}</p>
          )}
          {entry && reference && <p className="outwork-note">Workout type and intensity affect these numbers. The results show each metric separately.</p>}
        </section>
      </div>
    </main>
  );
}
