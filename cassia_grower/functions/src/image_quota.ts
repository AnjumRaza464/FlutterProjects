import { HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { FieldValue, Firestore, Timestamp } from "firebase-admin/firestore";

/** How many images one farmer may send for diagnosis in a rolling window. */
export const MAX_IMAGES_PER_WINDOW = 4;
/** The rolling window's length, in milliseconds (24 hours). */
const IMAGE_WINDOW_MS = 24 * 60 * 60 * 1000;

export interface ImageReservation {
  /** How many images the farmer has left once this request is counted. */
  remaining: number;
  /** Gives the images back, when the farmer got no diagnosis for them. */
  release: () => Promise<void>;
}

/**
 * Counts `requested` images against the farmer's rolling 24h quota.
 *
 * They are counted before the diagnosis runs, in a transaction, so requests
 * sent at the same moment can't both use the last of the quota.
 *
 * Throws `resource-exhausted` when there isn't enough left. The app knows
 * that error by its `details` and words it in the farmer's language.
 */
export async function reserveImages(
  db: Firestore,
  uid: string,
  requested: number
): Promise<ImageReservation> {
  const usage = db.collection("farmers").doc(uid).collection("imageUsage");
  const record = usage.doc();

  const remaining = await db.runTransaction(async (tx) => {
    const since = Timestamp.fromMillis(Date.now() - IMAGE_WINDOW_MS);
    const snap = await tx.get(usage.where("at", ">", since));

    let used = 0;
    for (const doc of snap.docs) {
      const count = doc.data().count;
      if (typeof count === "number") used += count;
    }

    const left = Math.max(0, MAX_IMAGES_PER_WINDOW - used);
    if (requested > left) {
      throw new HttpsError(
        "resource-exhausted",
        "You have reached the photo limit for 24 hours.",
        { reason: "image-limit", remaining: left }
      );
    }

    tx.create(record, { at: FieldValue.serverTimestamp(), count: requested });
    return left - requested;
  });

  return {
    remaining,
    release: async () => {
      try {
        await record.delete();
      } catch (err) {
        // The farmer should still hear why the diagnosis itself failed.
        logger.error("Could not give back images after a failed diagnosis", err);
      }
    },
  };
}
