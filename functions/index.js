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
 *  Calls       onCallCreated → incoming-call push,
 *              getTurnCredentials (Metered TURN relay for WebRTC)
 *  Pulse       dropDailyPulse (7:30 PM IST), getPulseFeed,
 *              submitPulseAnswer, sendPulseLike, setPinnedPulses
 *  Verify      verifySelfie (checks the peace-sign selfie with Claude)
 *  Safety      blockUser, unmatchUser, checkDevice, registerDevice
 *  Account     deleteAccount (wipes the user's data and login)
 *  Likes       getWhoLikedMe (full list for premium, count for free)
 *  Payments    createRazorpayOrder, verifyRazorpayPayment,
 *              revenueCatWebhook, activateBoost
 *  Upkeep      expireStatuses (hourly)
 *
 * SECRETS (set once before deploying):
 *   firebase functions:secrets:set RAZORPAY_KEY_ID
 *   firebase functions:secrets:set RAZORPAY_KEY_SECRET
 *   firebase functions:secrets:set REVENUECAT_WEBHOOK_AUTH
 *   firebase functions:secrets:set METERED_DOMAIN    (e.g. sparkmate.metered.live)
 *   firebase functions:secrets:set METERED_API_KEY   (TURN relay for voice calls)
 *   firebase functions:secrets:set ANTHROPIC_API_KEY (selfie pose verification)
 */

const crypto = require("crypto");
const Anthropic = require("@anthropic-ai/sdk").default;
const {setGlobalOptions} = require("firebase-functions");
const {
  onDocumentCreated,
  onDocumentDeleted,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const {onCall, onRequest, HttpsError} = require("firebase-functions/v2/https");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onObjectFinalized} = require("firebase-functions/v2/storage");
const vision = require("@google-cloud/vision");
const {defineSecret} = require("firebase-functions/params");
const logger = require("firebase-functions/logger");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");
const {getAuth} = require("firebase-admin/auth");
const {getStorage} = require("firebase-admin/storage");

initializeApp();
const db = getFirestore();
const messaging = getMessaging();

setGlobalOptions({maxInstances: 10, region: "asia-south1"});

// ── Configuration ──────────────────────────────────────────────────────

const RAZORPAY_KEY_ID = defineSecret("RAZORPAY_KEY_ID");
const RAZORPAY_KEY_SECRET = defineSecret("RAZORPAY_KEY_SECRET");
const REVENUECAT_WEBHOOK_AUTH = defineSecret("REVENUECAT_WEBHOOK_AUTH");
const METERED_DOMAIN = defineSecret("METERED_DOMAIN");
const METERED_API_KEY = defineSecret("METERED_API_KEY");
const ANTHROPIC_API_KEY = defineSecret("ANTHROPIC_API_KEY");

// Keep in sync with SwipeLimitService in the app.
const FREE_DAILY_SWIPES = 50;
const PREMIUM_DAILY_SWIPES = 1000;
const FREE_DAILY_SUPER_LIKES = 1;
const PREMIUM_DAILY_SUPER_LIKES = 5;
const MAX_ACCOUNTS_PER_DEVICE = 3;
const BOOST_MINUTES = 30;
const FREE_LIKES_PREVIEW = 3;
// Selfie verification: attempts per user per UTC day (each one is a paid
// Claude call).
const MAX_VERIFY_ATTEMPTS_PER_DAY = 5;
// Daily Pulse. Keep in sync with PulseService in the app.
const FREE_DAILY_PULSE_LIKES = 5;
const PREMIUM_DAILY_PULSE_LIKES = 20;
const PULSE_TAKE_MIN = 3;
const PULSE_TAKE_MAX = 120;
const PULSE_MAX_PINNED = 3;
const PULSE_MIN_FEED = 10; // below this, widen the radius
const PULSE_WIDE_RADIUS_KM = 50;
// Top of the app's distance slider: at or past it means "Anywhere".
// Must match ProfileOptions.anywhereKm in the app.
const DISTANCE_ANYWHERE_KM = 150;
const PULSE_REACTIONS = {
  agree: "💯 100% Agree",
  laugh: "😂 Made me laugh",
  disagree: "🤨 Hard disagree, explain",
};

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
 * @param {object} opts {title, body, data, channelId, priority, pref}
 *   pref: the Settings switch that can turn this kind of push off
 *   (settings.pushNewMatches / pushNewMessages / pushProfileLikes).
 * @return {Promise<void>}
 */
async function sendPush(uid, {title, body, data, channelId, priority, pref}) {
  if (pref) {
    const user = await db.doc(`users/${uid}`).get();
    const settings = (user.exists && user.data().settings) || {};
    if (settings[pref] === false) return;
  }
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
          // res/raw/spark_notify (the channel's own sound wins on Android 8+).
          sound: "spark_notify",
          // res/drawable/ic_stat_sparkmate: the Cupid logo in the status bar.
          icon: "ic_stat_sparkmate",
          color: "#E5426B",
        },
      },
      apns: {payload: {aps: {sound: "spark_notify.wav"}}},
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
 * @param {string} source "swipe" | "pulse"
 * @param {object|null} pulse both people's answers, pinned in the chat
 * @return {Promise<void>}
 */
async function createMatch(a, b, source, pulse = null) {
  const batch = db.batch();
  const now = FieldValue.serverTimestamp();
  batch.set(db.doc(`matches/${a}/users/${b}`), {matchedAt: now, source});
  batch.set(db.doc(`matches/${b}/users/${a}`), {matchedAt: now, source});
  batch.set(db.doc(`chats/${chatIdFor(a, b)}`), {
    users: [a, b].sort(),
    createdAt: now,
    ...(pulse ? {pulse} : {}),
  }, {merge: true});
  await batch.commit();
  logger.info(`Match created: ${a} <-> ${b} (${source})`);
}

/**
 * Removes the match and deletes the whole chat: messages, and the photos
 * and voice notes sent in it.
 * @param {string} a
 * @param {string} b
 * @return {Promise<void>}
 */
