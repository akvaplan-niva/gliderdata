export interface NmeaCoords {
  lat: number;
  lon: number;
}

const MAX_SENTINEL_ABS = 690000;

/**
 * Parse a numeric or string value into a finite number, or return null.
 */
export function toFiniteNumber(value: unknown): number | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (typeof value === "number") {
    if (!Number.isFinite(value)) return null;
    return value === 0 ? 0 : value;
  }
  if (typeof value === "string") {
    const trimmed = value.trim();
    if (trimmed === "") {
      return null;
    }
    const num = Number(trimmed);
    if (!Number.isFinite(num)) return null;
    return num === 0 ? 0 : num;
  }
  return null;
}

/**
 * Convert Slocum NMEA DDMM.MMMM (or DDDMM.MMMM) to decimal degrees rounded to 6 decimal places.
 * Rejects non-finite values, sentinel values (|nmea| >= 690000, e.g. 69696969), and minutes >= 60.
 */
export function nmeaToDecimal(nmea: unknown): number | null {
  const num = toFiniteNumber(nmea);
  if (num === null) {
    return null;
  }
  const abs = Math.abs(num);
  if (abs >= MAX_SENTINEL_ABS) {
    return null;
  }
  const sign = num < 0 ? -1 : 1;
  const deg = Math.trunc(abs / 100);
  const min = abs - deg * 100;
  if (min < 0 || min >= 60) {
    return null;
  }
  const dd = sign * (deg + min / 60);
  if (!Number.isFinite(dd)) {
    return null;
  }
  const rounded = Number(dd.toFixed(6));
  return rounded === 0 ? 0 : rounded;
}

/**
 * Parse and validate an NMEA latitude value into WGS84 decimal degrees [-90, 90].
 */
export function parseNmeaLat(nmea: unknown): number | null {
  const dd = nmeaToDecimal(nmea);
  if (dd === null || Math.abs(dd) > 90) {
    return null;
  }
  return dd;
}

/**
 * Parse and validate an NMEA longitude value into WGS84 decimal degrees [-180, 180].
 */
export function parseNmeaLon(nmea: unknown): number | null {
  const dd = nmeaToDecimal(nmea);
  if (dd === null || Math.abs(dd) > 180) {
    return null;
  }
  return dd;
}

/**
 * Parse and validate an NMEA (lat, lon) pair. Returns null if either coordinate is invalid.
 */
export function parseNmeaCoords(
  latNmea: unknown,
  lonNmea: unknown,
): NmeaCoords | null {
  const lat = parseNmeaLat(latNmea);
  const lon = parseNmeaLon(lonNmea);
  if (lat === null || lon === null) {
    return null;
  }
  return { lat, lon };
}
