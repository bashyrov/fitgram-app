import { describe, expect, it } from "vitest";

import type { Env } from "./env";
import { makeLogger } from "./log";
import { mirrorPremiumToSupabase, ownershipDecision, validateTransaction, fetchTrialOutcomes, trialOutcome } from "./subscriptions";

const valid = {
    bundleId: "app.fitgram.ios.bashyrov",
    environment: "Sandbox",
    expiresDate: Date.now() + 86_400_000,
    originalTransactionId: "200000000000001",
    productId: "fitgram_premium_monthly",
    transactionId: "200000000000002",
};

describe("App Store entitlement validation", () => {
    it("accepts a known Fitgram subscription", () => {
        expect(validateTransaction(valid, valid.bundleId)).toMatchObject({
            ok: true,
            productID: "fitgram_premium_monthly",
        });
    });

    it("rejects another app and unknown products", () => {
        expect(validateTransaction({ ...valid, bundleId: "com.other.app" }, valid.bundleId).ok)
            .toBe(false);
        expect(validateTransaction({ ...valid, productId: "fake_pro" }, valid.bundleId).ok)
            .toBe(false);
    });
});

describe("Premium mirror to Supabase", () => {
    const log = makeLogger("error");
    const userID = "3f0c5a52-7c1e-4a9b-9f43-0d6d3a5f1b22";
    const env = {
        SUPABASE_URL: "https://project.supabase.co/",
        SUPABASE_SERVICE_ROLE_KEY: "service-key",
    } as Env;

    it("patches premium_until with the service role key", async () => {
        const calls: { url: string; init: RequestInit }[] = [];
        const fetcher = (async (url: string, init: RequestInit) => {
            calls.push({ url, init });
            return new Response(null, { status: 204 });
        }) as unknown as typeof fetch;
        const expires = Date.UTC(2027, 0, 1);

        expect(await mirrorPremiumToSupabase(env, log, userID, expires, fetcher)).toBe(true);
        expect(calls).toHaveLength(1);
        expect(calls[0]!.url).toBe(`https://project.supabase.co/rest/v1/public_profiles?user_id=eq.${userID}`);
        expect(calls[0]!.init.method).toBe("PATCH");
        expect((calls[0]!.init.headers as Record<string, string>).Authorization).toBe("Bearer service-key");
        expect(JSON.parse(calls[0]!.init.body as string)).toEqual({ premium_until: "2027-01-01T00:00:00.000Z" });
    });

    it("clears premium_until for a revoked subscription", async () => {
        let body = "";
        const fetcher = (async (_url: string, init: RequestInit) => {
            body = init.body as string;
            return new Response(null, { status: 204 });
        }) as unknown as typeof fetch;

        await mirrorPremiumToSupabase(env, log, userID, null, fetcher);
        expect(JSON.parse(body)).toEqual({ premium_until: null });
    });

    it("does nothing without the service role key and survives failures", async () => {
        let called = false;
        const fetcher = (async () => {
            called = true;
            return new Response("nope", { status: 500 });
        }) as unknown as typeof fetch;

        expect(await mirrorPremiumToSupabase({ SUPABASE_URL: env.SUPABASE_URL } as Env, log, userID, 1, fetcher))
            .toBe(false);
        expect(called).toBe(false);
        expect(await mirrorPremiumToSupabase(env, log, userID, 1, fetcher)).toBe(false);
    });
});

describe("Subscription ownership", () => {
    const me = "aaaaaaaa-0000-0000-0000-000000000001";
    const other = "bbbbbbbb-0000-0000-0000-000000000002";

    it("links a purchase made by this account", () => {
        expect(ownershipDecision({ buyer: me, me, transfer: false, previousOwner: undefined })).toBe("link");
        expect(ownershipDecision({ buyer: me, me, transfer: false, previousOwner: other })).toBe("link");
    });

    it("never takes a purchase without a token silently", () => {
        expect(ownershipDecision({ buyer: undefined, me, transfer: false, previousOwner: undefined })).toBe(
            "linkedElsewhere",
        );
        expect(ownershipDecision({ buyer: undefined, me, transfer: false, previousOwner: other })).toBe(
            "linkedElsewhere",
        );
    });

    it("keeps a tokenless purchase with its owner", () => {
        expect(ownershipDecision({ buyer: undefined, me, transfer: false, previousOwner: me.toUpperCase() })).toBe(
            "link",
        );
    });

    it("moves any purchase on restore", () => {
        expect(ownershipDecision({ buyer: undefined, me, transfer: true, previousOwner: other })).toBe("link");
        expect(ownershipDecision({ buyer: other, me, transfer: true, previousOwner: other })).toBe("link");
    });
});

describe("Free trial outcome", () => {
    const trial = { offerDiscountType: "FREE_TRIAL", purchaseDate: 50, expiresDate: 100 };

    it("tells trial, purchase after trial and direct purchase apart", () => {
        expect(trialOutcome([trial])).toEqual({ trialStartedAt: 50, trialEndsAt: 100, paid: false });
        expect(trialOutcome([trial, { expiresDate: 200 }])).toEqual({ trialStartedAt: 50, trialEndsAt: 100, paid: true });
        expect(trialOutcome([{ expiresDate: 200 }])).toEqual({ trialStartedAt: null, trialEndsAt: null, paid: true });
    });

    it("does not count a refunded payment", () => {
        expect(trialOutcome([trial, { expiresDate: 200, revocationDate: 150 }]).paid).toBe(false);
    });

    it("reads the history from Apple, oldest first", async () => {
        const { privateKey } = await crypto.subtle.generateKey(
            { name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]
        ) as CryptoKeyPair;
        const der = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey("pkcs8", privateKey) as ArrayBuffer)));
        const jws = `e30.${btoa(JSON.stringify(trial)).replace(/=+$/, "")}.x`;
        let seen = "";
        const outcomes = await fetchTrialOutcomes(
            {
                APPLE_ISSUER_ID: "i", APPLE_KEY_ID: "k",
                APPLE_PRIVATE_KEY: `-----BEGIN PRIVATE KEY-----\n${der}\n-----END PRIVATE KEY-----`,
            } as never,
            ["42"],
            (async (input: RequestInfo | URL) => {
                seen = String(input);
                return Response.json({ signedTransactions: [jws] });
            }) as typeof fetch
        );
        expect(outcomes).toEqual([{ trialStartedAt: 50, trialEndsAt: 100, paid: false }]);
        expect(seen).toContain("/inApps/v2/history/42?sort=ASCENDING");
    });
});