async function removeMatchAndChat(a, b) {
  const batch = db.batch();
  batch.delete(db.doc(`matches/${a}/users/${b}`));
  batch.delete(db.doc(`matches/${b}/users/${a}`));
  await batch.commit();
  const chatId = chatIdFor(a, b);
  await db.recursiveDelete(db.doc(`chats/${chatId}`));
  await getStorage().bucket().deleteFiles({prefix: `chats/${chatId}/`})
      .catch((e) => logger.warn(`Chat media cleanup for ${chatId}: ${e}`));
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

  // Pulse Likes are counted (and limited) by sendPulseLike instead.
  const like = event.data.data() || {};
  const fromPulse = kind === "liked" && like.source === "pulse";

  // 1. Enforce daily limits atomically.
  const countRef = db.doc(`swipe_counts/${uid}`);
  const userRef = db.doc(`users/${uid}`);
  const allowed = fromPulse || await db.runTransaction(async (tx) => {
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
      const max = premium ? PREMIUM_DAILY_SWIPES : FREE_DAILY_SWIPES;
      if ((counts.count || 0) >= max) return false;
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
  // Never match with, or notify, a banned or deleted account.
  const otherSnap = await db.doc(`users/${otherUid}`).get();
  if (!otherSnap.exists || otherSnap.data().isBanned === true) return;

  // 2. Reverse index so "Who liked you" never needs to scan all users.
  //    A Pulse Like also carries the answer it was for, so the Likes tab
  //    can show why.
  const received = {
    at: FieldValue.serverTimestamp(),
    superLike: kind === "superLiked",
  };
  if (fromPulse) {
    const [promptSnap, answerSnap] = await Promise.all([
      db.doc(`daily_prompts/${like.promptId}`).get(),
      db.doc(`daily_prompts/${like.promptId}/answers/${otherUid}`).get(),
    ]);
    const prompt = promptSnap.data() || {};
    const answer = answerSnap.data() || {};
    const opt = pulseOption(prompt, answer.option);
    Object.assign(received, {
      source: "pulse",
      reactionTag: like.reactionTag || "",
      promptId: like.promptId || "",
      question: prompt.questionText || "",
      optionLabel: opt ? `${opt.emoji} ${opt.label}` : "",
      take: answer.take || "",
    });
  }
  await db.doc(`likes_received/${otherUid}/from/${uid}`).set(received);

  // 3. Mutual like → match.
  const [theyLiked, theySuperLiked] = await Promise.all([
    db.doc(`swipes/${otherUid}/liked/${uid}`).get(),
    db.doc(`swipes/${otherUid}/superLiked/${uid}`).get(),
  ]);
  if (theyLiked.exists || theySuperLiked.exists) {
    const theirs = theyLiked.exists ? theyLiked.data() : {};
    const promptId = fromPulse ? like.promptId :
      theirs.source === "pulse" ? theirs.promptId : null;
    const pulse = promptId ? await pulseChatContext(promptId, uid, otherUid) : null;
    await createMatch(uid, otherUid, pulse ? "pulse" : "swipe", pulse);
    return; // onNewMatch sends the "It's a match" push
  }

  // 4. No match yet → tell the other person.
  const likerName = await getName(uid);
  if (fromPulse) {
    const reaction = PULSE_REACTIONS[like.reactionTag] || "a like";
    await sendPush(otherUid, {
      title: "Someone liked your Pulse answer ⚡",
      body: `${likerName} reacted ${reaction} to your take.`,
      data: {type: "like", likerUserId: uid},
      channelId: "likes",
      pref: "pushProfileLikes",
    });
  } else if (kind === "superLiked") {
    await sendPush(otherUid, {
      title: "Someone Super Liked you! 🌟",
      body: `${likerName} thinks you're super! Tap to see who.`,
      data: {type: "superlike", likerUserId: uid},
      channelId: "likes",
      pref: "pushProfileLikes",
    });
  } else {
    if (isPremiumActive(otherSnap.data())) {
      await sendPush(otherUid, {
        title: "Someone likes you! 💕",
        body: `${likerName} just liked your profile. Check it out!`,
        data: {type: "like", likerUserId: uid},
        channelId: "likes",
        pref: "pushProfileLikes",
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
        pref: "pushNewMatches",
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

      // Call logs: only a missed call is worth a push (the call itself
      // already rang the phone otherwise).
      if (message.type === "call" && message.callStatus !== "missed") return;

      // Archived chats stay quiet (the recipient chose that in Messages).
      const prefs = await db.doc(`users/${recipientId}/private/chatPrefs`).get();
      const archived = prefs.exists ? prefs.get("archived") : null;
      if (archived && archived[message.senderId] === true) return;

      let preview = message.text || "";
      if (message.type === "music") {
        preview = `🎧 Shared a song: ${message.trackTitle || "a song"}`;
      }
      if (message.type === "image") preview = "📷 Photo";
      if (message.type === "voice") preview = "🎤 Voice message";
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
        pref: "pushNewMessages",
      });
    },
);

// Rings the callee's phone when the app isn't open. In the app the call
// screen opens from a Firestore listener instead.
//
// Android gets a data-only, high-priority push: the app's background
// handler shows a full-screen ringing call screen (Accept / Decline) with
// the SparkMate ringtone. iOS gets an alert that plays the ringtone
// (spark_ring.wav, ~24 s); tapping it opens the call.
exports.onCallCreated = onDocumentCreated(
    "calls/{callId}",
    async (event) => {
      const call = event.data && event.data.data();
      if (!call || call.status !== "ringing") return;
      const {callerId, calleeId} = call;
      if (!callerId || !calleeId || callerId === calleeId) return;
      const match = await db.doc(`matches/${calleeId}/users/${callerId}`).get();
      if (!match.exists) return;
      const token = await getFcmToken(calleeId);
      if (!token) return;
      const callerName = await getName(callerId);
      const callId = event.params.callId;
      try {
        await messaging.send({
          token,
          data: {
            type: "call",
            callId,
            callerId,
            callerName,
            callerPhoto: call.callerPhoto || "",
            sentAt: String(Date.now()),
          },
          android: {priority: "high", ttl: 45 * 1000},
          apns: {
            headers: {
              "apns-priority": "10",
              "apns-push-type": "alert",
              "apns-expiration": String(Math.floor(Date.now() / 1000) + 45),
            },
            payload: {
              aps: {
                "alert": {
                  title: `${callerName} is calling`,
                  body: "Incoming SparkMate voice call. Tap to answer.",
                },
                "sound": "spark_ring.wav",
                "interruption-level": "time-sensitive",
              },
            },
          },
        });
      } catch (error) {
        logger.error(`Call push to ${calleeId} failed: ${error.message}`);
      }
    },
);

// Stops the callee's phone ringing once the caller hangs up, the call is
// answered somewhere or times out.
exports.onCallUpdated = onDocumentUpdated(
    "calls/{callId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const after = event.data && event.data.after.data();
      if (!before || !after) return;
      if (before.status !== "ringing" || after.status === "ringing") return;
      const token = await getFcmToken(after.calleeId);
      if (!token) return;
      try {
        await messaging.send({
          token,
          data: {type: "call_ended", callId: event.params.callId},
          android: {priority: "high", ttl: 60 * 1000},
        });
      } catch (error) {
        logger.warn(`call_ended push failed: ${error.message}`);
      }
    },
);

// Call log in the chat: when a call finishes, one "call" message goes into
// the two people's conversation (completed with its length, missed or
// declined). Written here so there is exactly one entry per call, whoever
// hangs up and even if one phone closed the app.
exports.logCallInChat = onDocumentUpdated(
    "calls/{callId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const after = event.data && event.data.after.data();
      if (!before || !after) return;
      const {callerId, calleeId} = after;
      if (!callerId || !calleeId || callerId === calleeId) return;
      const ref = event.data.after.ref;

      // Remember when the call was picked up, for its length.
      if (after.status === "accepted" && before.status !== "accepted") {
        if (!after.acceptedAt) {
          await ref.update({acceptedAt: FieldValue.serverTimestamp()});
        }
        return;
      }

      const final = ["ended", "declined", "missed"];
      if (!final.includes(after.status) || final.includes(before.status)) return;

      const answered = !!after.acceptedAt || before.status === "accepted";
      const endMs = after.endedAt && after.endedAt.toMillis ?
        after.endedAt.toMillis() : Date.now();
      const startMs = after.acceptedAt && after.acceptedAt.toMillis ?
        after.acceptedAt.toMillis() : null;
      const durationSec = answered && startMs ?
        Math.max(0, Math.round((endMs - startMs) / 1000)) : 0;
      const callStatus = answered ? "completed" :
        after.status === "declined" ? "declined" : "missed";
      const text = callStatus === "completed" ? "📞 Voice call" :
        callStatus === "declined" ? "📞 Declined voice call" :
        "📞 Missed voice call";

      const chatId = [callerId, calleeId].sort().join("_");
      const chatRef = db.doc(`chats/${chatId}`);
      const chat = await chatRef.get();
      if (!chat.exists) return; // unmatched since

      try {
        // Fixed id: a retried trigger can't log the same call twice.
        await chatRef.collection("messages").doc(`call_${event.params.callId}`).create({
          type: "call",
          senderId: callerId,
          text,
          callStatus,
          durationSec,
          timestamp: FieldValue.serverTimestamp(),
          seen: false,
        });
      } catch (error) {
        if (error.code === 6) return; // ALREADY_EXISTS
        throw error;
      }
      await chatRef.set({
        lastMessage: text,
        lastMessageTime: FieldValue.serverTimestamp(),
        lastMessageSenderId: callerId,
      }, {merge: true});
    },
);

// TURN relay servers for voice calls. Most mobile networks block direct
// phone-to-phone connections, so calls are relayed through Metered
// (free plan). The API key stays here; the app only gets the relay list.
exports.getTurnCredentials = onCall(
    {invoker: "public", secrets: [METERED_DOMAIN, METERED_API_KEY]},
    async (request) => {
      requireAuth(request);
      const domain = METERED_DOMAIN.value().trim()
          .replace(/^https?:\/\//, "").replace(/\/.*$/, "");
      const key = encodeURIComponent(METERED_API_KEY.value().trim());
      const res = await fetch(
          `https://${domain}/api/v1/turn/credentials?apiKey=${key}`);
      if (!res.ok) {
        logger.error(`Metered TURN request failed: ${res.status}`);
        throw new HttpsError("unavailable", "Call relay unavailable.");
      }
      const servers = await res.json();
      if (!Array.isArray(servers)) {
        throw new HttpsError("internal", "Unexpected relay response.");
      }
      return {iceServers: servers};
    },
);

// ── Selfie verification ────────────────────────────────────────────────

const VERIFY_SCHEMA = {
  type: "object",
  properties: {
    live_selfie: {
      type: "boolean",
      description: "A real camera photo of a real person, not a screen, " +
        "printout, drawing, cartoon, mask or edited image.",
    },
    one_face_visible: {
      type: "boolean",
      description: "Exactly one person, face clearly visible and unobstructed.",
    },
    peace_sign: {
      type: "boolean",
      description: "That person is holding up a peace / V sign: index and " +
        "middle fingers raised and apart, the other fingers folded.",
    },
    reason: {
      type: "string",
      description: "One short sentence for the user explaining a failure, " +
        "or empty when everything passed.",
    },
  },
  required: ["live_selfie", "one_face_visible", "peace_sign", "reason"],
  additionalProperties: false,
};

const VERIFY_PROMPT =
  "You check verification selfies for a dating app. The user was asked " +
  "to take a live selfie showing their face while making a peace sign " +
  "(✌️) with one hand. Judge only this photo. Be strict: if a check is " +
  "unclear, mark it false. Write the reason to the user, kindly, " +
  "in plain words (for example: \"We couldn't see a peace sign. Hold " +
  "two fingers up in a V next to your face.\").";

/**
 * Checks the caller's verification selfie (Storage verifications/{uid}.jpg)
 * for a live face making a peace sign, and sets verificationStatus to
 * "verified" or "rejected". Returns {status, reason}.
 */
exports.verifySelfie = onCall(
    {invoker: "public", secrets: [ANTHROPIC_API_KEY], timeoutSeconds: 120},
    async (request) => {
      const uid = requireAuth(request);
      const userRef = db.doc(`users/${uid}`);
      const user = await userRef.get();
      if (!user.exists) {
        throw new HttpsError("failed-precondition", "Finish your profile first.");
      }
      if (user.data().verificationStatus === "verified") {
        return {status: "verified", reason: ""};
      }

      // Daily attempt limit, counted before the Claude call.
      const today = new Date().toISOString().slice(0, 10);
      const attemptsRef = db.doc(`verification_attempts/${uid}`);
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(attemptsRef);
        const d = snap.data() || {};
        const count = d.date === today ? (d.count || 0) : 0;
        if (count >= MAX_VERIFY_ATTEMPTS_PER_DAY) {
          throw new HttpsError("resource-exhausted",
              "Too many tries today. Please try again tomorrow.");
        }
        tx.set(attemptsRef, {date: today, count: count + 1});
      });

      const file = getStorage().bucket().file(`verifications/${uid}.jpg`);
      const [exists] = await file.exists();
      if (!exists) {
        throw new HttpsError("failed-precondition", "Take your selfie first.");
      }
      const [bytes] = await file.download();

      const client = new Anthropic({apiKey: ANTHROPIC_API_KEY.value().trim()});
      let response;
      try {
        response = await client.beta.messages.create({
          model: "claude-opus-5-5",
          max_tokens: 4000,
          betas: ["server-side-fallback-2026-07-01"],
          fallbacks: "default",
          output_config: {
            effort: "low",
            format: {type: "json_schema", schema: VERIFY_SCHEMA},
          },
          system: VERIFY_PROMPT,
          messages: [{
            role: "user",
            content: [
              {
                type: "image",
                source: {
                  type: "base64",
                  media_type: "image/jpeg",
                  data: bytes.toString("base64"),
                },
              },
              {type: "text", text: "Check this verification selfie."},
            ],
          }],
        });
      } catch (e) {
        logger.error("verifySelfie: Claude request failed", e);
        throw new HttpsError("unavailable",
            "We couldn't check your selfie right now. Please try again.");
      }

      if (response.stop_reason === "refusal") {
        logger.warn("verifySelfie: refused", response.stop_details);
        throw new HttpsError("unavailable",
            "We couldn't check this selfie. Please take a new one.");
      }
      const text = response.content
          .filter((b) => b.type === "text").map((b) => b.text).join("");
      let result;
      try {
        result = JSON.parse(text);
      } catch (e) {
        logger.error("verifySelfie: unreadable result", text);
        throw new HttpsError("internal",
            "We couldn't check your selfie. Please try again.");
      }

      const passed = result.live_selfie === true &&
        result.one_face_visible === true &&
        result.peace_sign === true;
      const reason = passed ? "" :
        (String(result.reason || "").slice(0, 200) ||
          "Your selfie didn't match the pose. Please try again.");

      await userRef.update({
        verificationStatus: passed ? "verified" : "rejected",
        isVerified: passed,
        verifiedAt: passed ? FieldValue.serverTimestamp() : null,
        verificationPoseRequested: "Peace Sign",
        verificationReason: reason,
        verificationCheckedAt: FieldValue.serverTimestamp(),
      });
      return {status: passed ? "verified" : "rejected", reason};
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
        pref: "pushProfileLikes",
        priority: "default",
      });
    },
);

