#!/usr/bin/env node
// Local-only HTTP smoke test for the account_deletion Edge Function.
// Signup, login, and Edge Function calls use the anon key. The local service
// key is used only by this test harness to confirm email for its random test
// users and to remove the exact test rows/accounts. It is never sent to the
// Edge Function or a production endpoint.

import { randomBytes } from 'node:crypto';

const baseUrl = process.env.POTIQ_LOCAL_SUPABASE_URL ?? 'http://127.0.0.1:54321';
const anonKey = process.env.POTIQ_LOCAL_ANON_KEY;
const cleanupKey = process.env.POTIQ_LOCAL_SERVICE_ROLE_KEY;

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function requireLocalUrl(value) {
  const url = new URL(value);
  assert(
    ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname),
    'Refusing to run against a non-loopback Supabase URL.',
  );
  assert(url.protocol === 'http:' || url.protocol === 'https:', 'Unsupported URL protocol.');
  return url.origin;
}

async function readJson(response) {
  const text = await response.text();
  try {
    return text.length === 0 ? null : JSON.parse(text);
  } catch {
    throw new Error(`Local Supabase returned non-JSON response (${response.status}).`);
  }
}

const root = requireLocalUrl(baseUrl);
assert(anonKey, 'Set POTIQ_LOCAL_ANON_KEY for the local Supabase project.');
assert(cleanupKey, 'Set POTIQ_LOCAL_SERVICE_ROLE_KEY for exact local cleanup only.');

