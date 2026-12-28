import { useEffect, useState, type FormEvent } from "react";

type Update = { id: string; goal: string; date: string; comment: string; image: string };

function openJournal(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open("personal-resolution-updates", 1);
    request.onupgradeneeded = () => {
      request.result.createObjectStore("updates", { keyPath: "id" }).createIndex("goal", "goal");
    };
    request.onerror = () => reject(request.error);
    request.onsuccess = () => resolve(request.result);
  });
}

async function journal(goal: string, change?: Update | string): Promise<Update[]> {
  const db = await openJournal();
  try {
    return await new Promise((resolve, reject) => {
      const tx = db.transaction("updates", change ? "readwrite" : "readonly");
      const store = tx.objectStore("updates");
      if (typeof change === "string") store.delete(change);
      else if (change) store.add(change);
      const result = store.index("goal").getAll(goal);
      tx.oncomplete = () => resolve(result.result.reverse());
      tx.onabort = () => reject(tx.error);
    });
  } finally {
    db.close();
  }
}

function download(title: string, updates: Update[]) {
  const link = document.createElement("a");
  const page = document.implementation.createHTMLDocument(title);
  const heading = page.createElement("h1");
  heading.textContent = title;
  page.body.append(heading);
  for (const update of updates) {
    const text = page.createElement("pre");
    text.style.whiteSpace = "pre-wrap";
    text.textContent = update.date + "\n" + update.comment;
    page.body.append(text);
    if (update.image) {
      const photo = page.createElement("img");
      photo.src = update.image;
      photo.style.maxWidth = "100%";
      page.body.append(photo);
    }
  }
  link.href = URL.createObjectURL(new Blob(['<!doctype html><meta charset="utf-8">', page.body.outerHTML], {type:"text/html"}));
  link.download = title + " - progress.html";
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 30000);
}

export default function Progress({goal, title, resize}: {
  goal: string; title: string; resize: (file: File) => Promise<string>;
}) {
  const [updates, setUpdates] = useState<Update[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  useEffect(() => {
    let active = true;
    journal(goal).then(rows => { if (active) setUpdates(rows); })
      .catch(() => setMessage("Browser storage unavailable. Allow site data to save updates."));
    return () => { active = false; };
  }, [goal]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const comment = String(data.get("comment")).trim();
    const file = data.get("photo") as File;
    if (!comment && !file.size) return setMessage("Add a comment or choose a photo first.");
    setBusy(true);
    try {
      const image = await resize(file).catch(() => { throw new Error("photo"); });
      const date = new Date().toISOString();
      setUpdates(await journal(goal, {id: date + crypto.randomUUID(), goal, date, image, comment}));
      form.reset();
      setMessage("Saved in this browser.");
    } catch (error) {
      setMessage(error instanceof Error && error.message === "photo"
        ? "Couldn’t read that image. Try JPEG, PNG or WebP."
        : "Couldn’t save. Check available browser storage and try again.");
    } finally {
      setBusy(false);
    }
  }

  async function remove(id: string) {
    if (!confirm("Delete this update and its photo from this browser?")) return;
    setBusy(true);
    try {
      setUpdates(await journal(goal, id));
      setMessage("Update deleted.");
    } catch {
      setMessage("Couldn’t delete this update.");
    } finally {
      setBusy(false);
    }
  }

  return <div className="progress-log">
    <details>
      <summary>Add progress</summary>
      <form onSubmit={submit}>
        <small>Saved only in this browser. Anyone using this browser profile can see your updates.
          Clearing site data removes them. Download a copy to keep them.</small>
        <label>Comment<textarea name="comment" rows={3} placeholder="What did you do?" /></label>
        <label>Photo or screenshot<input type="file" name="photo" accept="image/jpeg,image/png,image/webp" /></label>
        <small>Images are resized. Cover sensitive details before adding a photo.</small>
        <button disabled={busy}>{busy ? "Saving…" : "Save on this device"}</button>
      </form>
    </details>
    <div role="status">{message}</div>
    {updates.length > 0 && <>
      <button onClick={() => download(title, updates)}>Download progress ({updates.length})</button>
      {updates.map(u => <div className="progress-item" key={u.id}>
        <time dateTime={u.date}>{new Date(u.date).toLocaleString()}</time>
        {u.comment && <p>{u.comment}</p>}
        {u.image && <img loading="lazy" src={u.image} alt={"Progress for " + title}/>}
        <button disabled={busy} onClick={() => remove(u.id)}>Delete update</button>
      </div>)}
    </>}
  </div>;
}
