import {db, FieldValue} from "../config/firebase";
import {
  decryptSubscriptionPurchaseToken,
  encryptSubscriptionPurchaseToken,
  type EncryptedSubscriptionPurchaseToken,
} from "../domain/billing/subscriptionTokenCrypto";

const COLLECTION = "subscription_token_vault";

interface VaultDocument extends EncryptedSubscriptionPurchaseToken {
  uid: string;
  productId: string | null;
}

/**
 * Persist ONLY AES-256-GCM ciphertext + integrity metadata.
 * Raw purchase tokens are never written to Firestore.
 */
export async function storeSubscriptionPurchaseToken(params: {
  uid: string;
  purchaseToken: string;
  productId: string | null;
  vaultSecret: string;
}): Promise<void> {
  const encrypted = encryptSubscriptionPurchaseToken({
    uid: params.uid,
    purchaseToken: params.purchaseToken,
    vaultSecret: params.vaultSecret,
  });

  await db.collection(COLLECTION).doc(params.uid).set({
    uid: params.uid,
    productId: params.productId,
    version: encrypted.version,
    algorithm: encrypted.algorithm,
    ciphertext: encrypted.ciphertext,
    iv: encrypted.iv,
    authTag: encrypted.authTag,
    purchaseTokenHash: encrypted.purchaseTokenHash,
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});
}

/**
 * Decryption occurs server-side only.
 * Returns null when no verified token has been vaulted for this uid.
 */
export async function loadSubscriptionPurchaseToken(params: {
  uid: string;
  vaultSecret: string;
}): Promise<{
  purchaseToken: string;
  productId: string | null;
} | null> {
  const snap = await db.collection(COLLECTION).doc(params.uid).get();

  if (!snap.exists) {
    return null;
  }

  const data = snap.data() as Partial<VaultDocument>;

  if (data.uid !== params.uid) {
    throw new Error("subscription_token_vault_owner_mismatch");
  }

  if (
    data.version !== 1 ||
    data.algorithm !== "aes-256-gcm" ||
    typeof data.ciphertext !== "string" ||
    typeof data.iv !== "string" ||
    typeof data.authTag !== "string" ||
    typeof data.purchaseTokenHash !== "string"
  ) {
    throw new Error("subscription_token_vault_invalid_record");
  }

  const encrypted: EncryptedSubscriptionPurchaseToken = {
    version: 1,
    algorithm: "aes-256-gcm",
    ciphertext: data.ciphertext,
    iv: data.iv,
    authTag: data.authTag,
    purchaseTokenHash: data.purchaseTokenHash,
  };

  return {
    purchaseToken: decryptSubscriptionPurchaseToken({
      uid: params.uid,
      encrypted,
      vaultSecret: params.vaultSecret,
    }),
    productId:
      typeof data.productId === "string"
        ? data.productId
        : null,
  };
}