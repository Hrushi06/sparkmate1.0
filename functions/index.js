/**
 * SparkMate Cloud Functions
 *
 * Everything that involves money, status, matching or other users'
 * data runs here, because the app itself can be modified by anyone.
 * The Firestore rules deny clients from writing these things.
 *
 *  Swipes      onLikeCreated / onSuperLikeCreated / onPassCreated
 *              → daily limits, mutual-like matching, like notifications
 *  Matches     onNewMatch → push notification
 *  Messages    onNewMessage → push notification
 *  Confessions onRevealAccepted → match + chat
 *  Safety      blockUser, unmatchUser, checkDevice, registerDevice
 *  Likes       getWhoLikedMe (full list for premium, count for free)
 *  Payments    createRazorpayOrder, verifyRazorpayPayment,
 *              revenueCatWebhook, activateBoost
 *  AI          generateAiSuggestion (Gemini key stays on the server)
 *  Upkeep      expireStatuses (hourly)
 *
 * SECRETS (set once before deploying):
 *   firebase functions:secrets:set RAZORPAY_KEY_ID
 *   firebase functions:secrets:set RAZORPAY_KEY_SECRET
 *   firebase functions:secrets:set REVENUECAT_WEBHOOK_AUTH
 *   firebase functions:secrets:set GEMINI_API_KEY
 */

const crypto = require("crypto");
const {setGlobalOptions} = require("firebase-functions");
const {
  onDocumentCreated,
  onDocumentDeleted,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const {onCall, onRequest, HttpsError} = require("firebase-functions/v2/https");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {defineSecret, defineString} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();
const db = getFirestore();
const messaging = getMessaging();

setGlobalOptions({maxInstances: 10, region: "asia-south1"});

// ── Configuration ──────────────────────────────────────────────────────

const RAZORPAY_KEY_ID = defineSecret("RAZORPAY_KEY_ID");
const RAZORPAY_KEY_SECRET = defineSecret("RAZORPAY_KEY_SECRET");
const REVENUECAT_WEBHOOK_AUTH = defineSecret("REVENUECAT_WEBHOOK_AUTH");
const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
const GEMINI_MODEL = defineString("GEMINI_MODEL", {default: "gemini-2.5-flash"});

const FREE_DAILY_SWIPES = 25;
const FREE_DAILY_SUPER_LIKES = 1;
const PREMIUM_DAILY_SUPER_LIKES = 5;
const MAX_ACCOUNTS_PER_DEVICE = 3;
const AI_DAILY_LIMIT = 30;
const BOOST_MINUTES = 30;
const FREE_LIKES_PREVIEW = 3;

// Server-side price list. The client sends only the tier id, so a
// modified app cannot change the price.
const PREMIUM_TIERS = {
  "1_month": {amountInPaise: 9900, days: 30},
  "3_months": {amountInPaise: 24900, days: 90},
  "12_months": {amountInPaise: 89900, days: 365},
};

// ── Small helpers ──────────────────────────────────────────────────────

/**
 * Today's date in UTC as YYYY-MM-DD (the app uses the same key).
 * @return {string}
 */
function todayKey() {
  return new Date().toISOString().slice(0, 10);
}

/**
 * Sorted "uidA_uidB" chat id.
 * @param {string} a
 * @param {string} b
 * @return {string}
 */
function chatIdFor(a, b) {
  return [a, b].sort().join("_");
}

/**
 * Whether a user document currently has active premium.
 * @param {object|undefined} user
 * @return {boolean}
 */
function isPremiumActive(user) {
  if (!user || user.isPremium !== true) return false;
  const expires = user.premiumExpiresAt;
  return !expires || expires.toMillis() > Date.now();
}

/**
 * Throws unless the callable request is authenticated.
 * @param {object} request
 * @return {string} caller uid
 */
function requireAuth(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Please sign in first.");
  }
  return request.auth.uid;
}

/**
 * Validates that a value looks like a Firebase uid.
 * @param {*} value
 * @param {string} name
 * @return {string}
 */
