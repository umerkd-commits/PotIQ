import {
  makeBackupCode,
  normalizeBackupCode,
  randomHex,
  sha256Hex,
  validateMatchEnvelope,
} from "./core.ts";

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

Deno.test("invite tokens are cryptographically random hex with the requested size", () => {
  const token = randomHex(32);
  assert(/^[a-f0-9]{64}$/.test(token), "token format or length was invalid");
  assert(token !== randomHex(32), "independent tokens unexpectedly matched");
});

Deno.test("backup codes are readable, fixed-length and normalized consistently", () => {
  const code = makeBackupCode();
  assert(
    /^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{5}-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{5}$/
      .test(code),
    "backup format was invalid",
  );
  assert(
    normalizeBackupCode(code.toLowerCase()) === code.replace("-", ""),
    "normalization was inconsistent",
  );
});

Deno.test("the same secret always yields the same SHA-256 digest", async () => {
  const first = await sha256Hex("sample-secret");
  assert(/^[a-f0-9]{64}$/.test(first), "digest format was invalid");
  assert(
    first === await sha256Hex("sample-secret"),
    "identical secrets yielded different digests",
  );
  assert(
    first !== await sha256Hex("other-secret"),
    "different secrets yielded the same digest",
  );
});

Deno.test("creation envelope rejects unknown modes and non-object settings", () => {
  assert(
    validateMatchEnvelope({ game_mode: "snooker_standard" }) === null,
    "valid mode was rejected",
  );
  assert(
    validateMatchEnvelope({ game_mode: "made_up" }) ===
      "Unsupported game mode.",
    "unknown mode was accepted",
  );
  assert(
    validateMatchEnvelope({ game_mode: "points", settings: [] }) ===
      "Settings must be an object.",
    "array settings were accepted",
  );
});
