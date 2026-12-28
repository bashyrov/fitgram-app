import { decodeJwt, importPKCS8, SignJWT } from "jose";

import type { AuthContext } from "./auth";
import type { Env } from "./env";
import type { Logger } from "./log";
import { jsonResponse, problemResponse } from "./responses";

const ALLOWED_PRODUCTS = new Set([
  "fitgram_premium_monthly",
  "fitgram_premium_yearly",
]);

interface SyncRequest {
  transaction_id?: string;
  /** Set by "Restore purchases": move the Apple ID's subscription to the
   *  account that asked, even if another account had it. */
  transfer?: boolean;
}

interface AppleTransactionPayload {
  appAccountToken?: string;
  bundleId?: string;
  environment?: string;
  expiresDate?: number;
  /** "FREE_TRIAL" on the introductory week, absent on ordinary payments. */
  offerDiscountType?: string;
  originalTransactionId?: string;
  productId?: string;
  purchaseDate?: number;
  revocationDate?: number;
  transactionId?: string;
}

export async function handleSubscriptionSync(
  request: Request,
  env: Env,
  log: Logger,
  auth: AuthContext,
): Promise<Response> {
  if (request.method !== "POST")
    return problemResponse(405, "Method not allowed");
  if (!env.USAGE_DB)
    return problemResponse(503, "Subscription storage is unavailable");

  const config = appStoreConfig(env);
  if (!config)
    return problemResponse(503, "App Store verification is not configured");

  let body: SyncRequest;
  try {
    body = await request.json<SyncRequest>();
  } catch {
    return problemResponse(400, "Invalid JSON body");
  }
  const transactionID = body.transaction_id?.trim();
  if (!transactionID || !/^\d{6,30}$/.test(transactionID)) {
    return problemResponse(400, "Invalid transaction identifier");
  }

  try {
    const token = await makeAppStoreToken(config);
    const signedInfo = await fetchSignedTransaction(transactionID, token);
    const payload = decodeJwt(signedInfo) as AppleTransactionPayload;
    const verified = validateTransaction(payload, config.bundleID);
    if (!verified.ok) return problemResponse(403, verified.reason);
    // Who owns the subscription: an Apple subscription follows the Apple ID,
    // not the Fitgram account. Purchases from newer builds carry the buyer's
    // account id (appAccountToken); "Restore purchases" moves it explicitly.
    const buyer = payload.appAccountToken?.toLowerCase();
    const me = auth.userID.toLowerCase();
    const transfer = body.transfer === true;
    if (buyer && buyer !== me && !transfer) {
      return problemResponse(
        403,
        "Subscription was bought for another account",
      );
    }

    const existing = await env.USAGE_DB.prepare(
      "SELECT user_id FROM subscription_entitlements WHERE original_transaction_id = ?",
    )
      .bind(verified.originalTransactionID)
      .first<{ user_id: string }>();
    const previousOwner = existing?.user_id;
    if (
      ownershipDecision({ buyer, me, transfer, previousOwner }) === "linkedElsewhere"
    ) {
      log.warn("subscription not linked to this user", {
        user: auth.userID,
        originalTransactionID: verified.originalTransactionID,
      });
      return problemResponse(
        409,
        "Subscription is not linked to this account; restore purchases to move it",
      );
    }

    await env.USAGE_DB.prepare(
      `INSERT INTO subscription_entitlements (
                user_id, original_transaction_id, latest_transaction_id,
                product_id, environment, expires_at_ms, revoked_at_ms, updated_at_ms
             ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
             ON CONFLICT(original_transaction_id) DO UPDATE SET
                user_id = excluded.user_id,
                latest_transaction_id = excluded.latest_transaction_id,
                product_id = excluded.product_id,
                environment = excluded.environment,
                expires_at_ms = excluded.expires_at_ms,
                revoked_at_ms = excluded.revoked_at_ms,
                updated_at_ms = excluded.updated_at_ms`,
    )
      .bind(
        auth.userID,
        verified.originalTransactionID,
        verified.transactionID,
        verified.productID,
        verified.environment,
        verified.expiresAt,
        verified.revokedAt,
        Date.now(),
      )
      .run();

    if (previousOwner && previousOwner.toLowerCase() !== me) {
      log.info("subscription moved to another account", {
        from: previousOwner,
        to: auth.userID,
        originalTransactionID: verified.originalTransactionID,
      });
      await mirrorPremiumToSupabase(env, log, previousOwner, null);
    }

    await mirrorPremiumToSupabase(
      env,
      log,
      auth.userID,
      verified.revokedAt === null ? verified.expiresAt : null,
    );

    return jsonResponse({
      is_premium:
        verified.revokedAt === null && verified.expiresAt > Date.now(),
      product_id: verified.productID,
      expires_at_ms: verified.expiresAt,
    });
  } catch (error) {
    log.error("App Store subscription sync failed", {
      user: auth.userID,
      error: String(error),
    });
    return problemResponse(
      502,
      "App Store verification is temporarily unavailable",
    );
  }
}