function requireUid(value, name) {
  if (typeof value !== "string" || !/^[A-Za-z0-9]{1,128}$/.test(value)) {
    throw new HttpsError("invalid-argument", `Invalid ${name}.`);
  }
  return value;
}

/**
 * True if either user has blocked the other.
 * @param {string} a
 * @param {string} b
 * @return {Promise<boolean>}
 */
async function isBlockedEitherWay(a, b) {
  const [ab, ba] = await Promise.all([
    db.doc(`users/${a}/blocked_users/${b}`).get(),
    db.doc(`users/${b}/blocked_users/${a}`).get(),
  ]);
  return ab.exists || ba.exists;
}

/**
 * Reads a user's FCM token (private doc first, legacy field second).
 * @param {string} uid
 * @return {Promise<string|null>}
 */
async function getFcmToken(uid) {
  const priv = await db.doc(`users/${uid}/private/info`).get();
  if (priv.exists && priv.data().fcmToken) return priv.data().fcmToken;
  const user = await db.doc(`users/${uid}`).get();
  return (user.exists && user.data().fcmToken) || null;
}

/**
 * Display name for notifications.
 * @param {string} uid
 * @return {Promise<string>}
 */
async function getName(uid) {
  const snap = await db.doc(`users/${uid}`).get();
  return (snap.exists && snap.data().name) || "Someone";
}

/**
 * Sends a push notification and clears dead tokens.
 * @param {string} uid recipient
 * @param {object} opts {title, body, data, channelId, priority}
 * @return {Promise<void>}
 */
async function sendPush(uid, {title, body, data, channelId, priority}) {
  const token = await getFcmToken(uid);
  if (!token) return;
  try {
    await messaging.send({
      token,
      notification: {title, body},
      data: data || {},
      android: {
        notification: {
          channelId,
          priority: priority || "high",
          sound: "default",
        },
      },
      apns: {payload: {aps: {sound: "default"}}},
    });
  } catch (error) {
    if (
      error.code === "messaging/invalid-registration-token" ||
      error.code === "messaging/registration-token-not-registered"
    ) {
      logger.warn(`Clearing invalid FCM token for ${uid}`);
      await db.doc(`users/${uid}/private/info`)
          .set({fcmToken: FieldValue.delete()}, {merge: true});
      await db.doc(`users/${uid}`)
          .update({fcmToken: FieldValue.delete()}).catch(() => {});
    } else {
      logger.error(`Push to ${uid} failed: ${error.message}`);
    }
  }
}

/**
 * Creates both match documents and the chat document.
 * Idempotent: running it twice does not duplicate anything.
 * @param {string} a
 * @param {string} b
 * @param {string} source "swipe" | "confession"
 * @return {Promise<void>}
 */
async function createMatch(a, b, source) {
  const batch = db.batch();
  const now = FieldValue.serverTimestamp();
  batch.set(db.doc(`matches/${a}/users/${b}`), {matchedAt: now, source});
  batch.set(db.doc(`matches/${b}/users/${a}`), {matchedAt: now, source});
  batch.set(db.doc(`chats/${chatIdFor(a, b)}`), {
    users: [a, b].sort(),
    createdAt: now,
  }, {merge: true});
  await batch.commit();
  logger.info(`Match created: ${a} <-> ${b} (${source})`);
}

/**
 * Removes the match and deletes the whole chat (including messages).
 * @param {string} a
 * @param {string} b
 * @return {Promise<void>}
 */
async function removeMatchAndChat(a, b) {
  const batch = db.batch();
  batch.delete(db.doc(`matches/${a}/users/${b}`));
  batch.delete(db.doc(`matches/${b}/users/${a}`));
  await batch.commit();
  await db.recursiveDelete(db.doc(`chats/${chatIdFor(a, b)}`));
}

// ═══════════════════════════════════════════════════════════════════════
// SWIPES: limits, matching, like notifications
// ═══════════════════════════════════════════════════════════════════════

