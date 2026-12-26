// Real Firebase Firestore Emulator security-rules test suite for BOTH stages:
//   Stage 1 (transition v1 + v2): node tool/test_firestore_rules.mjs --stage=1
//   Stage 2 (strict v2-only):     node tool/test_firestore_rules.mjs --stage=2

const PROJECT = 'lal-khata-f8a8a';
const BASE = `http://127.0.0.1:8080/v1/projects/${PROJECT}/databases/(default)/documents`;
const DOC_ROOT = `projects/${PROJECT}/databases/(default)/documents`;

const stageArg = process.argv.find((a) => a.startsWith('--stage=')) ?? '--stage=1';
const STAGE = stageArg.split('=')[1];

function makeJwt(uid) {
  const b64 = (obj) => Buffer.from(JSON.stringify(obj)).toString('base64url');
  const header = b64({ alg: 'none', typ: 'JWT' });
  const payload = b64({
    iss: `https://securetoken.google.com/${PROJECT}`,
    aud: PROJECT,
    sub: uid,
    user_id: uid,
    iat: Math.floor(Date.now() / 1000),
    exp: Math.floor(Date.now() / 1000) + 3600,
  });
  return `${header}.${payload}.`;
}

async function req(method, path, { uid = null, body = null } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (uid) headers['Authorization'] = `Bearer ${makeJwt(uid)}`;
  const res = await fetch(`${BASE}${path}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  return { status: res.status, ok: res.ok, text };
}

async function commitBatch(uid, writes) {
  const headers = { 'Content-Type': 'application/json' };
  if (uid) headers['Authorization'] = `Bearer ${makeJwt(uid)}`;
  const res = await fetch(`${BASE}:commit`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ writes }),
  });
  const text = await res.text();
  return { status: res.status, ok: res.ok, text };
}

let passed = 0;
let failed = 0;

async function check(name, fn) {
  try {
    await fn();
    console.log(`PASS [Stage ${STAGE}]: ${name}`);
    passed++;
  } catch (e) {
    console.error(`FAIL [Stage ${STAGE}]: ${name} -> ${e.message}`);
    failed++;
  }
}

function assertStatus(res, expectedOk, label) {
  if (res.ok !== expectedOk) {
    throw new Error(
      `${label}: expected ok=${expectedOk}, got HTTP ${res.status} (${res.text.slice(0, 220)})`
    );
  }
}

const VALID_CT = 'Ag' + 'A'.repeat(90); // 92 chars, valid bounded base64-like string
const VALID_SALT = 'S'.repeat(24); // >= 20 chars (128-bit base64 = 24 chars)
const NOW_TS = '2026-12-21T10:00:00Z';

function validE2eeFields(iterations = 600000) {
  return {
    mapValue: {
      fields: {
        keyVersion: { integerValue: '1' },
        kdf: { stringValue: 'pbkdf2-sha256' },
        kdfParams: {
          mapValue: {
            fields: {
              iterations: { integerValue: String(iterations) },
            },
          },
        },
        passSalt: { stringValue: VALID_SALT },
        wrappedDekPass: { stringValue: VALID_CT },
        recSalt: { stringValue: VALID_SALT },
        wrappedDekRec: { stringValue: VALID_CT },
      },
    },
  };
}

async function runStage1LegacyV1Tests() {
  // Exact 16 legacy v1 checks preserved to verify zero regressions in Stage 1.
  await check('v1: Signed-out read/write denied', async () => {
    assertStatus(await req('GET', '/users/userA'), false, 'signed-out read');
    assertStatus(
      await req('PATCH', '/users/userA', {
        body: { fields: { displayName: { stringValue: 'X' } } },
      }),
      false,
      'signed-out write'
    );
  });

  await check('v1: Owner creates users/userA with opening balances', async () => {
    const r = await req('PATCH', '/users/userA', {
      uid: 'userA',
      body: {
        fields: {
          displayName: { stringValue: 'রাফি' },
          openingCashPaisa: { integerValue: '150000' },
          openingBkashPaisa: { integerValue: '150000' },
          openingCardPaisa: { integerValue: '0' },
          openingDate: { stringValue: '2026-10-01' },
        },
      },
    });
    assertStatus(r, true, 'owner create user doc');
  });

  await check('v1: User B cannot read or write User A data', async () => {
    assertStatus(await req('GET', '/users/userA', { uid: 'userB' }), false, 'cross-user read user');
    assertStatus(
      await req('PATCH', '/users/userA/entries/e1', {
        uid: 'userB',
        body: {
          fields: {
            type: { stringValue: 'khoroch' },
            amountPaisa: { integerValue: '1000' },
            description: { stringValue: 'hack' },
            category: { stringValue: 'food' },
            source: { stringValue: 'cash' },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
          },
        },
      }),
      false,
      'cross-user write entry'
    );
  });

  await check('v1: Unknown collection denied even for owner', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/secretNotes/n1', {
        uid: 'userA',
        body: { fields: { text: { stringValue: 'hi' } } },
      }),
      false,
      'unknown subcollection'
    );
    assertStatus(
      await req('PATCH', '/globalStuff/g1', {
        uid: 'userA',
        body: { fields: { text: { stringValue: 'hi' } } },
      }),
      false,
      'unknown root collection'
    );
  });

  await check('v1: Valid jama, khoroch, month boundaries, update, delete', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/entries/j1', {
        uid: 'userA',
        body: {
          fields: {
            type: { stringValue: 'joma' },
            amountPaisa: { integerValue: '500000' },
            description: { stringValue: 'বেতন' },
            category: { stringValue: '' },
            source: { stringValue: 'bkash' },
            date: { stringValue: '2026-12-01' },
            monthKey: { stringValue: '2026-12' },
          },
        },
      }),
      true,
      'jama empty category on Dec 01'
    );
    assertStatus(
      await req('PATCH', '/users/userA/entries/k1', {
        uid: 'userA',
        body: {
          fields: {
            type: { stringValue: 'khoroch' },
            amountPaisa: { integerValue: '18000' },
            description: { stringValue: 'দুপুরের খাবার' },
            category: { stringValue: 'food' },
            source: { stringValue: 'cash' },
            date: { stringValue: '2026-12-31' },
            monthKey: { stringValue: '2026-12' },
          },
        },
      }),
      true,
      'khoroch with category on Dec 31'
    );
    assertStatus(
      await req('PATCH', '/users/userA/entries/k1', {
        uid: 'userA',
        body: {
          fields: {
            type: { stringValue: 'khoroch' },
            amountPaisa: { integerValue: '25000' },
            description: { stringValue: 'দুপুরের খাবার আপডেট' },
            category: { stringValue: 'food' },
            source: { stringValue: 'bkash' },
            date: { stringValue: '2026-11-30' },
            monthKey: { stringValue: '2026-11' },
          },
        },
      }),
      true,
      'update entry across month'
    );
    assertStatus(await req('DELETE', '/users/userA/entries/k1', { uid: 'userA' }), true, 'delete entry');
  });

  await check('v1: Negative, zero, double, and string amountPaisa denied', async () => {
    const baseFields = {
      type: { stringValue: 'khoroch' },
      description: { stringValue: 'test' },
      category: { stringValue: '' },
      source: { stringValue: 'cash' },
      date: { stringValue: '2026-12-21' },
      monthKey: { stringValue: '2026-12' },
    };
    assertStatus(
      await req('PATCH', '/users/userA/entries/bad1', {
        uid: 'userA',
        body: { fields: { ...baseFields, amountPaisa: { integerValue: '-100' } } },
      }),
      false,
      'negative int'
    );
    assertStatus(
      await req('PATCH', '/users/userA/entries/bad2', {
        uid: 'userA',
        body: { fields: { ...baseFields, amountPaisa: { integerValue: '0' } } },
      }),
      false,
      'zero int'
    );
    assertStatus(
      await req('PATCH', '/users/userA/entries/bad3', {
        uid: 'userA',
        body: { fields: { ...baseFields, amountPaisa: { doubleValue: 12.5 } } },
      }),
      false,
      'double amount'
    );
    assertStatus(
      await req('PATCH', '/users/userA/entries/bad4', {
        uid: 'userA',
        body: { fields: { ...baseFields, amountPaisa: { stringValue: '100' } } },
      }),
      false,
      'string amount'
    );
  });

  await check('v1: monthSummaries, people, txns (empty memo denied, fallback allowed)', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/monthSummaries/2026-12', {
        uid: 'userA',
        body: {
          fields: {
            monthKey: { stringValue: '2026-12' },
            totalJomaPaisa: { integerValue: '500000' },
            entryCount: { integerValue: '1' },
          },
        },
      }),
      true,
      'monthSummary write'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1', {
        uid: 'userA',
        body: {
          fields: {
            name: { stringValue: 'করিম' },
            phone: { stringValue: '' },
            note: { stringValue: '' },
            netBalancePaisa: { integerValue: '20000' },
            firstTxnDate: { stringValue: '2026-12-21' },
            lastTxnDate: { stringValue: '2026-12-21' },
            archived: { booleanValue: false },
          },
        },
      }),
      true,
      'person with empty note'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t_bad', {
        uid: 'userA',
        body: {
          fields: {
            amountPaisa: { integerValue: '20000' },
            deltaPaisa: { integerValue: '20000' },
            kind: { stringValue: 'pabo' },
            description: { stringValue: '' },
            date: { stringValue: '2026-12-21' },
          },
        },
      }),
      false,
      'txn empty description denied'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: {
          fields: {
            amountPaisa: { integerValue: '20000' },
            deltaPaisa: { integerValue: '20000' },
            kind: { stringValue: 'pabo' },
            description: { stringValue: 'পাবো' },
            date: { stringValue: '2026-12-21' },
          },
        },
      }),
      true,
      'txn non-empty fallback allowed'
    );
  });

  await check('v1: reconciliations with adjustmentPaisa & listItems create/toggle', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/reconciliations/2026-12-21', {
        uid: 'userA',
        body: {
          fields: {
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            source: { stringValue: 'cash' },
            bookPaisa: { integerValue: '280000' },
            countedPaisa: { integerValue: '280000' },
            differencePaisa: { integerValue: '0' },
            adjustmentPaisa: { integerValue: '-5000' },
            sealed: { booleanValue: true },
            noteCounts: { mapValue: { fields: { '1000': { integerValue: '2' } } } },
          },
        },
      }),
      true,
      'reconciliation write'
    );
    assertStatus(
      await req('PATCH', '/users/userA/listItems/l1', {
        uid: 'userA',
        body: {
          fields: {
            name: { stringValue: 'চাল' },
            estimatePaisa: { nullValue: null },
            checked: { booleanValue: false },
          },
        },
      }),
      true,
      'listItem create with null estimate'
    );
    assertStatus(
      await req('PATCH', '/users/userA/listItems/l1?updateMask.fieldPaths=checked', {
        uid: 'userA',
        body: { fields: { checked: { booleanValue: true } } },
      }),
      true,
      'listItem toggle checked'
    );
  });

  await check('v1: Owner updates Baki txn with valid positive int amount', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: {
          fields: {
            amountPaisa: { integerValue: '15000' },
            deltaPaisa: { integerValue: '15000' },
            kind: { stringValue: 'pabo' },
            description: { stringValue: 'আপডেট' },
            date: { stringValue: '2026-12-21' },
          },
        },
      }),
      true,
      'owner update txn'
    );
  });

  await check('v1: Invalid Baki txn updates denied', async () => {
    const base = {
      deltaPaisa: { integerValue: '10000' },
      kind: { stringValue: 'pabo' },
      description: { stringValue: 'ok' },
      date: { stringValue: '2026-12-21' },
    };
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: { fields: { ...base, amountPaisa: { integerValue: '0' } } },
      }),
      false,
      'zero amount update'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: { fields: { ...base, amountPaisa: { integerValue: '-500' } } },
      }),
      false,
      'negative amount update'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: { fields: { ...base, amountPaisa: { integerValue: '10000' }, description: { stringValue: '' } } },
      }),
      false,
      'empty desc update'
    );
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userA',
        body: { fields: { ...base, amountPaisa: { integerValue: '10000' }, kind: { stringValue: 'invalid' } } },
      }),
      false,
      'bad kind update'
    );
  });

  await check('v1: User B cannot update or delete User A Baki txn', async () => {
    assertStatus(
      await req('PATCH', '/users/userA/people/p1/txns/t1', {
        uid: 'userB',
        body: {
          fields: {
            amountPaisa: { integerValue: '10000' },
            deltaPaisa: { integerValue: '10000' },
            kind: { stringValue: 'pabo' },
            description: { stringValue: 'hack' },
            date: { stringValue: '2026-12-21' },
          },
        },
      }),
      false,
      'userB update txn'
    );
    assertStatus(await req('DELETE', '/users/userA/people/p1/txns/t1', { uid: 'userB' }), false, 'userB delete txn');
  });

  await check('v1: Linked Baki settle batch allowed', async () => {
    const r = await commitBatch('userA', [
      {
        update: {
          name: `${DOC_ROOT}/users/userA/people/p1/txns/t_linked`,
          fields: {
            amountPaisa: { integerValue: '40000' },
            deltaPaisa: { integerValue: '-40000' },
            kind: { stringValue: 'received' },
            description: { stringValue: 'টাকা পেলাম' },
            date: { stringValue: '2026-12-22' },
            ledgerEntryId: { stringValue: 'e_linked_1' },
          },
        },
      },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/people/p1`,
          fields: { lastTxnDate: { stringValue: '2026-12-22' } },
        },
        updateMask: { fieldPaths: ['lastTxnDate'] },
        updateTransforms: [{ fieldPath: 'netBalancePaisa', increment: { integerValue: '-40000' } }],
      },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/entries/e_linked_1`,
          fields: {
            type: { stringValue: 'joma' },
            amountPaisa: { integerValue: '40000' },
            description: { stringValue: 'বাকি আদায় · করিম' },
            category: { stringValue: '' },
            source: { stringValue: 'cash' },
            date: { stringValue: '2026-12-22' },
            monthKey: { stringValue: '2026-12' },
          },
        },
      },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/monthSummaries/2026-12`,
          fields: { monthKey: { stringValue: '2026-12' } },
        },
        updateMask: { fieldPaths: ['monthKey'] },
        updateTransforms: [
          { fieldPath: 'totalJomaPaisa', increment: { integerValue: '40000' } },
          { fieldPath: 'cashJomaPaisa', increment: { integerValue: '40000' } },
          { fieldPath: 'entryCount', increment: { integerValue: '1' } },
        ],
      },
    ]);
    assertStatus(r, true, 'linked settle batch create');
  });

  await check('v1: Linked Baki edit batch allowed', async () => {
    const r = await commitBatch('userA', [
      {
        update: {
          name: `${DOC_ROOT}/users/userA/people/p1/txns/t_linked`,
          fields: {
            amountPaisa: { integerValue: '30000' },
            deltaPaisa: { integerValue: '-30000' },
            kind: { stringValue: 'received' },
            description: { stringValue: 'আংশিক পেলাম' },
            date: { stringValue: '2026-12-22' },
            ledgerEntryId: { stringValue: 'e_linked_1' },
          },
        },
      },
      {
        transform: {
          document: `${DOC_ROOT}/users/userA/people/p1`,
          fieldTransforms: [{ fieldPath: 'netBalancePaisa', increment: { integerValue: '10000' } }],
        },
      },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/entries/e_linked_1`,
          fields: { amountPaisa: { integerValue: '30000' } },
        },
        updateMask: { fieldPaths: ['amountPaisa'] },
      },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/monthSummaries/2026-12`,
          fields: { monthKey: { stringValue: '2026-12' } },
        },
        updateMask: { fieldPaths: ['monthKey'] },
        updateTransforms: [
          { fieldPath: 'totalJomaPaisa', increment: { integerValue: '-10000' } },
          { fieldPath: 'cashJomaPaisa', increment: { integerValue: '-10000' } },
        ],
      },
    ]);
    assertStatus(r, true, 'linked edit batch');
  });

  await check('v1: Linked Baki delete batch allowed', async () => {
    const r = await commitBatch('userA', [
      { delete: `${DOC_ROOT}/users/userA/people/p1/txns/t_linked` },
      {
        transform: {
          document: `${DOC_ROOT}/users/userA/people/p1`,
          fieldTransforms: [{ fieldPath: 'netBalancePaisa', increment: { integerValue: '30000' } }],
        },
      },
      { delete: `${DOC_ROOT}/users/userA/entries/e_linked_1` },
      {
        update: {
          name: `${DOC_ROOT}/users/userA/monthSummaries/2026-12`,
          fields: { monthKey: { stringValue: '2026-12' } },
        },
        updateMask: { fieldPaths: ['monthKey'] },
        updateTransforms: [
          { fieldPath: 'totalJomaPaisa', increment: { integerValue: '-30000' } },
          { fieldPath: 'cashJomaPaisa', increment: { integerValue: '-30000' } },
          { fieldPath: 'entryCount', increment: { integerValue: '-1' } },
        ],
      },
    ]);
    assertStatus(r, true, 'linked delete batch');
  });

  await check('v1: User B cannot commit linked Baki+Ledger batch on User A', async () => {
    const r = await commitBatch('userB', [
      {
        update: {
          name: `${DOC_ROOT}/users/userA/people/p1/txns/t_hack`,
          fields: {
            amountPaisa: { integerValue: '10000' },
            deltaPaisa: { integerValue: '-10000' },
            kind: { stringValue: 'received' },
            description: { stringValue: 'hack' },
            date: { stringValue: '2026-12-22' },
            ledgerEntryId: { stringValue: 'e_hack' },
          },
        },
      },
    ]);
    assertStatus(r, false, 'cross-user linked batch denied');
  });

  await check('v1: Account delete order works cleanly', async () => {
    for (const p of [
      '/users/userA/entries/j1',
      '/users/userA/monthSummaries/2026-12',
      '/users/userA/people/p1/txns/t1',
      '/users/userA/people/p1',
      '/users/userA/reconciliations/2026-12-21',
      '/users/userA/listItems/l1',
      '/users/userA',
    ]) {
      assertStatus(await req('DELETE', p, { uid: 'userA' }), true, `delete ${p}`);
    }
  });

  await check('Stage 1 transition: v1 user doc accepts e2ee + migrationState=in_progress and _v2Stage works', async () => {
    assertStatus(
      await req('PATCH', '/users/migUser', {
        uid: 'migUser',
        body: {
          fields: {
            displayName: { stringValue: 'রাফি' },
            openingCashPaisa: { integerValue: '150000' },
            e2ee: validE2eeFields(600000),
            migrationState: { stringValue: 'in_progress' },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v1 user + e2ee + migrationState'
    );
    assertStatus(
      await req('PATCH', '/users/migUser/_v2Stage/entries__e1', {
        uid: 'migUser',
        body: {
          fields: {
            v: { integerValue: '2' },
            targetCollection: { stringValue: 'entries' },
            targetParentId: { stringValue: '' },
            targetDocId: { stringValue: 'e1' },
            docData: {
              mapValue: {
                fields: {
                  v: { integerValue: '2' },
                  ct: { stringValue: VALID_CT },
                  date: { stringValue: '2026-12-21' },
                  monthKey: { stringValue: '2026-12' },
                  createdAt: { timestampValue: NOW_TS },
                },
              },
            },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'owner writes encrypted _v2Stage doc'
    );
    assertStatus(
      await req('DELETE', '/users/migUser/_v2Stage/entries__e1', { uid: 'migUser' }),
      true,
      'owner deletes _v2Stage doc'
    );
    assertStatus(await req('DELETE', '/users/migUser', { uid: 'migUser' }), true, 'cleanup migUser');
  });
}

async function runV2Tests() {
  const uid = 'v2User';

  await check('v2: Signed-out and cross-user access denied', async () => {
    assertStatus(await req('GET', `/users/${uid}`), false, 'signed-out read');
    assertStatus(
      await req('PATCH', `/users/${uid}`, {
        uid: 'otherUser',
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            e2ee: validE2eeFields(600000),
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'cross-user v2 write'
    );
  });

  await check('v2: Valid encrypted writes pass across all 7 collections', async () => {
    assertStatus(
      await req('PATCH', `/users/${uid}`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            e2ee: validE2eeFields(600000),
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 users/{uid}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/e1`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 entries/{id}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/monthSummaries/2026-12`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            monthKey: { stringValue: '2026-12' },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 monthSummaries/{YYYY-MM}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/people/p1`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 people/{id}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/people/p1/txns/t1`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 people/{id}/txns/{id}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/reconciliations/2026-12-21`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 reconciliations/{date}'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/listItems/l1`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      true,
      'v2 listItems/{id}'
    );
  });

  await check('v2: Hybrid v2 docs with leaked plaintext fields are REJECTED (hasOnly)', async () => {
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/bad_plain`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
            amountPaisa: { integerValue: '50000' },
          },
        },
      }),
      false,
      'v2 entry with leaked amountPaisa'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/people/bad_p`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            updatedAt: { timestampValue: NOW_TS },
            name: { stringValue: 'তানভীর' },
          },
        },
      }),
      false,
      'v2 person with leaked name'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            e2ee: validE2eeFields(600000),
            updatedAt: { timestampValue: NOW_TS },
            displayName: { stringValue: 'রাফি' },
          },
        },
      }),
      false,
      'v2 user with leaked displayName'
    );
  });

  await check('v2: Weak KDF (< 600,000 iterations), short/oversized ct, and mismatched date/monthKey are REJECTED', async () => {
    assertStatus(
      await req('PATCH', `/users/${uid}`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            e2ee: validE2eeFields(10000),
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'weak KDF iterations'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/short_ct`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: 'tooShort' },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'short ct'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/huge_ct`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: 'A'.repeat(9000) },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'oversized ct > 8192'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/bad_date`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            ct: { stringValue: VALID_CT },
            date: { stringValue: '2026-11-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'date/monthKey mismatch'
    );
  });

  await check('v2: Owner can delete all v2 subcollections then users/{uid}', async () => {
    for (const p of [
      `/users/${uid}/entries/e1`,
      `/users/${uid}/monthSummaries/2026-12`,
      `/users/${uid}/people/p1/txns/t1`,
      `/users/${uid}/people/p1`,
      `/users/${uid}/reconciliations/2026-12-21`,
      `/users/${uid}/listItems/l1`,
      `/users/${uid}`,
    ]) {
      assertStatus(await req('DELETE', p, { uid }), true, `delete ${p}`);
    }
  });
}

async function runStage2StrictOnlyRejections() {
  const uid = 'strictUser';

  await check('Stage 2 strict: ALL legacy v1 plaintext writes are DENIED across every collection', async () => {
    assertStatus(
      await req('PATCH', `/users/${uid}`, {
        uid,
        body: {
          fields: {
            displayName: { stringValue: 'রাফি' },
            openingCashPaisa: { integerValue: '150000' },
          },
        },
      }),
      false,
      'strict denies v1 user'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/e1`, {
        uid,
        body: {
          fields: {
            type: { stringValue: 'khoroch' },
            amountPaisa: { integerValue: '18000' },
            description: { stringValue: 'খাবার' },
            category: { stringValue: 'food' },
            source: { stringValue: 'cash' },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
          },
        },
      }),
      false,
      'strict denies v1 entry'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/monthSummaries/2026-12`, {
        uid,
        body: {
          fields: {
            monthKey: { stringValue: '2026-12' },
            totalJomaPaisa: { integerValue: '500000' },
            entryCount: { integerValue: '1' },
          },
        },
      }),
      false,
      'strict denies v1 monthSummary'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/people/p1`, {
        uid,
        body: {
          fields: {
            name: { stringValue: 'করিম' },
            netBalancePaisa: { integerValue: '20000' },
            firstTxnDate: { stringValue: '2026-12-21' },
            lastTxnDate: { stringValue: '2026-12-21' },
          },
        },
      }),
      false,
      'strict denies v1 person'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/people/p1/txns/t1`, {
        uid,
        body: {
          fields: {
            amountPaisa: { integerValue: '20000' },
            deltaPaisa: { integerValue: '20000' },
            kind: { stringValue: 'pabo' },
            description: { stringValue: 'বাকি' },
            date: { stringValue: '2026-12-21' },
          },
        },
      }),
      false,
      'strict denies v1 txn'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/reconciliations/2026-12-21`, {
        uid,
        body: {
          fields: {
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            source: { stringValue: 'cash' },
            bookPaisa: { integerValue: '280000' },
            countedPaisa: { integerValue: '280000' },
            differencePaisa: { integerValue: '0' },
            sealed: { booleanValue: true },
            noteCounts: { mapValue: { fields: {} } },
          },
        },
      }),
      false,
      'strict denies v1 reconciliation'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/listItems/l1`, {
        uid,
        body: {
          fields: {
            name: { stringValue: 'চাল' },
            estimatePaisa: { integerValue: '12000' },
            checked: { booleanValue: false },
          },
        },
      }),
      false,
      'strict denies v1 listItem'
    );
  });

  await check('Stage 2 strict: v != 2, _v2Stage, and unknown collections are DENIED', async () => {
    assertStatus(
      await req('PATCH', `/users/${uid}/entries/v1_explicit`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '1' },
            ct: { stringValue: VALID_CT },
            date: { stringValue: '2026-12-21' },
            monthKey: { stringValue: '2026-12' },
            createdAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      'v == 1 rejected'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/_v2Stage/s1`, {
        uid,
        body: {
          fields: {
            v: { integerValue: '2' },
            targetCollection: { stringValue: 'entries' },
            targetParentId: { stringValue: '' },
            targetDocId: { stringValue: 'e1' },
            docData: { mapValue: { fields: { v: { integerValue: '2' }, ct: { stringValue: VALID_CT } } } },
            updatedAt: { timestampValue: NOW_TS },
          },
        },
      }),
      false,
      '_v2Stage denied in strict rules'
    );
    assertStatus(
      await req('PATCH', `/users/${uid}/unknownCol/x1`, {
        uid,
        body: { fields: { v: { integerValue: '2' }, ct: { stringValue: VALID_CT } } },
      }),
      false,
      'unknown subcollection denied'
    );
  });
}

async function main() {
  if (STAGE === '1') {
    await runStage1LegacyV1Tests();
    await runV2Tests();
  } else if (STAGE === '2') {
    await runV2Tests();
    await runStage2StrictOnlyRejections();
  } else {
    throw new Error(`Unknown stage: ${STAGE}`);
  }
  console.log(`STAGE_${STAGE}_SUMMARY: ${passed} passed, ${failed} failed`);
  process.exit(failed > 0 ? 1 : 0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
