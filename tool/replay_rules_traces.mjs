// Replays exact Dart-recorded WriteBatches and document writes against the REAL
// Firebase Firestore Emulator for:
//   --stage=1 (firestore.rules):        fullRestore, partialRestore, AND migration
//   --stage=2 (firestore.strict.rules): fullRestore AND partialRestore
//
// Usage:
//   flutter test test/rules_replay_dump_test.dart
//   firebase emulators:exec --only firestore --project lal-khata-f8a8a "node tool/replay_rules_traces.mjs --stage=1"
//   firebase emulators:exec --only firestore --config firebase.strict.json --project lal-khata-f8a8a "node tool/replay_rules_traces.mjs --stage=2"

import fs from 'node:fs';
import path from 'node:path';

const PROJECT = 'lal-khata-f8a8a';
const BASE = `http://127.0.0.1:8080/v1/projects/${PROJECT}/databases/(default)/documents`;
const DOC_ROOT = `projects/${PROJECT}/databases/(default)/documents`;

const stageArg = process.argv.find((a) => a.startsWith('--stage=')) ?? '--stage=1';
const STAGE = stageArg.split('=')[1];
const tracePath = path.resolve('build/rules_replay_traces.json');

if (!fs.existsSync(tracePath)) {
  console.error(`Missing trace file: ${tracePath}. Run flutter test test/rules_replay_dump_test.dart first.`);
  process.exit(1);
}

const traces = JSON.parse(fs.readFileSync(tracePath, 'utf8'));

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

function toRestWrite(op) {
  const fullName = `${DOC_ROOT}/${op.path}`;
  if (op.kind === 'delete') {
    return { delete: fullName };
  }
  const write = {
    update: {
      name: fullName,
      fields: op.fields,
    },
  };
  if (op.merge) {
    write.updateMask = { fieldPaths: Object.keys(op.fields) };
  }
  return write;
}

