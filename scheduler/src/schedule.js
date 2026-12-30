import { sunTime } from "./solar.js";

const WEEKDAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
const EIGHT_WEEKS_MS = 60 * 24 * 7 * 8 * 60_000;
const formatters = new Map();

function formatterFor(timeZone) {
  let formatter = formatters.get(timeZone);
  if (!formatter) {
    formatter = new Intl.DateTimeFormat("en-GB", {
      timeZone,
      weekday: "short",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    });
    formatters.set(timeZone, formatter);
  }
  return formatter;
}

function pad(value) {
  return String(value).padStart(2, "0");
}

export function localParts(date, timeZone) {
  const parts = formatterFor(timeZone).formatToParts(date);
  const value = (type) => parts.find((part) => part.type === type)?.value ?? "";
  const weekday = value("weekday").slice(0, 3).toLowerCase();
  return {
    date: `${value("year")}-${value("month")}-${value("day")}`,
    time: `${value("hour")}:${value("minute")}`,
    weekday: WEEKDAYS.includes(weekday) ? weekday : weekday,
  };
}

export function scheduleKind(schedule) {
  return schedule.kind === "sunrise" || schedule.kind === "sunset" ? schedule.kind : "clock";
}

export function occurrenceTime(schedule, date) {
  const kind = scheduleKind(schedule);
  if (kind === "clock") return schedule.time;
  const local = localParts(date, schedule.timeZone);
  return sunTime({
    kind,
    latitude: schedule.latitude,
    longitude: schedule.longitude,
    timeZone: schedule.timeZone,
    date: local.date,
  });
}

export function occurrenceTimeOnDate(schedule, dateStr) {
  const kind = scheduleKind(schedule);
  if (kind === "clock") return schedule.time;
  return sunTime({
    kind,
    latitude: schedule.latitude,
    longitude: schedule.longitude,
    timeZone: schedule.timeZone,
    date: dateStr,
  });
}

export function isDue(schedule, date) {
  if (!schedule.enabled) return false;
  const local = localParts(date, schedule.timeZone);
  const time = occurrenceTime(schedule, date);
  if (time == null || local.time !== time) return false;
  if (schedule.once || schedule.days.length === 0) return true;
  return schedule.days.includes(local.weekday);
}

export function slotKey(schedule, date) {
  const local = localParts(date, schedule.timeZone);
  const time = occurrenceTime(schedule, date) ?? schedule.time;
  return `${schedule.id}|${local.date}|${time}`;
}

function isOneTime(schedule) {
  return Boolean(schedule.once) || schedule.days.length === 0;
}

function addLocalDays(dateStr, days) {
  const [year, month, day] = dateStr.split("-").map(Number);
  const shifted = new Date(Date.UTC(year, month - 1, day + days));
  return `${shifted.getUTCFullYear()}-${pad(shifted.getUTCMonth() + 1)}-${pad(shifted.getUTCDate())}`;
}

function offsetMsAt(utcMs, timeZone) {
  const local = localParts(new Date(utcMs), timeZone);
  const [year, month, day] = local.date.split("-").map(Number);
  const [hour, minute] = local.time.split(":").map(Number);
  return Date.UTC(year, month - 1, day, hour, minute) - utcMs;
}

function utcTimesForLocal(dateStr, timeStr, timeZone) {
  const [year, month, day] = dateStr.split("-").map(Number);
  const [hour, minute] = timeStr.split(":").map(Number);
  if (![year, month, day, hour, minute].every(Number.isFinite)) return [];
  const localAsUtc = Date.UTC(year, month - 1, day, hour, minute);
  const guess = localAsUtc - offsetMsAt(localAsUtc, timeZone);
  const refined = localAsUtc - offsetMsAt(guess, timeZone);
  const matches = [];
  for (const candidate of [refined - 3_600_000, refined, refined + 3_600_000]) {
    const local = localParts(new Date(candidate), timeZone);
    if (local.date === dateStr && local.time === timeStr) matches.push(candidate);
  }
  return [...new Set(matches)].sort((left, right) => left - right);
}

