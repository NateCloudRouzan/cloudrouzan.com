import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { DatabaseSync } from "node:sqlite";
import { test } from "node:test";
import { outworkLeaderboard } from "../src/outwork-nate/leaderboard-worker.ts";

const migration = readFileSync(new URL("../migrations/0002_outwork_leaderboard.sql", import.meta.url), "utf8");

function fixture(push) {
  const sqlite = new DatabaseSync(":memory:");
  sqlite.exec(migration);
  sqlite.exec(readFileSync(new URL("../migrations/0003_outwork_profile_photos.sql", import.meta.url), "utf8"));
  sqlite.exec(readFileSync(new URL("../migrations/0004_outwork_activity.sql", import.meta.url), "utf8"));
  sqlite.exec(readFileSync(new URL("../migrations/0005_outwork_workout_evidence.sql", import.meta.url), "utf8"));
  sqlite.exec(readFileSync(new URL("../migrations/0006_outwork_group_creation.sql", import.meta.url), "utf8"));
  sqlite.exec(readFileSync(new URL("../migrations/0007_outwork_workout_alerts.sql", import.meta.url), "utf8"));
  const insertGroup = sqlite.prepare("INSERT INTO outwork_groups (id, name, invite_hash) VALUES (?, ?, ?)");
  const code = "1".repeat(32);
  const otherCode = "2".repeat(32);
  insertGroup.run("group-a", "Run Club", createHash("sha256").update(code).digest("hex"));
  insertGroup.run("group-b", "Other Club", createHash("sha256").update(otherCode).digest("hex"));
  const db = {
    prepare(sql) {
      const statement = sqlite.prepare(sql);
      return {
        bind(...args) {
          return {
            async first() { return statement.get(...args) ?? null; },
            async all() { return { results: statement.all(...args) }; },
            async run() { return { meta: { changes: statement.run(...args).changes } }; },
          };
        },
      };
    },
    async batch(statements) { for (const statement of statements) await statement.run(); },
  };

  async function endpoint(path, { method = "GET", token, data } = {}) {
    const url = new URL("https://cloudrouzan.com/api/outwork/" + path);
    const response = await outworkLeaderboard(new Request(url, {
      method,
      headers: {
        ...(token && { Authorization: "Bearer " + token }),
        ...(data && { "Content-Type": "application/json" }),
      },
      body: data && JSON.stringify(data),
    }), url, db, push);
    return { status: response.status, body: await response.json() };
  }

  async function join(name, invite = code) {
    const { status, body } = await endpoint("join", { method: "POST", data: { name, code: invite } });
    assert.equal(status, 201);
    return body.token;
  }

  async function share(token, metric, value, achieved = "2024-06-01") {
    const result = await endpoint("scores", { method: "PUT", token,
      data: { scores: [{ metric, value, achieved, source: "health" }] } });
    assert.equal(result.status, 200, JSON.stringify(result.body));
  }

  function grantOrganizer(token) {
    const tokenHash = createHash("sha256").update(token).digest("hex");
    sqlite.prepare(`INSERT INTO outwork_scores
      SELECT id, 'challenge-schedule-owner', 'all', 1, 'owner', 'health', 'test'
      FROM outwork_members WHERE token_hash = ?`).run(tokenHash);
  }

  function grantInsightsAdmin(token) {
    const tokenHash = createHash("sha256").update(token).digest("hex");
    sqlite.prepare(`INSERT INTO outwork_scores
      SELECT id, 'platform-insights-admin', 'all', 1, 'admin', 'health', 'test'
      FROM outwork_members WHERE token_hash = ?`).run(tokenHash);
  }

  return { endpoint, join, share, otherCode, grantOrganizer, grantInsightsAdmin, sqlite };
}

test("invite-only standings return the top twenty-five plus the viewer and keep groups isolated", async () => {
  const { endpoint, join, share, otherCode } = fixture();
  assert.equal((await endpoint("board?metric=Mile")).status, 401);
  assert.equal((await endpoint("join", { method: "POST", data: { name: "Stranger", code: "0".repeat(32) } })).status, 403);
  const viewer = await join("Nate");
  await share(viewer, "Mile", 700);
  for (let index = 0; index < 26; index += 1) {
    await share(await join("Runner " + index), "Mile", 350 + index);
  }
  await share(await join("Outsider", otherCode), "Mile", 250);
  const { body } = await endpoint("board?metric=Mile", { token: viewer });
  assert.equal(body.rows.length, 26);
  assert.equal(body.rows[0].value, 350);
  assert.equal(body.rows[24].rank, 25);
  assert.equal(body.rows[25].rank, 27);
  assert.equal(body.rows[25].mine, 1);
  await share(viewer, "Mile", 340);
  await share(viewer, "Mile", 500);
  const promoted = (await endpoint("board?metric=Mile", { token: viewer })).body.rows;
  assert.equal(promoted.length, 25);
  assert.equal(promoted[0].value, 340);
});

test("period totals can be corrected, high-score records retain the best, and leaving removes scores", async () => {
  const { endpoint, join, share } = fixture();
  const first = await join("First");
  const second = await join("Second");
  const month = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" }).format(new Date()).slice(0, 7) + "-01";
  await share(first, "month-calories", 1200, month);
  await share(first, "month-calories", 1100, month);
  await share(second, "month-calories", 1150, month);
  const board = () => endpoint("board?metric=month-calories", { token: first });
  assert.deepEqual((await board()).body.rows.map(row => row.value), [1150, 1100]);
  await share(first, "Farthest Run", 20000);
  await share(first, "Farthest Run", 15000);
  assert.equal((await endpoint("board?metric=Farthest%20Run", { token: first })).body.rows[0].value, 20000);
  assert.equal((await endpoint("membership", { method: "DELETE", token: second })).status, 200);
  assert.equal((await board()).body.rows.length, 1);
});


test("profile photos can be uploaded and removed by their authenticated owner", async () => {
  const { endpoint, join, share } = fixture();
  const runner = await join("Runner");
  const other = await join("Teammate");
  assert.equal((await endpoint("profile")).status, 401);
  assert.deepEqual(await endpoint("profile", { token: runner }),
    { status: 200, body: { name: "Runner", group: "Run Club", groupId: "group-a", avatar: null, isDiesel: false } });
  await share(runner, "Mile", 420);
  assert.equal((await endpoint("profile", { method: "PUT", data: { avatar: null } })).status, 401);
  assert.equal((await endpoint("profile", { method: "PUT", token: runner, data: { avatar: "broken" } })).status, 400);
  const jpeg = Buffer.from([255, 216, 255, 224, 255, 217]).toString("base64");
  assert.equal((await endpoint("profile", { method: "PUT", token: runner, data: { avatar: jpeg } })).status, 200);
  assert.equal((await endpoint("board?metric=Mile", { token: other })).body.rows[0].avatar, jpeg);
  assert.equal((await endpoint("profile", { token: runner })).body.avatar, jpeg);
  assert.deepEqual((await endpoint("profile", { token: other })).body,
    { name: "Teammate", group: "Run Club", groupId: "group-a", avatar: null, isDiesel: false });
  assert.equal((await endpoint("profile", { method: "PUT", token: runner, data: { avatar: null } })).status, 200);
  assert.equal((await endpoint("board?metric=Mile", { token: other })).body.rows[0].avatar, null);
});

test("Sisyphus settles each completed Pacific weekday using scores from the same private group", async () => {
  const { endpoint, join, otherCode } = fixture();
  const nate = await join("Nate");
  const rival = await join("Challenger");
  const outsider = await join("Outsider", otherCode);
  const today = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" }).format(new Date());
  const day = new Date(today + "T00:00:00Z");
  const dates = [];
  let weekend;
  while (dates.length < 3 || !weekend) {
    day.setUTCDate(day.getUTCDate() - 1);
    const label = day.toISOString().slice(0, 10);
    if (day.getUTCDay() === 0 || day.getUTCDay() === 6) weekend ??= label;
    else if (dates.length < 3) dates.unshift(label);
  }
  const put = (token, date, calories) => endpoint("sisyphus", { method: "PUT", token, data: { days: [{ date, calories }] } });
  const result = () => endpoint("sisyphus", { token: nate });
  assert.equal((await endpoint("sisyphus")).status, 401);
  assert.equal((await put(nate, today, 500)).status, 400);
  assert.equal((await put(nate, weekend, 500)).status, 400);
  assert.equal((await put(nate, dates[0], 0)).status, 200);
  assert.equal((await put(outsider, dates[0], 900)).status, 200);
  assert.equal((await result()).body.lastLoss, null);
  assert.equal((await put(rival, dates[0], 1)).status, 200);
  assert.equal((await put(nate, dates[1], 450)).status, 200);
  assert.equal((await put(rival, dates[1], 450)).status, 200);
  assert.equal((await put(rival, dates[2], 900)).status, 200);
  assert.equal((await result()).body.lastLoss, dates[0]);
  assert.equal((await put(nate, dates[2], 899)).status, 200);
  assert.equal((await result()).body.lastLoss, dates[2]);
  assert.equal((await put(await join("Top challenger"), dates[2], 1000)).status, 200);
  assert.deepEqual((await result()).body.restarts, [
    { date: dates[2], challenger: "Top challenger" },
    { date: dates[0], challenger: "Challenger" },
  ]);
});

