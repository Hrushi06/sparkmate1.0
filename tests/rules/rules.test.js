// Security-rules tests for SparkMate. Run with:  cd tests/rules && npm test
// (starts the Firestore + Storage emulators; needs Java installed)

const {test, before, after, beforeEach} = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {
  doc, getDoc, setDoc, updateDoc, deleteDoc, addDoc, collection,
  serverTimestamp, arrayUnion, increment,
} = require("firebase/firestore");
const {ref, uploadBytes, getBytes} = require("firebase/storage");

const ROOT = path.join(__dirname, "..", "..");
const ALICE = "alice";
const BOB = "bob";
const EVE = "eve";
const CHAT = [ALICE, BOB].sort().join("_");
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-sparkmate",
    firestore: {rules: fs.readFileSync(path.join(ROOT, "firestore.rules"), "utf8")},
    storage: {rules: fs.readFileSync(path.join(ROOT, "storage.rules"), "utf8")},
  });
});

after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  // Seed as admin: Alice and Bob are matched, Eve is a stranger.
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const uid of [ALICE, BOB, EVE]) {
      await setDoc(doc(db, `users/${uid}`), {name: uid, age: 25, bio: "hi"});
    }
    await setDoc(doc(db, `matches/${ALICE}/users/${BOB}`), {matchedAt: new Date()});
    await setDoc(doc(db, `matches/${BOB}/users/${ALICE}`), {matchedAt: new Date()});
    await setDoc(doc(db, `chats/${CHAT}`), {users: [ALICE, BOB]});
    await setDoc(doc(db, `chats/${CHAT}/messages/m1`), {
      senderId: BOB, text: "hey", seen: false, timestamp: new Date(),
    });
    await setDoc(doc(db, `stories/s1`), {uid: BOB, imageUrl: "x", viewedBy: []});
    await setDoc(doc(db, `daily_prompts/2026-01-01`), {questionText: "Tea or coffee?"});
    await setDoc(doc(db, `daily_prompts/2026-01-01/answers/${BOB}`), {
      uid: BOB, option: "A", take: "chai",
    });
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();
const storageAs = (uid) => env.authenticatedContext(uid).storage();

// ── Users ─────────────────────────────────────────────────────────────
test("users cannot give themselves premium, verification or boosts", async () => {
  const db = as(ALICE);
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {isPremium: true}));
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {isVerified: true}));
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {boostExpiresAt: new Date()}));
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {isBanned: false}));
  await assertFails(setDoc(doc(db, `users/${ALICE}`), {isPremium: true}, {merge: true}));
});

test("users can edit normal profile fields", async () => {
  await assertSucceeds(updateDoc(doc(as(ALICE), `users/${ALICE}`), {
    bio: "new bio", interests: ["music"], latitude: 12.97, longitude: 77.59,
  }));
});

test("users cannot edit someone else's profile", async () => {
  await assertFails(updateDoc(doc(as(EVE), `users/${ALICE}`), {bio: "hacked"}));
});

test("precise coordinates are rejected, coarse ones accepted", async () => {
  const db = as(ALICE);
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {latitude: 12.971599}));
  await assertSucceeds(updateDoc(doc(db, `users/${ALICE}`), {latitude: 12.97}));
});

test("under-18 ages are rejected", async () => {
  await assertFails(updateDoc(doc(as(ALICE), `users/${ALICE}`), {age: 16}));
  await assertFails(setDoc(doc(as("newbie"), `users/newbie`), {name: "n", age: 15}));
  await assertSucceeds(setDoc(doc(as("newbie"), `users/newbie`), {name: "n", age: 19}));
});

test("private fields can't go on the public profile", async () => {
  await assertFails(updateDoc(doc(as(ALICE), `users/${ALICE}`), {email: "a@x.com"}));
  await assertFails(updateDoc(doc(as(ALICE), `users/${ALICE}`), {fcmToken: "t"}));
});

test("private doc is readable only by its owner", async () => {
  await assertSucceeds(setDoc(doc(as(ALICE), `users/${ALICE}/private/info`), {email: "a@x.com"}));
  await assertSucceeds(getDoc(doc(as(ALICE), `users/${ALICE}/private/info`)));
  await assertFails(getDoc(doc(as(EVE), `users/${ALICE}/private/info`)));
});