const created = [];
const createdRequestIds = new Set();
const makeUser = async () => {
  const suffix = randomBytes(12).toString('hex');
  const email = `potiq-deletion-smoke-${suffix}@example.invalid`;
  const password = `${randomBytes(24).toString('base64url')}Aa1!`;
  const response = await fetch(`${root}/auth/v1/signup`, {
    method: 'POST',
    headers: { apikey: anonKey, 'content-type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const body = await readJson(response);
  const userId = body?.user?.id ?? body?.id;
  let accessToken = body?.session?.access_token;
  if (typeof userId === 'string') created.push({ userId });
  if (!response.ok || typeof userId !== 'string') {
    throw new Error('Local public signup failed.');
  }
  if (typeof accessToken !== 'string') {
    // Local Auth may require email confirmation. Confirm only the random
    // account created above, then obtain its session through the public API.
    const confirm = await fetch(`${root}/auth/v1/admin/users/${encodeURIComponent(userId)}`, {
      method: 'PUT',
      headers: { apikey: cleanupKey, authorization: `Bearer ${cleanupKey}`, 'content-type': 'application/json' },
      body: JSON.stringify({ email_confirm: true }),
    });
    if (!confirm.ok) throw new Error('Could not confirm the temporary local signup account.');
    const login = await fetch(`${root}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: { apikey: anonKey, 'content-type': 'application/json' },
      body: JSON.stringify({ email, password }),
    });
    const session = await readJson(login);
    accessToken = session?.access_token;
    if (!login.ok || typeof accessToken !== 'string') {
      throw new Error('Temporary local signup could not obtain an authenticated session.');
    }
  }
  return { userId, accessToken };
};

async function invoke(action, token, confirmation) {
  return fetch(`${root}/functions/v1/account_deletion`, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      ...(token ? { authorization: `Bearer ${token}` } : {}),
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      action,
      ...(confirmation === undefined ? {} : { confirmation }),
    }),
  });
}

async function deleteOwnRequest(requestId, accessToken) {
  const response = await fetch(
    `${root}/rest/v1/account_deletion_requests?id=eq.${encodeURIComponent(requestId)}`,
    {
      method: 'DELETE',
      headers: {
        apikey: anonKey,
        authorization: `Bearer ${accessToken}`,
        prefer: 'return=minimal',
      },
    },
  );
  // Normal users are intentionally not allowed to delete request rows; this is
  // expected to fail and is used as an authorization assertion, not cleanup.
  return response;
}

async function cleanup() {
  let firstError;
  for (const requestId of createdRequestIds) {
    try {
      const response = await fetch(
        `${root}/rest/v1/account_deletion_requests?id=eq.${encodeURIComponent(requestId)}`,
        {
          method: 'DELETE',
          headers: {
            apikey: cleanupKey,
            authorization: `Bearer ${cleanupKey}`,
            prefer: 'return=minimal',
          },
        },
      );
      if (!response.ok) throw new Error('Could not remove the exact local smoke request row.');
    } catch (error) {
      firstError ??= error;
    }
  }
  for (const user of [...created].reverse()) {
    try {
      const response = await fetch(`${root}/auth/v1/admin/users/${encodeURIComponent(user.userId)}`, {
        method: 'DELETE',
        headers: { apikey: cleanupKey, authorization: `Bearer ${cleanupKey}` },
      });
      if (!response.ok && response.status !== 404) {
        throw new Error('Could not remove a local smoke test account.');
      }
    } catch (error) {
      firstError ??= error;
    }
  }
  if (firstError) throw firstError;
}

let testError;
try {
  const [owner, other] = await Promise.all([makeUser(), makeUser()]);

  const unauthenticated = await invoke('status');
  assert(unauthenticated.status === 401, 'Unauthenticated status access was not rejected.');

  const missingConfirmation = await invoke('submit', owner.accessToken, 'delete');
  assert(
    missingConfirmation.status === 400,
    'Deletion submission did not require the exact DELETE confirmation.',
  );

  const firstSubmit = await invoke('submit', owner.accessToken, 'DELETE');
  assert(firstSubmit.ok, 'Authenticated request submission failed.');
  const firstBody = await readJson(firstSubmit);
  const firstRequest = firstBody?.request;
  assert(typeof firstRequest?.id === 'string', 'Submission did not return a request ID.');
  assert(firstRequest.status === 'pending', 'New request was not pending.');
  createdRequestIds.add(firstRequest.id);

  const repeatedSubmit = await invoke('submit', owner.accessToken, 'DELETE');
  assert(repeatedSubmit.ok, 'Repeated request submission failed.');
  const repeatedBody = await readJson(repeatedSubmit);
  assert(repeatedBody?.request?.id === firstRequest.id, 'Repeated submission created a second active request.');

  const ownerStatusResponse = await invoke('status', owner.accessToken);
  assert(ownerStatusResponse.ok, 'Owner status request failed.');
  const ownerStatus = await readJson(ownerStatusResponse);
  assert(
    Array.isArray(ownerStatus?.requests) && ownerStatus.requests.length === 1 &&
      ownerStatus.requests[0].id === firstRequest.id,
    'Owner status did not return its own request.',
  );

  const otherStatusResponse = await invoke('status', other.accessToken);
  assert(otherStatusResponse.ok, 'Other-user status request failed.');
  const otherStatus = await readJson(otherStatusResponse);
  assert(
    Array.isArray(otherStatus?.requests) && !otherStatus.requests.some((row) => row.id === firstRequest.id),
    'Another user could read the owner request through the Edge Function.',
  );

  const rowDeleteAttempt = await deleteOwnRequest(firstRequest.id, other.accessToken);
  assert(
    [204, 401, 403].includes(rowDeleteAttempt.status),
    'Protected request deletion returned an unexpected status.',
  );
  const afterDeleteAttempt = await invoke('status', owner.accessToken);
  const afterDeleteBody = await readJson(afterDeleteAttempt);
  assert(
    afterDeleteBody?.requests?.some((row) => row.id === firstRequest.id),
    'An authenticated user directly deleted a protected request row.',
  );

  console.log('PASS: unauthenticated request denied');
  console.log('PASS: exact DELETE confirmation required');
  console.log('PASS: authenticated submit and idempotent repeat');
  console.log('PASS: owner can read own request; other user cannot');
  console.log('PASS: authenticated user cannot delete protected request row');
} catch (error) {
  testError = error;
} finally {
  try {
    await cleanup();
  } catch (error) {
    testError ??= error;
  }
}

if (testError) {
  // Intentionally print no email, token, key, or response body.
  console.error(`FAIL: ${testError instanceof Error ? testError.message : 'local smoke failed'}`);
  process.exitCode = 1;
} else {
  console.log('PASS: exact smoke request rows and temporary accounts cleaned up');
}
