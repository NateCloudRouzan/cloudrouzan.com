import { useRef, useState, type ChangeEvent } from "react";
import { backupLimit, fillMissing, parseBackup, type Backup } from "./backup";

type CloudSnapshot = { revision: string | null; backup: Backup };

export default function WatchlistBackup({ current, onRestore }: {
  current: Backup;
  onRestore: (backup: Backup) => void;
}) {
  const [message, setMessage] = useState("");
  const [cloud, setCloud] = useState<CloudSnapshot>();
  const [signInRequired, setSignInRequired] = useState(false);
  const [busy, setBusy] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const latest = useRef(current);
  latest.current = current;

  function download() {
    const data = URL.createObjectURL(new Blob([JSON.stringify(current, null, 2)], { type: "application/json" }));
    const link = document.createElement("a");
    link.href = data;
    link.download = "watchlist-backup.json";
    link.click();
    window.setTimeout(() => URL.revokeObjectURL(data), 1000);
    setMessage("Backup downloaded.");
  }

  async function loadFile(event: ChangeEvent<HTMLInputElement>) {
    const file = event.currentTarget.files?.[0];
    event.currentTarget.value = "";
    if (!file) return;
    try {
      if (file.size > backupLimit) throw new Error("File is too large.");
      const backup = parseBackup(await file.text());
      onRestore(fillMissing(latest.current, backup));
      setMessage("Backup imported. Existing titles and decisions took priority.");
    } catch {
      setMessage("Could not import this file. Choose a valid Watchlist JSON backup under 512 KB.");
    }
  }

  async function checkCloud() {
    setBusy(true);
    setMessage("");
    setCloud(undefined);
    setSignInRequired(false);
    try {
      const response = await fetch("/api/watchlist/snapshot", { cache: "no-store", redirect: "manual" });
      if (response.type === "opaqueredirect" || response.status === 401 || response.status === 403) {
        setSignInRequired(true);
        setMessage("Sign in to open your household backup, then check again.");
      } else if (response.ok && response.headers.get("content-type")?.includes("application/json")) {
        const snapshot = await response.json() as CloudSnapshot;
        setCloud({ revision: snapshot.revision, backup: parseBackup(JSON.stringify(snapshot.backup)) });
      } else {
        setMessage("Cloud backup is unavailable. You can still export a file.");
      }
    } catch {
      setMessage("Could not reach cloud backup. Try again.");
    } finally {
      setBusy(false);
    }
  }

  async function saveCloud() {
    if (!cloud) return;
    setBusy(true);
    try {
      const backup = fillMissing(latest.current, cloud.backup);
      const response = await fetch("/api/watchlist/snapshot", {
        method: "PUT",
        redirect: "manual",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ revision: cloud.revision, backup }),
      });
      if (!response.ok || !response.headers.get("content-type")?.includes("application/json")) {
        if (response.status === 409) setCloud(undefined);
        setMessage(response.status === 409 ? "The household backup changed. Check it again before saving."
          : "Cloud backup could not be saved. Your browser copy is still here.");
        return;
      }
      const { revision } = await response.json();
      setCloud({ revision, backup });
      onRestore(fillMissing(latest.current, backup));
      setMessage("Saved to the household backup.");
    } catch {
      setMessage("Could not save the household backup. Your browser copy is still here.");
    } finally {
      setBusy(false);
    }
  }

  return <>
    <button onClick={() => dialog.current?.showModal()}>Backup</button>
    <dialog ref={dialog} aria-labelledby="backup-title">
      <div className="section-heading">
        <h2 id="backup-title">Watchlist backup</h2>
        <button onClick={() => dialog.current?.close()}>Close</button>
      </div>
      <p>Back up your saved titles and movie decisions together.</p>
      <div className="actions backup-actions">
        <button onClick={download}>Export JSON</button>
        <label>Import JSON <input type="file" accept=".json,application/json" onChange={loadFile} disabled={busy} /></label>
      </div>
      <div className="actions backup-actions">
        <button onClick={checkCloud} disabled={busy}>Check cloud backup</button>
        {signInRequired && <a href="/api/watchlist/sign-in" target="_blank" rel="noreferrer">Household sign-in</a>}
        {cloud && <>
          <button onClick={() => {
            onRestore(fillMissing(latest.current, cloud.backup));
            setMessage("Imported missing titles and decisions from the household backup.");
          }} disabled={busy || !cloud.revision}>Import from cloud</button>
          <button onClick={saveCloud} disabled={busy}>Merge and save to cloud</button>
        </>}
      </div>
      {message && <p className="backup-message" role="status">{message}</p>}
    </dialog>
  </>;
}