test("Weak Link requires mutual partners and uses the lower submitted calories, including zero", async () => {
  const { endpoint, join, otherCode } = fixture();
  const first = await join("First");
  const second = await join("Second");
  const third = await join("Third");
  const outsider = await join("Outsider", otherCode);
  const load = (token) => endpoint("weak-link", { token });
  const firstBoard = (await load(first)).body;
  const secondBoard = (await load(second)).body;
  const firstID = secondBoard.members.find(({ name }) => name === "First").id;
  const secondID = firstBoard.members.find(({ name }) => name === "Second").id;
  const thirdID = firstBoard.members.find(({ name }) => name === "Third").id;
  const send = (token, partner, calories, date = firstBoard.date) =>
    endpoint("weak-link", { method: "PUT", token, data: { date, partner, calories } });

  assert.equal((await load()).status, 401);
  assert.equal((await send(outsider, firstID)).status, 400);
  assert.equal((await send(first, firstID)).status, 400);
  assert.equal((await send(first, secondID, 640, "2020-01-01")).status, 400);
  assert.equal((await send(first, secondID, 640)).status, 200);
  assert.deepEqual((await load(first)).body.teams, []);
  assert.equal((await send(first, thirdID, 640)).status, 409);
  assert.equal((await send(second, firstID)).status, 200);
  assert.equal((await load(third)).body.teams[0].score, null);
  assert.equal((await send(second, firstID, 410)).status, 200);
  const team = (await load(third)).body.teams[0];
  assert.equal(team.score, 410);
  assert.deepEqual([team.first, team.second].sort(), ["First", "Second"]);
  assert.deepEqual(Object.keys(team).sort(), ["first", "id", "score", "second"]);
  assert.equal((await send(second, firstID, 0)).status, 200);
  assert.equal((await load(first)).body.teams[0].score, 0);
  assert.deepEqual((await load(outsider)).body.teams, []);
  assert.equal((await endpoint("membership", { method: "DELETE", token: second })).status, 200);
  assert.deepEqual((await load(first)).body.teams, []);
});

test("Round-Robin draws a stable weekly field with a bye and keeps scores between opponents", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-02T18:00:00Z") });
  const { endpoint, join, otherCode } = fixture();
  const members = await Promise.all(["A", "B", "C"].map(async (name) => ({ name, token: await join(name) })));
  const outsider = await join("Other", otherCode);
  const view = async (token) => (await endpoint("round-robin", { token })).body;
  const signup = (token, week, join) => endpoint("round-robin", { method: "PUT", token, data: { week, join } });
  const share = (token, week, calories) => endpoint("round-robin", { method: "POST", token, data: { week, calories } });
  const first = await view(members[0].token);
  assert.equal(first.nextWeek, "2026-12-07");
  assert.equal((await signup(members[0].token, first.week, true)).status, 400);
  assert.equal((await signup(outsider, first.nextWeek, true)).status, 200);
  for (const { token } of members) {
    assert.equal((await signup(token, first.nextWeek, true)).status, 200);
    assert.equal((await view(token)).enrolled, true);
  }
  mock.timers.setTime(Date.parse("2026-12-07T08:00:00Z"));
  const drawn = await Promise.all(members.map(async (member) => ({ ...member, board: await view(member.token) })));
  const paired = drawn.filter(({ board }) => board.opponent);
  const bye = drawn.find(({ board }) => board.bye);
  assert.equal(paired.length, 2);
  assert.ok(bye);
  assert.equal(paired[0].board.opponent, paired[1].name);
  assert.equal(paired[1].board.opponent, paired[0].name);
  assert.equal((await view(outsider)).bye, true);
  assert.equal((await share(bye.token, first.nextWeek, 100)).status, 400);
  assert.equal((await share(paired[0].token, first.nextWeek, 450)).status, 200);
  assert.equal((await share(paired[1].token, first.nextWeek, 610)).status, 200);
  assert.equal((await view(paired[0].token)).theirs, 610);
  assert.equal((await view(paired[1].token)).theirs, 450);
  assert.equal((await view(bye.token)).theirs, null);
  mock.timers.setTime(Date.parse("2026-12-14T08:00:00Z"));
  assert.deepEqual((await view(paired[0].token)).previous, { opponent: paired[1].name, yours: 450, theirs: 610 });
});

test("all-user records are separately opted in across groups and omit private photos", async () => {
  const { endpoint, join, share, otherCode } = fixture();
  const first = await join("First");
  const outsider = await join("Other group", otherCode);
  const global = (token) => endpoint("board?metric=Mile&scope=all-users", { token });
  const publish = (token, metric, value) => endpoint("scores", { method: "PUT", token,
    data: { scope: "all-users", scores: [{ metric, value, achieved: "2024-06-01", source: "health" }] } });
  await share(first, "Mile", 380);
  assert.deepEqual((await global(outsider)).body.rows, []);
  assert.equal((await publish(first, "Mile", 420)).status, 200);
  assert.equal((await publish(outsider, "Mile", 400)).status, 200);
  assert.equal((await global()).status, 401);
  const rows = (await global(outsider)).body.rows;
  assert.deepEqual(rows.map(({ value }) => value), [400, 420]);
  assert.ok(rows.every(({ avatar }) => avatar === null));
  assert.deepEqual((await endpoint("board?metric=Mile", { token: first })).body.rows.map(({ value }) => value), [380]);
  assert.deepEqual((await endpoint("board?metric=week-calories&scope=all-users", { token: first })).body.rows, []);
  assert.equal((await endpoint("membership", { method: "DELETE", token: first })).status, 200);
  assert.equal((await global(outsider)).body.rows.length, 1);
});

test("all-time date history supports repeat names and deduplicates legacy same-day rows", async () => {
  const { endpoint, join, share } = fixture();
  const runner = await join("Runner");
  await share(runner, "Mile", 440, "2024-06-01");
  const publish = (scores) => endpoint("scores", { method: "PUT", token: runner, data: { history: true, scores } });
  const entry = (value, achieved) => ({ metric: "Mile", value, achieved, source: "health" });
  const scores = [entry(420, "2024-06-01"), entry(450, "2024-06-03"), entry(460, "2024-06-04")];
  assert.equal((await publish(scores)).status, 200);
  assert.equal((await publish(scores)).status, 200);
  assert.equal((await publish([scores[0], scores[0]])).status, 400);
  const rows = (await endpoint("board?metric=Mile", { token: runner })).body.rows;
  assert.deepEqual(rows.map(({ name, value }) => [name, value]), [["Runner", 420], ["Runner", 450], ["Runner", 460]]);
});

test("only an organizer can schedule events and calorie-event scores use the configured dates", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-07T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const organizer = await join("Organizer");
  const member = await join("Member");
  const outsider = await join("Other", otherCode);
  grantOrganizer(organizer);
  const set = (token, challenge, start, end) =>
    endpoint("challenge-dates", { method: "PUT", token, data: { challenge, start, end } });
  const start = "2026-12-07", end = "2026-12-08";
  assert.equal((await set(member, "weak-link", start, end)).status, 403);
  assert.equal((await set(organizer, "weak-link", end, start)).status, 400);
  assert.equal((await set(organizer, "calorie-standings", start, end)).status, 200);
  assert.deepEqual((await endpoint("challenge-dates", { token: member })).body.dates["calorie-standings"], { start, end });
  assert.deepEqual((await endpoint("challenge-dates", { token: outsider })).body.dates, {});
  const send = (token, calories) => endpoint("calorie-event", { method: "PUT", token, data: { start, end, calories } });
  assert.equal((await send(member, 300)).status, 200);
  assert.equal((await send(organizer, 420)).status, 200);
  assert.equal((await send(outsider, 500)).status, 404);
  assert.deepEqual((await endpoint("badges", { token: organizer })).body.awards, []);
  mock.timers.setTime(Date.parse("2026-12-09T08:00:00Z"));
  assert.equal((await send(member, 500)).status, 400);
  const board = (await endpoint("calorie-event", { token: member })).body;
  assert.equal(board.open, false);
  assert.deepEqual(board.rows.map(({ value }) => value), [420, 300]);
  assert.deepEqual((await endpoint("badges", { token: organizer })).body.awards, [{ game: "calorie-standings", date: end }]);
  assert.deepEqual((await endpoint("badges", { token: member })).body.awards, []);
});