/**
 * Shared handler for a new swipe document.
 * @param {"liked"|"superLiked"|"passed"} kind
 * @param {object} event Firestore event
 * @return {Promise<void>}
 */
async function handleSwipe(kind, event) {
  const {uid, otherUid} = event.params;
  if (uid === otherUid) {
    await event.data.ref.delete();
    return;
  }

  // 1. Enforce daily limits atomically.
  const countRef = db.doc(`swipe_counts/${uid}`);
  const userRef = db.doc(`users/${uid}`);
  const allowed = await db.runTransaction(async (tx) => {
    const [countSnap, userSnap] = await Promise.all([
      tx.get(countRef),
      tx.get(userRef),
    ]);
    if (userSnap.exists && userSnap.data().isBanned === true) return false;

    const premium = isPremiumActive(userSnap.data());
    const today = todayKey();
    const counts = countSnap.exists && countSnap.data().date === today ?
      countSnap.data() :
      {date: today, count: 0, superLikes: 0};

    if (kind === "superLiked") {
      const max = premium ? PREMIUM_DAILY_SUPER_LIKES : FREE_DAILY_SUPER_LIKES;
      if ((counts.superLikes || 0) >= max) return false;
      counts.superLikes = (counts.superLikes || 0) + 1;
    } else {
      if (!premium && (counts.count || 0) >= FREE_DAILY_SWIPES) return false;
      counts.count = (counts.count || 0) + 1;
    }
    tx.set(countRef, {
      date: today,
      count: counts.count || 0,
      superLikes: counts.superLikes || 0,
    });
    return true;
  });

  if (!allowed) {
    logger.info(`Swipe limit reached: ${uid} ${kind} ${otherUid}`);
    await event.data.ref.delete();
    return;
  }

  if (kind === "passed") return;

  if (await isBlockedEitherWay(uid, otherUid)) return;

  // 2. Reverse index so "Who liked you" never needs to scan all users.
  await db.doc(`likes_received/${otherUid}/from/${uid}`).set({
    at: FieldValue.serverTimestamp(),
    superLike: kind === "superLiked",
  });

  // 3. Mutual like → match.
  const [theyLiked, theySuperLiked] = await Promise.all([
    db.doc(`swipes/${otherUid}/liked/${uid}`).get(),
    db.doc(`swipes/${otherUid}/superLiked/${uid}`).get(),
  ]);
  if (theyLiked.exists || theySuperLiked.exists) {
    await createMatch(uid, otherUid, "swipe");
    return; // onNewMatch sends the "It's a match" push
  }

  // 4. No match yet → tell the other person.
  const likerName = await getName(uid);
  if (kind === "superLiked") {
    await sendPush(otherUid, {
      title: "Someone Super Liked you! 🌟",
      body: `${likerName} thinks you're super! Tap to see who.`,
      data: {type: "superlike", likerUserId: uid},
      channelId: "likes",
    });
  } else {
    const likedSnap = await db.doc(`users/${otherUid}`).get();
    if (isPremiumActive(likedSnap.data())) {
      await sendPush(otherUid, {
        title: "Someone likes you! 💕",
        body: `${likerName} just liked your profile. Check it out!`,
        data: {type: "like", likerUserId: uid},
        channelId: "likes",
        priority: "default",
      });
    }
  }
}

exports.onLikeCreated = onDocumentCreated(
    "swipes/{uid}/liked/{otherUid}",
    (event) => handleSwipe("liked", event),
);

exports.onSuperLikeCreated = onDocumentCreated(
    "swipes/{uid}/superLiked/{otherUid}",
    (event) => handleSwipe("superLiked", event),
);

exports.onPassCreated = onDocumentCreated(
    "swipes/{uid}/passed/{otherUid}",
    (event) => handleSwipe("passed", event),
);