/**
 * Writes the verified expiry into Supabase `public_profiles.premium_until`,
 * which gates posting and drives the Premium mark. Best effort: the app
 * re-syncs on every launch, purchase, restore and renewal.
 */
export async function mirrorPremiumToSupabase(
  env: Env,
  log: Logger,
  userID: string,
  premiumUntilMs: number | null,
  fetcher: typeof fetch = fetch,
): Promise<boolean> {
  if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_ROLE_KEY) {
    log.warn(
      "Premium mirror skipped: SUPABASE_SERVICE_ROLE_KEY not configured",
    );
    return false;
  }
  const base = env.SUPABASE_URL.replace(/\/$/, "");
  try {
    const response = await fetcher(
      `${base}/rest/v1/public_profiles?user_id=eq.${encodeURIComponent(userID)}`,
      {
        method: "PATCH",
        headers: {
          apikey: env.SUPABASE_SERVICE_ROLE_KEY,
          Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
          "Content-Type": "application/json",
          Prefer: "return=minimal",
        },
        body: JSON.stringify({
          premium_until:
            premiumUntilMs === null
              ? null
              : new Date(premiumUntilMs).toISOString(),
        }),
      },
    );
    if (!response.ok) {
      log.warn("Premium mirror failed", {
        user: userID,
        status: response.status,
      });
      return false;
    }
    return true;
  } catch (error) {
    log.warn("Premium mirror error", { user: userID, error: String(error) });
    return false;
  }
}

function appStoreConfig(env: Env): {
  issuerID: string;
  keyID: string;
  privateKey: string;
  bundleID: string;
} | null {
  if (!env.APPLE_ISSUER_ID || !env.APPLE_KEY_ID || !env.APPLE_PRIVATE_KEY)
    return null;
  return {
    issuerID: env.APPLE_ISSUER_ID,
    keyID: env.APPLE_KEY_ID,
    privateKey: env.APPLE_PRIVATE_KEY.replace(/\\n/g, "\n"),
    bundleID: env.APPLE_BUNDLE_ID ?? "app.fitgram.ios.bashyrov",
  };
}

async function makeAppStoreToken(
  config: NonNullable<ReturnType<typeof appStoreConfig>>,
): Promise<string> {
  const key = await importPKCS8(config.privateKey, "ES256");
  return new SignJWT({ bid: config.bundleID })
    .setProtectedHeader({ alg: "ES256", kid: config.keyID, typ: "JWT" })
    .setIssuer(config.issuerID)
    .setAudience("appstoreconnect-v1")
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(key);
}

async function fetchSignedTransaction(
  transactionID: string,
  token: string,
): Promise<string> {
  const path = `/inApps/v1/transactions/${encodeURIComponent(transactionID)}`;
  let lastStatus = 0;
  for (const origin of [
    "https://api.storekit.itunes.apple.com",
    "https://api.storekit-sandbox.itunes.apple.com",
  ]) {
    const response = await fetch(`${origin}${path}`, {
      headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
    });
    if (response.ok) {
      const body = await response.json<{ signedTransactionInfo?: string }>();
      if (!body.signedTransactionInfo)
        throw new Error("Apple response omitted transaction info");
      return body.signedTransactionInfo;
    }
    // TestFlight and App Review purchases live in the sandbox. Production
    // answers 404 for them, or 401 while the app is not yet on the store,
    // so both fall through to the sandbox lookup.
    if (response.status !== 404 && response.status !== 401) {
      throw new Error(`Apple transaction API returned ${response.status}`);
    }
    lastStatus = response.status;
  }
  throw new Error(
    `Transaction not found in production or sandbox (last status ${lastStatus})`,
  );
}

