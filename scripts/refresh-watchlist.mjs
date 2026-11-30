import { readFile, writeFile } from "node:fs/promises";

const target = new URL("../src/watchlist/release-feed.json", import.meta.url);
const universalSite = "https://www.universalpictures.com";
const apiRoot = "https://apis.justwatch.com/contentpartner/v2/content/";
const locale = "en_US";
const token = process.env.JUSTWATCH_PARTNER_TOKEN;
const today = new Intl.DateTimeFormat("en-CA", { timeZone: "America/Los_Angeles" }).format(new Date());
const day = 86400;
const start = Date.parse(today) / 1000;
const providersWanted = /^(Netflix|Hulu|Amazon Prime Video|Disney Plus|Disney\+|Max|HBO Max|Apple TV|Apple TV\+|Peacock|Paramount\+|Shudder)(?: Premium| Basic| with Ads)?$/i;
const datePattern = /^\d{4}-(?:0[1-9]|1[0-2])(?:-(?:0[1-9]|[12]\d|3[01]))?$/;

async function json(url, source) {
  try {
    const response = await fetch(url, { signal: AbortSignal.timeout(20000), redirect: "error" });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.json();
  } catch (error) {
    // The JustWatch request URL contains a secret. Never print it or the response body.
    throw new Error(`${source} request failed${/^HTTP \d+$/.test(error.message) ? `: ${error.message}` : ""}.`);
  }
}

function expectArray(value, source) {
  const items = Array.isArray(value) ? value : value?.titles ?? value?.results ?? value?.items;
  if (!Array.isArray(items)) throw new Error(`${source} returned an unexpected response shape.`);
  return items;
}

function youtubeId(value) {
  if (typeof value !== "string") return;
  try {
    const url = new URL(value);
    if (!["www.youtube.com", "youtube.com", "youtu.be"].includes(url.hostname)) return;
    const id = url.hostname === "youtu.be" ? url.pathname.slice(1) : url.searchParams.get("v");
    if (/^[\w-]{11}$/.test(id ?? "")) return id;
  } catch {
    return;
  }
}

async function universal() {
  const items = expectArray(await json(`${universalSite}/cms/movies/all/`, "Universal Pictures"), "Universal Pictures");
  if (!items.some((item) => typeof item?.slug === "string" && datePattern.test(item.dates?.release))) {
    throw new Error("Universal Pictures returned no recognizable release records.");
  }
  return items.flatMap((item) => {
    const date = item.dates?.release;
    if (!datePattern.test(date) || date < today.slice(0, date.length)
      || !/^[a-z0-9-]+$/.test(item.slug ?? "") || typeof item.title !== "string"
      || /^untitled\b/i.test(item.title)) return [];
    const schema = item.pages?.home?.schema;
    return [{
      id: `universal-${item.slug}`,
      title: item.title.trim(),
      date,
      companies: ["Universal Pictures"],
      genres: [],
      summary: "",
      source: schema ? `${universalSite}/movies/${item.slug}/` : `${universalSite}/movies/`,
      video: youtubeId(schema?.trailer?.url),
    }];
  });
}

async function justWatch(path, query = {}) {
  const url = new URL(path, apiRoot);
  url.search = new URLSearchParams({ ...query, token }).toString();
  const response = await json(url, "JustWatch");
  if (typeof response !== "string") return response;
  try {
    return JSON.parse(response);
  } catch {
    throw new Error("JustWatch returned an unexpected text response.");
  }
}

function exactDate(window) {
  const from = typeof window.release_window_from === "string" ? window.release_window_from.slice(0, 10) : undefined;
  const to = typeof window.release_window_to === "string" ? window.release_window_to.slice(0, 10) : undefined;
  return from === to && /^\d{4}-\d\d-\d\d$/.test(from ?? "") && datePattern.test(from)
    && from >= today ? from : undefined;
}

