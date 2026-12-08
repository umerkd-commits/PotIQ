const encoder = new TextEncoder();

export const LIVE_MODES = new Set([
  "snooker_standard",
  "snooker_doubles_v1",
  "snooker_doubles_v2",
  "century",
  "team_century",
  "shootout",
  "points",
]);

export function randomHex(byteLength: number): string {
  if (!Number.isInteger(byteLength) || byteLength < 16 || byteLength > 64) {
    throw new Error("Invalid random byte length");
  }
  const bytes = crypto.getRandomValues(new Uint8Array(byteLength));
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join(
    "",
  );
}

export function makeBackupCode(): string {
  // 40 bits of randomness, grouped for manual transcription. Ambiguous glyphs
  // are removed only after generation; rejection sampling avoids modulo bias.
  const alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
  const max = Math.floor(256 / alphabet.length) * alphabet.length;
  let code = "";
  while (code.length < 10) {
    for (const byte of crypto.getRandomValues(new Uint8Array(16))) {
      if (byte < max) code += alphabet[byte % alphabet.length];
      if (code.length === 10) break;
    }
  }
  return `${code.slice(0, 5)}-${code.slice(5)}`;
}

export async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", encoder.encode(value));
  return Array.from(
    new Uint8Array(digest),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
}

export function validateMatchEnvelope(
  body: Record<string, unknown>,
): string | null {
  if (typeof body.game_mode !== "string" || !LIVE_MODES.has(body.game_mode)) {
    return "Unsupported game mode.";
  }
  if (
    body.settings !== undefined &&
    (!body.settings || typeof body.settings !== "object" ||
      Array.isArray(body.settings))
  ) {
    return "Settings must be an object.";
  }
  if (
    body.initial_snapshot !== undefined &&
    (!body.initial_snapshot || typeof body.initial_snapshot !== "object" ||
      Array.isArray(body.initial_snapshot))
  ) {
    return "Initial snapshot must be an object.";
  }
  return null;
}

export function normalizeBackupCode(value: string): string {
  return value.toUpperCase().replace(
    /[^23456789ABCDEFGHJKLMNPQRSTUVWXYZ]/g,
    "",
  );
}