// ═══════════════════════════════════════════════════════════════════════
// DAILY PULSE: one playful either/or question a day, dropped at 7:30 PM
// IST. You answer first, then you can read (and like) everyone else's.
// ═══════════════════════════════════════════════════════════════════════

// The pool the daily question is picked from, in order, so the schedule
// runs on autopilot. To run a specific question on a given day, create
// daily_prompts/{YYYY-MM-DD} yourself before 7:30 PM IST that day.
const PULSE_PROMPTS = [
  ["Ideal Sunday?", ["😴", "Sleep till noon"], ["🚗", "6 AM road trip"]],
  ["Texting style?", ["⚡", "Reply in 2 seconds"], ["🐢", "3 business days later"]],
  ["First date spot?", ["🍢", "Street food stall"], ["🌇", "Aesthetic rooftop café"]],
  ["Voice notes are…", ["🎙️", "Super convenient"], ["🙉", "A podcast nobody asked for"]],
  ["Midnight plans?", ["👻", "Horror movie"], ["📺", "Comfort sitcom rewatch"]],
  ["Chai or coffee?", ["🍵", "Cutting chai forever"], ["☕", "Cold brew everything"]],
  ["Trip planning?", ["🗂️", "Spreadsheet itinerary"], ["🎲", "Book it and wing it"]],
  ["Party mode?", ["🕺", "First on the dance floor"], ["🐶", "Hanging out with the host's dog"]],
  ["Mountains or beach?", ["🏔️", "Mountains, with a hoodie"], ["🏖️", "Beach, with sunscreen"]],
  ["Splitting the bill?", ["🤝", "Always split it"], ["🔁", "Take turns paying"]],
  ["Pineapple on pizza?", ["🍍", "Absolutely yes"], ["🚫", "A crime"]],
  ["Morning person?", ["🌅", "Up before the alarm"], ["⏰", "Snooze five times"]],
  ["Weekend energy?", ["🎉", "Plans every night"], ["🛋️", "Do absolutely nothing"]],
  ["Phone calls?", ["📞", "Just call me"], ["💬", "This could've been a text"]],
  ["Ordering food?", ["🔁", "Same dish every time"], ["🧪", "Something new always"]],
  ["Movie theatre seat?", ["🎬", "Front-row chaos"], ["🍿", "Back-row corner"]],
  ["Getting ready?", ["⏱️", "10 minutes flat"], ["💅", "An hour, minimum"]],
  ["Gym or not?", ["🏋️", "Gym rat"], ["🚶", "My steps count"]],
  ["Music in the car?", ["🎤", "Loud singalong"], ["🎧", "Quiet lo-fi"]],
  ["Spice level?", ["🌶️", "Extra spicy, no regrets"], ["🥛", "Mild, I need my tongue"]],
  ["Messy or tidy?", ["🧺", "Organised chaos"], ["🧼", "Everything has a place"]],
  ["Birthday plans?", ["🎂", "Big party"], ["🕯️", "Small dinner, close people"]],
  ["Rainy day?", ["🌧️", "Walk in the rain"], ["🪟", "Pakoras by the window"]],
  ["Fights in a relationship?", ["🗣️", "Talk it out now"], ["🧊", "Cool off, talk tomorrow"]],
  ["Holiday photos?", ["📸", "500 photos a day"], ["👀", "Just live in the moment"]],
  ["Pets?", ["🐕", "Dog person"], ["🐈", "Cat person"]],
  ["Late-night cravings?", ["🍜", "Maggi at 2 AM"], ["🍨", "Ice cream straight from the tub"]],
  ["Social media?", ["📱", "Post everything"], ["🕶️", "Lurk only"]],
  ["Surprises?", ["🎁", "Love them"], ["😬", "Tell me in advance, please"]],
  ["Ideal vacation?", ["🏙️", "City, museums, cafés"], ["🌲", "Cabin, no Wi-Fi"]],
  // Gen Z
  ["Situationship or label?", ["🫠", "Vibes, no labels"], ["🏷️", "Define the relationship"]],
  ["Left on read for 6 hours?", ["🧘", "Unbothered, they're busy"], ["🕵️", "Checking their last seen"]],
  ["Soft launch or hard launch?", ["🤏", "Hand-in-frame soft launch"], ["📣", "Full face, full caption"]],
  ["Main character energy?", ["🎬", "Every day is my movie"], ["🎞️", "Happy as the side quest"]],
  ["Red flag or ick?", ["🚩", "Rude to the waiter"], ["🤢", "Claps when the plane lands"]],
  ["Date night plan?", ["📍", "Planned down to the reel"], ["🎲", "Spontaneous, no itinerary"]],
  ["Your love language?", ["📲", "Sending memes all day"], ["🤗", "Showing up in person"]],
  ["Ghosting is…", ["👻", "Sometimes necessary"], ["🙅", "Never okay"]],
  ["Delulu is the solulu?", ["🦄", "Manifesting it"], ["🧠", "Stay grounded"]],
  ["Close friends story?", ["🟢", "My whole personality"], ["🔒", "Barely post at all"]],
  ["Gym fit or comfy fit?", ["🏋️", "Matching set, always"], ["🛌", "Oversized hoodie era"]],
  ["Rizz style?", ["😏", "Smooth one-liners"], ["🤓", "Unhinged but charming"]],
  ["Playlist sharing?", ["🎧", "Collab playlist on date 2"], ["🙈", "My Spotify is private"]],
  ["Reels at 2 AM?", ["📱", "Just one more…"], ["😴", "Phone down by midnight"]],
  ["Matching on looks or bio?", ["👀", "Photos first"], ["📝", "Bio makes or breaks it"]],
  ["Talking stage length?", ["⚡", "A week, then meet"], ["🐌", "A month of texting first"]],
  ["Couple goals?", ["🎮", "Gaming duo"], ["✈️", "Travel buddies"]],
  ["Ex follows you back?", ["🫡", "Mature, we're cool"], ["🚫", "Instant block"]],
  ["Plans cancelled last minute?", ["🥳", "Secretly relieved"], ["😤", "Genuinely annoyed"]],
  ["Astrology?", ["♏", "Tell me your big three"], ["🔭", "It's just space rocks"]],
];

