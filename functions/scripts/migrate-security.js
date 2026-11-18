/**
 * One-off migration for the security update. Run it ONCE, after deploying
 * the new functions and BEFORE (or right after) deploying the new rules.
 *
 *   cd functions
 *   gcloud auth application-default login     # or set GOOGLE_APPLICATION_CREDENTIALS
 *   node scripts/migrate-security.js --dry-run
 *   node scripts/migrate-security.js
 *
 * What it does, per user:
 *   • moves email / phone / dob / birthday / fcmToken / verificationSelfie
 *     from the public profile into users/{uid}/private/info
 *   • rounds latitude / longitude to 2 decimals (~1 km)
 *   • moves deviceIds into the server-only devices/{sha256} collection
 * And it backfills likes_received/{to}/from/{from} from existing likes so
 * "Who liked you" keeps working.
 */

const crypto = require("crypto");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");

initializeApp({projectId: process.env.GCLOUD_PROJECT || "sparkmate1"});
const db = getFirestore();
const DRY_RUN = process.argv.includes("--dry-run");

const PRIVATE_FIELDS = [
  "email", "phone", "dob", "birthday", "fcmToken", "verificationSelfie",
];

const round2 = (v) => (typeof v === "number" ? Math.round(v * 100) / 100 : v);

/**
 * Moves private fields, rounds coordinates, relocates device ids.
 * @return {Promise<void>}
 */
async function migrateUsers() {
  const users = await db.collection("users").get();
  let changed = 0;
  for (const doc of users.docs) {
    const data = doc.data();
    const priv = {};
    const pub = {};

    for (const f of PRIVATE_FIELDS) {
      if (data[f] !== undefined) {
        if (data[f] !== null && data[f] !== "") priv[f] = data[f];
        pub[f] = FieldValue.delete();
      }
    }
    for (const f of ["latitude", "longitude"]) {
      if (typeof data[f] === "number" && round2(data[f]) !== data[f]) {
        pub[f] = round2(data[f]);
      }
    }
    const deviceIds = Array.isArray(data.deviceIds) ? data.deviceIds : [];
    if (data.deviceIds !== undefined) pub.deviceIds = FieldValue.delete();

    if (!Object.keys(priv).length && !Object.keys(pub).length) continue;
    changed++;
    console.log(`${doc.id}: private=[${Object.keys(priv)}] public=[${Object.keys(pub)}]`);
    if (DRY_RUN) continue;

    if (Object.keys(priv).length) {
      await doc.ref.collection("private").doc("info").set(priv, {merge: true});
    }
    for (const id of deviceIds) {
      const key = crypto.createHash("sha256").update(String(id)).digest("hex");
      await db.doc(`devices/${key}`).set({
        uids: FieldValue.arrayUnion(doc.id),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
    }
    await doc.ref.update(pub);
  }
  console.log(`Users: ${changed} of ${users.size} ${DRY_RUN ? "would change" : "updated"}`);
}

/**
 * Builds likes_received from existing swipes/{from}/{liked|superLiked}/{to}.
 * @return {Promise<void>}
 */
async function backfillLikes() {
  let count = 0;
  for (const kind of ["liked", "superLiked"]) {
    const snap = await db.collectionGroup(kind).get();
    for (const like of snap.docs) {
      const fromUid = like.ref.parent.parent && like.ref.parent.parent.id;
      const toUid = like.id;
      if (!fromUid || like.ref.parent.parent.parent.id !== "swipes") continue;
      count++;
      if (DRY_RUN) continue;
      await db.doc(`likes_received/${toUid}/from/${fromUid}`).set({
        at: like.get("timestamp") || FieldValue.serverTimestamp(),
        superLike: kind === "superLiked",
      }, {merge: true});
    }
  }
  console.log(`Likes: ${count} ${DRY_RUN ? "would be indexed" : "indexed"}`);
}

(async () => {
  console.log(DRY_RUN ? "DRY RUN — nothing will be written\n" : "Migrating…\n");
  await migrateUsers();
  await backfillLikes();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