async function commitBatch(uid, batch) {
  if (batch.ops.length > 400) {
    throw new Error(`Batch #${batch.index} exceeded 400 ops (${batch.ops.length})`);
  }
  const writes = batch.ops.map(toRestWrite);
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

async function getDoc(uid, docPath) {
  const headers = {};
  if (uid) headers['Authorization'] = `Bearer ${makeJwt(uid)}`;
  const res = await fetch(`${BASE}/${docPath}`, { method: 'GET', headers });
  const text = await res.text();
  return { status: res.status, ok: res.ok, json: res.ok ? JSON.parse(text) : null, text };
}

async function listAllDocs(uid, colPath) {
  const headers = {};
  if (uid) headers['Authorization'] = `Bearer ${makeJwt(uid)}`;
  const all = [];
  let pageToken = null;
  while (true) {
    const qs = pageToken
      ? `pageSize=300&pageToken=${encodeURIComponent(pageToken)}`
      : 'pageSize=300';
    const res = await fetch(`${BASE}/${colPath}?${qs}`, { method: 'GET', headers });
    const text = await res.text();
    if (!res.ok) {
      throw new Error(`GET ${colPath} failed: HTTP ${res.status} ${text.slice(0, 200)}`);
    }
    const json = JSON.parse(text);
    if (Array.isArray(json.documents)) {
      all.push(...json.documents);
    }
    if (!json.nextPageToken) break;
    pageToken = json.nextPageToken;
  }
  return all;
}

let passed = 0;
let failed = 0;

async function replayScenario(label, scenario, { expectedEntries, expectedPeople, expectedTxns, expectedRecs, expectedItems, expectedSummaries, verifyPreExistingUnchanged = false }) {
  const { uid, setupBatches, replayBatches } = scenario;
  const batchSizes = replayBatches.map((b) => b.ops.length);
  console.log(`\n--- [${label} | Stage ${STAGE}] uid=${uid} setup=${setupBatches.length} batches, replay=${replayBatches.length} batches (sizes=[${batchSizes.join(', ')}]) ---`);

  // 1. Setup batches
  for (let i = 0; i < setupBatches.length; i++) {
    const b = setupBatches[i];
    const r = await commitBatch(uid, b);
    if (!r.ok) {
      console.error(`FAIL [${label} | Stage ${STAGE}]: setup batch #${i} (${b.ops.length} ops, first=${b.ops[0]?.kind} ${b.ops[0]?.path}) -> HTTP ${r.status}: ${r.text.slice(0, 300)}`);
      failed++;
      return false;
    }
  }

  let preExistingUserCt = null;
  let preExistingEntry0Ct = null;
  if (verifyPreExistingUnchanged) {
    preExistingUserCt = (await getDoc(uid, `users/${uid}`)).json?.fields?.ct?.stringValue;
    preExistingEntry0Ct = (await getDoc(uid, `users/${uid}/entries/e_0`)).json?.fields?.ct?.stringValue;
  }

  // 2. Cross-user check: another user MUST be denied replaying the first batch!
  if (replayBatches.length > 0) {
    const cross = await commitBatch('evilOtherUser', replayBatches[0]);
    if (cross.ok) {
      console.error(`FAIL [${label} | Stage ${STAGE}]: cross-user replay was unexpectedly ALLOWED!`);
      failed++;
      return false;
    }
  }

  // 3. Replay every app batch in EXACT recorded order
  let totalOps = 0;
  for (let i = 0; i < replayBatches.length; i++) {
    const b = replayBatches[i];
    totalOps += b.ops.length;
    const r = await commitBatch(uid, b);
    if (!r.ok) {
      const sampleOps = b.ops.slice(0, 5).map((o) => `${o.kind}${o.merge ? '(merge)' : ''} ${o.path}`).join(', ');
      console.error(`FAIL [${label} | Stage ${STAGE}]: replay batch #${i} (${b.ops.length} ops: [${sampleOps}]) -> HTTP ${r.status}: ${r.text.slice(0, 400)}`);
      failed++;
      return false;
    }
  }

  // 4. Exhaustive paginated post-replay verification on real emulator state
  const userRes = await getDoc(uid, `users/${uid}`);
  if (!userRes.ok) {
    console.error(`FAIL [${label} | Stage ${STAGE}]: post-replay users/${uid} unreadable -> HTTP ${userRes.status}`);
    failed++;
    return false;
  }
  const uFields = userRes.json?.fields ?? {};
  if (uFields.v?.integerValue !== '2' || !uFields.ct?.stringValue) {
    console.error(`FAIL [${label} | Stage ${STAGE}]: post-replay users/${uid} is not strict v2!`);
    failed++;
    return false;
  }
  if (uFields.displayName || uFields.openingCashPaisa || uFields.migrationState) {
    console.error(`FAIL [${label} | Stage ${STAGE}]: post-replay users/${uid} still has legacy/migration fields!`);
    failed++;
    return false;
  }
  if (verifyPreExistingUnchanged) {
    const afterUserCt = uFields.ct?.stringValue;
    const afterEntry0Ct = (await getDoc(uid, `users/${uid}/entries/e_0`)).json?.fields?.ct?.stringValue;
    if (afterUserCt !== preExistingUserCt || afterEntry0Ct !== preExistingEntry0Ct) {
      console.error(`FAIL [${label} | Stage ${STAGE}]: pre-existing doc was modified during partial restore!`);
      failed++;
      return false;
    }
  }

  const entries = await listAllDocs(uid, `users/${uid}/entries`);
  const summaries = await listAllDocs(uid, `users/${uid}/monthSummaries`);
  const people = await listAllDocs(uid, `users/${uid}/people`);
  const recs = await listAllDocs(uid, `users/${uid}/reconciliations`);
  const items = await listAllDocs(uid, `users/${uid}/listItems`);
  let totalTxns = 0;
  for (const p of people) {
    const pid = p.name.split('/').pop();
    const txns = await listAllDocs(uid, `users/${uid}/people/${pid}/txns`);
    totalTxns += txns.length;
    for (const t of txns) {
      if (t.fields?.v?.integerValue !== '2' || !t.fields?.ct?.stringValue) {
        console.error(`FAIL [${label} | Stage ${STAGE}]: non-v2 txn found under people/${pid}`);
        failed++;
        return false;
      }
    }
  }

  for (const [col, docs] of [['entries', entries], ['monthSummaries', summaries], ['people', people], ['reconciliations', recs], ['listItems', items]]) {
    for (const d of docs) {
      if (d.fields?.v?.integerValue !== '2' || !d.fields?.ct?.stringValue) {
        console.error(`FAIL [${label} | Stage ${STAGE}]: non-v2 doc found in ${col}`);
        failed++;
        return false;
      }
    }
  }

  if (
    entries.length !== expectedEntries ||
    people.length !== expectedPeople ||
    totalTxns !== expectedTxns ||
    recs.length !== expectedRecs ||
    items.length !== expectedItems ||
    summaries.length !== expectedSummaries
  ) {
    console.error(
      `FAIL [${label} | Stage ${STAGE}]: doc counts mismatch! got entries=${entries.length}/${expectedEntries}, people=${people.length}/${expectedPeople}, txns=${totalTxns}/${expectedTxns}, recs=${recs.length}/${expectedRecs}, items=${items.length}/${expectedItems}, summaries=${summaries.length}/${expectedSummaries}`
    );
    failed++;
    return false;
  }

  console.log(
    `PASS [${label} | Stage ${STAGE}]: ${replayBatches.length} batches (${totalOps} ops, sizes=[${batchSizes.join(', ')}]) accepted; emulator verified ${entries.length} entries, ${people.length} people, ${totalTxns} txns, ${recs.length} recs, ${items.length} items, ${summaries.length} summaries (all v2)`
  );
  passed++;
  return true;
}

async function main() {
  const fullExpected = {
    expectedEntries: 523,
    expectedPeople: 3,
    expectedTxns: 6,
    expectedRecs: 3,
    expectedItems: 6,
    expectedSummaries: 3,
  };
  const partialExpected = {
    expectedEntries: 523,
    expectedPeople: 3,
    expectedTxns: 5, // t_tanvir_2 skipped because linked e_linked_0 already existed!
    expectedRecs: 3,
    expectedItems: 6,
    expectedSummaries: 3,
    verifyPreExistingUnchanged: true,
  };

  if (STAGE === '1') {
    await replayScenario('fullRestore', traces.fullRestore, fullExpected);
    await replayScenario('partialRestore', traces.partialRestore, partialExpected);
    const migOk = await replayScenario('migration', traces.migration, fullExpected);
    if (migOk) {
      const stageDocs = await listAllDocs(traces.migration.uid, `users/${traces.migration.uid}/_v2Stage`);
      if (stageDocs.length !== 0) {
        console.error(`FAIL [migration | Stage 1]: _v2Stage not empty after migration (${stageDocs.length} left)`);
        failed++;
      } else {
        console.log(`PASS [migration | Stage 1]: _v2Stage cleanly emptied (0 docs left)`);
        passed++;
      }
    }
  } else if (STAGE === '2') {
    await replayScenario('fullRestore', traces.fullRestore, fullExpected);
    await replayScenario('partialRestore', traces.partialRestore, partialExpected);
  } else {
    throw new Error(`Unknown stage: ${STAGE}`);
  }

  console.log(`\nREPLAY_STAGE_${STAGE}_SUMMARY: ${passed} passed, ${failed} failed`);
  process.exit(failed > 0 ? 1 : 0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
