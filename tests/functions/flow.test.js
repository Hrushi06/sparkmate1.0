// Integration test for the swipe/match Cloud Functions, run inside the
// Functions + Firestore emulators:  cd tests/rules && npm run test:functions
const {test, before} = require("node:test");
const assert = require("node:assert");
const path = require("node:path");
const {createRequire} = require("node:module");
// Use the functions folder's own firebase-admin.
const fnRequire = createRequire(path.join(__dirname, "..", "..", "functions", "index.js"));
const {initializeApp} = fnRequire("firebase-admin/app");
const {getFirestore, FieldValue} = fnRequire("firebase-admin/firestore");

initializeApp({projectId: "demo-sparkmate"});
const db = getFirestore();

const waitFor = async (check, ms = 15000) => {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (await check()) return true;
    await new Promise((r) => setTimeout(r, 250));
  }
  return false;
};
const exists = (p) => db.doc(p).get().then((s) => s.exists);
const like = (from, to, kind = "liked") =>
  db.doc(`swipes/${from}/${kind}/${to}`).set({timestamp: FieldValue.serverTimestamp()});

before(async () => {
  for (const uid of ["a", "b", "c", "d", "free", "rich"]) {
    await db.doc(`users/${uid}`).set({name: uid, age: 25});
  }
  await db.doc("users/rich").set({isPremium: true}, {merge: true});
});

test("mutual like creates match + chat; one-sided like does not", async () => {
  await like("a", "b");
  await new Promise((r) => setTimeout(r, 2000));
  assert.equal(await exists("matches/a/users/b"), false);
  assert.ok(await exists("likes_received/b/from/a"), "reverse like index");

  await like("b", "a");
  assert.ok(await waitFor(() => exists("matches/a/users/b")), "match a->b");
  assert.ok(await exists("matches/b/users/a"), "match b->a");
  assert.ok(await exists("chats/a_b"), "chat created");
});

test("blocked users never match", async () => {
  await db.doc("users/d/blocked_users/c").set({blockedAt: new Date()});
  await like("c", "d");
  await like("d", "c");
  await new Promise((r) => setTimeout(r, 3000));
  assert.equal(await exists("matches/c/users/d"), false);
});

test("free users are cut off after 30 swipes; premium is not", async () => {
  for (let i = 0; i < 32; i++) {
    await db.doc(`swipes/free/passed/x${i}`).set({timestamp: FieldValue.serverTimestamp()});
    await db.doc(`swipes/rich/passed/x${i}`).set({timestamp: FieldValue.serverTimestamp()});
  }
  const countPassed = (uid) => db.collection(`swipes/${uid}/passed`).get().then((s) => s.size);
  assert.ok(await waitFor(async () => (await countPassed("free")) === 30, 30000),
      "free user's extra swipes deleted");
  assert.equal((await db.doc("swipe_counts/free").get()).data().count, 30);
  assert.equal(await countPassed("rich"), 32);
});

test("nobody matches with a banned account", async () => {
  await db.doc("users/banned").set({name: "banned", age: 30, isBanned: true});
  await like("banned", "d");
  await like("d", "banned");
  await new Promise((r) => setTimeout(r, 3000));
  assert.equal(await exists("matches/d/users/banned"), false);
});

test("free users get 1 super like per day", async () => {
  await like("a", "s1", "superLiked");
  await like("a", "s2", "superLiked");
  assert.ok(await waitFor(async () => !(await exists("swipes/a/superLiked/s2")) &&
      await exists("swipes/a/superLiked/s1")), "second super like removed");
});

test("pulse like carries the answer and pins both answers in the chat", async () => {
  const key = "2026-01-01";
  await db.doc(`daily_prompts/${key}`).set({
    questionText: "Ideal Sunday?",
    optionA: {emoji: "😴", label: "Sleep till noon"},
    optionB: {emoji: "🚗", label: "6 AM road trip"},
  });
  await db.doc(`daily_prompts/${key}/answers/c`).set({option: "A", take: "naps"});
  await db.doc(`daily_prompts/${key}/answers/a`).set({option: "B", take: "highway chai"});
  // What sendPulseLike writes.
  await db.doc("swipes/c/liked/a").set({
    timestamp: FieldValue.serverTimestamp(), source: "pulse",
    promptId: key, pulseAnswerId: `${key}_a`, reactionTag: "disagree",
  });
  assert.ok(await waitFor(async () =>
    (await db.doc("likes_received/a/from/c").get()).data()?.source === "pulse"));
  const received = (await db.doc("likes_received/a/from/c").get()).data();
  assert.equal(received.take, "highway chai");
  assert.equal(received.reactionTag, "disagree");

  await like("a", "c");
  assert.ok(await waitFor(() => exists("matches/a/users/c")));
  const chat = (await db.doc("chats/a_c").get()).data();
  assert.equal(chat.pulse.question, "Ideal Sunday?");
  assert.equal(chat.pulse.answers.a.take, "highway chai");
  assert.equal(chat.pulse.answers.c.label, "Sleep till noon");
});
