import { readFileSync } from "node:fs";
import { initializeTestEnvironment, assertSucceeds, assertFails } from "@firebase/rules-unit-testing";
import { doc, getDoc, setDoc, updateDoc, deleteDoc, addDoc, collection, getDocs, query, where, Timestamp, serverTimestamp } from "firebase/firestore";

const ADMIN = "yel5HGeqTfXRUmraIzfZK4XVhrS2";
const env = await initializeTestEnvironment({
  projectId: "demo-agwida",
  firestore: { rules: readFileSync("flutter_app/firestore.rules", "utf8") },
});

let failed = 0;
async function t(name, fn) {
  try { await fn(); console.log("ok   ", name); } catch (e) { failed++; console.log("FAIL ", name, "\n     ", String(e.message).split("\n")[0]); }
}
const db = (uid) => env.authenticatedContext(uid).firestore();
const hours = (h) => Timestamp.fromDate(new Date(Date.now() + h * 3600 * 1000));

async function seed(fn) { await env.withSecurityRulesDisabled(async (c) => fn(c.firestore())); }
await seed(async (d) => {
  await setDoc(doc(d, "subscriptions/FREECODE"), { code: "FREECODE", plan: "1y", maxClients: 500, expiresAt: hours(24 * 365), usedBy: null, devices: {} });
  await setDoc(doc(d, "subscriptions/TAKEN"), { code: "TAKEN", plan: "1y", maxClients: 500, expiresAt: hours(24 * 365), usedBy: "alice", usedByEmail: "a@x.com", devices: {} });
  await setDoc(doc(d, "clients/c1"), { uid: "alice", name: "x" });
  await setDoc(doc(d, "ledgerPeople/p1"), { uid: "alice", name: "x" });
  await setDoc(doc(d, "usedTrialDevices/dev1"), { count: 1 });
  await setDoc(doc(d, "offers/o1"), { title: "t", active: true });
});

// ---- subscriptions: the paywall
await t("user cannot create an arbitrary subscription", () => assertFails(setDoc(doc(db("mallory"), "subscriptions/MYCODE"), { code: "MYCODE", plan: "1y", usedBy: "mallory", expiresAt: hours(24 * 3650), maxClients: 500 })));
await t("user cannot create TRIAL for someone else", () => assertFails(setDoc(doc(db("mallory"), "subscriptions/TRIAL_bob"), { code: "TRIAL_bob", plan: "trial", usedBy: "mallory", expiresAt: hours(72), maxClients: 500 })));
await t("user can create own 3-day trial", () => assertSucceeds(setDoc(doc(db("carol"), "subscriptions/TRIAL_carol"), { code: "TRIAL_carol", plan: "trial", planLabel: "x", maxClients: 500, expiresAt: hours(72), usedBy: "carol", usedAt: serverTimestamp(), usedByEmail: "c@x.com", createdBy: "system_trial", createdAt: serverTimestamp(), notes: "", devices: {} })));
await t("trial longer than 3.5 days is refused", () => assertFails(setDoc(doc(db("dave"), "subscriptions/TRIAL_dave"), { code: "TRIAL_dave", plan: "trial", maxClients: 500, expiresAt: hours(24 * 30), usedBy: "dave", devices: {} })));
await t("trial with extra field is refused", () => assertFails(setDoc(doc(db("erin"), "subscriptions/TRIAL_erin"), { code: "TRIAL_erin", plan: "trial", maxClients: 500, expiresAt: hours(72), usedBy: "erin", isAdmin: true, devices: {} })));
await t("trial that is not plan=trial is refused", () => assertFails(setDoc(doc(db("frank"), "subscriptions/TRIAL_frank"), { code: "TRIAL_frank", plan: "1y", maxClients: 500, expiresAt: hours(72), usedBy: "frank", devices: {} })));
await t("owner cannot delete own trial (no re-trial farming)", () => assertFails(deleteDoc(doc(db("carol"), "subscriptions/TRIAL_carol"))));

await t("cannot list all subscriptions", () => assertFails(getDocs(collection(db("mallory"), "subscriptions"))));
await t("cannot list unused codes", () => assertFails(getDocs(query(collection(db("mallory"), "subscriptions"), where("usedBy", "==", null)))));
await t("can list own subscriptions", () => assertSucceeds(getDocs(query(collection(db("alice"), "subscriptions"), where("usedBy", "==", "alice")))));
await t("can look up an unused code by id", () => assertSucceeds(getDoc(doc(db("grace"), "subscriptions/FREECODE"))));
await t("cannot read someone else's used code", () => assertFails(getDoc(doc(db("grace"), "subscriptions/TAKEN"))));
await t("admin can list everything", () => assertSucceeds(getDocs(collection(db(ADMIN), "subscriptions"))));

