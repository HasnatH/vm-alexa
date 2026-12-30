import { dueOccurrences, isDue, localParts, nextRuns, slotKey } from "./schedule.js";
import { sunTime } from "./solar.js";
import { triggerRoutine } from "./voiceMonkey.js";

const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const DAYS = new Set(["sun", "mon", "tue", "wed", "thu", "fri", "sat"]);
const MISSED_LOOKBACK_MS = 12 * 60 * 60_000;

export default {
  async fetch(request, env) {
    const secret = env.SCHEDULE_SECRET;
    if (typeof secret !== "string" || secret.length === 0) {
      return new Response("Unauthorized", { status: 401 });
    }
    const url = new URL(request.url);
    if (!url.pathname.startsWith("/v1/")) {
      return new Response("Not found", { status: 404 });
    }
    if (request.headers.get("Authorization") !== `Bearer ${secret}`) {
      return new Response("Unauthorized", { status: 401 });
    }
    if (request.method === "GET" && url.pathname === "/v1/snapshot") {
      return json(await snapshot(env));
    }
    if (request.method === "POST" && url.pathname === "/v1/schedules") {
      return saveSchedule(env, null, await request.json());
    }
    const skipMatch = url.pathname.match(/^\/v1\/schedules\/([^/]+)\/skip$/);
    if (skipMatch && request.method === "POST") {
      return skipSchedule(env, skipMatch[1], await request.json());
    }
    const match = url.pathname.match(/^\/v1\/schedules\/([^/]+)$/);
    if (match && request.method === "PUT") {
      return saveSchedule(env, match[1], await request.json());
    }
    if (match && request.method === "DELETE") {
      await env.DB.prepare("DELETE FROM schedules WHERE id = ?").bind(match[1]).run();
      return new Response(null, { status: 204 });
    }
    return new Response("Not found", { status: 404 });
  },

  async scheduled(controller, env) {
    const now = new Date(controller.scheduledTime);
    now.setUTCSeconds(0, 0);
    const schedules = await loadSchedules(env, true);
    const skipped = await loadSkipped(env);
    for (const schedule of schedules) {
      if (!isDue(schedule, now)) continue;
      const slot = slotKey(schedule, now);
      if (skipped.has(slot)) continue;
      const claimed = await env.DB.prepare("INSERT OR IGNORE INTO handled (slot) VALUES (?)").bind(slot).run();
      if ((claimed.meta?.changes ?? 0) === 0) continue;
      const result = await triggerRoutine(env.VOICEMONKEY_TOKEN, schedule.routineId);
      await recordRun(env, schedule, now, result);
      if (schedule.once) {
        await env.DB.prepare("UPDATE schedules SET enabled = 0 WHERE id = ?").bind(schedule.id).run();
      }
    }
    const last = await env.DB.prepare("SELECT value FROM meta WHERE key = 'lastCronAt'").first();
    const missedThrough = new Date(now.getTime() - 120_000);
    if (last?.value) {
      const lastAt = new Date(last.value);
      const lookbackStart = Math.max(lastAt.getTime() + 60_000, missedThrough.getTime() - MISSED_LOOKBACK_MS);
      await markMissed(env, schedules, lookbackStart, missedThrough.getTime());
      if (missedThrough > lastAt) {
        await env.DB.prepare(
          "INSERT INTO meta (key, value) VALUES ('lastCronAt', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        ).bind(missedThrough.toISOString()).run();
      }
    } else {
      await env.DB.prepare(
        "INSERT INTO meta (key, value) VALUES ('lastCronAt', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
      ).bind(now.toISOString()).run();
    }
    await trimRuns(env);
  },
};

async function snapshot(env) {
  const schedules = await loadSchedules(env);
  const runs = await env.DB.prepare(
    "SELECT id, routine_id AS routineId, routine_name AS routineName, scheduled_for AS at, result FROM runs ORDER BY scheduled_for DESC LIMIT 500",
  ).all();
  const now = new Date();
  const byRoutine = new Map();
  for (const schedule of schedules) {
    if (!schedule.enabled) continue;
    const group = byRoutine.get(schedule.routineId) ?? [];
    group.push(schedule);
    byRoutine.set(schedule.routineId, group);
  }
  const skipped = await loadSkipped(env);
  const routineNextRuns = [...byRoutine.values()]
    .map((group) => nextRuns(group, now, 1, skipped)[0])
    .filter(Boolean);
  const scheduleNextRuns = schedules
    .filter((schedule) => schedule.enabled)
    .map((schedule) => nextRuns([schedule], now, 1, skipped)[0])
    .filter(Boolean);
  return {
    schedules,
    upcoming: nextRuns(schedules, now, 10, skipped),
    routineNextRuns,
    scheduleNextRuns,
    runs: runs.results ?? [],
  };
}

async function loadSkipped(env) {
  const rows = await env.DB.prepare("SELECT slot FROM skipped").all();
  return new Set((rows.results ?? []).map((row) => row.slot));
}

async function skipSchedule(env, id, body) {
  const at = new Date(body?.at);
  if (Number.isNaN(at.getTime())) {
    return new Response("Invalid schedule", { status: 400 });
  }
  const schedules = await loadSchedules(env);
  const schedule = schedules.find((item) => item.id === id);
  if (!schedule) {
    return new Response("Not found", { status: 404 });
  }
  await env.DB.prepare("INSERT OR IGNORE INTO skipped (slot) VALUES (?)").bind(slotKey(schedule, at)).run();
  if (schedule.once || schedule.days.length === 0) {
    await env.DB.prepare("DELETE FROM schedules WHERE id = ?").bind(id).run();
  }
  return new Response(null, { status: 204 });
}

async function loadSchedules(env, includeEnabledAt = false) {
  const rows = await env.DB.prepare("SELECT * FROM schedules").all();
  return (rows.results ?? []).map((row) => {
    const schedule = {
      id: row.id,
      routineId: row.routine_id,
      routineName: row.routine_name,
      time: row.time,
      days: JSON.parse(row.days),
      timeZone: row.time_zone,
      enabled: row.enabled === 1,
      once: row.once === 1,
      kind: row.kind === "sunrise" || row.kind === "sunset" ? row.kind : "clock",
      placeName: row.place_name ?? null,
      latitude: row.latitude ?? null,
      longitude: row.longitude ?? null,
    };
    if (includeEnabledAt) {
      schedule.enabledAt = row.enabled_at ? Date.parse(row.enabled_at) : null;
    }
    return schedule;
  });
}

async function saveSchedule(env, id, body) {
  const days = Array.isArray(body.days) ? body.days.filter((day) => DAYS.has(day)) : [];
  const kind = body.kind === "sunrise" || body.kind === "sunset" ? body.kind : "clock";
  const latitude = Number(body.latitude);
  const longitude = Number(body.longitude);
  if (!body.routineId || !body.routineName || !body.timeZone) {
    return new Response("Invalid schedule", { status: 400 });
  }
  if (kind !== "clock") {
    if (!body.placeName || !Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      return new Response("Invalid schedule", { status: 400 });
    }
  } else if (!TIME.test(body.time)) {
    return new Response("Invalid schedule", { status: 400 });
  }
  const time = kind === "clock"
    ? body.time
    : (sunTime({
      kind,
      latitude,
      longitude,
      timeZone: body.timeZone,
      date: localParts(new Date(), body.timeZone).date,
    }) ?? "00:00");
  const record = {
    id: id ?? crypto.randomUUID(),
    routineId: body.routineId,
    routineName: body.routineName,
    time,
    days,
    timeZone: body.timeZone,
    enabled: body.enabled !== false,
    once: days.length === 0,
    kind,
    placeName: kind === "clock" ? null : body.placeName,
    latitude: kind === "clock" ? null : latitude,
    longitude: kind === "clock" ? null : longitude,
  };
  await env.DB.prepare(
    `INSERT INTO schedules (id, routine_id, routine_name, time, days, time_zone, enabled, once, enabled_at, kind, place_name, latitude, longitude)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET
       routine_id = excluded.routine_id,
       routine_name = excluded.routine_name,
       time = excluded.time,
       days = excluded.days,
       time_zone = excluded.time_zone,
       enabled = excluded.enabled,
       once = excluded.once,
       enabled_at = excluded.enabled_at,
       kind = excluded.kind,
       place_name = excluded.place_name,
       latitude = excluded.latitude,
       longitude = excluded.longitude`,
  ).bind(
    record.id,
    record.routineId,
    record.routineName,
    record.time,
    JSON.stringify(record.days),
    record.timeZone,
    record.enabled ? 1 : 0,
    record.once ? 1 : 0,
    new Date().toISOString(),
    record.kind,
    record.placeName,
    record.latitude,
    record.longitude,
  ).run();
  return json(record);
}

async function markMissed(env, schedules, startMs, endMs) {
  if (!(startMs <= endMs)) return;
  const candidates = [];
  schedules.forEach((schedule, index) => {
    for (const utcMs of dueOccurrences(schedule, startMs, endMs)) {
      // Rows saved before enabled_at existed have no timestamp and keep the old behavior.
      if (schedule.enabledAt != null && !(schedule.enabledAt < utcMs)) continue;
      candidates.push({ schedule, utcMs, index });
    }
  });
  candidates.sort((left, right) => left.utcMs - right.utcMs || left.index - right.index);
  for (const { schedule, utcMs } of candidates) {
    const minute = new Date(utcMs);
    const slot = slotKey(schedule, minute);
    const skipped = await env.DB.prepare("SELECT slot FROM skipped WHERE slot = ?").bind(slot).first();
    if (skipped) continue;
    const claimed = await env.DB.prepare("INSERT OR IGNORE INTO handled (slot) VALUES (?)").bind(slot).run();
    if ((claimed.meta?.changes ?? 0) === 0) continue;
    await recordRun(env, schedule, minute, "Missed");
    if (schedule.once) {
      await env.DB.prepare("UPDATE schedules SET enabled = 0 WHERE id = ?").bind(schedule.id).run();
    }
  }
}

async function recordRun(env, schedule, at, result) {
  await env.DB.prepare(
    "INSERT INTO runs (id, schedule_id, routine_id, routine_name, scheduled_for, result) VALUES (?, ?, ?, ?, ?, ?)",
  ).bind(crypto.randomUUID(), schedule.id, schedule.routineId, schedule.routineName, at.toISOString(), result).run();
}

async function trimRuns(env) {
  await env.DB.prepare(
    `DELETE FROM runs WHERE id NOT IN (
      SELECT id FROM runs ORDER BY scheduled_for DESC LIMIT 500
    )`,
  ).run();
}

function json(value) {
  return new Response(JSON.stringify(value), {
    headers: { "Content-Type": "application/json" },
  });
}