/** What one customer's purchase history says about the free trial. */
export interface TrialOutcome {
  /** Start of the free trial; null when the customer never had one. */
  trialStartedAt: number | null;
  /** End of the free trial, or the moment Apple revoked it. */
  trialEndsAt: number | null;
  /** A payment followed that was not refunded. */
  paid: boolean;
}

export function trialOutcome(
  history: Pick<AppleTransactionPayload, "expiresDate" | "offerDiscountType" | "purchaseDate" | "revocationDate">[],
): TrialOutcome {
  const isTrial = (t: { offerDiscountType?: string }): boolean => t.offerDiscountType === "FREE_TRIAL";
  const trial = history.find(isTrial);
  return {
    trialStartedAt: trial ? (trial.purchaseDate ?? 0) : null,
    trialEndsAt: trial ? (trial.revocationDate ?? trial.expiresDate ?? 0) : null,
    paid: history.some((t) => !isTrial(t) && t.revocationDate === undefined),
  };
}

/**
 * Reads production purchase histories from Apple, oldest transactions first:
 * the first page holds the trial and the first payments, which is all we need.
 */
export async function fetchTrialOutcomes(
  env: Env,
  transactionIDs: string[],
  fetcher: typeof fetch = fetch,
): Promise<TrialOutcome[]> {
  if (transactionIDs.length === 0) return [];
  const config = appStoreConfig(env);
  if (!config) throw new Error("App Store verification is not configured");
  const token = await makeAppStoreToken(config);
  return Promise.all(
    transactionIDs.map(async (id) => {
      const response = await fetcher(
        `https://api.storekit.itunes.apple.com/inApps/v2/history/${encodeURIComponent(id)}` +
          "?sort=ASCENDING&productType=AUTO_RENEWABLE",
        {
          headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
          signal: AbortSignal.timeout(10_000),
        },
      );
      if (!response.ok) throw new Error(`Apple history API returned ${response.status}`);
      const body = (await response.json()) as { signedTransactions?: string[] };
      return trialOutcome(
        (body.signedTransactions ?? []).map((t) => decodeJwt(t) as AppleTransactionPayload),
      );
    }),
  );
}

export function validateTransaction(
  payload: AppleTransactionPayload,
  bundleID: string,
):
  | { ok: false; reason: string }
  | {
      ok: true;
      transactionID: string;
      originalTransactionID: string;
      productID: string;
      environment: string;
      expiresAt: number;
      revokedAt: number | null;
    } {
  if (payload.bundleId !== bundleID)
    return { ok: false, reason: "Transaction belongs to another app" };
  if (!payload.productId || !ALLOWED_PRODUCTS.has(payload.productId)) {
    return { ok: false, reason: "Unknown subscription product" };
  }
  if (
    !payload.transactionId ||
    !payload.originalTransactionId ||
    !payload.expiresDate
  ) {
    return { ok: false, reason: "Incomplete transaction information" };
  }
  return {
    ok: true,
    transactionID: payload.transactionId,
    originalTransactionID: payload.originalTransactionId,
    productID: payload.productId,
    environment: payload.environment ?? "Unknown",
    expiresAt: payload.expiresDate,
    revokedAt: payload.revocationDate ?? null,
  };
}

/**
 * Whether the signed-in account may take this subscription.
 *
 * An Apple subscription follows the Apple ID, so every Fitgram account on
 * the iPhone sees it. The account that bought it (appAccountToken) owns it;
 * "Restore purchases" (transfer) moves it. A purchase without a token, made
 * by builds before 1.0, is never taken silently: it stays with its current
 * owner, and with no owner it waits for a restore.
 */
export function ownershipDecision(input: {
  buyer: string | undefined;
  me: string;
  transfer: boolean;
  previousOwner: string | undefined;
}): "link" | "linkedElsewhere" {
  const { buyer, me, transfer, previousOwner } = input;
  if (transfer || buyer === me) return "link";
  if (previousOwner?.toLowerCase() === me) return "link";
  return "linkedElsewhere";
}