const IST_OFFSET_MS = 330 * 60 * 1000;
const PULSE_DROP_MS = (19 * 60 + 30) * 60 * 1000; // 7:30 PM
const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * The Pulse that is live right now. Each one runs from 7:30 PM IST for
 * 24 hours and is keyed by the IST date it started on (YYYY-MM-DD).
 * The app computes the same key (PulseService.currentKey).
 * @param {number} now epoch ms
 * @return {{key: string, startsAt: number, expiresAt: number}}
 */
function currentPulseWindow(now = Date.now()) {
  const key = new Date(now + IST_OFFSET_MS - PULSE_DROP_MS)
      .toISOString().slice(0, 10);
  const startsAt = Date.parse(`${key}T00:00:00Z`) - IST_OFFSET_MS + PULSE_DROP_MS;
  return {key, startsAt, expiresAt: startsAt + DAY_MS};
}

/**
 * Returns the live prompt, creating it from PULSE_PROMPTS if nobody
 * scheduled one by hand.
 * @param {{key: string, startsAt: number, expiresAt: number}} win
 * @return {Promise<object>} prompt data
 */
async function ensurePulsePrompt(win) {
  const ref = db.doc(`daily_prompts/${win.key}`);
  const snap = await ref.get();
  if (snap.exists) return snap.data();
  const day = Math.floor(Date.parse(`${win.key}T00:00:00Z`) / DAY_MS);
  const [questionText, a, b] = PULSE_PROMPTS[day % PULSE_PROMPTS.length];
  const prompt = {
    questionText,
    optionA: {emoji: a[0], label: a[1]},
    optionB: {emoji: b[0], label: b[1]},
    startsAt: Timestamp.fromMillis(win.startsAt),
    expiresAt: Timestamp.fromMillis(win.expiresAt),
    answerCount: 0,
  };
  try {
    await ref.create(prompt);
    return prompt;
  } catch (e) {
    if (e.code !== 6) throw e; // 6 = ALREADY_EXISTS: someone beat us to it
    return (await ref.get()).data();
  }
}

/**
 * The {emoji, label} for "A" or "B".
 * @param {object} prompt
 * @param {string} option
 * @return {{emoji: string, label: string}|null}
 */