test("verification can only be requested, not approved", async () => {
  const db = as(ALICE);
  await assertSucceeds(updateDoc(doc(db, `users/${ALICE}`), {verificationStatus: "pending"}));
  await assertFails(updateDoc(doc(db, `users/${ALICE}`), {verificationStatus: "verified"}));
});

// ── Swipes & matches ──────────────────────────────────────────────────
test("users can like, but not write someone else's swipes", async () => {
  await assertSucceeds(setDoc(doc(as(ALICE), `swipes/${ALICE}/liked/${EVE}`), {timestamp: serverTimestamp()}));
  await assertSucceeds(setDoc(doc(as(ALICE), `swipes/${ALICE}/superLiked/${EVE}`), {timestamp: serverTimestamp()}));
  await assertFails(setDoc(doc(as(ALICE), `swipes/${EVE}/liked/${ALICE}`), {timestamp: serverTimestamp()}));
  await assertFails(setDoc(doc(as(ALICE), `swipes/${ALICE}/hacked/${EVE}`), {timestamp: serverTimestamp()}));
});

test("users can't see who liked them by reading others' swipes", async () => {
  await assertFails(getDoc(doc(as(ALICE), `swipes/${EVE}/liked/${ALICE}`)));
});

test("banned users can't swipe", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    updateDoc(doc(ctx.firestore(), `users/${EVE}`), {isBanned: true}));
  await assertFails(setDoc(doc(as(EVE), `swipes/${EVE}/liked/${ALICE}`), {timestamp: serverTimestamp()}));
});

test("clients cannot create or delete matches", async () => {
  await assertFails(setDoc(doc(as(EVE), `matches/${EVE}/users/${ALICE}`), {matchedAt: serverTimestamp()}));
  await assertFails(setDoc(doc(as(EVE), `matches/${ALICE}/users/${EVE}`), {matchedAt: serverTimestamp()}));
  await assertFails(deleteDoc(doc(as(ALICE), `matches/${BOB}/users/${ALICE}`)));
});

test("swipe counts and notifications are server-only", async () => {
  await assertFails(setDoc(doc(as(ALICE), `swipe_counts/${ALICE}`), {count: 0}));
  await assertSucceeds(getDoc(doc(as(ALICE), `swipe_counts/${ALICE}`)));
  await assertFails(addDoc(collection(as(ALICE), "notifications"), {to: BOB, title: "spam"}));
});

// ── Chat ──────────────────────────────────────────────────────────────
test("matched users can message each other", async () => {
  await assertSucceeds(addDoc(collection(as(ALICE), `chats/${CHAT}/messages`), {
    senderId: ALICE, text: "hello", timestamp: serverTimestamp(), seen: false,
  }));
});

test("strangers cannot message or read a chat", async () => {
  const eveChat = [ALICE, EVE].sort().join("_");
  await assertFails(addDoc(collection(as(EVE), `chats/${eveChat}/messages`), {
    senderId: EVE, text: "hi", timestamp: serverTimestamp(), seen: false,
  }));
  await assertFails(getDoc(doc(as(EVE), `chats/${CHAT}/messages/m1`)));
});

test("users can't send messages as someone else", async () => {
  await assertFails(addDoc(collection(as(ALICE), `chats/${CHAT}/messages`), {
    senderId: BOB, text: "fake", timestamp: serverTimestamp(), seen: false,
  }));
});

test("users can't edit the other person's message text", async () => {
  await assertFails(updateDoc(doc(as(ALICE), `chats/${CHAT}/messages/m1`), {text: "edited"}));
});

test("recipient can mark as seen; sender can't fake it", async () => {
  await assertSucceeds(updateDoc(doc(as(ALICE), `chats/${CHAT}/messages/m1`), {seen: true}));
  await assertFails(updateDoc(doc(as(BOB), `chats/${CHAT}/messages/m1`), {seen: true}));
});

test("reactions: only your own", async () => {
  await assertSucceeds(updateDoc(doc(as(ALICE), `chats/${CHAT}/messages/m1`), {reactions: {[ALICE]: "❤️"}}));
  await assertFails(updateDoc(doc(as(ALICE), `chats/${CHAT}/messages/m1`), {reactions: {[BOB]: "👎"}}));
});

