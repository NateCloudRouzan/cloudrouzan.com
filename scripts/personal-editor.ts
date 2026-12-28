import { categories } from "../src/personal/categories";
import { readFile, writeFile, rename } from "node:fs/promises";
import type { Plugin } from "vite";

// Only the local development server can edit the journal.
export function personalEditor(): Plugin {
  const file = new URL("../src/personal/entries.json", import.meta.url);
  let saving = false;
  return {
    name: "personal-editor",
    configureServer(server) {
      server.middlewares.use("/__personal", async (req, res) => {
        const host = req.headers.host;
        if (req.method !== "POST" || !/^(localhost|127\.0\.0\.1):\d+$/.test(host ?? "") ||
            req.headers.origin !== "http://" + host || req.headers["content-type"] !== "application/json" ||
            !["127.0.0.1", "::1", "::ffff:127.0.0.1"].includes(req.socket.remoteAddress ?? "")) {
          res.writeHead(403).end();
          return;
        }
        if (saving) return res.writeHead(409).end();
        saving = true;
        try {
          let body = "";
          req.setEncoding("utf8");
          for await (const chunk of req) {
            body += chunk;
            if (body.length > 3000000) return res.writeHead(413).end();
          }
          const { section, title, date, notes, photo, point, category, toggle } = JSON.parse(body);
          const entries = JSON.parse(await readFile(file, "utf8"));
          if (toggle) {
            const item = entries.find((entry: { id: string }) => entry.id === toggle);
            if (!item || item.section === "Travel") throw Error();
            item.done = !item.done;
          } else {
            if (!["BucketList","2027","Travel"].includes(section) ||
                typeof title !== "string" || !title.trim() || typeof notes !== "string" ||
                typeof date !== "string" || typeof photo !== "string" ||
                (photo && !/^data:image\/jpeg;base64,[A-Za-z0-9+/=]+$/.test(photo))) throw Error();
            if (section === "Travel" && (!Array.isArray(point) || point.length !== 2 ||
                !point.every(Number.isFinite) || Math.abs(point[0]) > 85 || Math.abs(point[1]) > 180)) throw Error();
            if (section === "BucketList" && !categories.includes(category)) throw Error();
            entries.unshift({ id: crypto.randomUUID(), section, title, date, notes, photo, point, category, done: false });
          }
          const temp = new URL("entries.tmp", file);
          await writeFile(temp, JSON.stringify(entries, null, 2) + "\n");
          await rename(temp, file);
          res.writeHead(204).end();
        } catch {
          res.writeHead(400).end();
        } finally {
          saving = false;
        }
      });
    },
  };
}
