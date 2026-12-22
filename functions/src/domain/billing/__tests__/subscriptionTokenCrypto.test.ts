import test from "node:test";
import assert from "node:assert/strict";

import {
  decryptSubscriptionPurchaseToken,
  encryptSubscriptionPurchaseToken,
} from "../subscriptionTokenCrypto";

const SECRET =
  "test-only-high-entropy-secret-0123456789-abcdefghijklmnopqrstuvwxyz";

const TOKEN =
  "TEST_PURCHASE_TOKEN_NEVER_REAL_0123456789";

test("AES-256-GCM vault round-trips a token", () => {
  const encrypted = encryptSubscriptionPurchaseToken({
    uid: "uid-a",
    purchaseToken: TOKEN,
    vaultSecret: SECRET,
  });

  assert.equal(encrypted.version, 1);
  assert.equal(encrypted.algorithm, "aes-256-gcm");
  assert.notEqual(encrypted.ciphertext, TOKEN);
  assert.equal(encrypted.purchaseTokenHash.length, 64);

  const decrypted = decryptSubscriptionPurchaseToken({
    uid: "uid-a",
    encrypted,
    vaultSecret: SECRET,
  });

  assert.equal(decrypted, TOKEN);
});

test("ciphertext cannot be moved to a different uid", () => {
  const encrypted = encryptSubscriptionPurchaseToken({
    uid: "uid-a",
    purchaseToken: TOKEN,
    vaultSecret: SECRET,
  });

  assert.throws(() =>
    decryptSubscriptionPurchaseToken({
      uid: "uid-b",
      encrypted,
      vaultSecret: SECRET,
    }),
  );
});

test("wrong vault secret cannot decrypt", () => {
  const encrypted = encryptSubscriptionPurchaseToken({
    uid: "uid-a",
    purchaseToken: TOKEN,
    vaultSecret: SECRET,
  });

  assert.throws(() =>
    decryptSubscriptionPurchaseToken({
      uid: "uid-a",
      encrypted,
      vaultSecret:
        "another-high-entropy-secret-abcdefghijklmnopqrstuvwxyz-9876543210",
    }),
  );
});

test("serialized encrypted record contains no plaintext token", () => {
  const encrypted = encryptSubscriptionPurchaseToken({
    uid: "uid-a",
    purchaseToken: TOKEN,
    vaultSecret: SECRET,
  });

  assert.equal(
    JSON.stringify(encrypted).includes(TOKEN),
    false,
  );
});

test("weak or missing vault secret is rejected", () => {
  assert.throws(() =>
    encryptSubscriptionPurchaseToken({
      uid: "uid-a",
      purchaseToken: TOKEN,
      vaultSecret: "too-short",
    }),
  );
});