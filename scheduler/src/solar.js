const ZENITH = 90.833;

function rad(degrees) {
  return degrees * Math.PI / 180;
}

function deg(radians) {
  return radians * 180 / Math.PI;
}

function norm(value, modulus) {
  return ((value % modulus) + modulus) % modulus;
}

function dayOfYear(year, month, day) {
  const n1 = Math.floor(275 * month / 9);
  const n2 = Math.floor((month + 9) / 12);
  const n3 = 1 + Math.floor((year - 4 * Math.floor(year / 4) + 2) / 3);
  return n1 - (n2 * n3) + day - 30;
}

function utcHours(kind, latitude, longitude, year, month, day) {
  const n = dayOfYear(year, month, day);
  const lngHour = longitude / 15;
  const t = kind === "sunrise"
    ? n + ((6 - lngHour) / 24)
    : n + ((18 - lngHour) / 24);
  const meanAnomaly = (0.9856 * t) - 3.289;
  let trueLongitude = meanAnomaly
    + (1.916 * Math.sin(rad(meanAnomaly)))
    + (0.020 * Math.sin(rad(2 * meanAnomaly)))
    + 282.634;
  trueLongitude = norm(trueLongitude, 360);
  let rightAscension = deg(Math.atan(0.91764 * Math.tan(rad(trueLongitude))));
  rightAscension = norm(rightAscension, 360);
  const lQuadrant = Math.floor(trueLongitude / 90) * 90;
  const raQuadrant = Math.floor(rightAscension / 90) * 90;
  rightAscension = (rightAscension + (lQuadrant - raQuadrant)) / 15;
  const sinDec = 0.39782 * Math.sin(rad(trueLongitude));
  const cosDec = Math.cos(Math.asin(sinDec));
  const cosH = (Math.cos(rad(ZENITH)) - (sinDec * Math.sin(rad(latitude))))
    / (cosDec * Math.cos(rad(latitude)));
  if (cosH > 1 || cosH < -1) return null;
  let hourAngle = kind === "sunrise" ? 360 - deg(Math.acos(cosH)) : deg(Math.acos(cosH));
  hourAngle /= 15;
  const localMean = hourAngle + rightAscension - (0.06571 * t) - 6.622;
  return norm(localMean - lngHour, 24);
}

export function sunTime({ kind, latitude, longitude, timeZone, date }) {
  if (kind !== "sunrise" && kind !== "sunset") return null;
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (typeof timeZone !== "string" || timeZone.length === 0) return null;
  if (typeof date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return null;
  const [year, month, day] = date.split("-").map(Number);
  const hours = utcHours(kind, latitude, longitude, year, month, day);
  if (hours == null) return null;
  const roundedMinutes = Math.round(hours * 60);
  const instant = new Date(Date.UTC(year, month - 1, day) + roundedMinutes * 60_000);
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone,
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(instant);
  const value = (type) => parts.find((part) => part.type === type)?.value ?? "";
  return `${value("hour")}:${value("minute")}`;
}
