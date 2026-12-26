import { useEffect, useState } from "react";

type Post = {
  id: string;
  author: string;
  note: string;
  created: number;
  mime: string;
};
const keyFor = (id: string) => "cookbook-delete-" + id;
function saved(id: string) {
  try {
    return localStorage.getItem(keyFor(id)) || "";
  } catch {
    return "";
  }
}

export function Discussion({ recipe }: { recipe: string }) {
  const url = "/api/cookbook/" + recipe;
  const [posts, setPosts] = useState<Post[]>([]);
  const [busy, setBusy] = useState(true);
  const [more, setMore] = useState(false);
  const [message, setMessage] = useState("");
  async function load(before?: number) {
    setBusy(true);
    try {
      const response = await fetch(url + (before ? "?before=" + before : ""));
      if (!response.ok) throw Error();
      const rows: Post[] = await response.json();
      setPosts((old) => (before ? [...old, ...rows] : rows));
      setMore(rows.length === 25);
      setMessage("");
    } catch {
      setMessage("Couldn’t load comments. Try refreshing.");
    } finally {
      setBusy(false);
    }
  }
  useEffect(() => {
    void load();
  }, [recipe]);

  async function submit(form: HTMLFormElement) {
    const data = new FormData(form);
    const file = data.get("file");
    const size = file instanceof File ? file.size : 0;
    if (!size && !String(data.get("note")).trim())
      return setMessage("Add a comment or attachment.");
    if (size > 8388608)
      return setMessage("Choose a file under 8 MB or trim your video.");
    const key = crypto.randomUUID();
    setBusy(true);
    try {
      const response = await fetch(url, {
        method: "POST",
        headers: { "X-Post-Key": key },
        body: data,
      });
      const row = await response.json();
      if (!response.ok) return setMessage(row.error || "Couldn’t post.");
      setPosts((old) => [row, ...old]);
      form.reset();
      try {
        localStorage.setItem(keyFor(row.id), key);
        setMessage("Posted publicly.");
      } catch {
        setMessage(
          "Posted. Browser storage is disabled, so deletion will require the site owner.",
        );
      }
    } catch {
      setMessage("Couldn’t confirm your post. Refresh before retrying.");
    } finally {
      setBusy(false);
    }
  }
  async function remove(id: string) {
    if (!confirm("Delete your comment and any attachment?")) return;
    setBusy(true);
    try {
      const response = await fetch(url + "/" + id, {
        method: "DELETE",
        headers: { "X-Post-Key": saved(id) },
      });
      if (!response.ok) throw Error();
      setPosts((old) => old.filter((p) => p.id !== id));
      setMessage("Post deleted.");
    } catch {
      setMessage("Couldn’t delete the post.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="discussion">
      <h2>Kitchen notes</h2>
      <p>How did yours turn out? Share a tweak, a photo or a short video.</p>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          void submit(e.currentTarget);
        }}
      >
        <label>
          Display name (optional)
          <input name="author" maxLength={50} placeholder="Guest" />
        </label>
        <label>
          Comment
          <textarea name="note" maxLength={2000} rows={3} />
        </label>
        <label>
          Photo or video · up to 8 MB
          <input
            name="file"
            type="file"
            accept="image/jpeg,image/png,image/webp,video/mp4,video/webm,video/quicktime"
          />
        </label>
        <small>
          JPEG, PNG, WebP, MP4, MOV or WebM. Posts appear publicly right away.
          Files may include location data. Only share what you have permission
          to publish. Delete your posts from this browser.
        </small>
        <button disabled={busy}>Post publicly</button>
      </form>
      <div role="status">{busy ? "Working…" : message}</div>
      <button disabled={busy} onClick={() => load()}>
        Refresh comments
      </button>
      {!busy && !posts.length && !message && <p>No comments yet.</p>}
      {posts.map((post) => {
        const src = "/api/cookbook/media/" + post.id;
        return (
          <div className="post" key={post.id}>
            <strong>{post.author}</strong> ·{" "}
            {new Date(post.created).toLocaleDateString()}
            <p>{post.note}</p>
            {post.mime &&
              (post.mime.startsWith("video/") ? (
                <video controls playsInline preload="none" src={src} />
              ) : (
                <img
                  loading="lazy"
                  src={src}
                  alt={"Photo shared by " + post.author}
                />
              ))}
            {post.mime && (
              <a href={src} download>
                Download attachment
              </a>
            )}
            {saved(post.id) && (
              <button disabled={busy} onClick={() => remove(post.id)}>
                Delete my post
              </button>
            )}
          </div>
        );
      })}
      {more && posts.length > 0 && (
        <button
          disabled={busy}
          onClick={() => load(posts[posts.length - 1]?.created)}
        >
          Older comments
        </button>
      )}
    </section>
  );
}
