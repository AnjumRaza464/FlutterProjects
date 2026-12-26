// Tests for the parts of the functions that need neither OpenAI nor Firebase.
// Run with: npm test
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { reserveImages } = require("../lib/image_quota.js");
const { plainText } = require("../lib/plain_text.js");

/** Just enough of Firestore for the quota: one farmer's usage records. */
function fakeDb(counts = []) {
  const records = new Map(counts.map((count, i) => [`old${i}`, { count }]));
  let next = 0;
  const usage = {
    where: () => usage,
    doc: () => {
      const id = `new${next++}`;
      return { id, delete: async () => void records.delete(id) };
    },
  };
  const farmer = { collection: () => usage };
  let queue = Promise.resolve();
  return {
    records,
    collection: () => ({ doc: () => farmer }),
    // One at a time, as Firestore guarantees.
    runTransaction: (work) => {
      const run = queue.then(() =>
        work({
          get: async () => ({
            docs: [...records.values()].map((r) => ({ data: () => r })),
          }),
          create: (ref, data) => void records.set(ref.id, data),
        })
      );
      queue = run.catch(() => {});
      return run;
    },
  };
}

test("images are counted and the number left is returned", async () => {
  const db = fakeDb([1]);
  const { remaining } = await reserveImages(db, "f", 2);
  assert.equal(remaining, 1);
  assert.equal(db.records.size, 2);
});

test("a failed diagnosis gives its images back", async () => {
  const db = fakeDb([1]);
  const reservation = await reserveImages(db, "f", 3);
  await reservation.release();
  assert.equal(db.records.size, 1);
  assert.equal((await reserveImages(db, "f", 3)).remaining, 0);
});

test("going over the limit says so, with how many are left", async () => {
  const db = fakeDb([3]);
  await assert.rejects(reserveImages(db, "f", 2), (err) => {
    assert.equal(err.code, "resource-exhausted");
    assert.deepEqual(err.details, { reason: "image-limit", remaining: 1 });
    return true;
  });
  assert.equal(db.records.size, 1);
});

test("requests sent together cannot pass the limit", async () => {
  const db = fakeDb();
  const results = await Promise.allSettled([
    reserveImages(db, "f", 3),
    reserveImages(db, "f", 3),
  ]);
  assert.deepEqual(results.map((r) => r.status), ["fulfilled", "rejected"]);
});

test("Markdown marks are removed and the words are kept", () => {
  assert.equal(
    plainText("## Okra\n1. **Sowing**: March\n* **Water** weekly\n- Soil 2*3"),
    "Okra\n1. Sowing: March\n• Water weekly\n- Soil 2*3"
  );
  assert.equal(plainText("**آبپاشی**: ہفتہ وار"), "آبپاشی: ہفتہ وار");
});