await t("claim an unused code (usedBy/usedAt/usedByEmail only)", () => assertSucceeds(updateDoc(doc(db("heidi"), "subscriptions/FREECODE"), { usedBy: "heidi", usedAt: serverTimestamp(), usedByEmail: "h@x.com" })));
await seed(async (d) => setDoc(doc(d, "subscriptions/FREE2"), { code: "FREE2", plan: "1y", maxClients: 500, expiresAt: hours(24), usedBy: null, devices: {} }));
await t("claim cannot extend expiry", () => assertFails(updateDoc(doc(db("ivan"), "subscriptions/FREE2"), { usedBy: "ivan", expiresAt: hours(24 * 3650) })));
await t("cannot claim a code that is already taken", () => assertFails(updateDoc(doc(db("mallory"), "subscriptions/TAKEN"), { usedBy: "mallory" })));
await t("owner can register a device", () => assertSucceeds(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { "devices.d1": { uid: "alice", lastSeen: "now", type: "Android" } })));
await t("owner cannot change expiresAt", () => assertFails(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { expiresAt: hours(24 * 3650) })));
await t("owner cannot change plan or limits", () => assertFails(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { maxClients: 99999 })));
await t("owner can clear own email + devices (account deletion)", () => assertSucceeds(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { usedByEmail: null, devices: {} })));
const eight = Object.fromEntries(Array.from({ length: 8 }, (_, i) => [`d${i}`, { uid: "alice" }]));
await t("device map larger than 7 is refused", () => assertFails(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { devices: eight })));
await t("admin can edit any subscription", () => assertSucceeds(updateDoc(doc(db(ADMIN), "subscriptions/TAKEN"), { expiresAt: hours(24 * 400) })));
await t("admin can create a gift for a user", () => assertSucceeds(setDoc(doc(db(ADMIN), "subscriptions/GIFT_X"), { code: "GIFT_X", plan: "gift", usedBy: "zed", expiresAt: hours(24 * 30), maxClients: 500, devices: {} })));

// ---- customer data
await t("owner reads own client", () => assertSucceeds(getDoc(doc(db("alice"), "clients/c1"))));
await t("stranger cannot read a client", () => assertFails(getDoc(doc(db("mallory"), "clients/c1"))));
await t("user can create own client", () => assertSucceeds(addDoc(collection(db("alice"), "clients"), { uid: "alice", name: "n" })));
await t("user cannot create a client for someone else", () => assertFails(addDoc(collection(db("mallory"), "clients"), { uid: "alice", name: "n" })));
await t("owner cannot hand a client to another uid", () => assertFails(updateDoc(doc(db("alice"), "clients/c1"), { uid: "mallory" })));
await t("admin can read a client", () => assertSucceeds(getDoc(doc(db(ADMIN), "clients/c1"))));
await t("ledger: owner ok, stranger blocked", async () => { await assertSucceeds(getDoc(doc(db("alice"), "ledgerPeople/p1"))); await assertFails(getDoc(doc(db("mallory"), "ledgerPeople/p1"))); });
await t("ledger: cannot reassign owner", () => assertFails(updateDoc(doc(db("alice"), "ledgerPeople/p1"), { uid: "mallory" })));
await t("ledger query for own uid works", () => assertSucceeds(getDocs(query(collection(db("alice"), "ledgerEntries"), where("uid", "==", "alice")))));
await t("ledger query without uid filter is refused", () => assertFails(getDocs(query(collection(db("alice"), "ledgerEntries"), where("personId", "==", "p1")))));