function pulseOption(prompt, option) {
  if (option === "A") return prompt.optionA || null;
  if (option === "B") return prompt.optionB || null;
  return null;
}

/**
 * Both people's answers to one Pulse, for the card pinned in a new chat.
 * @param {string} promptId
 * @param {string} a
 * @param {string} b
 * @return {Promise<object|null>}
 */
async function pulseChatContext(promptId, a, b) {
  const [promptSnap, aSnap, bSnap] = await Promise.all([
    db.doc(`daily_prompts/${promptId}`).get(),
    db.doc(`daily_prompts/${promptId}/answers/${a}`).get(),
    db.doc(`daily_prompts/${promptId}/answers/${b}`).get(),
  ]);
  if (!promptSnap.exists) return null;
  const prompt = promptSnap.data();
  const answers = {};
  for (const [uid, snap] of [[a, aSnap], [b, bSnap]]) {
    if (!snap.exists) continue;
    const opt = pulseOption(prompt, snap.data().option) || {};
    answers[uid] = {
      emoji: opt.emoji || "",
      label: opt.label || "",
      take: snap.data().take || "",
    };
  }
  return {promptId, question: prompt.questionText, answers};
}

/**
 * Prompt fields the app needs.
 * @param {string} id
 * @param {object} p
 * @return {object}
 */
function publicPrompt(id, p) {
  return {
    id,
    question: p.questionText,
    optionA: p.optionA,
    optionB: p.optionB,
    startsAt: p.startsAt.toMillis(),
    expiresAt: p.expiresAt.toMillis(),
  };
}

/**
 * Distance in kilometres between two points (the app shows km too).
 * @param {number} lat1
 * @param {number} lng1
 * @param {number} lat2
 * @param {number} lng2
 * @return {number}
 */
function kmBetween(lat1, lng1, lat2, lng2) {
  const rad = (d) => d * Math.PI / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const h = Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(h));
}

/**
 * Same gender filter as the Discover deck.
 * @param {string} interestedIn
 * @param {string} gender
 * @return {boolean}
 */
function wantsGender(interestedIn, gender) {
  if (!interestedIn || interestedIn === "Everyone") return true;
  const map = {
    "Men": "Man", "Man": "Man",
    "Women": "Woman", "Woman": "Woman",
    "Non-binary people": "Non-binary", "Non-binary": "Non-binary",
  };
  return (gender || "") === (map[interestedIn] || interestedIn);
}

/**
 * Pulse Likes the user has left for this Pulse.
 * @param {object|undefined} counts pulse_counts doc
 * @param {string} key current Pulse key
 * @param {boolean} premium
 * @return {number}
 */
function pulseLikesLeft(counts, key, premium) {
  const limit = premium ? PREMIUM_DAILY_PULSE_LIKES : FREE_DAILY_PULSE_LIKES;
  const used = counts && counts.promptId === key ? (counts.likes || 0) : 0;
  return Math.max(0, limit - used);
}

// 7:30 PM IST: make sure today's question exists and tell everyone.
exports.dropDailyPulse = onSchedule(
    {schedule: "30 19 * * *", timeZone: "Asia/Kolkata"},
    async () => {
      // Run a minute late-proof: the window may still be the previous
      // one for a few ms right at 19:30:00, so look slightly ahead.
      const win = currentPulseWindow(Date.now() + 60 * 1000);
      const prompt = await ensurePulsePrompt(win);
      const a = prompt.optionA || {};
      const b = prompt.optionB || {};
      await messaging.send({
        topic: "daily_pulse",
        notification: {
          title: "Today's Pulse is live ⚡",
          body: `${prompt.questionText} ${a.emoji} ${a.label} or ${b.emoji} ${b.label}?`,
        },
        data: {type: "pulse", promptId: win.key},
        android: {notification: {
          channelId: "pulse",
          sound: "spark_notify",
          icon: "ic_stat_sparkmate",
          color: "#E5426B",
        }},
        apns: {payload: {aps: {sound: "spark_notify.wav"}}},
      });
      logger.info(`Daily Pulse ${win.key} dropped: ${prompt.questionText}`);
    },
);

exports.submitPulseAnswer = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const {promptId, option} = request.data || {};
  if (option !== "A" && option !== "B") {
    throw new HttpsError("invalid-argument", "Pick a side first.");
  }
  const rawTake = (request.data && request.data.take) || "";
  if (typeof rawTake !== "string") {
    throw new HttpsError("invalid-argument", "Invalid take.");
  }
  const take = rawTake.replace(/\s+/g, " ").trim();
  if ([...take].length < PULSE_TAKE_MIN) {
    throw new HttpsError("invalid-argument",
        "Add a short take to share why you picked that side.");
  }
  if ([...take].length > PULSE_TAKE_MAX) {
    throw new HttpsError("invalid-argument",
        `Keep your take under ${PULSE_TAKE_MAX} characters.`);
  }

  const win = currentPulseWindow();
  if (promptId !== win.key) {
    throw new HttpsError("failed-precondition",
        "That Pulse has ended. Pull down to load today's.");
  }
  const me = await db.doc(`users/${uid}`).get();
  if (me.exists && me.data().isBanned === true) {
    throw new HttpsError("permission-denied", "Your account is suspended.");
  }

  const prompt = await ensurePulsePrompt(win);
  const opt = pulseOption(prompt, option);
  try {
    await db.doc(`daily_prompts/${win.key}/answers/${uid}`).create({
      uid, option, take, createdAt: FieldValue.serverTimestamp(),
    });
  } catch (e) {
    if (e.code === 6) {
      throw new HttpsError("already-exists", "You've already answered today's Pulse.");
    }
    throw e;
  }
  await Promise.all([
    db.doc(`users/${uid}/pulse_history/${win.key}`).set({
      question: prompt.questionText,
      option,
      optionEmoji: opt.emoji,
      optionLabel: opt.label,
      take,
      answeredAt: FieldValue.serverTimestamp(),
    }),
    // Public "Active today" flag for the Discover deck (no answer in it).
    db.doc(`users/${uid}`).set({pulseActive: win.key}, {merge: true}),
    db.doc(`daily_prompts/${win.key}`).update({answerCount: FieldValue.increment(1)}),
  ]);
  return {ok: true};
});

