// Cloud Functions for "إدارة بطاقاتك". Deploy with:  firebase deploy --only functions
// (needs the Firebase Blaze plan).
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

// When the owner creates a document in `notifications`, push it to the phones
// as well. Customers subscribe to the "all" topic and to one segment topic
// (seg_trial / seg_paid / seg_expired / seg_none) from inside the app.
exports.sendPush = onDocumentCreated("notifications/{id}", async (event) => {
  const snap = event.data;
  if (!snap) return;
  const n = snap.data();
  if (!n || n.pushSent) return;

  const audience = n.audience || "all";
  // "expired" also means customers who never subscribed ("none").
  const topics = audience === "all" ? ["all"] : audience === "expired" ? ["seg_expired", "seg_none"] : [`seg_${audience}`];

  const title = String(n.title || "").slice(0, 120);
  const body = String(n.body || "").slice(0, 500);

  for (const topic of topics) {
    await admin.messaging().send({
      topic,
      notification: { title, body },
      android: { priority: "high" },
    });
  }
  await snap.ref.update({ pushSent: true, pushSentAt: admin.firestore.FieldValue.serverTimestamp() });
});