export function dueOccurrences(schedule, startMs, endMs) {
  if (!schedule.enabled || startMs > endMs) return [];
  const firstDate = localParts(new Date(startMs), schedule.timeZone).date;
  const lastDate = localParts(new Date(endMs), schedule.timeZone).date;
  const found = [];
  for (let dateStr = firstDate; dateStr <= lastDate; dateStr = addLocalDays(dateStr, 1)) {
    const time = occurrenceTimeOnDate(schedule, dateStr);
    if (time == null) continue;
    for (const utcMs of utcTimesForLocal(dateStr, time, schedule.timeZone)) {
      if (utcMs < startMs || utcMs > endMs) continue;
      if (!isDue(schedule, new Date(utcMs))) continue;
      found.push(utcMs);
    }
  }
  return found;
}

// No time zone is more than 14 hours ahead of UTC, so a later local date
// cannot produce an instant earlier than this margin before its UTC midnight.
const MAX_AHEAD_OF_UTC_MS = 16 * 3_600_000;

export function nextRuns(schedules, from, limit, skipped = new Set()) {
  const found = [];
  const emittedOnce = new Set();
  const queuedOnce = new Set();
  const cursor = new Date(from.getTime());
  cursor.setUTCSeconds(0, 0);
  const windowStart = cursor.getTime() + 60_000;
  const windowEnd = cursor.getTime() + EIGHT_WEEKS_MS;
  const enabled = schedules
    .map((schedule, index) => ({ schedule, index }))
    .filter(({ schedule }) => schedule.enabled);
  if (enabled.length === 0 || limit <= 0) return [];

  let minDate = null;
  let maxDate = null;
  for (const { schedule } of enabled) {
    const startDate = localParts(new Date(windowStart), schedule.timeZone).date;
    const endDate = localParts(new Date(windowEnd), schedule.timeZone).date;
    if (minDate === null || startDate < minDate) minDate = startDate;
    if (maxDate === null || endDate > maxDate) maxDate = endDate;
  }

  let pending = [];
  const emitBefore = (cutoff) => {
    pending.sort((left, right) => left.utcMs - right.utcMs || left.index - right.index);
    let consumed = 0;
    while (consumed < pending.length && pending[consumed].utcMs < cutoff) {
      const candidate = pending[consumed];
      consumed += 1;
      if (isOneTime(candidate.schedule) && emittedOnce.has(candidate.schedule)) continue;
      found.push({
        scheduleId: candidate.schedule.id,
        routineId: candidate.schedule.routineId,
        routineName: candidate.schedule.routineName,
        at: new Date(candidate.utcMs).toISOString(),
      });
      if (isOneTime(candidate.schedule)) emittedOnce.add(candidate.schedule);
      if (found.length === limit) return true;
    }
    pending = pending.slice(consumed);
    return false;
  };

  for (let dateStr = minDate; dateStr <= maxDate; dateStr = addLocalDays(dateStr, 1)) {
    for (const { schedule, index } of enabled) {
      if (queuedOnce.has(schedule)) continue;
      const time = occurrenceTimeOnDate(schedule, dateStr);
      if (time == null) continue;
      for (const utcMs of utcTimesForLocal(dateStr, time, schedule.timeZone)) {
        if (utcMs < windowStart || utcMs > windowEnd) continue;
        if (!isDue(schedule, new Date(utcMs))) continue;
        if (skipped.has(slotKey(schedule, new Date(utcMs)))) continue;
        pending.push({ schedule, utcMs, index });
        if (isOneTime(schedule)) {
          queuedOnce.add(schedule);
          break;
        }
      }
    }
    const [year, month, day] = dateStr.split("-").map(Number);
    const earliestLater = Date.UTC(year, month - 1, day + 1) - MAX_AHEAD_OF_UTC_MS;
    if (emitBefore(earliestLater)) return found;
    if (queuedOnce.size === enabled.length) break;
  }

  emitBefore(Infinity);
  return found;
}
