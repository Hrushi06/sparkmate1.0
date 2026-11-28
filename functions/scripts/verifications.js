/**
 * Review selfie verifications (the app only ever sets "pending").
 *
 *   cd functions
 *   gcloud auth application-default login     # or set GOOGLE_APPLICATION_CREDENTIALS
 *   node scripts/verifications.js list
 *   node scripts/verifications.js approve <uid>
 *   node scripts/verifications.js reject <uid> ["reason shown to the user"]
 *
 * "list" prints each pending user with a 1-hour link to their selfie and
 * their profile photos, so you can compare them and check the pose.
 * Approving gives them the verified badge; both send them a push.
 */

const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const {getMessaging} = require("firebase-admin/messaging");

const PROJECT = process.env.GCLOUD_PROJECT || "sparkmate1";
initializeApp({projectId: PROJECT, storageBucket: `${PROJECT}.firebasestorage.app`});
const db = getFirestore();

/**
 * Sends a push if the user has a token; never fails the review.
 * @param {string} uid
 * @param {string} title
 * @param {string} body
 * @return {Promise<void>}
 */
async function notify(uid, title, body) {
  const priv = await db.doc(`users/${uid}/private/info`).get();
  const token = priv.exists && priv.data().fcmToken;
  if (!token) return;
  try {
    await getMessaging().send({
      token,
      notification: {title, body},
      data: {type: "verification"},
    });
  } catch (e) {
    console.warn(`Push to ${uid} failed: ${e.message}`);
  }
}

/** Prints everyone waiting for review. */
async function list() {
  const snap = await db.collection("users")
      .where("verificationStatus", "==", "pending").get();
  if (snap.empty) {
    console.log("No pending verifications.");
    return;
  }
  const bucket = getStorage().bucket();
  for (const doc of snap.docs) {
    const u = doc.data();
    let selfie = "(no selfie uploaded)";
    try {
      [selfie] = await bucket.file(`verifications/${doc.id}.jpg`).getSignedUrl({
        action: "read",
        expires: Date.now() + 60 * 60 * 1000,
      });
    } catch (e) {
      selfie = `(couldn't sign selfie link: ${e.message})`;
    }
    const submitted = u.verificationSubmittedAt ?
      u.verificationSubmittedAt.toDate().toISOString() : "unknown";
    console.log([
      `\n${u.name || "(no name)"}, ${u.age || "?"}   uid: ${doc.id}`,
      `  submitted: ${submitted}`,
      `  pose asked for: ${u.verificationPoseRequested || "?"}`,
      `  selfie: ${selfie}`,
      ...((u.photos || [u.photoUrl]).filter(Boolean).map((p) => `  photo:  ${p}`)),
    ].join("\n"));
  }
  console.log(`\n${snap.size} pending.`);
}

/**
 * Approves or rejects one user.
 * @param {string} uid
 * @param {boolean} approve
 * @param {string} reason
 * @return {Promise<void>}
 */
async function review(uid, approve, reason) {
  const ref = db.doc(`users/${uid}`);
  const snap = await ref.get();
  if (!snap.exists) throw new Error(`No user ${uid}`);
  if (approve) {
    await ref.update({
      verificationStatus: "verified",
      isVerified: true,
      verifiedAt: FieldValue.serverTimestamp(),
      verificationRejectedReason: FieldValue.delete(),
    });
    await notify(uid, "You're verified ✅", "Your profile now shows the verified badge.");
  } else {
    await ref.update({
      verificationStatus: "rejected",
      isVerified: false,
      verificationRejectedReason: reason || "",
    });
    await notify(uid, "Verification not approved",
        reason || "We couldn't match your selfie to your photos. Please try again.");
  }
  console.log(`${approve ? "Approved" : "Rejected"} ${snap.data().name || uid}.`);
}

(async () => {
  const [cmd, uid, ...rest] = process.argv.slice(2);
  if (cmd === "list") return list();
  if ((cmd === "approve" || cmd === "reject") && uid) {
    return review(uid, cmd === "approve", rest.join(" "));
  }
  console.log("Usage: node scripts/verifications.js list | approve <uid> | reject <uid> [reason]");
  process.exitCode = 1;
})().catch((e) => {
  console.error(e.message);
  process.exitCode = 1;
});
