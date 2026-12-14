/**
 * ARCHIVED CLOUD FUNCTIONS — not deployed, kept for review later.
 *
 * generateAiSuggestion and onRevealAccepted were removed from
 * functions/index.js in commit 00bb3bf ("Replace Confessions with Daily
 * Pulse…") but stayed live on Firebase until 2026-12-14, when they were
 * deleted from the project (asia-south1). The code below is copied
 * unchanged from functions/index.js at commit 993de1c.
 *
 * This file lives outside functions/, so Firebase never uploads or lints
 * it. To bring one back: copy it into functions/index.js, plus what it
 * needs:
 *
 *   generateAiSuggestion
 *     const {defineString} = require("firebase-functions/params");
 *     const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");  // secret must exist
 *     const GEMINI_MODEL = defineString("GEMINI_MODEL", {default: "gemini-2.5-flash"});
 *     const AI_DAILY_LIMIT = 30;
 *     function todayKey() { return new Date().toISOString().slice(0, 10); }
 *     (requireAuth, requireUid, db, logger, HttpsError already exist)
 *
 *   onRevealAccepted
 *     onDocumentUpdated (already imported), isBlockedEitherWay, createMatch
 *     (both still in index.js). Only useful if the app writes
 *     reveal_requests again (the Confessions feature).
 *
 * Then: firebase deploy --only functions:generateAiSuggestion,functions:onRevealAccepted
 */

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
