import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index.js";
import { nextRuns } from "../src/schedule.js";

const schema = readFileSync(new URL("../schema.sql", import.meta.url), "utf8");
const base = "https://scheduler.example.test";
const originalFetch = globalThis.fetch;

function createDb() {
  const sqlite = new DatabaseSync(":memory:");
  sqlite.exec(schema);
  return {
    sqlite,
    prepare(sql) {
      let bound = [];
      const statement = {
        bind(...args) {
          bound = args;
          return statement;
        },
        async first() {
          return sqlite.prepare(sql).get(...bound) ?? null;
        },
        async all() {
          return { results: sqlite.prepare(sql).all(...bound) };
        },
        async run() {
          const result = sqlite.prepare(sql).run(...bound);
          return { success: true, meta: { changes: Number(result.changes) } };
        },
      };
      return statement;
    },
  };
}

const draft = {
  routineId: "lamp-on",
  routineName: "Lamp on",
  time: "07:30",
  days: ["mon", "wed"],
  timeZone: "UTC",
  enabled: true,
};

function request(env, method, path, body, authorization = "Bearer schedule-secret") {
  const headers = { "Content-Type": "application/json" };
  if (authorization !== null) headers.Authorization = authorization;
  return worker.fetch(
    new Request(`${base}${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
    env,
  );
}

function cron(env, iso) {
  return worker.scheduled({ scheduledTime: Date.parse(iso) }, env);
}

let env;
let triggerCalls;

beforeEach(() => {
  env = { DB: createDb(), SCHEDULE_SECRET: "schedule-secret", VOICEMONKEY_TOKEN: "test-token" };
  triggerCalls = 0;
  globalThis.fetch = async () => {
    triggerCalls += 1;
    return { status: 200, json: async () => ({ success: true }) };
  };
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date("2026-12-29T12:00:00Z"));
});

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  globalThis.fetch = originalFetch;
});

describe("authorization", () => {
  it.each([undefined, null, ""])("rejects every request when SCHEDULE_SECRET is %j", async (secret) => {
    const unsecured = { ...env, SCHEDULE_SECRET: secret };
    for (const authorization of [null, "Bearer ", "Bearer undefined", "Bearer null"]) {
      expect((await request(unsecured, "GET", "/v1/snapshot", undefined, authorization)).status).toBe(401);
      expect((await request(unsecured, "POST", "/v1/schedules", draft, authorization)).status).toBe(401);
      expect((await request(unsecured, "GET", "/", undefined, authorization)).status).toBe(401);
    }
    expect(env.DB.sqlite.prepare("SELECT COUNT(*) AS n FROM schedules").get().n).toBe(0);
  });

  it("rejects a wrong or missing Authorization header", async () => {
    expect((await request(env, "GET", "/v1/snapshot", undefined, "Bearer wrong")).status).toBe(401);
    expect((await request(env, "GET", "/v1/snapshot", undefined, null)).status).toBe(401);
  });
});

describe("schedule handlers", () => {
  it("creates, updates, lists, and deletes a schedule", async () => {
    const created = await request(env, "POST", "/v1/schedules", draft);
    expect(created.status).toBe(200);
    const schedule = await created.json();
    expect(schedule).toMatchObject({ ...draft, once: false });

    const updated = await request(env, "PUT", `/v1/schedules/${schedule.id}`, { ...draft, time: "08:15", days: [] });
    expect(updated.status).toBe(200);
    expect(await updated.json()).toMatchObject({ id: schedule.id, time: "08:15", days: [], once: true });

    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.schedules).toHaveLength(1);
    expect(snapshot.schedules[0]).toMatchObject({ id: schedule.id, time: "08:15", once: true });
    expect(snapshot.upcoming).toEqual([
      { scheduleId: schedule.id, routineId: "lamp-on", routineName: "Lamp on", at: "2026-12-30T08:15:00.000Z" },
    ]);
    expect(snapshot.runs).toEqual([]);

    const deleted = await request(env, "DELETE", `/v1/schedules/${schedule.id}`);
    expect(deleted.status).toBe(204);
    const after = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(after.schedules).toEqual([]);
    expect(after.upcoming).toEqual([]);
  });

  it("returns the latest 51 scheduled runs in the snapshot", async () => {
    for (let index = 0; index < 51; index += 1) {
      env.DB.sqlite.prepare(
        "INSERT INTO runs (id, schedule_id, routine_id, routine_name, scheduled_for, result) VALUES (?, ?, ?, ?, ?, ?)",
      ).run(
        `run-${index}`,
        "sch-1",
        "lamp-on",
        "Lamp on",
        new Date(Date.UTC(2026, 11, 1, 0, index)).toISOString(),
        "Sent to Alexa",
      );
    }
    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.runs).toHaveLength(51);
  });

  it.each(["24:00", "7:30", "07:60", "noon", ""])("rejects invalid time %j", async (time) => {
    const response = await request(env, "POST", "/v1/schedules", { ...draft, time });
    expect(response.status).toBe(400);
    expect(await response.text()).toBe("Invalid schedule");
    const update = await request(env, "PUT", "/v1/schedules/sch-1", { ...draft, time });
    expect(update.status).toBe(400);
    expect(env.DB.sqlite.prepare("SELECT COUNT(*) AS n FROM schedules").get().n).toBe(0);
  });

  it("saves a sunrise schedule and rejects one without a place", async () => {
    const created = await request(env, "POST", "/v1/schedules", {
      routineId: "lamp-on",
      routineName: "Lamp on",
      days: ["wed"],
      timeZone: "Europe/London",
      enabled: true,
      kind: "sunrise",
      placeName: "Manchester",
      latitude: 53.4808,
      longitude: -2.2426,
    });
    expect(created.status).toBe(200);
    expect(await created.json()).toMatchObject({
      kind: "sunrise",
      placeName: "Manchester",
      latitude: 53.4808,
      longitude: -2.2426,
    });

    const rejected = await request(env, "POST", "/v1/schedules", {
      routineId: "lamp-on",
      routineName: "Lamp on",
      days: ["wed"],
      timeZone: "Europe/London",
      enabled: true,
      kind: "sunrise",
    });
    expect(rejected.status).toBe(400);
  });

  it("skips the next occurrence and omits it from snapshot upcoming", async () => {
    const schedule = await (await request(env, "POST", "/v1/schedules", {
      ...draft,
      days: ["wed"],
    })).json();
    const skip = await request(env, "POST", `/v1/schedules/${schedule.id}/skip`, {
      at: "2026-12-30T07:30:00.000Z",
    });
    expect(skip.status).toBe(204);
    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.upcoming.map((run) => run.at)).not.toContain("2026-12-30T07:30:00.000Z");
    expect(snapshot.upcoming[0].at).toBe("2027-01-06T07:30:00.000Z");
    expect(snapshot.scheduleNextRuns[0].at).toBe("2027-01-06T07:30:00.000Z");
    expect(snapshot.schedules).toHaveLength(1);
  });

  it("does not fire a skipped occurrence", async () => {
    const schedule = await (await request(env, "POST", "/v1/schedules", {
      ...draft,
      days: ["wed"],
    })).json();
    await request(env, "POST", `/v1/schedules/${schedule.id}/skip`, { at: "2026-12-30T07:30:00.000Z" });
    await cron(env, "2026-12-30T07:30:00Z");
    expect(triggerCalls).toBe(0);
  });

  it("deletes a once schedule when its only run is skipped", async () => {
    const schedule = await (await request(env, "POST", "/v1/schedules", { ...draft, days: [] })).json();
    const skip = await request(env, "POST", `/v1/schedules/${schedule.id}/skip`, {
      at: "2026-12-30T07:30:00.000Z",
    });
    expect(skip.status).toBe(204);
    expect(env.DB.sqlite.prepare("SELECT id FROM schedules").all()).toEqual([]);
  });

  it("includes each routine's next run beyond the global 10", async () => {
    const everyDay = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
    for (let hour = 13; hour < 23; hour += 1) {
      await request(env, "POST", "/v1/schedules", { ...draft, time: `${hour}:00`, days: everyDay });
    }
    await request(env, "POST", "/v1/schedules", { ...draft, routineId: "later", time: "06:00", days: ["sat"] });
    await request(env, "POST", "/v1/schedules", { ...draft, routineId: "paused", enabled: false });

    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.upcoming).toHaveLength(10);
    expect(snapshot.upcoming.some((run) => run.routineId === "later")).toBe(false);
    const byRoutine = Object.fromEntries(snapshot.routineNextRuns.map((run) => [run.routineId, run.at]));
    expect(byRoutine).toEqual({
      "lamp-on": "2026-12-29T13:00:00.000Z",
      later: "2027-01-02T06:00:00.000Z",
    });
  });
});

describe("missed runs", () => {
  it("does not mark a one-time schedule Missed when it was saved after its clock time", async () => {
    await cron(env, "2026-12-30T07:29:00Z");
    vi.setSystemTime(new Date("2026-12-30T07:30:20Z"));
    const schedule = await (await request(env, "POST", "/v1/schedules", { ...draft, days: [] })).json();

    await cron(env, "2026-12-30T07:32:00Z");
    await cron(env, "2026-12-30T07:33:00Z");

    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.runs).toEqual([]);
    expect(snapshot.schedules[0]).toMatchObject({ id: schedule.id, enabled: true });
    expect(triggerCalls).toBe(0);

    await cron(env, "2026-12-31T07:30:00Z");
    const later = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(later.runs.map((run) => run.result)).toEqual(["Sent to Alexa"]);
    expect(later.schedules[0].enabled).toBe(false);
  });

  it("does not mark a re-enabled schedule Missed for a minute before it was enabled", async () => {
    vi.setSystemTime(new Date("2026-12-29T12:00:00Z"));
    const schedule = await (await request(env, "POST", "/v1/schedules", { ...draft, enabled: false })).json();
    await cron(env, "2026-12-30T07:29:00Z");
    vi.setSystemTime(new Date("2026-12-30T07:31:00Z"));
    await request(env, "PUT", `/v1/schedules/${schedule.id}`, draft);
    await cron(env, "2026-12-30T07:33:00Z");

    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.runs).toEqual([]);
  });

  it("still marks a schedule Missed when it was enabled before that minute", async () => {
    vi.setSystemTime(new Date("2026-12-30T07:00:00Z"));
    await request(env, "POST", "/v1/schedules", draft);
    await cron(env, "2026-12-30T07:29:00Z");
    await cron(env, "2026-12-30T07:32:00Z");

    const snapshot = await (await request(env, "GET", "/v1/snapshot")).json();
    expect(snapshot.runs.map((run) => [run.at, run.result])).toEqual([["2026-12-30T07:30:00.000Z", "Missed"]]);
    expect(triggerCalls).toBe(0);
  });

  it("bounds the missed-run lookback and advances lastCronAt", async () => {
    const everyDay = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
    vi.setSystemTime(new Date("2026-11-01T00:00:00Z"));
    await request(env, "POST", "/v1/schedules", { ...draft, days: everyDay });
    await cron(env, "2026-11-02T00:00:00Z");
    await cron(env, "2026-12-30T10:00:00Z");

    const runs = env.DB.sqlite.prepare("SELECT scheduled_for, result FROM runs").all();
    expect(runs.map((run) => [run.scheduled_for, run.result])).toEqual([["2026-12-30T07:30:00.000Z", "Missed"]]);
    const meta = env.DB.sqlite.prepare("SELECT value FROM meta WHERE key = 'lastCronAt'").get();
    expect(meta.value).toBe("2026-12-30T09:58:00.000Z");
  });
});

describe("nextRuns early stop", () => {
  it("stops searching once 10 runs are found", () => {
    const from = new Date("2026-12-29T12:00:00Z");
    const daily = { ...draft, id: "daily", days: ["sun", "mon", "tue", "wed", "thu", "fri", "sat"], once: false };
    const original = Intl.DateTimeFormat.prototype.formatToParts;
    const inspected = [];
    vi.spyOn(Intl.DateTimeFormat.prototype, "formatToParts").mockImplementation(function (date) {
      inspected.push(new Date(date).getTime());
      return original.call(this, date);
    });

    const runs = nextRuns([daily], from, 10);
    expect(runs).toHaveLength(10);
    const farOut = inspected.filter((ms) => ms > from.getTime() + 15 * 24 * 3_600_000);
    // Only the initial end-of-window lookup may look that far ahead.
    expect(farOut.length).toBeLessThanOrEqual(1);
  });

  it("keeps time order across distant time zones", () => {
    const everyDay = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
    const ahead = { ...draft, id: "ahead", time: "00:30", days: everyDay, timeZone: "Pacific/Kiritimati", once: false };
    const behind = { ...draft, id: "behind", time: "23:30", days: everyDay, timeZone: "Pacific/Pago_Pago", once: false };
    const once = { ...draft, id: "once", time: "12:00", days: [], timeZone: "Asia/Tokyo", once: true };
    const from = new Date("2026-12-29T00:00:00Z");
    const runs = nextRuns([behind, ahead, once], from, 10);
    const times = runs.map((run) => run.at);
    expect(times).toEqual([...times].sort());
    expect(runs.filter((run) => run.scheduleId === "once")).toHaveLength(1);

    const expected = [behind, ahead, once]
      .flatMap((schedule) => nextRuns([schedule], from, 10))
      .sort((left, right) => left.at.localeCompare(right.at))
      .slice(0, 10);
    expect(runs).toEqual(expected);
  });
});
