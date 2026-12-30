import { afterEach, describe, expect, it } from "vitest";
import { isDue, nextRuns, occurrenceTime, slotKey } from "../src/schedule.js";
import worker from "../src/index.js";
import { triggerRoutine } from "../src/voiceMonkey.js";

const londonMorning = {
  id: "sch-1",
  routineId: "lamp-on",
  routineName: "Lamp on",
  time: "07:30",
  days: ["mon", "wed"],
  timeZone: "Europe/London",
  enabled: true,
  once: false,
};

describe("isDue", () => {
  it("matches the local minute and weekday", () => {
    expect(isDue(londonMorning, new Date("2026-12-30T07:30:00Z"))).toBe(true);
  });

  it("does not match a paused schedule", () => {
    expect(isDue({ ...londonMorning, enabled: false }, new Date("2026-12-30T07:30:00Z"))).toBe(false);
  });

  it("does not match a different minute", () => {
    expect(isDue(londonMorning, new Date("2026-12-30T07:31:00Z"))).toBe(false);
  });
});

describe("nextRuns", () => {
  it("returns upcoming enabled runs in time order", () => {
    const runs = nextRuns([londonMorning], new Date("2026-12-29T12:00:00Z"), 10);
    expect(runs).toHaveLength(10);
    expect(runs[0].routineName).toBe("Lamp on");
    expect(runs[0].at).toBe("2026-12-30T07:30:00.000Z");
    expect(runs[1].at).toBe("2027-01-04T07:30:00.000Z");
    const times = runs.map((run) => run.at);
    expect(times).toEqual([...times].sort());
  });

  it("returns only the next run for a one-time schedule", () => {
    const once = {
      ...londonMorning,
      id: "sch-once",
      days: [],
      once: true,
    };
    const runs = nextRuns([once], new Date("2026-12-29T12:00:00Z"), 10);
    expect(runs).toHaveLength(1);
    expect(runs[0].at).toBe("2026-12-30T07:30:00.000Z");
  });
});

const manchesterSunrise = {
  id: "sch-sun",
  routineId: "lamp-on",
  routineName: "Lamp on",
  time: "08:25",
  days: ["wed"],
  timeZone: "Europe/London",
  enabled: true,
  once: false,
  kind: "sunrise",
  placeName: "Manchester",
  latitude: 53.4808,
  longitude: -2.2426,
};

it("treats a missing kind as a clock schedule", () => {
  expect(isDue(londonMorning, new Date("2026-12-30T07:30:00Z"))).toBe(true);
});

it("is due at that day's calculated sunrise", () => {
  expect(occurrenceTime(manchesterSunrise, new Date("2026-12-30T08:25:00Z"))).toBe("08:25");
  expect(isDue(manchesterSunrise, new Date("2026-12-30T08:25:00Z"))).toBe(true);
  expect(isDue(manchesterSunrise, new Date("2026-12-30T08:26:00Z"))).toBe(false);
});

it("uses the calculated minute in the skip slot", () => {
  expect(slotKey(manchesterSunrise, new Date("2026-12-30T08:25:00Z"))).toBe("sch-sun|2026-12-30|08:25");
});

it("does not fire on a polar date with no sunrise", () => {
  const polar = {
    ...manchesterSunrise,
    days: [],
    once: true,
    timeZone: "Arctic/Longyearbyen",
    latitude: 78.2232,
    longitude: 15.6267,
    placeName: "Longyearbyen",
  };
  expect(occurrenceTime(polar, new Date("2026-12-21T12:00:00Z"))).toBeNull();
  expect(isDue(polar, new Date("2026-12-21T12:00:00Z"))).toBe(false);
});

it("nextRuns skips polar dates and uses the next sunrise", () => {
  const polar = {
    ...manchesterSunrise,
    days: [],
    once: true,
    timeZone: "Arctic/Longyearbyen",
    latitude: 78.2232,
    longitude: 15.6267,
    placeName: "Longyearbyen",
  };
  const runs = nextRuns([polar], new Date("2027-02-10T12:00:00Z"), 1);
  expect(runs).toHaveLength(1);
  expect(runs[0].at).toBe("2027-02-16T10:33:00.000Z");
});

it("rejects a snapshot request without the secret", async () => {
  const response = await worker.fetch(
    new Request("https://scheduler.example.test/v1/snapshot"),
    { SCHEDULE_SECRET: "schedule-secret" },
    {},
  );
  expect(response.status).toBe(401);
});

const originalFetch = globalThis.fetch;

afterEach(() => {
  globalThis.fetch = originalFetch;
});

function scheduleRow(schedule) {
  return {
    id: schedule.id,
    routine_id: schedule.routineId,
    routine_name: schedule.routineName,
    time: schedule.time,
    days: JSON.stringify(schedule.days),
    time_zone: schedule.timeZone,
    enabled: schedule.enabled ? 1 : 0,
    once: schedule.once ? 1 : 0,
    kind: schedule.kind ?? "clock",
  };
}