// Today's Pulse plus the feed. Answers are only sent once the caller has
// answered themselves ("give to get"); before that, just a count and a
// few photos to blur.
exports.getPulseFeed = onCall(
    {invoker: "public", memory: "512MiB"},
    async (request) => {
      const uid = requireAuth(request);
      const win = currentPulseWindow();
      const [prompt, meSnap, mineSnap, countSnap] = await Promise.all([
        ensurePulsePrompt(win),
        db.doc(`users/${uid}`).get(),
        db.doc(`daily_prompts/${win.key}/answers/${uid}`).get(),
        db.doc(`pulse_counts/${uid}`).get(),
      ]);
      const me = meSnap.data() || {};
      const premium = isPremiumActive(me);
      const mine = mineSnap.exists ? mineSnap.data() : null;

      const answersSnap = await db.collection(`daily_prompts/${win.key}/answers`)
          .orderBy("createdAt", "desc").limit(300).get();
      const answers = answersSnap.docs.filter((d) => d.id !== uid);

      // People already liked, passed, matched or blocked don't show up.
      const ids = (path) => db.collection(path).select().get()
          .then((s) => s.docs.map((d) => d.id));
      const seen = new Set((await Promise.all([
        ids(`swipes/${uid}/liked`),
        ids(`swipes/${uid}/superLiked`),
        ids(`swipes/${uid}/passed`),
        ids(`matches/${uid}/users`),
        ids(`users/${uid}/blocked_users`),
      ])).flat());
      const fresh = answers.filter((d) => !seen.has(d.id));

      const [profiles, theirBlocks] = fresh.length ? await Promise.all([
        db.getAll(...fresh.map((d) => db.doc(`users/${d.id}`))),
        db.getAll(...fresh.map((d) => db.doc(`users/${d.id}/blocked_users/${uid}`))),
      ]) : [[], []];

      const filters = me.filters || {};
      const minAge = Number(filters.minAge) || 18;
      const maxAge = Number(filters.maxAge) || 60;
      // Saved in miles before the switch to km (no distanceUnit).
      const rawDistance = Number(filters.maxDistance) || 0;
      const maxDistance = !rawDistance ? 100 :
        filters.distanceUnit === "km" ? rawDistance : rawDistance * 1.60934;
      const anywhere = maxDistance >= DISTANCE_ANYWHERE_KM;
      const myLat = typeof me.latitude === "number" ? me.latitude : null;
      const myLng = typeof me.longitude === "number" ? me.longitude : null;

      const people = [];
      fresh.forEach((answer, i) => {
        const p = profiles[i];
        if (!p.exists || theirBlocks[i].exists) return;
        const d = p.data();
        if (d.isBanned === true || d.isGhostMode === true) return;
        if (d.underReview === true) return;
        if (d.settings && d.settings.isLocationHidden === true) return;
        if (!wantsGender(filters.interestedIn, d.gender)) return;
        const age = Number(d.age) || 0;
        if (age > 0 && (age < minAge || age > maxAge)) return;
        let km = null;
        if (myLat !== null && typeof d.latitude === "number" &&
            typeof d.longitude === "number") {
          km = kmBetween(myLat, myLng, d.latitude, d.longitude);
        }
        const a = answer.data();
        people.push({
          uid: answer.id,
          name: d.name || "",
          age: age || null,
          photoUrl: d.photoUrl || "",
          verified: d.verificationStatus === "verified",
          km,
          option: a.option,
          take: a.take || "",
          createdAt: a.createdAt ? a.createdAt.toMillis() : 0,
        });
      });

      // Small user base: widen the radius rather than show an empty feed.
      const within = (r) => people.filter((p) => p.km === null || p.km <= r);
      let feed = anywhere ? people : within(maxDistance);
      let expanded = false;
      if (feed.length < PULSE_MIN_FEED && maxDistance < PULSE_WIDE_RADIUS_KM) {
        feed = within(PULSE_WIDE_RADIUS_KM);
        expanded = true;
      }
      if (feed.length < PULSE_MIN_FEED && feed.length < people.length) {
        feed = people;
        expanded = true;
      }

      const result = {
        prompt: {...publicPrompt(win.key, prompt), answerCount: prompt.answerCount || 0},
        myAnswer: mine ? {option: mine.option, take: mine.take || ""} : null,
        likesLeft: pulseLikesLeft(countSnap.data(), win.key, premium),
        likesLimit: premium ? PREMIUM_DAILY_PULSE_LIKES : FREE_DAILY_PULSE_LIKES,
        count: feed.length,
        expanded,
      };

      if (!mine) {
        result.previews = feed.map((p) => p.photoUrl).filter(Boolean).slice(0, 6);
        result.cards = [];
        return result;
      }

      result.cards = feed.map((p) => ({
        uid: p.uid,
        name: p.name,
        age: p.age,
        photoUrl: p.photoUrl,
        verified: p.verified,
        distanceKm: p.km === null ? null : Math.round(p.km * 10) / 10,
        // Kept for app builds from before the switch to km.
        distanceMiles: p.km === null ? null : Math.round(p.km / 1.60934 * 10) / 10,
        option: p.option,
        take: p.take,
        createdAt: p.createdAt,
        vibe: p.option === mine.option ? "matched" : "clashed",
      }));
      // For the "Matched Vibes on Pulse" tag in Discover.
      result.vibes = Object.fromEntries(answers.map((d) =>
        [d.id, d.data().option === mine.option ? "matched" : "clashed"]));
      return result;
    },
);

// A reaction on someone's answer: sends them a Like that carries the
// answer and reaction, through the usual match logic in handleSwipe.
exports.sendPulseLike = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const target = requireUid(request.data && request.data.targetUid, "targetUid");
  const reaction = request.data && request.data.reaction;
  if (target === uid) throw new HttpsError("invalid-argument", "That's you!");
  if (!Object.prototype.hasOwnProperty.call(PULSE_REACTIONS, reaction)) {
    throw new HttpsError("invalid-argument", "Unknown reaction.");
  }

  const win = currentPulseWindow();
  const [mine, theirs, liked, superLiked] = await Promise.all([
    db.doc(`daily_prompts/${win.key}/answers/${uid}`).get(),
    db.doc(`daily_prompts/${win.key}/answers/${target}`).get(),
    db.doc(`swipes/${uid}/liked/${target}`).get(),
    db.doc(`swipes/${uid}/superLiked/${target}`).get(),
  ]);
  if (!mine.exists) {
    throw new HttpsError("failed-precondition", "Answer today's Pulse first.");
  }
  if (!theirs.exists || await isBlockedEitherWay(uid, target)) {
    throw new HttpsError("not-found", "This answer is no longer available.");
  }
  if (liked.exists || superLiked.exists) {
    throw new HttpsError("already-exists", "You've already liked them.");
  }

  const countRef = db.doc(`pulse_counts/${uid}`);
  const left = await db.runTransaction(async (tx) => {
    const [countSnap, meSnap] = await Promise.all([
      tx.get(countRef), tx.get(db.doc(`users/${uid}`)),
    ]);
    if (meSnap.exists && meSnap.data().isBanned === true) return -1;
    const remaining = pulseLikesLeft(countSnap.data(), win.key,
        isPremiumActive(meSnap.data()));
    if (remaining <= 0) return -1;
    const used = countSnap.exists && countSnap.data().promptId === win.key ?
      (countSnap.data().likes || 0) : 0;
    tx.set(countRef, {promptId: win.key, likes: used + 1});
    return remaining - 1;
  });
  if (left < 0) {
    throw new HttpsError("resource-exhausted",
        "You've used all your Pulse Likes for today.");
  }

  await db.doc(`swipes/${uid}/liked/${target}`).set({
    timestamp: FieldValue.serverTimestamp(),
    source: "pulse",
    promptId: win.key,
    pulseAnswerId: `${win.key}_${target}`,
    reactionTag: reaction,
  });
  return {ok: true, likesLeft: left};
});

// Up to three past answers shown on the profile. Copied from the user's
// own history so nobody can pin an answer they never gave.
exports.setPinnedPulses = onCall({invoker: "public"}, async (request) => {
  const uid = requireAuth(request);
  const raw = request.data && request.data.promptIds;
  if (!Array.isArray(raw) || raw.length > PULSE_MAX_PINNED ||
      raw.some((id) => typeof id !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(id))) {
    throw new HttpsError("invalid-argument",
        `Pick up to ${PULSE_MAX_PINNED} answers.`);
  }
  const promptIds = [...new Set(raw)];
  const snaps = promptIds.length ? await db.getAll(
      ...promptIds.map((id) => db.doc(`users/${uid}/pulse_history/${id}`))) : [];
  const pinned = snaps.filter((s) => s.exists).map((s) => {
    const h = s.data();
    return {
      promptId: s.id,
      question: h.question || "",
      optionEmoji: h.optionEmoji || "",
      optionLabel: h.optionLabel || "",
      take: h.take || "",
    };
  });
  await db.doc(`users/${uid}`).set({pinnedPulses: pinned}, {merge: true});
  return {pinned};
});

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