test("Army vs Navy balances team assignments and sums only same-event group scores", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-07T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const members = await Promise.all(["A", "B", "C", "D"].map((name) => join(name)));
  const outsider = await join("Other", otherCode);
  grantOrganizer(members[0]);
  const start = "2026-12-08", end = "2026-12-09";
  const schedule = await endpoint("challenge-dates", {
    method: "PUT", token: members[0], data: { challenge: "army-navy", start, end },
  });
  assert.equal(schedule.status, 200);
  const load = async (token) => (await endpoint("army-navy", { token })).body;
  const submit = (token, action, calories) =>
    endpoint("army-navy", { method: "PUT", token, data: { start, end, action, calories } });
  assert.equal((await endpoint("army-navy")).status, 401);
  assert.equal((await load(outsider)).dates, null);
  assert.equal((await load(members[0])).open, false);
  assert.equal((await submit(members[0], "score", 300)).status, 400);
  const joined = await Promise.all(members.slice(0, 3).map((token) => submit(token, "join")));
  assert.ok(joined.every(({ status }) => status === 200));
  const before = await load(members[0]);
  assert.deepEqual(before.teams.map(({ members }) => members).sort(), [1, 2]);
  assert.equal((await submit(members[0], "join")).status, 200);
  assert.equal((await load(members[0])).team, before.team);

  mock.timers.setTime(Date.parse("2026-12-08T08:00:00Z"));
  assert.equal((await submit(members[3], "score", 999)).status, 409);
  assert.equal((await submit(members[3], "join")).status, 200);
  const scores = [640, 410, 0, 275];
  const expected = { army: 0, navy: 0 };
  for (const [index, token] of members.entries()) {
    const board = await load(token);
    expected[board.team] += scores[index];
    assert.equal((await submit(token, "score", scores[index])).status, 200);
  }
  expected[before.team] += 100;
  assert.equal((await submit(members[0], "score", 740)).status, 200);
  mock.timers.setTime(Date.parse("2026-12-10T08:00:00Z"));
  assert.equal((await submit(members[0], "score", 1200)).status, 400);
  const final = await load(members[0]);
  assert.equal(final.yours, 740);
  assert.equal(final.open, false);
  assert.equal(final.canJoin, false);
  assert.deepEqual(final.teams.map(({ id, members, submitted, calories }) =>
    [id, members, submitted, calories]).sort(), [["army", 2, 2, expected.army], ["navy", 2, 2, expected.navy]]);
});

test("Group Weight Goal pools only opted-in deltas and preserves the first milestone", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-08T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const organizer = await join("Organizer");
  const friend = await join("Friend");
  const spectator = await join("Spectator");
  const outsider = await join("Other", otherCode);
  grantOrganizer(organizer);
  const start = "2026-12-07", end = "2026-12-20", goal = 50;
  const schedule = (token, target) => endpoint("challenge-dates", { method: "PUT", token,
    data: { challenge: "group-weight", start, end, goal: target } });
  const contribute = (token, pounds, extra = {}) => endpoint("group-weight", { method: "PUT", token,
    data: { start, end, goal, pounds, ...extra } });
  const load = async (token) => (await endpoint("group-weight", { token })).body;
  assert.equal((await endpoint("group-weight")).status, 401);
  assert.equal((await schedule(friend, goal)).status, 403);
  assert.equal((await schedule(organizer, 60)).status, 400);
  assert.equal((await schedule(organizer, goal)).status, 200);
  assert.deepEqual((await load(organizer)).dates, { start, end, goal });
  assert.equal((await load(outsider)).dates, null);
  assert.equal((await contribute(friend, 10, { startingWeight: 210 })).status, 400);
  assert.equal((await contribute(organizer, 20)).status, 200);
  assert.equal((await load(spectator)).pounds, null);
  assert.equal((await load(organizer)).yours, 20);
  assert.equal((await contribute(friend, 25)).status, 200);
  assert.equal((await load(spectator)).pounds, 45);
  assert.equal((await load(spectator)).yours, null);
  assert.equal((await load(spectator)).reached, null);
  mock.timers.setTime(Date.parse("2026-12-09T20:00:00Z"));
  assert.equal((await contribute(friend, 30)).status, 200);
  assert.equal((await load(spectator)).pounds, 50);
  assert.equal((await load(spectator)).reached, "2026-12-09");
  mock.timers.setTime(Date.parse("2026-12-10T20:00:00Z"));
  assert.equal((await contribute(friend, 32)).status, 200);
  assert.equal((await load(spectator)).pounds, 52);
  assert.equal((await load(spectator)).reached, "2026-12-09");
  mock.timers.setTime(Date.parse("2026-12-21T08:00:00Z"));
  assert.equal((await contribute(friend, 33)).status, 400);
  assert.equal((await load(spectator)).open, false);
});

test("challenge lifecycle advances at Pacific boundaries and proposed signup feeds the weekly draw", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-06T18:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const organizer = await join("Organizer");
  const member = await join("Member");
  const outsider = await join("Other", otherCode);
  grantOrganizer(organizer);
  const start = "2026-12-07", end = "2026-12-09", challenge = "round-robin";
  const read = async (token) => (await endpoint("challenge-dates", { token })).body.lifecycle[challenge];
  const signup = (token, join, overrides = {}) => endpoint("challenge-signup", { method: "PUT", token,
    data: { challenge, join, start, end, ...overrides } });
  assert.deepEqual(await read(member), { phase: "available", joined: false, members: 0 });
  assert.equal((await endpoint("challenge-dates", { method: "PUT", token: organizer,
    data: { challenge, start, end } })).status, 200);
  assert.deepEqual(await read(member), { phase: "proposed", joined: false, members: 0 });
  assert.equal((await signup(outsider, true)).status, 409);
  assert.equal((await signup(member, true, { end: "2026-12-10" })).status, 409);
  assert.equal((await signup(member, true)).status, 200);
  assert.equal((await signup(member, true)).status, 200);
  assert.deepEqual(await read(member), { phase: "proposed", joined: true, members: 1 });
  assert.equal((await signup(member, false)).status, 200);
  assert.deepEqual(await read(member), { phase: "proposed", joined: false, members: 0 });
  assert.equal((await signup(member, true)).status, 200);
  assert.equal((await signup(organizer, true)).status, 200);
  mock.timers.setTime(Date.parse("2026-12-07T07:59:59Z"));
  assert.equal((await read(member)).phase, "proposed");
  mock.timers.setTime(Date.parse("2026-12-07T08:00:00Z"));
  assert.deepEqual(await read(member), { phase: "in-progress", joined: true, members: 2 });
  assert.equal((await signup(member, false)).status, 409);
  assert.equal((await endpoint("round-robin", { token: member })).body.opponent, "Organizer");
  assert.equal((await endpoint("round-robin", { method: "POST", token: member,
    data: { week: start, calories: 420 } })).status, 200);
  mock.timers.setTime(Date.parse("2026-12-14T08:00:00Z"));
  assert.deepEqual(await read(member), { phase: "completed", joined: true, members: 2 });
  const final = (await endpoint("round-robin", { token: member })).body;
  assert.equal(final.week, start);
  assert.equal(final.yours, 420);
  assert.equal(final.open, false);
});

test("scheduled Sisyphus uses the chosen group member’s score for everyone", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-09T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const organizer = await join("Organizer"), climber = await join("Climber"), outsider = await join("Other", otherCode);
  grantOrganizer(organizer);
  grantOrganizer(outsider);
  const config = (token) => endpoint("challenge-dates", { token });
  const id = (await config(organizer)).body.members.find(({ name }) => name === "Climber").id;
  const outsideID = (await config(outsider)).body.members[0].id;
  const schedule = (id) => endpoint("challenge-dates", { method: "PUT", token: organizer,
    data: { challenge: "sisyphus", start: "2026-12-07", end: "2026-12-11", climber: id } });
  assert.equal((await schedule(outsideID)).status, 400);
  assert.equal((await schedule(id)).status, 200);
  assert.equal((await config(climber)).body.dates.sisyphus.isClimber, true);
  assert.equal((await config(organizer)).body.dates.sisyphus.isClimber, false);
  for (const [token, calories] of [[organizer, 500], [climber, 400]]) {
    assert.equal((await endpoint("sisyphus", { method: "PUT", token,
      data: { days: [{ date: "2026-12-08", calories }] } })).status, 200);
  }
  for (const token of [organizer, climber]) {
    assert.deepEqual((await endpoint("sisyphus", { token })).body.restarts,
      [{ date: "2026-12-08", challenger: "Organizer" }]);
  }
});

test("Sisyphus signup and withdrawal work during the event and stay scoped to the group", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-09T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const owner = await join("Organizer"), member = await join("Climber"), outsider = await join("Other", otherCode);
  grantOrganizer(owner);
  const event = { challenge: "sisyphus", start: "2026-12-07", end: "2026-12-11" };
  const signup = (token, join) => endpoint("challenge-signup", { method: "PUT", token, data: { ...event, join } });
  const state = async () => (await endpoint("challenge-dates", { token: member })).body.lifecycle.sisyphus;
  assert.equal((await endpoint("challenge-dates", { method: "PUT", token: owner, data: event })).status, 200);
  assert.equal((await signup(outsider, true)).status, 409);
  assert.equal((await signup(member, true)).status, 200);
  assert.deepEqual(await state(), { phase: "in-progress", joined: true, members: 1, joinedOn: "2026-12-09" });
  assert.equal((await signup(member, false)).status, 200);
  assert.deepEqual(await state(), { phase: "in-progress", joined: false, members: 0 });
  mock.timers.setTime(new Date("2026-12-12T20:00:00Z").getTime());
  assert.equal((await signup(member, true)).status, 409);
});