// ---- other collections
await t("device trial counter: create with count 1", () => assertSucceeds(setDoc(doc(db("alice"), "usedTrialDevices/dev2"), { count: 1 })));
await t("device trial counter: create with count 0 refused", () => assertFails(setDoc(doc(db("alice"), "usedTrialDevices/dev3"), { count: 0 })));
await t("device trial counter: +1 allowed", () => assertSucceeds(updateDoc(doc(db("alice"), "usedTrialDevices/dev1"), { count: 2 })));
await t("device trial counter: reset to 0 refused", () => assertFails(updateDoc(doc(db("alice"), "usedTrialDevices/dev1"), { count: 0 })));
await t("registeredUsers: create own, not others", async () => { await assertSucceeds(setDoc(doc(db("alice"), "registeredUsers/alice"), { uid: "alice", name: "a", email: "a@x.com" })); await assertFails(setDoc(doc(db("alice"), "registeredUsers/bob"), { uid: "bob" })); });
await t("registeredUsers: touch lastSeen only", async () => { await assertSucceeds(updateDoc(doc(db("alice"), "registeredUsers/alice"), { lastSeenAt: serverTimestamp(), platform: "Android" })); await assertFails(updateDoc(doc(db("alice"), "registeredUsers/alice"), { name: "evil" })); });
await t("registeredUsers: only admin reads", async () => { await assertFails(getDoc(doc(db("mallory"), "registeredUsers/alice"))); await assertSucceeds(getDoc(doc(db(ADMIN), "registeredUsers/alice"))); });
await t("offers: users read, cannot write; admin writes", async () => { await assertSucceeds(getDoc(doc(db("alice"), "offers/o1"))); await assertFails(setDoc(doc(db("alice"), "offers/o2"), { title: "x" })); await assertSucceeds(setDoc(doc(db(ADMIN), "offers/o2"), { title: "x" })); });
await t("notifications: users read, cannot write; admin writes", async () => { await assertFails(addDoc(collection(db("alice"), "notifications"), { title: "x" })); await assertSucceeds(addDoc(collection(db(ADMIN), "notifications"), { title: "x" })); await assertSucceeds(getDocs(collection(db("alice"), "notifications"))); });
await t("affiliates: users cannot touch", async () => { await assertFails(setDoc(doc(db("alice"), "affiliates/A1"), { totalPaid: 99999 })); });
await t("activityLog: cannot impersonate", async () => { await assertFails(addDoc(collection(db("alice"), "activityLog"), { performedByUid: ADMIN })); await assertSucceeds(addDoc(collection(db("alice"), "activityLog"), { performedByUid: "alice" })); });
// ---- owner settings
const unauth = env.unauthenticatedContext().firestore();
await t("config: anyone reads (even signed out)", async () => { await assertSucceeds(getDoc(doc(unauth, "config/app"))); await assertSucceeds(getDoc(doc(db("alice"), "config/app"))); });
await t("config: users cannot change price; admin can", async () => { await assertFails(setDoc(doc(db("alice"), "config/app"), { price: 1 })); await assertFails(setDoc(doc(unauth, "config/app"), { price: 1 })); await assertSucceeds(setDoc(doc(db(ADMIN), "config/app"), { price: 99, trialDays: 7, maxDevices: 2 })); });
await t("trial follows owner setting: 7 days allowed now", () => assertSucceeds(setDoc(doc(db("gina"), "subscriptions/TRIAL_gina"), { code: "TRIAL_gina", plan: "trial", maxClients: 500, expiresAt: hours(24 * 7), usedBy: "gina", devices: {} })));
await t("trial longer than owner setting refused", () => assertFails(setDoc(doc(db("hank"), "subscriptions/TRIAL_hank"), { code: "TRIAL_hank", plan: "trial", maxClients: 500, expiresAt: hours(24 * 8), usedBy: "hank", devices: {} })));
await t("device limit follows owner setting (2)", async () => { await assertSucceeds(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { devices: { a: {}, b: {} } })); await assertFails(updateDoc(doc(db("alice"), "subscriptions/TAKEN"), { devices: { a: {}, b: {}, c: {} } })); });
await t("payments: users cannot read or write; admin reads", async () => { await seed(async (d) => setDoc(doc(d, "payments/P1"), { uid: "alice", amount: 99 })); await assertFails(getDoc(doc(db("alice"), "payments/P1"))); await assertFails(setDoc(doc(db("alice"), "payments/P2"), { uid: "alice", status: "paid" })); await assertSucceeds(getDoc(doc(db(ADMIN), "payments/P1"))); });
await t("unknown collection is denied", () => assertFails(getDoc(doc(db("alice"), "secrets/x"))));

await env.cleanup();
console.log(failed === 0 ? "\nALL RULES TESTS PASSED" : `\n${failed} TEST(S) FAILED`);
process.exit(failed === 0 ? 0 : 1);