// Rewinding a like removes it from the other person's "liked you" list
// (unless a super like for the same person still exists, or vice versa).
exports.onLikeDeleted = onDocumentDeleted(
    "swipes/{uid}/{kind}/{otherUid}",
    async (event) => {
      const {uid, kind, otherUid} = event.params;
      if (kind !== "liked" && kind !== "superLiked") return;
      const other = kind === "liked" ? "superLiked" : "liked";
      const stillLikes = await db.doc(`swipes/${uid}/${other}/${otherUid}`).get();
      if (!stillLikes.exists) {
        await db.doc(`likes_received/${otherUid}/from/${uid}`).delete();
      }
    },
);

// ═══════════════════════════════════════════════════════════════════════
// NOTIFICATIONS: matches, messages, profile views
// ═══════════════════════════════════════════════════════════════════════

exports.onNewMatch = onDocumentCreated(
    "matches/{userId}/users/{matchedUserId}",
    async (event) => {
      const {userId, matchedUserId} = event.params;
      const matchedName = await getName(matchedUserId);
      await sendPush(userId, {
        title: "It's a Match! 🎉",
        body: `You and ${matchedName} liked each other!`,
        data: {
          type: "match",
          matchedUserId,
          matchedUserName: matchedName,
        },
        channelId: "matches",
      });
    },
);

exports.onNewMessage = onDocumentCreated(
    "chats/{chatId}/messages/{messageId}",
    async (event) => {
      const {chatId} = event.params;
      const message = event.data && event.data.data();
      if (!message || !message.senderId) return;

      const ids = chatId.split("_");
      if (ids.length !== 2 || !ids.includes(message.senderId)) return;
      const recipientId = ids[0] === message.senderId ? ids[1] : ids[0];

      let preview = message.text || "";
      if (message.type === "image") preview = "📷 Photo";
      if (message.type === "gif") preview = "🎬 GIF";
      if (preview.length > 100) preview = preview.substring(0, 100) + "...";

      const senderName = await getName(message.senderId);
      await sendPush(recipientId, {
        title: senderName,
        body: preview,
        data: {
          type: "message",
          chatId,
          senderId: message.senderId,
          senderName,
        },
        channelId: "messages",
      });
    },
);

exports.onProfileViewed = onDocumentCreated(
    "views/{viewedUserId}/viewers/{viewerUserId}",
    async (event) => {
      const {viewedUserId, viewerUserId} = event.params;
      const viewed = await db.doc(`users/${viewedUserId}`).get();
      if (!isPremiumActive(viewed.data())) return;
      if (await isBlockedEitherWay(viewedUserId, viewerUserId)) return;

      const viewerName = await getName(viewerUserId);
      await sendPush(viewedUserId, {
        title: "New Profile View 👀",
        body: `${viewerName} just checked out your profile!`,
        data: {type: "view", viewerUserId},
        channelId: "views",
        priority: "default",
      });
    },
);

// ═══════════════════════════════════════════════════════════════════════
// CONFESSIONS: accepting a reveal request creates the match
// ═══════════════════════════════════════════════════════════════════════

exports.onRevealAccepted = onDocumentUpdated(
    "reveal_requests/{requestId}",
    async (event) => {
      const before = event.data.before.data();
      const after = event.data.after.data();
      if (before.status !== "pending" || after.status !== "matched") return;
      if (await isBlockedEitherWay(after.fromUid, after.toUid)) return;
      await createMatch(after.fromUid, after.toUid, "confession");
    },
);

// ═══════════════════════════════════════════════════════════════════════
// SAFETY: block, unmatch, device checks
// ═══════════════════════════════════════════════════════════════════════

exports.blockUser = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const target = requireUid(request.data && request.data.targetUid, "targetUid");
  if (target === uid) throw new HttpsError("invalid-argument", "Cannot block yourself.");

  const batch = db.batch();
  batch.set(db.doc(`users/${uid}/blocked_users/${target}`), {
    blockedAt: FieldValue.serverTimestamp(),
  });
  for (const [a, b] of [[uid, target], [target, uid]]) {
    batch.delete(db.doc(`swipes/${a}/liked/${b}`));
    batch.delete(db.doc(`swipes/${a}/superLiked/${b}`));
    batch.delete(db.doc(`likes_received/${b}/from/${a}`));
  }
  await batch.commit();
  await removeMatchAndChat(uid, target);
  return {ok: true};
});