test("Army vs Navy alternates ranked signups when the event starts", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-07T20:00:00Z") });
  const { endpoint, join, grantOrganizer } = fixture();
  const members = await Promise.all(["A", "B", "C", "D"].map((name) => join(name)));
  grantOrganizer(members[0]);
  const start = "2026-12-08", end = "2026-12-10";
  assert.equal((await endpoint("challenge-dates", { method: "PUT", token: members[0],
    data: { challenge: "army-navy", start, end, balanceByCalories: true } })).status, 200);
  for (const [i, averageCalories] of [400, 800, 200, 600].entries()) {
    assert.equal((await endpoint("challenge-signup", { method: "PUT", token: members[i],
      data: { challenge: "army-navy", join: true, start, end, averageCalories } })).status, 200);
  }
  assert.equal((await endpoint("army-navy", { token: members[0] })).body.team, null);
  mock.timers.setTime(Date.parse("2026-12-08T08:00:00Z"));
  const boards = await Promise.all(members.map(async (token) => (await endpoint("army-navy", { token })).body));
  assert.deepEqual(boards.map(({ team }) => team), ["army", "army", "navy", "navy"]);
  assert.ok(boards.every(({ canJoin, completed }) => !canJoin && !completed));
  assert.ok(boards.every((board) => !JSON.stringify(board).includes("averageCalories")));
});

test("Cardio Points supports each format, freezes its draw, and ranks the latest points", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-07T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const players = await Promise.all(["A", "B", "C"].map((name) => join(name)));
  const outsider = await join("Outside", otherCode);
  const organizer = players[0];
  grantOrganizer(organizer);
  const eventEnd = "2026-12-20";
  const read = async (token) => (await endpoint("cardio-points", { token })).body;
  for (const [format, previous, day] of [
    ["individual", "2026-12-07", "2026-12-08"],
    ["teams", "2026-12-08", "2026-12-09"],
    ["partners", "2026-12-09", "2026-12-10"],
  ]) {
    mock.timers.setTime(Date.parse(previous + "T20:00:00Z"));
    const event = { start: day, end: eventEnd };
    const schedule = (start) => endpoint("challenge-dates", { method: "PUT", token: organizer,
      data: { ...event, start, challenge: "cardio-points", cardioFormat: format } });
    assert.equal((await schedule(previous)).status, 400);
    assert.equal((await schedule(day)).status, 200);
    for (const token of players) {
      assert.equal((await endpoint("challenge-signup", { method: "PUT", token, data: {
        ...event, challenge: "cardio-points", join: true, cardioFormat: format,
      } })).status, 200);
    }
    mock.timers.setTime(Date.parse(day + "T08:00:00Z"));
    const rosters = await Promise.all(players.map(read));
    assert.ok(rosters.every(({ joined }) => joined));
    assert.equal((await read(outsider)).dates, null);
    const share = (token, points) => endpoint("cardio-points", {
      method: "PUT", token, data: { ...event, format, points },
    });
    for (const [index, token] of players.entries()) {
      assert.equal((await share(token, index + 1.25)).status, rosters[index].bye ? 400 : 200);
    }
    const board = await read(organizer);
    assert.equal(board.rows.length, format === "individual" ? 3 : format === "teams" ? 2 : 1);
    if (format === "teams") assert.deepEqual(board.rows.map(({ members }) => members).sort(), [1, 2]);
    if (format === "partners") {
      assert.equal(rosters.filter(({ bye }) => bye).length, 1);
      assert.equal(board.rows[0].members, 2);
    }
    if (format === "individual") assert.deepEqual(board.rows.map(({ points }) => points), [3.25, 2.25, 1.25]);
    for (const [index, token] of players.entries()) assert.equal((await read(token)).team, rosters[index].team);
  }
});

test("only the group organizer can archive an event, preserving its scores and closing updates", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-07T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const owner = await join("Organizer");
  const member = await join("Member");
  const outsider = await join("Other Organizer", otherCode);
  grantOrganizer(owner);
  grantOrganizer(outsider);
  const dates = { challenge: "calorie-standings", start: "2026-12-07", end: "2026-12-09" };
  const schedule = (token, data) => endpoint("challenge-dates", { method: "PUT", token, data });
  const score = (calories) => endpoint("calorie-event", { method: "PUT", token: member,
    data: { start: dates.start, end: dates.end, calories } });
  const archive = { ...dates, action: "archive" };
  assert.equal((await schedule(owner, dates)).status, 200);
  assert.equal((await score(300)).status, 200);
  assert.equal((await schedule(member, archive)).status, 403);
  assert.equal((await schedule(outsider, archive)).status, 409);
  assert.equal((await schedule(owner, { ...archive, end: "2026-12-10" })).status, 409);
  assert.equal((await schedule(owner, archive)).status, 200);
  assert.equal((await schedule(owner, archive)).status, 200);
  assert.equal((await score(500)).status, 400);
  const saved = (await endpoint("challenge-dates", { token: member })).body;
  assert.equal(saved.dates["calorie-standings"].archivedOn, "2026-12-07");
  assert.equal(saved.lifecycle["calorie-standings"].phase, "completed");
  const board = (await endpoint("calorie-event", { token: member })).body;
  assert.equal(board.open, false);
  assert.deepEqual(board.rows.map(({ value }) => value), [300]);
  assert.equal((await schedule(owner, { ...dates, start: "2026-12-10", end: "2026-12-12" })).status, 200);
  assert.equal((await endpoint("challenge-dates", { token: member })).body.dates["calorie-standings"].archivedOn, undefined);
});

test("Daily Steps ranks goal days, caps available points, and accepts a final sync the next day", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-06T20:00:00Z") });
  const { endpoint, join, grantOrganizer, otherCode } = fixture();
  const owner = await join("Organizer");
  const runner = await join("Runner");
  const outsider = await join("Other Group", otherCode);
  grantOrganizer(owner);
  const event = { start: "2026-12-07", end: "2026-12-08", goal: 8000 };
  const settings = { challenge: "daily-steps", ...event };
  const schedule = (data) => endpoint("challenge-dates", { method: "PUT", token: owner, data });
  const signup = (token) => endpoint("challenge-signup", { method: "PUT", token, data: { ...settings, join: true } });
  const score = (token, points) => endpoint("daily-steps", { method: "PUT", token, data: { ...event, points } });
  const board = (token) => endpoint("daily-steps", { token });
  assert.equal((await schedule({ ...settings, goal: 0 })).status, 400);
  assert.equal((await schedule(settings)).status, 200);
  assert.equal((await signup(owner)).status, 200);
  assert.equal((await signup(runner)).status, 200);
  assert.equal((await score(runner, 1)).status, 400);
  mock.timers.setTime(Date.parse("2026-12-07T20:00:00Z"));
  assert.equal((await score(runner, 2)).status, 400);
  assert.equal((await score(runner, 0.5)).status, 400);
  assert.equal((await score(runner, 1)).status, 200);
  assert.equal((await score(runner, 1)).status, 200);
  assert.equal((await score(owner, 0)).status, 200);
  assert.deepEqual((await board(runner)).body.rows.map(({ points }) => points), [1, 0]);
  assert.deepEqual((await board(outsider)).body.rows, []);
  mock.timers.setTime(Date.parse("2026-12-09T20:00:00Z"));
  assert.equal((await score(runner, 3)).status, 400);
  assert.equal((await score(runner, 2)).status, 200);
  mock.timers.setTime(Date.parse("2026-12-10T20:00:00Z"));
  assert.equal((await score(runner, 1)).status, 400);
  assert.equal((await board(owner)).body.open, false);
  assert.deepEqual((await board(owner)).body.rows.map(({ points }) => points), [2, 0]);
});

test("biking records rank higher results first and support private and all-user boards", async () => {
  const { endpoint, join, share } = fixture();
  const rider = await join("Rider");
  const teammate = await join("Teammate");
  await share(rider, "Farthest Ride", 12000);
  await share(teammate, "Farthest Ride", 9000);
  const path = "board?metric=Farthest%20Ride";
  assert.deepEqual((await endpoint(path, { token: rider })).body.rows.map(row => row.value), [12000, 9000]);
  const published = await endpoint("scores", { token: teammate, method: "PUT", data: {
    scope: "all-users", history: true, scores: [{ metric: "Farthest Ride", value: 9000, achieved: "2024-06-01", source: "health" }],
  } });
  assert.equal(published.status, 200);
  assert.deepEqual((await endpoint(path + "&scope=all-users", { token: rider })).body.rows.map(row => row.value), [9000]);
});

