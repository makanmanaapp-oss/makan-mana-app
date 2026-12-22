export type BillingAdminAction = "subscription.force_sync";

export interface BillingAdminCommand {
  action: BillingAdminAction;
  targetUid: string;
  reason: string;
}

export type BillingAdminParseResult =
  | {
      ok: true;
      command: BillingAdminCommand;
    }
  | {
      ok: false;
      code: "INVALID_ACTION" | "INVALID_TARGET" | "INVALID_REASON";
    };

function validUid(value: unknown): value is string {
  if (typeof value !== "string") {
    return false;
  }

  const uid = value.trim();

  return uid.length >= 1
    && uid.length <= 128
    && !uid.includes("/")
    && !/\s/.test(uid);
}

export function parseBillingAdminCommand(input: {
  commandType: unknown;
  resourceType: unknown;
  resourceId: unknown;
  payload?: unknown;
  reason: unknown;
}): BillingAdminParseResult {
  if (
    input.commandType !== "subscription.force_sync" ||
    input.resourceType !== "subscription"
  ) {
    return {
      ok: false,
      code: "INVALID_ACTION",
    };
  }

  if (!validUid(input.resourceId)) {
    return {
      ok: false,
      code: "INVALID_TARGET",
    };
  }

  const reason =
    typeof input.reason === "string"
      ? input.reason.trim()
      : "";

  if (reason.length < 3 || reason.length > 500) {
    return {
      ok: false,
      code: "INVALID_REASON",
    };
  }

  if (
    input.payload !== undefined &&
    input.payload !== null
  ) {
    if (
      typeof input.payload !== "object" ||
      Array.isArray(input.payload)
    ) {
      return {
        ok: false,
        code: "INVALID_ACTION",
      };
    }

    const payload =
      input.payload as Record<string, unknown>;

    const payloadKeys = Object.keys(payload);

    if (
      payloadKeys.some((key) => key !== "action")
    ) {
      return {
        ok: false,
        code: "INVALID_ACTION",
      };
    }

    if (
      payload.action !== undefined &&
      payload.action !== "force_sync"
    ) {
      return {
        ok: false,
        code: "INVALID_ACTION",
      };
    }
  }

  return {
    ok: true,
    command: {
      action: "subscription.force_sync",
      targetUid: input.resourceId.trim(),
      reason,
    },
  };
}