test("only the sender can delete a message", async () => {
  await assertFails(deleteDoc(doc(as(ALICE), `chats/${CHAT}/messages/m1`)));
  await assertSucceeds(deleteDoc(doc(as(BOB), `chats/${CHAT}/messages/m1`)));
});

test("typing indicator: only your own flag", async () => {
  await assertSucceeds(updateDoc(doc(as(ALICE), `chats/${CHAT}`), {[`typing_${ALICE}`]: true}));
  await assertFails(updateDoc(doc(as(ALICE), `chats/${CHAT}`), {[`typing_${BOB}`]: true}));
});

// ── Stories, Pulse, reports ────────────────────────────
test("stories: viewers can add only themselves to viewedBy", async () => {
  await assertSucceeds(updateDoc(doc(as(ALICE), "stories/s1"), {viewedBy: arrayUnion(ALICE)}));
  await assertFails(updateDoc(doc(as(ALICE), "stories/s1"), {viewedBy: arrayUnion(EVE)}));
  await assertFails(updateDoc(doc(as(ALICE), "stories/s1"), {caption: "defaced"}));
});

test("pulse: answers are hidden from others and server-written only", async () => {
  await assertSucceeds(getDoc(doc(as(EVE), "daily_prompts/2026-01-01")));
  await assertFails(getDoc(doc(as(EVE), `daily_prompts/2026-01-01/answers/${BOB}`)));
  await assertSucceeds(getDoc(doc(as(BOB), `daily_prompts/2026-01-01/answers/${BOB}`)));
  await assertFails(setDoc(doc(as(EVE), `daily_prompts/2026-01-01/answers/${EVE}`), {option: "B"}));
  await assertFails(setDoc(doc(as(EVE), "daily_prompts/2026-01-02"), {questionText: "x"}));
  await assertFails(setDoc(doc(as(EVE), `pulse_counts/${EVE}`), {likes: 0}));
});

test("pulse: users cannot fake activity or pinned answers", async () => {
  await assertFails(updateDoc(doc(as(ALICE), `users/${ALICE}`), {pulseActive: "2026-01-01"}));
  await assertFails(updateDoc(doc(as(ALICE), `users/${ALICE}`), {pinnedPulses: [{take: "fake"}]}));
});

test("reports are write-only", async () => {
  await assertSucceeds(addDoc(collection(as(ALICE), "reports"), {reporterId: ALICE, reportedUserId: EVE, reason: "spam"}));
  await assertFails(addDoc(collection(as(ALICE), "reports"), {reporterId: BOB, reportedUserId: EVE}));
});

test("unknown collections are denied", async () => {
  await assertFails(setDoc(doc(as(ALICE), "payments/p1"), {uid: ALICE}));
  await assertFails(getDoc(doc(as(ALICE), "devices/d1")));
});

// ── Storage ───────────────────────────────────────────────────────────
test("storage: photo uploads only to your own folder, images only", async () => {
  const s = storageAs(ALICE);
  await assertSucceeds(uploadBytes(ref(s, `user_photos/${ALICE}/1.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(uploadBytes(ref(s, `user_photos/${BOB}/1.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(uploadBytes(ref(s, `user_photos/${ALICE}/x.html`), JPEG, {contentType: "text/html"}));
});

test("storage: chat images need a match", async () => {
  const eveChat = [ALICE, EVE].sort().join("_");
  await assertSucceeds(uploadBytes(ref(storageAs(ALICE), `chats/${CHAT}/1.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(uploadBytes(ref(storageAs(EVE), `chats/${eveChat}/1.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(getBytes(ref(storageAs(EVE), `chats/${CHAT}/1.jpg`)));
});

test("storage: verification selfies are private", async () => {
  await assertSucceeds(uploadBytes(ref(storageAs(ALICE), `verifications/${ALICE}.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(getBytes(ref(storageAs(EVE), `verifications/${ALICE}.jpg`)));
});

test("storage: stories use your own uid prefix", async () => {
  await assertSucceeds(uploadBytes(ref(storageAs(ALICE), `stories/${ALICE}_123.jpg`), JPEG, {contentType: "image/jpeg"}));
  await assertFails(uploadBytes(ref(storageAs(ALICE), `stories/${BOB}_123.jpg`), JPEG, {contentType: "image/jpeg"}));
});