test("invite checks validate only the signed-in member's current group code", async () => {
  const { endpoint, join, otherCode } = fixture();
  const token = await join("Inviter");
  const check = (code, auth = token) => endpoint("invite-code", { method: "PUT", token: auth, data: { code } });
  assert.deepEqual(await check("1".repeat(32)), { status: 200, body: { valid: true } });
  assert.deepEqual(await check(otherCode), { status: 200, body: { valid: false } });
  assert.equal((await check("1".repeat(32), null)).status, 401);
});

test("renaming a profile keeps scores, checks unique names, and preserves Diesel's comparison role", async () => {
  const { endpoint, join, share } = fixture();
  const diesel = await join("Diesel");
  const teammate = await join("Teammate");
  const rename = (token, name) => endpoint("profile", { method: "PUT", token, data: { name } });
  await share(diesel, "Mile", 420);
  assert.equal((await rename(diesel, "TEAMMATE")).status, 409);
  assert.equal((await rename(diesel, "   ")).status, 400);
  assert.deepEqual(await rename(diesel, "  Nate  "), { status: 200, body: { name: "Nate" } });
  assert.equal((await rename(teammate, "Diesel")).status, 409);
  assert.deepEqual((await endpoint("profile", { token: diesel })).body,
    { name: "Nate", group: "Run Club", groupId: "group-a", avatar: null, isDiesel: true });
  assert.equal((await endpoint("board?metric=Mile", { token: teammate })).body.rows[0].name, "Nate");
  const date = "diesel-weight-loss?date=2024-06-01";
  assert.equal((await endpoint(date, { token: teammate, method: "PUT", data: { pounds: 2 } })).status, 403);
  assert.equal((await endpoint(date, { token: diesel, method: "PUT", data: { pounds: 2 } })).status, 200);
  assert.deepEqual((await endpoint(date, { token: teammate })).body, { pounds: 2 });
});

test("activity reports a strictly beaten record only to its previous leader", async () => {
  const { endpoint, join, share, otherCode } = fixture();
  const leader = await join("Leader");
  const challenger = await join("Challenger");
  const outsider = await join("Outside", otherCode);
  await share(leader, "Mile", 420);
  await share(challenger, "Mile", 420);
  assert.deepEqual((await endpoint("activity", { token: leader })).body.records, []);
  await share(outsider, "Mile", 380);
  await share(challenger, "Mile", 390, "2024-06-02");
  await share(challenger, "Mile", 390, "2024-06-02");
  const records = (await endpoint("activity", { token: leader })).body.records;
  assert.equal(records.length, 1);
  assert.deepEqual((await endpoint("activity-count", { token: leader })).body, { unread: 1 });
  assert.deepEqual((await endpoint("activity-count?after=" + records[0].id, { token: leader })).body, { unread: 0 });
  assert.deepEqual([records[0].name, records[0].metric, records[0].value, records[0].achieved],
    ["Challenger", "Mile", 390, "2024-06-02"]);
  assert.deepEqual((await endpoint("activity", { token: challenger })).body.records, []);
  assert.deepEqual((await endpoint("activity", { token: outsider })).body.records, []);
});

test("group record ranges filter before ranking and include exactly 365 Pacific dates", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-03-01T07:30:00Z") });
  const { endpoint, join, otherCode } = fixture();
  const token = await join("Runner");
  const outsider = await join("Outsider", otherCode);
  const publish = (token, entries) => endpoint("scores", { token, method: "PUT", data: {
    history: true, scores: entries.map(([achieved, value]) => ({ metric: "Mile", achieved, value, source: "health" })),
  } });
  assert.equal((await publish(token, [["2025-02-28", 300], ["2025-03-01", 320], ["2026-02-28", 340]])).status, 200);
  assert.equal((await publish(outsider, [["2026-02-28", 240]])).status, 200);
  const results = async (range) => (await endpoint("board?metric=Mile" + range, { token })).body.rows.map(row => row.value);
  assert.deepEqual(await results(""), [300, 320, 340]);
  assert.deepEqual(await results("&range=year"), [340]);
  assert.deepEqual(await results("&range=past-year"), [320, 340]);
  assert.equal((await endpoint("board?metric=week-calories&range=year", { token })).status, 400);
  assert.equal((await endpoint("board?metric=Mile&scope=all-users&range=year", { token })).status, 400);
});

test("group insights require a group organizer and reveal no workout values or other groups", async () => {
  const { endpoint, join, share, grantOrganizer, otherCode } = fixture();
  const owner = await join("Organizer");
  const teammate = await join("Teammate");
  const other = await join("Outsider", otherCode);
  grantOrganizer(owner);
  grantOrganizer(other);
  await share(teammate, "Mile", 420);
  assert.equal((await endpoint("group-insights", { token: teammate })).status, 403);
  const { body } = await endpoint("group-insights", { token: owner });
  assert.deepEqual(body.members.map(row => row.name), ["Organizer", "Teammate"]);
  assert.equal(body.members[0].lastShared, null);
  assert.match(body.members[1].lastShared, /^\d{4}-\d{2}-\d{2}T/);
  assert.deepEqual(Object.keys(body.members[1]).sort(), ["id", "lastShared", "name", "signups"]);
  assert.deepEqual((await endpoint("group-insights", { token: other })).body.members.map(row => row.name), ["Outsider"]);
});

test("Diesel publishes only daily comparison totals, with administrator access and safe retries", async () => {
  const { endpoint, join, grantInsightsAdmin, grantOrganizer } = fixture();
  const admin = await join("Admin");
  const other = await join("Diesel");
  grantInsightsAdmin(admin);
  grantOrganizer(other);
  const today = new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Los_Angeles" }).format(new Date());
  const yesterday = new Date(Date.parse(today) - 86400000).toISOString().slice(0, 10);
  const day = { activeCalories: 600, averageHeartRate: 148, duration: 45, workoutCount: 1, heartRateMinutes: 45 };
  const put = (token, days) => endpoint("diesel-days", { token, method: "PUT", data: { days } });
  assert.equal((await put(undefined, { [today]: day })).status, 401);
  assert.equal((await put(other, { [today]: day })).status, 403);
  assert.equal((await put(admin, { [today]: day, [yesterday]: { ...day, duration: -1 } })).status, 400);
  assert.deepEqual((await endpoint("diesel-days")).body, { days: {}, updated: null });
  assert.equal((await put(admin, { [today]: { ...day, workoutTypes: [1] }, [yesterday]: day })).status, 200);
  const corrected = { ...day, activeCalories: 900, workoutCount: 2 };
  await put(admin, { [today]: corrected });
  const retry = await put(admin, { [today]: corrected });
  assert.deepEqual((await endpoint("diesel-days")).body, {
    days: { [today]: corrected, [yesterday]: day }, updated: retry.body.updated,
  });
});

test("the platform administrator can inspect any group while organizers only see their own", async () => {
  const { endpoint, join, otherCode, grantOrganizer, grantInsightsAdmin } = fixture();
  const admin = await join("Admin");
  const organizer = await join("Organizer", otherCode);
  grantOrganizer(organizer);
  grantInsightsAdmin(admin);
  assert.deepEqual((await endpoint("groups-insights", { token: organizer })).body.groups.map(group => group.id), ["group-b"]);
  assert.equal((await endpoint("group-insights?group=group-a", { token: organizer })).status, 403);
  assert.deepEqual((await endpoint("groups-insights", { token: admin })).body.groups.map(group => group.id), ["group-b", "group-a"]);
  assert.deepEqual((await endpoint("group-insights?group=group-b", { token: admin })).body.members.map(member => member.name), ["Organizer"]);
});

test("year-to-date calories use the current Pacific year and stay in the group", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-01-01T07:59:59Z") });
  const { endpoint, join, share } = fixture();
  const token = await join("Runner");
  await share(token, "year-calories", 350, "2025-01-01");
  mock.timers.setTime(Date.parse("2026-01-01T08:00:00Z"));
  const path = "board?metric=year-calories";
  assert.deepEqual((await endpoint(path, { token })).body.rows, []);
  await share(token, "year-calories", 90, "2026-01-01");
  assert.deepEqual((await endpoint(path, { token })).body.rows.map(row => row.value), [90]);
  assert.deepEqual((await endpoint(path + "&scope=all-users", { token })).body.rows, []);
});

test("group participation only reports the signed-in member's private leaderboard sharing", async () => {
  const { endpoint, join, share } = fixture();
  const member = await join("Runner");
  const teammate = await join("Teammate");
  assert.equal((await endpoint("group-participation")).status, 401);
  await share(teammate, "Mile", 420);
  const read = () => endpoint("group-participation", { token: member });
  assert.deepEqual((await read()).body, { shared: false });
  await share(member, "Mile", 450);
  assert.deepEqual((await read()).body, { shared: true });
});