function createMemoryDb(schedules) {
  const handled = new Set();
  const runs = [];
  const meta = new Map();
  const rows = schedules.map(scheduleRow);

  return {
    handled,
    runs,
    prepare(sql) {
      let bound = [];
      const statement = {
        bind(...args) {
          bound = args;
          return statement;
        },
        async first() {
          if (sql.includes("FROM meta")) {
            const value = meta.get("lastCronAt");
            return value ? { value } : null;
          }
          if (sql.includes("FROM handled")) {
            return handled.has(bound[0]) ? { slot: bound[0] } : null;
          }
          return null;
        },
        async all() {
          if (sql.includes("FROM schedules")) return { results: rows };
          if (sql.includes("FROM runs")) return { results: runs };
          return { results: [] };
        },
        async run() {
          if (sql.includes("INSERT OR IGNORE INTO handled")) {
            if (handled.has(bound[0])) return { success: true, meta: { changes: 0 } };
            handled.add(bound[0]);
            return { success: true, meta: { changes: 1 } };
          }
          if (sql.includes("INSERT INTO runs")) {
            runs.push({
              id: bound[0],
              scheduleId: bound[1],
              routineId: bound[2],
              routineName: bound[3],
              at: bound[4],
              result: bound[5],
            });
            return { success: true, meta: { changes: 1 } };
          }
          if (sql.includes("UPDATE schedules SET enabled = 0")) {
            const row = rows.find((item) => item.id === bound[0]);
            if (row) row.enabled = 0;
            return { success: true, meta: { changes: row ? 1 : 0 } };
          }
          if (sql.includes("INSERT INTO meta")) {
            meta.set("lastCronAt", bound[0]);
            return { success: true, meta: { changes: 1 } };
          }
          return { success: true, meta: { changes: 0 } };
        },
      };
      return statement;
    },
  };
}

it("returns Could not reach Voice Monkey when fetch throws", async () => {
  const result = await triggerRoutine("test-token", "lamp-on", async () => {
    throw new Error("network down");
  });
  expect(result).toBe("Could not reach Voice Monkey");
});

it("sends a due schedule at most once when two cron runs overlap", async () => {
  let fetchCalls = 0;
  let release;
  const gate = new Promise((resolve) => {
    release = resolve;
  });
  let fetchStarted;
  const inFlight = new Promise((resolve) => {
    fetchStarted = resolve;
  });
  globalThis.fetch = async () => {
    fetchCalls += 1;
    fetchStarted();
    await gate;
    return {
      status: 200,
      json: async () => ({ success: true }),
    };
  };

  const db = createMemoryDb([londonMorning]);
  const env = { DB: db, VOICEMONKEY_TOKEN: "test-token" };
  const controller = { scheduledTime: Date.parse("2026-12-30T07:30:00Z") };
  const first = worker.scheduled(controller, env);
  const second = worker.scheduled(controller, env);
  await inFlight;
  release();
  await Promise.all([first, second]);

  expect(fetchCalls).toBe(1);
  expect(db.runs).toHaveLength(1);
  expect(db.runs[0].result).toBe("Sent to Alexa");
});

it("does not mark an in-flight scheduled minute Missed when the next cron overlaps", async () => {
  let fetchCalls = 0;
  globalThis.fetch = async () => {
    fetchCalls += 1;
    return {
      status: 200,
      json: async () => ({ success: true }),
    };
  };

  const db = createMemoryDb([londonMorning]);
  const env = { DB: db, VOICEMONKEY_TOKEN: "test-token" };
  await worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:29:00Z") },
    env,
  );

  let releaseEarlier;
  const earlierGate = new Promise((resolve) => {
    releaseEarlier = resolve;
  });
  let earlierStarted;
  const earlierInFlight = new Promise((resolve) => {
    earlierStarted = resolve;
  });
  const originalPrepare = db.prepare.bind(db);
  let heldEarlierLoad = false;
  db.prepare = (sql) => {
    const statement = originalPrepare(sql);
    if (!heldEarlierLoad && sql.includes("FROM schedules")) {
      heldEarlierLoad = true;
      const originalAll = statement.all.bind(statement);
      statement.all = async () => {
        earlierStarted();
        await earlierGate;
        return originalAll();
      };
    }
    return statement;
  };

  const earlier = worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:30:00Z") },
    env,
  );
  await earlierInFlight;
  await worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:31:00Z") },
    env,
  );
  releaseEarlier();
  await earlier;

  expect(fetchCalls).toBe(1);
  expect(db.runs).toHaveLength(1);
  expect(db.runs[0].at).toBe("2026-12-30T07:30:00.000Z");
  expect(db.runs[0].result).toBe("Sent to Alexa");
});

it("records Missed only after an unclaimed minute is at least two minutes old", async () => {
  let fetchCalls = 0;
  globalThis.fetch = async () => {
    fetchCalls += 1;
    return {
      status: 200,
      json: async () => ({ success: true }),
    };
  };

  const laterMinute = {
    ...londonMorning,
    id: "sch-2",
    time: "07:31",
  };
  const db = createMemoryDb([londonMorning, laterMinute]);
  const env = { DB: db, VOICEMONKEY_TOKEN: "test-token" };
  await worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:29:00Z") },
    env,
  );
  await worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:32:00Z") },
    env,
  );

  expect(fetchCalls).toBe(0);
  expect(db.runs).toHaveLength(1);
  expect(db.runs[0].at).toBe("2026-12-30T07:30:00.000Z");
  expect(db.runs[0].result).toBe("Missed");
});

it("continues with other due schedules after a Voice Monkey network failure", async () => {
  const secondSchedule = {
    ...londonMorning,
    id: "sch-2",
    routineId: "lamp-off",
    routineName: "Lamp off",
  };
  const called = [];
  globalThis.fetch = async (_url, init) => {
    const routineId = JSON.parse(init.body).device;
    called.push(routineId);
    if (routineId === "lamp-on") throw new Error("network down");
    return {
      status: 200,
      json: async () => ({ success: true }),
    };
  };

  const db = createMemoryDb([londonMorning, secondSchedule]);
  await worker.scheduled(
    { scheduledTime: Date.parse("2026-12-30T07:30:00Z") },
    { DB: db, VOICEMONKEY_TOKEN: "test-token" },
  );

  expect(called).toEqual(["lamp-on", "lamp-off"]);
  expect(db.runs.map((run) => run.result)).toEqual([
    "Could not reach Voice Monkey",
    "Sent to Alexa",
  ]);
});
