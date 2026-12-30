import { describe, expect, it } from "vitest";
import { sunTime } from "../src/solar.js";

describe("sunTime", () => {
  it("returns Manchester sunrise and sunset on 30 Dec 2026", () => {
    expect(sunTime({
      kind: "sunrise",
      latitude: 53.4808,
      longitude: -2.2426,
      timeZone: "Europe/London",
      date: "2026-12-30",
    })).toBe("08:25");
    expect(sunTime({
      kind: "sunset",
      latitude: 53.4808,
      longitude: -2.2426,
      timeZone: "Europe/London",
      date: "2026-12-30",
    })).toBe("15:58");
  });

  it("returns London sunrise and sunset on 21 Jun 2026", () => {
    expect(sunTime({
      kind: "sunrise",
      latitude: 51.5074,
      longitude: -0.1278,
      timeZone: "Europe/London",
      date: "2026-06-21",
    })).toBe("04:43");
    expect(sunTime({
      kind: "sunset",
      latitude: 51.5074,
      longitude: -0.1278,
      timeZone: "Europe/London",
      date: "2026-06-21",
    })).toBe("21:21");
  });

  it("returns null when the sun does not rise", () => {
    expect(sunTime({
      kind: "sunrise",
      latitude: 78.2232,
      longitude: 15.6267,
      timeZone: "Arctic/Longyearbyen",
      date: "2026-12-21",
    })).toBeNull();
  });
});