test("workout boards require 15 minutes for rowing heart rate and 30 for other activities", async () => {
  const { endpoint, join, otherCode } = fixture();
  const member = await join("Player");
  const outsider = await join("Other group", otherCode);
  const achieved = "2024-06-01";
  const activities = ["stairmaster", "elliptical", "basketball", "tennis", "hiit", "indoor-rowing", "yoga"];
  const scores = activities.flatMap(activity => [
    { metric: `workout-${activity}-duration`, value: 1200, achieved, source: "health" },
    { metric: `workout-${activity}-calories`, value: 300, achieved, source: "health" },
    { metric: `workout-${activity}-heart-rate`, value: 155, achieved, source: "health", workoutDuration: activity === "indoor-rowing" ? 900 : 1800 },
  ]);
  const publish = (scores, scope) => endpoint("scores", { method: "PUT", token: member, data: { scores, scope } });
  assert.equal((await publish([{ ...scores[2], workoutDuration: 1799.99 }])).status, 400);
  assert.equal((await publish([{ ...scores[2], workoutDuration: undefined }])).status, 400);
  assert.equal((await publish(scores)).status, 200);
  for (const { metric, value } of scores) {
    const result = await endpoint(`board?metric=${metric}`, { token: member });
    assert.deepEqual(result.body.rows.map(row => row.value), [value]);
  }
  const path = "board?metric=workout-indoor-rowing-heart-rate";
  assert.deepEqual((await endpoint(path, { token: outsider })).body.rows, []);
  assert.equal((await publish([{ ...scores[17], workoutDuration: 899.99 }], "all-users")).status, 400);
  assert.equal((await publish([scores[17]], "all-users")).status, 200);
  assert.deepEqual((await endpoint(path + "&scope=all-users", { token: outsider })).body.rows.map(row => row.value), [155]);
});

test("equipment-specific records enforce their workout duration rules", async () => {
  const { endpoint, join } = fixture();
  const token = await join("Athlete");
  const timed = ["workout-indoor-rowing-speed", "workout-elliptical-steps-per-minute", "workout-cycling-heart-rate"];
  const unrestricted = ["workout-stairmaster-floors", "workout-stairmaster-floors-per-minute",
    "workout-indoor-rowing-distance", "workout-elliptical-distance"];
  const publish = (metric, workoutDuration) => endpoint("scores", { method: "PUT", token, data: {
    scope: "all-users", history: true,
    scores: [{ metric, value: 20, achieved: "2024-06-01", source: "health", workoutDuration }],
  } });
  for (const metric of timed) {
    const minimum = metric === "workout-indoor-rowing-speed" ? 900 : 1800;
    assert.equal((await publish(metric, minimum - 0.01)).status, 400);
    assert.equal((await publish(metric)).status, 400);
    assert.equal((await publish(metric, minimum)).status, 200);
  }
  for (const metric of unrestricted) assert.equal((await publish(metric)).status, 200);
  assert.equal((await publish("workout-yoga-speed", 1800)).status, 400);
  for (const metric of [...timed, ...unrestricted]) {
    const result = await endpoint(`board?metric=${metric}&scope=all-users`, { token });
    assert.deepEqual(result.body.rows.map(row => row.value), [20]);
  }
});

test("workout evidence requires media, stays in the group, and can be withdrawn", async () => {
  const { endpoint, join, otherCode } = fixture();
  const owner = await join("Owner");
  const teammate = await join("Teammate");
  const outsider = await join("Outsider", otherCode);
  const id = "00000000-0000-4000-8000-000000000001";
  const path = "workout-evidence/" + id;
  const data = { activity: "indoor-rowing", achieved: "2024-06-01", amount: 7000, duration: 900,
    type: "image/jpeg", data: Buffer.concat([Buffer.from([255, 216, 255]), Buffer.alloc(100_000), Buffer.from([255, 217])]).toString("base64") };
  assert.equal((await endpoint(path, { method: "PUT", token: owner, data: { ...data, data: "" } })).status, 400);
  assert.equal((await endpoint(path, { method: "PUT", token: owner, data })).status, 200);
  assert.equal((await endpoint(path)).status, 401);
  assert.equal((await endpoint(path, { token: outsider })).status, 404);
  assert.equal((await endpoint(path, { token: teammate })).body.data, data.data);
  const board = "board?metric=workout-indoor-rowing-speed";
  const result = await endpoint(board, { token: teammate });
  assert.deepEqual(result.body.rows.map(row => [row.value, row.evidence, row.source]), [[7.78, id, "manual-evidence"]]);
  assert.deepEqual((await endpoint(board + "&scope=all-users", { token: teammate })).body.rows, []);
  await endpoint(path, { method: "DELETE", token: teammate });
  assert.equal((await endpoint(path, { token: teammate })).status, 200);
  assert.equal((await endpoint(path, { method: "PUT", token: owner, data: { ...data, duration: 899 } })).status, 200);
  assert.deepEqual((await endpoint(board, { token: teammate })).body.rows, []);
  await endpoint(path, { method: "DELETE", token: owner });
  assert.equal((await endpoint(path, { token: teammate })).status, 404);
});

test("running and biking evidence ranks in the group and accepts result corrections", async () => {
  const { endpoint, join } = fixture();
  const owner = await join("Athlete");
  const reader = await join("Reader");
  const path = "workout-evidence/00000000-0000-4000-8000-000000000002";
  const share = (activity, amount, duration = 0) => endpoint(path, { method: "PUT", token: owner, data: {
    activity, amount, duration, achieved: "2024-06-01", type: "video/mp4",
    data: Buffer.from("0000ftypisom0000").toString("base64"),
  } });
  const scores = async (metric, scope = "") => (await endpoint("board?metric=" + metric + scope, { token: reader })).body.rows;
  assert.equal((await share("5K", 1500)).status, 200);
  assert.equal((await share("5K", 1550)).status, 200);
  assert.deepEqual((await scores("5K")).map(row => [row.value, row.source]), [[1550, "manual-evidence"]]);
  assert.deepEqual(await scores("5K", "&scope=all-users"), []);
  assert.equal((await share("workout-cycling-heart-rate", 170, 1799)).status, 400);
  assert.equal((await share("workout-cycling-heart-rate", 170, 1800)).status, 200);
  assert.deepEqual((await scores("workout-cycling-heart-rate")).map(row => row.value), [170]);
  assert.deepEqual(await scores("5K"), []);
  assert.equal((await share("stairmaster", 200, 3600)).status, 200);
  const medals = (await endpoint("badges", { token: owner })).body.medals;
  assert.deepEqual(medals.map(({ metric, value }) => [metric, value]), [
    ["workout-stairmaster-floors", 200], ["workout-stairmaster-floors-per-minute", 3.33],
  ]);
  assert.deepEqual((await endpoint("badges?scope=all-users", { token: owner })).body.medals, []);
});

test("two JPEG attachments round trip and can return to one attachment", async () => {
  const { endpoint, join } = fixture();
  const token = await join("Athlete");
  const path = "workout-evidence/00000000-0000-4000-8000-000000000003";
  const jpeg = (length) => Buffer.concat([Buffer.from([255, 216, 255]), Buffer.alloc(length),
    Buffer.from([255, 217])]).toString("base64");
  const first = jpeg(100_000);
  const second = jpeg(200_001);
  const result = { activity: "5K", amount: 1500, duration: 0, achieved: "2024-06-01", type: "image/jpeg", data: first };
  const share = (data) => endpoint(path, { method: "PUT", token, data });
  assert.equal((await share({ ...result, secondPhoto: second })).status, 200);
  assert.deepEqual((await endpoint(path, { token })).body, { type: "image/jpeg", data: first, secondPhoto: second });
  assert.equal((await share({ ...result, secondPhoto: "not-a-photo" })).status, 400);
  assert.equal((await share(result)).status, 200);
  assert.deepEqual((await endpoint(path, { token })).body, { type: "image/jpeg", data: first });
});

test("members can look up a second group by invite while scores stay scoped to their selected membership", async () => {
  const { endpoint, join, share, otherCode } = fixture();
  const friends = await join("Athlete");
  assert.equal((await endpoint("group-invite", { method: "PUT", data: { code: otherCode } })).status, 401);
  assert.equal((await endpoint("group-invite", { method: "PUT", token: friends, data: { code: "invalid" } })).status, 403);
  assert.deepEqual((await endpoint("group-invite", { method: "PUT", token: friends, data: { code: otherCode } })).body,
                   { group: "Other Club", groupId: "group-b" });
  const added = await endpoint("join", { method: "POST", data: { name: "Athlete", code: otherCode } });
  assert.equal(added.status, 201);
  assert.equal(added.body.groupId, "group-b");
  const family = added.body.token;
  await share(friends, "5K", 1200);
  await share(family, "5K", 1260);
  const board = token => endpoint("board?metric=5K", { token });
  assert.deepEqual((await board(friends)).body.rows.map(row => row.value), [1200]);
  assert.deepEqual((await board(family)).body.rows.map(row => row.value), [1260]);
  await endpoint("membership", { method: "DELETE", token: family });
  assert.equal((await board(family)).status, 401);
  assert.deepEqual((await board(friends)).body.rows.map(row => row.value), [1200]);
});