// ═══════════════════════════════════════════════════════════════════════
// REPORTS: prioritise child safety, hide repeatedly reported profiles
// ═══════════════════════════════════════════════════════════════════════

const CHILD_SAFETY_REASON = "Underage or child safety";
// Distinct reporters before a profile is hidden from Discover and Pulse
// until someone reviews it in the console.
const REPORTS_BEFORE_HIDE = 3;

exports.onReportCreated = onDocumentCreated(
    "reports/{reportId}",
    async (event) => {
      const report = event.data && event.data.data();
      if (!report || typeof report.reportedUser !== "string") return;
      const target = report.reportedUser;
      const urgent = report.reason === CHILD_SAFETY_REASON;

      await event.data.ref.set({
        status: "open",
        priority: urgent ? "urgent" : "normal",
      }, {merge: true});

      const all = await db.collection("reports")
          .where("reportedUser", "==", target).get();
      const reporters = new Set(all.docs.map((d) => d.data().reportedBy));
      if (urgent || reporters.size >= REPORTS_BEFORE_HIDE) {
        await db.doc(`users/${target}`).set({
          underReview: true,
          underReviewAt: FieldValue.serverTimestamp(),
        }, {merge: true});
        logger.warn("Profile hidden pending review", {
          target, urgent, reporters: reporters.size,
        });
      }
    },
);

// ═══════════════════════════════════════════════════════════════════════
// MODERATION: screen uploaded photos with Cloud Vision SafeSearch
// ═══════════════════════════════════════════════════════════════════════
// Needs the Cloud Vision API enabled on the project.

const visionClient = new vision.ImageAnnotatorClient();
const LIKELIHOOD = {
  UNKNOWN: 0, VERY_UNLIKELY: 1, UNLIKELY: 2, POSSIBLE: 3, LIKELY: 4,
  VERY_LIKELY: 5,
};

/**
 * Why an image breaks the content rules, or null if it is fine.
 * @param {object} safe SafeSearch annotation
 * @param {boolean} strict profile photos and stories (seen by everyone)
 * @return {string|null}
 */
function moderationVerdict(safe, strict) {
  const at = (k) => LIKELIHOOD[safe[k]] || 0;
  if (at("adult") >= (strict ? LIKELIHOOD.LIKELY : LIKELIHOOD.VERY_LIKELY)) {
    return "sexual";
  }
  if (at("violence") >= LIKELIHOOD.VERY_LIKELY) return "violent";
  if (strict && at("racy") >= LIKELIHOOD.VERY_LIKELY) return "racy";
  return null;
}

exports.moderateUpload = onObjectFinalized(
    {memory: "512MiB"},
    async (event) => {
      const {name, bucket, contentType} = event.data;
      if (!name || !contentType || !contentType.startsWith("image/")) return;
      const parts = name.split("/");
      const area = parts[0];
      if (!["user_photos", "stories", "chats"].includes(area)) return;

      const [result] = await visionClient.safeSearchDetection(
          `gs://${bucket}/${name}`);
      const safe = result.safeSearchAnnotation;
      if (!safe) return;
      const reason = moderationVerdict(safe, area !== "chats");
      if (!reason) return;

      const encoded = encodeURIComponent(name);
      const uses = (url) => typeof url === "string" && url.includes(encoded);
      let owner = null;

      if (area === "user_photos") {
        owner = parts[1];
        const ref = db.doc(`users/${owner}`);
        const d = (await ref.get()).data() || {};
        const photos = (d.photos || []).filter((u) => !uses(u));
        const update = {photos, photoUrl: photos[0] || ""};
        if (Array.isArray(d.facePhotos)) {
          update.facePhotos = d.facePhotos.filter((u) => !uses(u));
        }
        await ref.set(update, {merge: true});
      } else if (area === "stories") {
        owner = parts[1].split("_")[0];
        const stories = await db.collection("stories")
            .where("uid", "==", owner).get();
        await Promise.all(stories.docs
            .filter((d) => uses(d.data().imageUrl))
            .map((d) => d.ref.delete()));
      } else {
        const chatId = parts[1];
        const recent = await db.collection(`chats/${chatId}/messages`)
            .orderBy("timestamp", "desc").limit(30).get();
        for (const m of recent.docs) {
          if (!uses(m.data().imageUrl)) continue;
          owner = m.data().senderId;
          await m.ref.update({
            type: "text",
            imageUrl: FieldValue.delete(),
            text: "📷 Photo removed: it broke SparkMate's community rules.",
          });
        }
      }

      await getStorage().bucket(bucket).file(name)
          .delete({ignoreNotFound: true});
      await db.collection("moderation").add({
        path: name, area, owner, reason,
        safeSearch: {
          adult: safe.adult, racy: safe.racy, violence: safe.violence,
        },
        createdAt: FieldValue.serverTimestamp(),
      });
      if (owner) {
        await db.doc(`users/${owner}`).set({
          moderationStrikes: FieldValue.increment(1),
        }, {merge: true});
        await sendPush(owner, {
          title: "A photo was removed",
          body: "One of your photos broke our community rules and was removed.",
          data: {type: "moderation"},
        }).catch(() => {});
      }
      logger.warn("Removed image", {name, reason, owner});
    },
);

// ═══════════════════════════════════════════════════════════════════════
// DISCOVER: build the swipe deck on the server
// ═══════════════════════════════════════════════════════════════════════

const DECK_MAX = 150;