exports.unmatchUser = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const target = requireUid(request.data && request.data.targetUid, "targetUid");
  await removeMatchAndChat(uid, target);
  return {ok: true};
});

/**
 * Hashes a device id so raw hardware ids are never stored.
 * @param {*} deviceId
 * @return {string}
 */
function deviceKey(deviceId) {
  if (typeof deviceId !== "string" || deviceId.length < 4 || deviceId.length > 512) {
    throw new HttpsError("invalid-argument", "Invalid device id.");
  }
  return crypto.createHash("sha256").update(deviceId).digest("hex");
}

/**
 * Evaluates whether a device may hold another account.
 * @param {string} key hashed device id
 * @param {string|null} uid caller (null before sign-up)
 * @return {Promise<object>} {allowed, reason}
 */
async function evaluateDevice(key, uid) {
  const snap = await db.doc(`devices/${key}`).get();
  const uids = (snap.exists && snap.data().uids) || [];
  if (uid && uids.includes(uid)) return {allowed: true};

  const users = await Promise.all(uids.map((u) => db.doc(`users/${u}`).get()));
  if (users.some((u) => u.exists && u.data().isBanned === true)) {
    return {allowed: false, reason: "device-banned"};
  }
  if (uids.length >= MAX_ACCOUNTS_PER_DEVICE) {
    return {allowed: false, reason: "device-blocked"};
  }
  return {allowed: true};
}

// Called before sign-up (no account yet).
exports.checkDevice = onCall({invoker: "public"}, async (request) => {
  const key = deviceKey(request.data && request.data.deviceId);
  return evaluateDevice(key, null);
});

// Called after sign-in / sign-up to link the device to the account.
exports.registerDevice = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const key = deviceKey(request.data && request.data.deviceId);
  const result = await evaluateDevice(key, uid);
  if (result.allowed) {
    await db.doc(`devices/${key}`).set({
      uids: FieldValue.arrayUnion(uid),
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
  }
  return result;
});

// ═══════════════════════════════════════════════════════════════════════
// WHO LIKED YOU
// ═══════════════════════════════════════════════════════════════════════

exports.getWhoLikedMe = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const [me, likesSnap] = await Promise.all([
    db.doc(`users/${uid}`).get(),
    db.collection(`likes_received/${uid}/from`)
        .orderBy("at", "desc").limit(100).get(),
  ]);

  // Drop people the caller already swiped on or blocked.
  const candidates = [];
  for (const doc of likesSnap.docs) {
    const [liked, passed, blocked] = await Promise.all([
      db.doc(`swipes/${uid}/liked/${doc.id}`).get(),
      db.doc(`swipes/${uid}/passed/${doc.id}`).get(),
      db.doc(`users/${uid}/blocked_users/${doc.id}`).get(),
    ]);
    if (!liked.exists && !passed.exists && !blocked.exists) {
      candidates.push({uid: doc.id, superLike: doc.data().superLike === true});
    }
  }

  // Free users see the first FREE_LIKES_PREVIEW people; for the rest they
  // only get a count, so a modified app can't reveal who they are.
  const premium = isPremiumActive(me.data());
  const visible = premium ? candidates : candidates.slice(0, FREE_LIKES_PREVIEW);

  const profiles = await Promise.all(
      visible.map((c) => db.doc(`users/${c.uid}`).get()),
  );
  const users = profiles
      .map((p, i) => ({p, superLike: visible[i].superLike}))
      .filter(({p}) => p.exists && p.data().isBanned !== true)
      .map(({p, superLike}) => {
        const d = p.data();
        return {
          uid: p.id,
          name: d.name || "",
          age: d.age || null,
          photoUrl: d.photoUrl || "",
          bio: d.bio || "",
          verificationStatus: d.verificationStatus || null,
          location: d.location || "",
          superLike,
        };
      });
  return {
    isPremium: premium,
    count: users.length + (candidates.length - visible.length),
    users,
  };
});