test("creating a named private group saves its description and gives its creator organizer access", async () => {
  const { endpoint, join, otherCode } = fixture();
  const outsider = await join("Outsider", otherCode);
  const draft = {
    id: "45c6db34-d2ca-4979-9a6a-f403bd36bef7", token: "9".repeat(64), code: "8".repeat(32),
    group: " Family Fitness ", description: " Weekend goals and walks. ", name: "Organizer",
  };
  const create = data => endpoint("groups", { method: "POST", data });
  assert.equal((await create({ ...draft, group: "" })).status, 400);
  assert.equal((await create({ ...draft, description: "x".repeat(241) })).status, 400);
  const made = await create(draft);
  assert.deepEqual(made, { status: 201, body: {
    token: draft.token, group: "Family Fitness", groupId: draft.id, description: "Weekend goals and walks.",
  } });
  assert.deepEqual(await create(draft), made);
  const profile = await endpoint("profile", { token: draft.token });
  assert.equal(profile.body.description, "Weekend goals and walks.");
  assert.equal((await endpoint("challenge-dates", { token: draft.token })).body.canEdit, true);
  assert.equal((await endpoint("group-insights?group=" + draft.id, { token: outsider })).status, 403);
  const teammate = await join("Teammate", draft.code);
  assert.equal((await endpoint("profile", { token: teammate })).body.description, "Weekend goals and walks.");
  assert.equal((await endpoint("challenge-dates", { token: teammate })).body.canEdit, false);
  await endpoint("membership", { method: "DELETE", token: draft.token });
  assert.equal((await endpoint("challenge-dates", { token: teammate })).body.canEdit, true);
});

test("group creation limits return a retryable error after the daily allowance", async () => {
  const { endpoint } = fixture();
  for (let index = 0; index < 6; index++) {
    const made = await endpoint("groups", { method: "POST", data: {
      id: `45c6db34-d2ca-4979-9a6a-f403bd36bef${index}`,
      token: String(index).repeat(64), code: String(index + 10).padStart(32, "0"),
      group: "Group " + index, name: "Organizer",
    } });
    assert.equal(made.status, index === 5 ? 429 : 201);
  }
});


test("workout alerts respect opt-ins, group boundaries, and workout identity", async ({ mock }) => {
  const now = new Date("2026-12-10T20:00:00Z");
  mock.timers.enable({ apis: ["Date"], now });
  const key = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const pem = Buffer.from(await crypto.subtle.exportKey("pkcs8", key.privateKey)).toString("base64");
  const sends = mock.method(globalThis, "fetch", async () => new Response(null, { status: 200 }));
  const { endpoint, join, otherCode } = fixture({
    OUTWRK_APNS_KEY: pem, OUTWRK_APNS_KEY_ID: "test-key", OUTWRK_APNS_TEAM_ID: "test-team",
  });
  const actor = await join("Diesel"), teammate = await join("Teammate"), outsider = await join("Outsider", otherCode);
  const quiet = await join("Quiet");
  const settings = (token, data) => endpoint("workout-alert-settings", { method: "PUT", token, data });
  const publish = (id, endedAt) => endpoint("workout-alerts", {
    method: "POST", token: actor, data: { id, endedAt, kind: "rowing" },
  });
  assert.equal((await settings(teammate, { deviceToken: "b".repeat(64) })).status, 200);
  assert.equal((await settings(outsider, { deviceToken: "c".repeat(64) })).status, 200);
  assert.equal((await settings(actor, { deviceToken: "d".repeat(64) })).status, 200);
  assert.equal((await settings(quiet, { deviceToken: null })).status, 200);
  assert.equal((await publish("0".repeat(64), +now / 1000 - 1)).body.saved, false);
  assert.equal((await settings(actor, { share: true })).status, 200);
  mock.timers.setTime(+now + 60_000);
  assert.equal((await publish("1".repeat(64), +now / 1000 - 1)).body.saved, false);
  assert.equal((await publish("2".repeat(64), +now / 1000 + 30)).body.saved, true);
  assert.equal((await publish("2".repeat(64), +now / 1000 + 30)).body.saved, false);
  assert.equal(sends.mock.callCount(), 1);
  const [url, request] = sends.mock.calls[0].arguments;
  assert.equal(url, "https://api.push.apple.com/3/device/" + "b".repeat(64));
  assert.deepEqual(JSON.parse(request.body), { aps: { alert: { title: "Diesel finished a workout", body: "Rowing" }, sound: "default" } });
  assert.equal((await settings(actor, { share: false })).status, 200);
  assert.equal((await publish("3".repeat(64), +now / 1000 + 45)).body.saved, false);
  assert.equal(sends.mock.callCount(), 1);
});

test("Move ring standings use current Pacific periods and records require completed periods", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-11T20:00:00Z") });
  const { endpoint, join, otherCode } = fixture();
  const member = await join("Rings");
  const outsider = await join("Other group", otherCode);
  const publish = (metric, value, achieved, scope, history) => endpoint("scores", {
    method: "PUT", token: member, data: { scores: [{ metric, value, achieved, source: "health" }], scope, history },
  });
  const current = "move-rings-current-month", month = "move-rings-record-month", year = "move-rings-record-year";
  assert.equal((await publish(current, 11, "2026-12-01")).status, 200);
  assert.equal((await publish(current, 12, "2026-12-01")).status, 400);
  assert.equal((await publish(current, 1, "2026-11-01")).status, 400);
  const globalBoard = () => endpoint("board?metric=" + current + "&scope=all-users", { token: outsider });
  assert.deepEqual((await globalBoard()).body.rows, []);
  assert.equal((await publish(current, 10, "2026-12-01", "all-users")).status, 200);
  assert.deepEqual((await globalBoard()).body.rows.map(row => row.value), [10]);
  assert.deepEqual((await endpoint("board?metric=" + current, { token: member })).body.rows.map(row => row.value), [11]);
  assert.deepEqual((await endpoint("board?metric=" + current, { token: outsider })).body.rows, []);
  assert.equal((await publish(month, 5, "2026-12-01")).status, 400);
  assert.equal((await publish(month, 29, "2024-02-01", "all-users", true)).status, 200);
  assert.equal((await publish(month, 30, "2024-02-01")).status, 400);
  assert.equal((await publish(year, 366, "2024-01-01")).status, 200);
  assert.equal((await publish(year, 366, "2025-01-01")).status, 400);
  assert.deepEqual((await endpoint("board?metric=" + month + "&scope=all-users", { token: outsider })).body.rows.map(row => row.value), [29]);
  mock.timers.setTime(Date.parse("2027-01-01T08:00:00Z"));
  assert.deepEqual((await globalBoard()).body.rows, []);
});

test("running boards retain walking-workout sources in private and app-wide results", async () => {
  const { endpoint, join, otherCode } = fixture();
  const member = await join("Run walker");
  const teammate = await join("Teammate");
  const outsider = await join("Other group", otherCode);
  const publish = (metric, source, scope) => endpoint("scores", { method: "PUT", token: member, data: {
    scope, scores: [{ metric, source, value: 600, achieved: "2024-06-01" }],
  } });
  assert.equal((await publish("Mile", "walk-gps")).status, 200);
  assert.equal((await publish("Mile", "walk-health", "all-users")).status, 200);
  assert.equal((await publish("Farthest Run", "walk-health")).status, 200);
  assert.equal((await publish("Farthest Ride", "walk-health")).status, 400);
  assert.deepEqual((await endpoint("board?metric=Mile", { token: teammate })).body.rows.map(row => row.source), ["walk-gps"]);
  assert.deepEqual((await endpoint("board?metric=Mile", { token: outsider })).body.rows, []);
  assert.deepEqual((await endpoint("board?metric=Mile&scope=all-users", { token: outsider })).body.rows.map(row => row.source), ["walk-health"]);
});

test("implausible automatic miles are hidden and can be corrected on the same day", async () => {
  const { endpoint, join, sqlite } = fixture();
  const token = await join("Walker");
  const date = "2024-06-01";
  const history = (value, source) => endpoint("scores", { method: "PUT", token, data: {
    history: true, scores: [{ metric: "Mile", value, source, achieved: date }],
  } });
  assert.equal((await history(181, "walk-gps")).status, 400);
  const memberHash = createHash("sha256").update(token).digest("hex");
  for (const metric of ["Mile", "all-users:Mile"]) {
    sqlite.prepare(`INSERT INTO outwork_scores
      SELECT id, ?, ?, 181, ?, 'walk-gps', 'test' FROM outwork_members WHERE token_hash = ?`)
      .run(metric, date, date, memberHash);
  }
  const board = () => endpoint("board?metric=Mile", { token });
  assert.deepEqual((await board()).body.rows, []);
  assert.deepEqual((await endpoint("board?metric=Mile&scope=all-users", { token })).body.rows, []);
  assert.equal((await history(826, "walk-gps")).status, 200);
  assert.deepEqual((await board()).body.rows.map(row => row.value), [826]);
});