// Returns the uids for the caller's swipe deck, best first: hard filters
// (seen, blocked, banned, hidden, gender, age) are applied here so the
// app never downloads the whole users collection. The app loads these
// profiles and applies the soft preferences itself.
exports.getDeck = onCall(
    {invoker: "public", memory: "512MiB"},
    async (request) => {
      const uid = requireAuth(request);
      const me = (await db.doc(`users/${uid}`).get()).data() || {};
      const filters = me.filters || {};
      const minAge = Number(filters.minAge) || 18;
      const maxAge = Number(filters.maxAge) || 60;
      const rawDistance = Number(filters.maxDistance) || 0;
      const maxDistance = !rawDistance ? 100 :
        filters.distanceUnit === "km" ? rawDistance : rawDistance * 1.60934;
      const anywhere = maxDistance >= DISTANCE_ANYWHERE_KM;
      const myLat = typeof me.latitude === "number" ? me.latitude : null;
      const myLng = typeof me.longitude === "number" ? me.longitude : null;

      const ids = (path) => db.collection(path).select().get()
          .then((s) => s.docs.map((d) => d.id));
      const seen = new Set((await Promise.all([
        ids(`swipes/${uid}/liked`),
        ids(`swipes/${uid}/superLiked`),
        ids(`swipes/${uid}/passed`),
        ids(`matches/${uid}/users`),
        ids(`users/${uid}/blocked_users`),
      ])).flat());
      seen.add(uid);

      let query = db.collection("users");
      if (filters.interestedIn && filters.interestedIn !== "Everyone") {
        const map = {
          "Men": "Man", "Women": "Woman", "Non-binary people": "Non-binary",
        };
        query = query.where("gender", "==",
            map[filters.interestedIn] || filters.interestedIn);
      }
      const snap = await query.select(
          "name", "age", "bio", "gender", "latitude", "longitude",
          "isBanned", "isGhostMode", "underReview", "settings",
          "boostExpiresAt").get();

      const now = Date.now();
      const people = [];
      for (const doc of snap.docs) {
        if (seen.has(doc.id)) continue;
        const d = doc.data();
        if (d.isBanned === true || d.isGhostMode === true) continue;
        if (d.underReview === true) continue;
        if (d.settings && d.settings.isLocationHidden === true) continue;
        if (d.name == null || d.age == null || d.bio == null) continue;
        if (!wantsGender(filters.interestedIn, d.gender)) continue;
        const age = Number(d.age) || 0;
        if (age > 0 && (age < minAge || age > maxAge)) continue;
        let km = null;
        if (myLat !== null && typeof d.latitude === "number" &&
            typeof d.longitude === "number") {
          km = kmBetween(myLat, myLng, d.latitude, d.longitude);
        }
        const boosted = !!(d.boostExpiresAt &&
          d.boostExpiresAt.toMillis() > now);
        const near = anywhere || km === null || km <= maxDistance;
        people.push({uid: doc.id, km, boosted, near});
      }

      // Drop people who blocked the caller.
      const theirBlocks = people.length ? await db.getAll(
          ...people.map((p) => db.doc(`users/${p.uid}/blocked_users/${uid}`)),
      ) : [];
      const visible = people.filter((_, i) => !theirBlocks[i].exists);

      visible.sort((a, b) =>
        (b.boosted - a.boosted) || (b.near - a.near) ||
        ((a.km === null ? 1e9 : a.km) - (b.km === null ? 1e9 : b.km)));

      return {
        candidates: visible.slice(0, DECK_MAX).map((p) => ({
          uid: p.uid,
          km: p.km === null ? null : Math.round(p.km * 10) / 10,
        })),
      };
    },
);

// ═══════════════════════════════════════════════════════════════════════
// ACCOUNT: permanent deletion
// ═══════════════════════════════════════════════════════════════════════

/**
 * Deletes every document matching a query, in batches.
 * @param {FirebaseFirestore.Query} query
 * @return {Promise<void>}
 */
async function deleteQuery(query) {
  const snap = await query.get();
  await Promise.all(snap.docs.map((d) => db.recursiveDelete(d.ref)));
}

// Permanently deletes the caller's account: profile, photos, matches,
// chats, swipes, likes, Pulse answers, stories and finally the login itself.
// Device records are kept so deleting and re-creating accounts can't be
// used to get around bans or the per-device account limit.
exports.deleteAccount = onCall(
    {invoker: "public", timeoutSeconds: 300, memory: "512MiB"},
    async (request) => {
      const uid = requireAuth(request);
      logger.info(`Deleting account ${uid}`);

      // 1. Matches and the chats that belong to them.
      const matches = await db.collection(`matches/${uid}/users`).get();
      for (const m of matches.docs) {
        await removeMatchAndChat(uid, m.id);
      }

      // 2. Likes this user gave, as seen by the people they liked.
      for (const kind of ["liked", "superLiked"]) {
        const given = await db.collection(`swipes/${uid}/${kind}`).get();
        const batch = db.batch();
        given.docs.forEach((d) => {
          batch.delete(db.doc(`likes_received/${d.id}/from/${uid}`));
        });
        if (!given.empty) await batch.commit();
      }

      // 3. Everything stored under the user's own id.
      await Promise.all([
        db.recursiveDelete(db.doc(`swipes/${uid}`)),
        db.recursiveDelete(db.doc(`matches/${uid}`)),
        db.recursiveDelete(db.doc(`likes_received/${uid}`)),
        db.recursiveDelete(db.doc(`views/${uid}`)),
        db.doc(`swipe_counts/${uid}`).delete(),
        db.doc(`verification_attempts/${uid}`).delete(),
        db.doc(`pulse_counts/${uid}`).delete(),
      ]);

      // Pulse answers live under each day's prompt; the history says which.
      const history = await db.collection(`users/${uid}/pulse_history`).get();
      await Promise.all(history.docs.map((h) =>
        db.doc(`daily_prompts/${h.id}/answers/${uid}`).delete()));

      // 4. Content they posted.
      await Promise.all([
        deleteQuery(db.collection("stories").where("uid", "==", uid)),
        deleteQuery(db.collection("notifications").where("to", "==", uid)),
      ]);

      // 5. Photos in Cloud Storage.
      const bucket = getStorage().bucket();
      await Promise.all([
        bucket.deleteFiles({prefix: `user_photos/${uid}/`}),
        bucket.deleteFiles({prefix: `profile_images/${uid}.jpg`}),
        bucket.deleteFiles({prefix: `stories/${uid}_`}),
        bucket.file(`verifications/${uid}.jpg`).delete({ignoreNotFound: true}),
      ]).catch((e) => logger.warn(`Storage cleanup for ${uid}: ${e}`));

      // 6. The profile (with private info and block list), then the login.
      await db.recursiveDelete(db.doc(`users/${uid}`));
      try {
        await getAuth().deleteUser(uid);
      } catch (e) {
        if (e.code !== "auth/user-not-found") throw e;
      }
      return {ok: true};
    },
);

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
        .orderBy("at", "desc").limit(300).get(),
  ]);

  // Everyone who liked the caller stays listed, even after the caller
  // likes them back or passes; `status` says which. Only blocks hide them.
  // Likes still waiting for an answer come first.
  const pending = [];
  const answered = [];
  await Promise.all(likesSnap.docs.map(async (doc) => {
    const [liked, superLiked, passed, blocked, matched] = await Promise.all([
      db.doc(`swipes/${uid}/liked/${doc.id}`).get(),
      db.doc(`swipes/${uid}/superLiked/${doc.id}`).get(),
      db.doc(`swipes/${uid}/passed/${doc.id}`).get(),
      db.doc(`users/${uid}/blocked_users/${doc.id}`).get(),
      db.doc(`matches/${uid}/users/${doc.id}`).get(),
    ]);
    if (blocked.exists) return;
    const status = matched.exists ? "matched" :
      (liked.exists || superLiked.exists) ? "liked" :
      passed.exists ? "passed" : null;
    const d = doc.data();
    const entry = {
      uid: doc.id,
      at: d.at ? d.at.toMillis() : 0,
      status,
      superLike: d.superLike === true,
      pulse: d.source === "pulse" ? {
        reaction: PULSE_REACTIONS[d.reactionTag] || "",
        question: d.question || "",
        optionLabel: d.optionLabel || "",
        take: d.take || "",
      } : null,
    };
    (status ? answered : pending).push(entry);
  }));
  const newest = (a, b) => b.at - a.at;
  const candidates = [...pending.sort(newest), ...answered.sort(newest)];

  // Free users see the first FREE_LIKES_PREVIEW people; for the rest they
  // only get a count, so a modified app can't reveal who they are.
  const premium = isPremiumActive(me.data());
  const visible = premium ? candidates : candidates.slice(0, FREE_LIKES_PREVIEW);

  const profiles = await Promise.all(
      visible.map((c) => db.doc(`users/${c.uid}`).get()),
  );
  const users = profiles
      .map((p, i) => ({
        p,
        superLike: visible[i].superLike,
        pulse: visible[i].pulse,
        status: visible[i].status,
      }))
      .filter(({p}) => p.exists && p.data().isBanned !== true)
      .map(({p, superLike, pulse, status}) => {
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
          pulse,
          status,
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