// ═══════════════════════════════════════════════════════════════════════
// PAYMENTS
// ═══════════════════════════════════════════════════════════════════════

/**
 * Calls the Razorpay REST API.
 * @param {string} method
 * @param {string} path
 * @param {object|undefined} body
 * @return {Promise<object>}
 */
async function razorpay(method, path, body) {
  const auth = Buffer.from(
      `${RAZORPAY_KEY_ID.value()}:${RAZORPAY_KEY_SECRET.value()}`,
  ).toString("base64");
  const res = await fetch(`https://api.razorpay.com/v1${path}`, {
    method,
    headers: {
      "Authorization": `Basic ${auth}`,
      "Content-Type": "application/json",
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const json = await res.json();
  if (!res.ok) {
    logger.error(`Razorpay ${method} ${path} failed`, json);
    throw new HttpsError("internal", "Payment provider error.");
  }
  return json;
}

exports.createRazorpayOrder = onCall(
    {secrets: [RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET], invoker: "public"},
    async (request) => {
      const uid = requireAuth(request);
      const tierId = request.data && request.data.tierId;
      const tier = PREMIUM_TIERS[tierId];
      if (!tier) throw new HttpsError("invalid-argument", "Unknown plan.");

      const order = await razorpay("POST", "/orders", {
        amount: tier.amountInPaise,
        currency: "INR",
        receipt: `sm_${Date.now()}`,
        notes: {uid, tierId},
      });
      return {
        orderId: order.id,
        amount: order.amount,
        currency: order.currency,
        keyId: RAZORPAY_KEY_ID.value(),
      };
    },
);

exports.verifyRazorpayPayment = onCall(
    {secrets: [RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET], invoker: "public"},
    async (request) => {
      const uid = requireAuth(request);
      const {orderId, paymentId, signature} = request.data || {};
      if (![orderId, paymentId, signature].every((v) => typeof v === "string" && v.length < 200)) {
        throw new HttpsError("invalid-argument", "Missing payment details.");
      }

      // 1. Signature proves Razorpay issued this payment for this order.
      const expected = crypto
          .createHmac("sha256", RAZORPAY_KEY_SECRET.value())
          .update(`${orderId}|${paymentId}`)
          .digest("hex");
      const valid = expected.length === signature.length &&
        crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(signature));
      if (!valid) throw new HttpsError("permission-denied", "Invalid payment signature.");

      // 2. The order must belong to this user, and the amount must match.
      const order = await razorpay("GET", `/orders/${orderId}`);
      const tier = PREMIUM_TIERS[order.notes && order.notes.tierId];
      if (!tier || order.notes.uid !== uid || order.amount !== tier.amountInPaise) {
        throw new HttpsError("permission-denied", "Order does not match this account.");
      }

      // 3. Grant premium once per payment.
      const userRef = db.doc(`users/${uid}`);
      const paymentRef = db.doc(`payments/${paymentId}`);
      const expiresAt = await db.runTransaction(async (tx) => {
        const [paymentSnap, userSnap] = await Promise.all([
          tx.get(paymentRef),
          tx.get(userRef),
        ]);
        if (paymentSnap.exists) {
          if (paymentSnap.data().uid !== uid) {
            throw new HttpsError("permission-denied", "Payment already used.");
          }
          return paymentSnap.data().premiumExpiresAt;
        }
        const current = userSnap.exists && userSnap.data().premiumExpiresAt;
        const start = isPremiumActive(userSnap.data()) && current ?
          Math.max(current.toMillis(), Date.now()) :
          Date.now();
        const newExpiry = Timestamp.fromMillis(start + tier.days * 86400000);

        tx.set(paymentRef, {
          uid,
          orderId,
          tierId: order.notes.tierId,
          amount: order.amount,
          provider: "razorpay",
          premiumExpiresAt: newExpiry,
          createdAt: FieldValue.serverTimestamp(),
        });
        tx.set(userRef, {
          isPremium: true,
          premiumTier: order.notes.tierId,
          premiumExpiresAt: newExpiry,
          premiumSource: "razorpay",
          lastPaymentId: paymentId,
        }, {merge: true});
        return newExpiry;
      });

      return {isPremium: true, premiumExpiresAt: expiresAt.toMillis()};
    },
);

// RevenueCat → set this URL in RevenueCat → Integrations → Webhooks, with
// the Authorization header value equal to the REVENUECAT_WEBHOOK_AUTH secret.
exports.revenueCatWebhook = onRequest(
    {secrets: [REVENUECAT_WEBHOOK_AUTH], invoker: "public"},
    async (req, res) => {
      const expected = `Bearer ${REVENUECAT_WEBHOOK_AUTH.value()}`;
      const got = req.get("Authorization") || "";
      if (got.length !== expected.length ||
          !crypto.timingSafeEqual(Buffer.from(got), Buffer.from(expected))) {
        res.status(401).send("Unauthorized");
        return;
      }

      const event = req.body && req.body.event;
      if (!event || !event.id || !event.app_user_id) {
        res.status(400).send("Bad request");
        return;
      }
      const uid = event.app_user_id;
      if (uid.startsWith("$RCAnonymousID")) {
        res.status(200).send("Ignored anonymous user");
        return;
      }

      const eventRef = db.doc(`revenuecat_events/${event.id}`);
      if ((await eventRef.get()).exists) {
        res.status(200).send("Duplicate");
        return;
      }

      const userRef = db.doc(`users/${uid}`);
      const entitlements = event.entitlement_ids || [];
      const grantsPremium = entitlements.includes("premium");

      switch (event.type) {
        case "INITIAL_PURCHASE":
        case "RENEWAL":
        case "PRODUCT_CHANGE":
        case "UNCANCELLATION":
          if (grantsPremium) {
            await userRef.set({
              isPremium: true,
              premiumTier: event.product_id || "revenuecat",
              premiumExpiresAt: event.expiration_at_ms ?
                Timestamp.fromMillis(event.expiration_at_ms) : null,
              premiumSource: "revenuecat",
            }, {merge: true});
          }
          break;
        case "EXPIRATION":
          if (grantsPremium) {
            await userRef.set({isPremium: false}, {merge: true});
          }
          break;
        case "NON_RENEWING_PURCHASE":
          if (String(event.product_id || "").toLowerCase().includes("boost")) {
            await userRef.set({boostCredits: FieldValue.increment(1)}, {merge: true});
          }
          break;
        default:
          break;
      }

      await eventRef.set({
        type: event.type,
        uid,
        receivedAt: FieldValue.serverTimestamp(),
      });
      res.status(200).send("OK");
    },
);

// Spends one boost credit (bought through RevenueCat).
exports.activateBoost = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const userRef = db.doc(`users/${uid}`);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    const user = snap.data() || {};
    const now = Date.now();
    if (user.boostExpiresAt && user.boostExpiresAt.toMillis() > now) {
      return {active: true, boostExpiresAt: user.boostExpiresAt.toMillis()};
    }
    if ((user.boostCredits || 0) < 1) {
      throw new HttpsError("failed-precondition", "No boosts available.");
    }
    const expires = Timestamp.fromMillis(now + BOOST_MINUTES * 60000);
    tx.update(userRef, {
      boostCredits: FieldValue.increment(-1),
      isBoostActive: true,
      boostActivatedAt: Timestamp.fromMillis(now),
      boostExpiresAt: expires,
    });
    return {active: true, boostExpiresAt: expires.toMillis()};
  });
});