test("step records rank calendar totals independently in Group and Everyone", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-25T18:00:00Z") });
  const { endpoint, join, otherCode } = fixture();
  const member = await join("Walker");
  const outsider = await join("Other group", otherCode);
  const publish = (metric, value, achieved, scope, source = "health") => endpoint("scores", {
    method: "PUT", token: member, data: { scope, history: true, scores: [{ metric, value, achieved, source }] },
  });
  const board = (metric, token, query = "") => endpoint("board?metric=" + metric + query, { token });
  for (const [metric, value, start] of [
    ["steps-day", 25000, "2026-12-25"], ["steps-week", 90000, "2026-12-21"],
    ["steps-month", 350000, "2026-12-01"], ["steps-year", 3600000, "2026-01-01"],
  ]) {
    assert.equal((await publish(metric, value, start)).status, 200);
    assert.deepEqual((await board(metric, outsider)).body.rows, []);
    assert.deepEqual((await board(metric, outsider, "&scope=all-users")).body.rows, []);
    assert.equal((await publish(metric, value, start, "all-users")).status, 200);
    assert.deepEqual((await board(metric, outsider, "&scope=all-users")).body.rows.map(row => row.value), [value]);
  }
  assert.equal((await publish("steps-day", 30000, "2025-01-01")).status, 200);
  assert.deepEqual((await board("steps-day", member)).body.rows.map(row => row.value), [30000, 25000]);
  assert.deepEqual((await board("steps-day", member, "&range=year")).body.rows.map(row => row.value), [25000]);
  assert.equal((await publish("steps-week", 10, "2026-12-22")).status, 400);
  assert.equal((await publish("steps-month", 10, "2026-12-02")).status, 400);
  assert.equal((await publish("steps-year", 10, "2026-02-01")).status, 400);
  assert.equal((await publish("steps-day", 10.5, "2026-12-25")).status, 400);
  assert.equal((await publish("steps-day", 10, "2026-12-25", undefined, "screenshot")).status, 400);
});

test("step boards return the best 25 within each Pacific range, including repeat athletes", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-26T18:00:00Z") });
  const { endpoint, join } = fixture();
  const token = await join("Walker");
  const publish = (dates, base) => endpoint("scores", { token, method: "PUT", data: {
    history: true, scores: dates.map((achieved, i) => ({ metric: "steps-day", achieved, value: base + i, source: "health" })),
  } });
  const days = month => Array.from({ length: 25 }, (_, i) => month + "-" + String(i + 1).padStart(2, "0"));
  assert.equal((await publish(days("2025-01"), 40000)).status, 200);
  assert.equal((await publish(days("2026-11"), 30000)).status, 200);
  assert.equal((await publish(days("2026-12"), 20000)).status, 200);
  const rows = async range => (await endpoint("board?metric=steps-day" + range, { token })).body.rows;
  for (const [range, base] of [["", 40000], ["&range=past-year", 30000], ["&range=year", 30000], ["&range=month", 20000]]) {
    assert.deepEqual((await rows(range)).map(row => row.value), Array.from({ length: 25 }, (_, i) => base + 24 - i));
  }
  assert.deepEqual((await rows("&range=week")).map(row => row.achieved),
    ["2026-12-25", "2026-12-24", "2026-12-23", "2026-12-22", "2026-12-21"]);
});

test("podium badges rank one best result per athlete and metric, independently by scope", async () => {
  const { endpoint, join, share, otherCode } = fixture();
  const first = await join("First");
  const second = await join("Second");
  const other = await join("Other", otherCode);
  const badges = async (token, scope = "") => (await endpoint("badges" + scope, { token })).body.medals;
  assert.equal((await endpoint("scores", { token: first, method: "PUT", data: {
    history: true, scores: [300, 310, 320].map((value, i) => ({
      metric: "Mile", value, achieved: "2024-06-0" + (i + 1), source: "health",
    })),
  } })).status, 200);
  await share(first, "steps-day", 22000);
  await share(second, "Mile", 350);
  await share(other, "Mile", 260);
  assert.equal((await endpoint("badges")).status, 401);
  assert.deepEqual(await badges(first), [
    { metric: "Mile", rank: 1, value: 300, achieved: "2024-06-01" },
    { metric: "steps-day", rank: 1, value: 22000, achieved: "2024-06-01" },
  ]);
  assert.equal((await badges(second))[0].rank, 2);
  const mile = (await endpoint("board?metric=Mile", { token: first })).body.rows;
  assert.deepEqual(mile.map(row => [row.rank, row.medalRank]), [[1, 1], [2, null], [3, null], [4, 2]]);
  assert.deepEqual(await badges(first, "?scope=all-users"), []);
  for (const [token, value] of [[first, 400], [other, 300], [second, 350]]) {
    assert.equal((await endpoint("scores", { token, method: "PUT", data: {
      scope: "all-users", scores: [{ metric: "Mile", value, achieved: "2024-06-01", source: "health" }],
    } })).status, 200);
  }
  assert.equal((await badges(first, "?scope=all-users"))[0].rank, 3);
  assert.equal((await badges(first))[0].rank, 1);
  await share(second, "Mile", 280, "2024-06-04");
  assert.equal((await badges(first)).find(row => row.metric === "Mile").rank, 2);
});

test("challenge badges use completed results, team membership and group boundaries", async ({ mock }) => {
  mock.timers.enable({ apis: ["Date"], now: new Date("2026-12-31T20:00:00Z") });
  const { endpoint, join, sqlite, otherCode } = fixture();
  const tokens = await Promise.all(["A", "B", "C", "D"].map(name => join(name)));
  const outsider = await join("Other", otherCode);
  const ids = tokens.map(token => sqlite.prepare("SELECT id FROM outwork_members WHERE token_hash = ?")
    .get(createHash("sha256").update(token).digest("hex")).id);
  const event = "2026-12-01/2026-12-12";
  const day = "2026-12-10";
  const score = (i, metric, period, value, achieved = day) =>
    sqlite.prepare("INSERT INTO outwork_scores VALUES (?, ?, ?, ?, ?, 'health', 'test')")
      .run(ids[i], metric, period, value, achieved);
  for (let i = 0; i < 4; i++) {
    score(i, "daily-steps-score", event + "/10000", i === 0 ? 10 : 3);
    score(i, "army-navy-team", event, 1, i < 2 ? "army" : "navy");
    score(i, "army-navy-calories", event, i < 2 ? 800 : 200);
    score(i, "cardio-roster", event + "/partners", 1, i < 2 ? "pair-1" : "pair-2");
    score(i, "cardio-score", event + "/partners", i < 2 ? 11 : 5);
    score(i, "weak-link-partner", day, 1, ids[i ^ 1]);
    score(i, "weak-link-calories", day, i < 2 ? 400 : 100);
    score(i, "round-robin-match", "2026-12-07", 1, ids[i ^ 1]);
    score(i, "round-robin-calories", "2026-12-07", i % 2 === 0 ? 200 : 100);
  }
  score(0, "group-weight-goal-reached", event + "/50", 1);
  score(0, "group-weight-pounds", event + "/50", 31);
  score(1, "group-weight-pounds", event + "/50", 21);
  const awards = async token => (await endpoint("badges", { token })).body.awards.map(a => a.game).sort();
  assert.deepEqual(await awards(tokens[0]), ["army-navy", "cardio-points", "daily-steps", "group-weight", "round-robin", "weak-link"]);
  assert.deepEqual(await awards(tokens[1]), ["army-navy", "cardio-points", "group-weight", "weak-link"]);
  assert.deepEqual(await awards(tokens[3]), []);
  assert.deepEqual(await awards(outsider), []);
});

test("hourly calorie medals match the Everyone profile even when one athlete holds the top three rows", async () => {
  const { endpoint, join, otherCode } = fixture();
  const first = await join("Runner");
  const second = await join("Other", otherCode);
  const publish = (token, values) => endpoint("scores", { token, method: "PUT", data: {
    scope: "all-users", history: true,
    scores: values.map((value, i) => ({ metric: "Most in an hour", value, achieved: "2024-06-0" + (i + 1), source: "health" })),
  } });
  assert.equal((await publish(first, [1064, 1027, 1026, 1017])).status, 200);
  assert.equal((await publish(second, [1000])).status, 200);
  const rows = (await endpoint("board?metric=Most%20in%20an%20hour&scope=all-users", { token: first })).body.rows;
  assert.deepEqual(rows.map(row => row.medalRank), [1, null, null, null, 2]);
  const medals = (await endpoint("badges?scope=all-users", { token: first })).body.medals;
  assert.deepEqual(medals.map(row => [row.value, row.rank]), [[1064, 1]]);
});
