import { recipes } from "./recipes";

type Statement = {
  bind(...args: (string | number | ArrayBuffer)[]): Statement;
  first<T>(): Promise<T | null>;
  all<T>(): Promise<{ results: T[] }>;
  run(): Promise<{ meta: { changes: number } }>;
};
export type CookbookDB = {
  prepare(sql: string): Statement;
  batch(q: Statement[]): Promise<unknown>;
};

const limit = 8 * 1024 * 1024;
const headers = {
  "Cache-Control": "no-store",
  "X-Content-Type-Options": "nosniff",
};
const json = (value: unknown, status = 200) =>
  Response.json(value, { status, headers });
const fail = (message: string, status = 400) =>
  json({ error: message }, status);
async function digest(value: string) {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(value),
  );
  return btoa(String.fromCharCode(...new Uint8Array(hash)));
}

function mediaType(buffer: ArrayBuffer) {
  const bytes = new Uint8Array(buffer);
  const tag = (i: number, n: number) =>
    String.fromCharCode(...bytes.slice(i, i + n));
  if (tag(0, 3) === "\xff\xd8\xff") return "image/jpeg";
  if (tag(0, 8) === "\x89PNG\r\n\x1a\n") return "image/png";
  if (tag(0, 4) === "RIFF" && tag(8, 4) === "WEBP") return "image/webp";
  if (
    tag(4, 4) === "ftyp" &&
    /^(isom|iso[2-9]|mp4[12]|avc1|M4V )$/.test(tag(8, 4))
  )
    return "video/mp4";
  if (tag(4, 8) === "ftypqt  ") return "video/quicktime";
  if (tag(0, 4) === "\x1aE\xdf\xa3" && tag(0, 64).includes("webm"))
    return "video/webm";
  return "";
}

async function attachment(db: CookbookDB, id: string, request: Request) {
  const post = await db
    .prepare("SELECT mime,size FROM cookbook_posts WHERE id=? AND size>0")
    .bind(id)
    .first<{ mime: string; size: number }>();
  if (!post) return fail("Attachment not found.", 404);
  const range = request.headers.get("Range")?.match(/^bytes=(\d+)-(\d*)$/);
  const start = Number(range?.[1] || 0);
  const end = Math.min(post.size - 1, Number(range?.[2] || post.size - 1));
  if (start > end)
    return new Response(null, {
      status: 416,
      headers: { "Content-Range": "bytes */" + post.size },
    });
  const chunk = 1024 * 1024;
  const body = new Uint8Array(end - start + 1);
  for (
    let part = Math.floor(start / chunk);
    part <= Math.floor(end / chunk);
    part++
  ) {
    const row = await db
      .prepare("SELECT data FROM cookbook_files WHERE post=? AND part=?")
      .bind(id, part)
      .first<{ data: number[] }>();
    if (!row) return fail("Attachment unavailable.", 503);
    const offset = part * chunk;
    body.set(
      new Uint8Array(row.data).subarray(
        Math.max(0, start - offset),
        end - offset + 1,
      ),
      Math.max(0, offset - start),
    );
  }
  return new Response(body, {
    status: range ? 206 : 200,
    headers: {
      ...headers,
      "Content-Type": post.mime,
      "Accept-Ranges": "bytes",
      "Content-Security-Policy": "default-src 'none'; sandbox",
      "Cross-Origin-Resource-Policy": "same-origin",
      "Content-Length": String(body.length),
      ...(range
        ? { "Content-Range": `bytes ${start}-${end}/${post.size}` }
        : {}),
    },
  });
}

export async function cookbookApi(request: Request, db?: CookbookDB) {
  const url = new URL(request.url);
  if (!db) return fail("Discussion unavailable.", 503);
  const [recipe, id, extra] = url.pathname
    .slice("/api/cookbook/".length)
    .split("/");
  try {
    if (recipe === "media" && id && request.method === "GET")
      return await attachment(db, id, request);
    if (extra || !recipes.some((r) => r.id === recipe))
      return fail("Unknown recipe.", 404);
    if (request.method === "GET" && !id) {
      const before = Number(
        url.searchParams.get("before") || Number.MAX_SAFE_INTEGER,
      );
      const rows = await db
        .prepare(
          "SELECT id,author,note,created,mime FROM cookbook_posts WHERE recipe=? AND created<? ORDER BY created DESC LIMIT 25",
        )
        .bind(recipe, before)
        .all();
      return json(rows.results);
    }
    if (
      request.headers.get("Origin") !== url.origin ||
      (url.hostname !== "cloudrouzan.com" &&
        !["127.0.0.1", "localhost"].includes(url.hostname))
    )
      return fail("Post from the cookbook website.", 403);
    const key = request.headers.get("X-Post-Key") || "";
    if (!/^[a-f0-9-]{36}$/.test(key)) return fail("Missing post key.");
    const owner = await digest(key);
    if (request.method === "DELETE" && id) {
      const result = await db
        .prepare(
          "DELETE FROM cookbook_posts WHERE id=? AND recipe=? AND owner=?",
        )
        .bind(id, recipe, owner)
        .run();
      return result.meta.changes
        ? json({ id })
        : fail("Cannot delete this post.", 403);
    }
    if (request.method !== "POST" || id)
      return fail("Unsupported request.", 405);
    const length = Number(request.headers.get("Content-Length"));
    if (!length || length > limit + 16000)
      return fail("Maximum upload is 8 MB.", 413);
    const form = await request.formData().catch(() => null);
    const author = String(form?.get("author") || "").trim() || "Guest";
    const note = String(form?.get("note") || "").trim();
    const file = form?.get("file");
    const size = file instanceof File ? file.size : 0;
    if (size > limit) return fail("Maximum upload is 8 MB.", 413);
    if (author.length > 50 || note.length > 2000 || (!note && !size))
      return fail("Check your name, note and attachment.");
    const buffer =
      file instanceof File && size
        ? await file.arrayBuffer()
        : new ArrayBuffer(0);
    const mime = mediaType(buffer);
    if (size && !mime)
      return fail("Choose a JPEG, PNG, WebP, MP4, MOV or WebM file.");
    const salt = await db
      .prepare("SELECT salt FROM cookbook_settings")
      .first<{ salt: string }>();
    if (!salt) return fail("Discussion unavailable.", 503);
    const client = await digest(
      salt.salt + request.headers.get("CF-Connecting-IP"),
    );
    const created = Date.now();
    const post = crypto.randomUUID();
    const statements = [
      db
        .prepare("INSERT INTO cookbook_limits VALUES(?,?)")
        .bind(client, created),
      db
        .prepare(
          "INSERT INTO cookbook_posts(id,recipe,author,note,created,owner,mime,size) VALUES(?,?,?,?,?,?,?,?)",
        )
        .bind(post, recipe, author, note, created, owner, mime, size),
    ];
    for (let offset = 0; offset < size; offset += 1048576) {
      statements.push(
        db
          .prepare("INSERT INTO cookbook_files VALUES(?,?,?)")
          .bind(post, offset / 1048576, buffer.slice(offset, offset + 1048576)),
      );
    }
    await db.batch(statements);
    return json({ id: post, author, note, created, mime }, 201);
  } catch (error) {
    if (String(error).includes("slow down"))
      return fail("Posting limit reached. Please try again in an hour.", 429);
    if (String(error).includes("media full"))
      return fail("Upload storage is full. You can still post text.", 507);
    return fail("Discussion unavailable. Please try again.", 503);
  }
}
