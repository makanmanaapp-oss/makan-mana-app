import {
  createCipheriv,
  createDecipheriv,
  createHash,
  randomBytes,
} from "node:crypto";

export const SUBSCRIPTION_TOKEN_VAULT_VERSION = 1 as const;
export const SUBSCRIPTION_TOKEN_VAULT_ALGORITHM = "aes-256-gcm" as const;

export interface EncryptedSubscriptionPurchaseToken {
  version: typeof SUBSCRIPTION_TOKEN_VAULT_VERSION;
  algorithm: typeof SUBSCRIPTION_TOKEN_VAULT_ALGORITHM;
  ciphertext: string;
  iv: string;
  authTag: string;
  purchaseTokenHash: string;
}

function deriveVaultKey(secret: string): Buffer {
  const normalized = secret.trim();

  if (normalized.length < 32) {
    throw new Error("billing_token_vault_not_configured");
  }

  return createHash("sha256")
    .update(`makanmana_subscription_token_vault_v1:${normalized}`)
    .digest();
}

function aadFor(uid: string): Buffer {
  if (!uid || uid.length > 128) {
    throw new Error("invalid_subscription_vault_uid");
  }

  return Buffer.from(
    `makanmana:subscription_token_vault:v1:${uid}`,
    "utf8",
  );
}

export function hashPurchaseToken(purchaseToken: string): string {
  return createHash("sha256")
    .update(purchaseToken)
    .digest("hex");
}

export function encryptSubscriptionPurchaseToken(params: {
  uid: string;
  purchaseToken: string;
  vaultSecret: string;
}): EncryptedSubscriptionPurchaseToken {
  if (!params.purchaseToken || params.purchaseToken.length < 8) {
    throw new Error("invalid_purchase_token");
  }

  const key = deriveVaultKey(params.vaultSecret);
  const iv = randomBytes(12);

  const cipher = createCipheriv(
    SUBSCRIPTION_TOKEN_VAULT_ALGORITHM,
    key,
    iv,
  );

  cipher.setAAD(aadFor(params.uid));

  const ciphertext = Buffer.concat([
    cipher.update(params.purchaseToken, "utf8"),
    cipher.final(),
  ]);

  const authTag = cipher.getAuthTag();

  return {
    version: SUBSCRIPTION_TOKEN_VAULT_VERSION,
    algorithm: SUBSCRIPTION_TOKEN_VAULT_ALGORITHM,
    ciphertext: ciphertext.toString("base64"),
    iv: iv.toString("base64"),
    authTag: authTag.toString("base64"),
    purchaseTokenHash: hashPurchaseToken(params.purchaseToken),
  };
}

export function decryptSubscriptionPurchaseToken(params: {
  uid: string;
  encrypted: EncryptedSubscriptionPurchaseToken;
  vaultSecret: string;
}): string {
  if (
    params.encrypted.version !== SUBSCRIPTION_TOKEN_VAULT_VERSION ||
    params.encrypted.algorithm !== SUBSCRIPTION_TOKEN_VAULT_ALGORITHM
  ) {
    throw new Error("unsupported_subscription_token_vault_version");
  }

  const key = deriveVaultKey(params.vaultSecret);

  const decipher = createDecipheriv(
    SUBSCRIPTION_TOKEN_VAULT_ALGORITHM,
    key,
    Buffer.from(params.encrypted.iv, "base64"),
  );

  decipher.setAAD(aadFor(params.uid));
  decipher.setAuthTag(
    Buffer.from(params.encrypted.authTag, "base64"),
  );

  const plaintext = Buffer.concat([
    decipher.update(
      Buffer.from(params.encrypted.ciphertext, "base64"),
    ),
    decipher.final(),
  ]).toString("utf8");

  if (
    hashPurchaseToken(plaintext) !==
    params.encrypted.purchaseTokenHash
  ) {
    throw new Error("subscription_token_vault_integrity_failed");
  }

  return plaintext;
}