// ═══════════════════════════════════════════════════════════════════════
// AI SUGGESTIONS (Gemini key never ships in the app)
// ═══════════════════════════════════════════════════════════════════════

exports.generateAiSuggestion = onCall(
    {secrets: [GEMINI_API_KEY], invoker: "public"},
    async (request) => {
      const uid = requireAuth(request);
      const {kind} = request.data || {};
      const otherUid = requireUid(request.data && request.data.otherUserId, "otherUserId");
      if (kind !== "icebreaker" && kind !== "meetup") {
        throw new HttpsError("invalid-argument", "Unknown suggestion type.");
      }

      const match = await db.doc(`matches/${uid}/users/${otherUid}`).get();
      if (!match.exists) throw new HttpsError("permission-denied", "Not matched.");

      // Per-user daily cap to protect the API bill.
      const usageRef = db.doc(`ai_usage/${uid}`);
      const ok = await db.runTransaction(async (tx) => {
        const snap = await tx.get(usageRef);
        const today = todayKey();
        const used = snap.exists && snap.data().date === today ? snap.data().count : 0;
        if (used >= AI_DAILY_LIMIT) return false;
        tx.set(usageRef, {date: today, count: used + 1});
        return true;
      });
      if (!ok) throw new HttpsError("resource-exhausted", "Daily AI limit reached.");

      const other = (await db.doc(`users/${otherUid}`).get()).data() || {};
      const name = String(other.name || "them").slice(0, 50);
      const bio = String(other.bio || "").slice(0, 500);
      const interests = (Array.isArray(other.interests) ? other.interests : [])
          .slice(0, 10).map((i) => String(i).slice(0, 40)).join(", ");

      const prompt = kind === "icebreaker" ?
        `You are a witty, charming dating app assistant. Write one short, casual opening message to ${name}. ` +
        `Their bio: "${bio}". Their interests: ${interests}. ` +
        `Under 2 sentences, no quotes, no extra commentary, easy to reply to.` :
        `You are a fun dating app assistant. Suggest one casual, low-pressure first date to ${name} ` +
        `that loosely fits their interests: ${interests}. ` +
        `Write exactly the message to send, under 2 sentences, no quotes, no extra commentary.`;

      try {
        const res = await fetch(
            `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL.value()}:generateContent`,
            {
              method: "POST",
              headers: {
                "Content-Type": "application/json",
                "x-goog-api-key": GEMINI_API_KEY.value(),
              },
              body: JSON.stringify({contents: [{parts: [{text: prompt}]}]}),
            },
        );
        const json = await res.json();
        const text = json && json.candidates && json.candidates[0] &&
          json.candidates[0].content && json.candidates[0].content.parts &&
          json.candidates[0].content.parts[0] &&
          json.candidates[0].content.parts[0].text;
        if (!res.ok || !text) throw new Error(JSON.stringify(json).slice(0, 300));
        return {text: text.trim()};
      } catch (error) {
        logger.error(`Gemini call failed: ${error.message}`);
        throw new HttpsError("unavailable", "AI suggestion unavailable.");
      }
    },
);

// ═══════════════════════════════════════════════════════════════════════
// UPKEEP: turn off expired premium and boosts
// ═══════════════════════════════════════════════════════════════════════

exports.expireStatuses = onSchedule("every 60 minutes", async () => {
  const now = Timestamp.now();
  const [premium, boosts] = await Promise.all([
    db.collection("users")
        .where("isPremium", "==", true)
        .where("premiumExpiresAt", "<", now).limit(200).get(),
    db.collection("users")
        .where("isBoostActive", "==", true)
        .where("boostExpiresAt", "<", now).limit(200).get(),
  ]);
  const batch = db.batch();
  premium.docs.forEach((d) => batch.update(d.ref, {isPremium: false}));
  boosts.docs.forEach((d) => batch.update(d.ref, {isBoostActive: false}));
  await batch.commit();
  logger.info(`Expired ${premium.size} premium, ${boosts.size} boosts`);
});