async function streaming() {
  const [providerData, genreData] = await Promise.all([
    justWatch(`providers/all/locale/${locale}`),
    justWatch(`genres/all/locale/${locale}`),
  ]);
  const providers = expectArray(providerData, "JustWatch providers").filter((provider) =>
    providersWanted.test(provider.clear_name ?? "") && /^[\w-]+$/.test(provider.short_name ?? ""));
  if (!providers.length) throw new Error("JustWatch returned none of the configured U.S. providers.");
  const genres = new Map(expectArray(genreData, "JustWatch genres").map((genre) => [
    genre.id, ({ act: "Action", scf: "Sci-fi", trl: "Thriller" })[genre.short_name] ?? genre.translation,
  ]));
  const found = new Map();
  for (const provider of providers) {
    const path = `titles/upcoming/object_type/movie/locale/${locale}/provider/${provider.short_name}`;
    const entries = expectArray(await justWatch(path, {
      start_timestamp: start, end_timestamp: start + 90 * day,
    }), "JustWatch upcoming titles");
    if (entries.length >= 25) console.warn(`JustWatch result cap reached for ${provider.short_name}.`);
    if (entries.length && !entries.some((entry) => Array.isArray(entry.upcoming))) {
      throw new Error("JustWatch upcoming titles did not include release windows. Check the live response schema.");
    }
    for (const entry of entries) {
      if (!Number.isSafeInteger(entry.justwatch_id) || typeof entry.title !== "string"
        || !/^\/us\/movie\/[a-z0-9-]+\/?$/.test(entry.full_path ?? "")) continue;
      for (const window of entry.upcoming ?? []) {
        const homeDate = exactDate(window);
        if (!homeDate || window.country !== "US" || window.provider_id !== provider.id
          || !["digital", "re_release"].includes(window.release_type)) continue;
        const id = `justwatch-${entry.justwatch_id}`;
        const movie = found.get(id) ?? {
          id,
          title: entry.title.trim(),
          companies: [],
          genres: [...new Set((entry.genre_ids ?? []).map((genre) => genres.get(genre)).filter(Boolean))].sort(),
          summary: entry.short_description ?? "",
          source: `https://www.justwatch.com${entry.full_path}`,
          originalYear: entry.original_release_year,
          streaming: [],
        };
        if (!movie.streaming.some((release) => release.provider === provider.clear_name && release.date === homeDate)) {
          movie.streaming.push({ provider: provider.clear_name, date: homeDate });
        }
        found.set(id, movie);
      }
    }
  }
  return [...found.values()].map((movie) => ({
    ...movie,
    streaming: movie.streaming.sort((a, b) => a.date.localeCompare(b.date) || a.provider.localeCompare(b.provider)),
  }));
}

function update(previous, latest) {
  const byId = new Map(previous.map((movie) => [movie.id, movie]));
  for (const movie of latest) byId.set(movie.id, movie);
  return [...byId.values()].sort((a, b) => a.id.localeCompare(b.id));
}

const current = JSON.parse(await readFile(target, "utf8"));
const [studioResult, streamingResult] = await Promise.allSettled([
  universal(),
  token ? streaming() : Promise.resolve([]),
]);
if (!token) console.log("JustWatch: awaiting the JUSTWATCH_PARTNER_TOKEN repository secret.");
for (const result of [studioResult, streamingResult]) {
  if (result.status === "rejected") console.warn(result.reason.message);
}
if (studioResult.status === "rejected" && (!token || streamingResult.status === "rejected")) {
  process.exitCode = 1;
} else {
  const next = {
    universal: update(current.universal, studioResult.status === "fulfilled" ? studioResult.value : []),
    justwatch: update(current.justwatch, streamingResult.status === "fulfilled" ? streamingResult.value : []),
  };
  await writeFile(target, JSON.stringify(next, null, 2) + "\n");
  console.log(`Catalog snapshot: ${next.universal.length} Universal titles and ${next.justwatch.length} JustWatch titles.`);
}
