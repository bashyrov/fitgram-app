import { describe, expect, it } from "vitest";

import { handleAdmin } from "./admin";
import type { Env } from "./env";
import { makeLogger } from "./log";
import { buildOverview, dayOf, loadOverview, type Account, type Activity, type OverviewSources } from "./overview";
import { renderOverview } from "./overview-page";
import { summarizeUsage } from "./usage";

const log = makeLogger("silent" as never);
const now = Date.parse("2026-12-28T12:00:00Z");
const at = (iso: string): number => Date.parse(iso);
const account = (id: string, created: string, email: string | null = null): Account => ({
    id, email, provider: "apple", createdAt: at(created),
});
const meal = (userID: string, iso: string): Activity => ({ userID, at: at(iso), meal: true });
const sources = (over: Partial<OverviewSources> = {}): OverviewSources => ({
    accounts: [], records: [], onboarded: [], posts: [], ai: [], subscriptions: [], trials: [], profiles: [], reports: [], ...over,
});

describe("admin overview numbers", () => {
    it("counts days in Polish time", () => {
        expect(dayOf(at("2026-12-27T23:30:00Z"))).toBe("2026-12-28");
        const o = buildOverview(sources({ accounts: [account("a", "2026-12-27T23:30:00Z")] }), now);
        expect(o.people?.signupsByDay.at(-1)).toEqual({ day: "2026-12-28", count: 1 });
        expect(o.people?.signupsByDay).toHaveLength(30);
    });

    it("leaves our own accounts out everywhere", () => {
        const o = buildOverview(
            sources({
                accounts: [
                    account("real", "2026-12-20T10:00:00Z", "a@b.pl"),
                    account("demo", "2026-12-20T10:00:00Z", "Demo@fitgram.space"),
                    account("own", "2026-12-20T10:00:00Z", "own@x.com"),
                ],
                records: [meal("demo", "2026-12-28T10:00:00Z"), meal("own", "2026-12-28T10:00:00Z")],
                subscriptions: ["real", "own"].map((userID) => ({
                    userID, transactionID: "1", productID: "fitgram_premium_monthly", expiresAt: now + 1, revokedAt: null,
                })),
            }),
            now,
            [" OWN@x.com "]
        );
        expect(o.people).toMatchObject({ total: 1, internal: 2 });
        expect(o.activity?.active24h).toBe(0);
        expect(o.subscriptions).toEqual({ active: 1, monthly: 1, yearly: 0, ended: 0 });
    });

    it("measures retention only on accounts old enough", () => {
        const o = buildOverview(
            sources({
                accounts: [
                    account("next", "2026-12-18T10:00:00Z"),
                    account("week", "2026-12-18T10:00:00Z"),
                    account("sameDay", "2026-12-18T10:00:00Z"),
                    account("yesterday", "2026-12-27T10:00:00Z"),
                ],
                records: [
                    meal("next", "2026-12-19T10:00:00Z"),
                    meal("week", "2026-12-25T10:00:00Z"),
                    meal("sameDay", "2026-12-18T11:00:00Z"),
                    meal("yesterday", "2026-12-28T10:00:00Z"),
                ],
            }),
            now
        );
        expect(o.activity?.retention.map((r) => [r.returned, r.eligible])).toEqual([[1, 3], [1, 3], [0, 0]]);
        expect(o.activity?.firstSteps).toMatchObject({ registered: 4, loggedMeal: 4 });
    });

    it("shows where new accounts stop", () => {
        const accounts = ["left", "empty", "eats"].map((id) => account(id, "2026-12-20T10:00:00Z"));
        const records = [meal("eats", "2026-12-20T11:00:00Z")];
        const o = buildOverview(sources({ accounts, records, onboarded: ["empty"] }), now);
        expect(o.activity?.firstSteps).toEqual({ registered: 3, onboarded: 2, loggedMeal: 1, onboardedWithoutMeal: 1 });
        const missing = buildOverview(sources({ accounts, records, onboarded: null }), now);
        expect(missing.activity?.firstSteps).toMatchObject({ onboarded: null, onboardedWithoutMeal: null, loggedMeal: 1 });
    });

    it("counts trials by outcome, without our own accounts", () => {
        const o = buildOverview(
            sources({
                accounts: [account("own", "2026-12-20T10:00:00Z", "kasia@fitgram.space")],
                trials: [
                    { userID: "a", trialStartedAt: now - 1000, trialEndsAt: now + 1, paid: false },
                    { userID: "b", trialStartedAt: at("2026-12-10T10:00:00Z"), trialEndsAt: now - 1, paid: false },
                    { userID: "c", trialStartedAt: at("2026-12-10T10:00:00Z"), trialEndsAt: now - 1, paid: true },
                    { userID: "d", trialStartedAt: null, trialEndsAt: null, paid: true },
                    { userID: "own", trialStartedAt: now - 1000, trialEndsAt: now + 1, paid: false },
                ],
            }),
            now
        );
        expect(o.trials).toMatchObject({ active: 1, finished: 2, bought: 1 });
        expect(o.trials?.startedByDay.filter((d) => d.count > 0)).toEqual([
            { day: "2026-12-10", count: 2 },
            { day: "2026-12-28", count: 1 },
        ]);
    });

    it("ignores AI calls made before sign-in and expired or refunded subscriptions", () => {
        const o = buildOverview(
            sources({
                accounts: [account("a", "2026-12-20T10:00:00Z")],
                ai: [{ userID: "ip:abc", at: now - 1000, meal: false }],
                subscriptions: [
                    { userID: "a", transactionID: "1", productID: "fitgram_premium_yearly", expiresAt: now - 1, revokedAt: null },
                    { userID: "a", transactionID: "2", productID: "fitgram_premium_yearly", expiresAt: now + 1, revokedAt: now - 5 },
                ],
            }),
            now
        );
        expect(o.activity?.active7d).toBe(0);
        expect(o.subscriptions).toMatchObject({ active: 0, ended: 2 });
    });
});

const env = { SUPABASE_URL: "https://x.supabase.co", SUPABASE_SERVICE_ROLE_KEY: "svc", ADMIN_TOKEN: "secret" } as Env;

/** Supabase double: every table is served in pages, capped below the requested size. */
function supabase(tables: Record<string, unknown[]>, seen: string[] = []): typeof fetch {
    return (async (input: RequestInfo | URL) => {
        const url = new URL(String(input));
        seen.push(String(input));
        const table = url.pathname.split("/").pop()!;
        const cap = 2;
        const page = Number(url.searchParams.get("page") ?? 1);
        const offset = Number(url.searchParams.get("offset") ?? (page - 1) * cap);
        const all = tables[table];
        if (!all) return new Response("", { status: 500 });
        const paged = url.searchParams.has("offset") || url.searchParams.has("page");
        const rows = paged ? all.slice(offset, offset + cap) : all;
        return Response.json(table === "users" ? { users: rows } : rows);
    }) as typeof fetch;
}

describe("admin overview loading", () => {
    const users = ["a", "b", "c"].map((id) => ({ id, created_at: "2026-12-20T10:00:00Z", app_metadata: { provider: "apple" } }));

    it("reads all pages and never asks for record contents", async () => {
        const seen: string[] = [];
        const o = await loadOverview(
            env, log, supabase({ users, user_records: [], posts: [], public_profiles: [], moderation_reports: [] }, seen), now
        );
        expect(o.people?.total).toBe(3);
        expect(seen.map((url) => new URL(url).searchParams.get("select")).some((s) => s?.includes("payload"))).toBe(false);
        expect([...o.failures].sort()).toEqual(["запросы к ИИ", "подписки"]);
        expect(o.trials).toBeNull();
        expect(o.subscriptions).toBeNull();
    });

    it("shows a failed source as missing, not as zero", async () => {
        const o = await loadOverview(env, log, supabase({ users }), now);
        expect(o.activity).toBeNull();
        expect(o.reports).toBeNull();
        const html = renderOverview(o, await summarizeUsage(env, log));
        expect(html).toContain("Не ответили:");
    });

    it("attaches the reported post and escapes user text", async () => {
        const post = "11111111-2222-3333-4444-555555555555";
        const o = await loadOverview(env, log, supabase({
            users, user_records: [],
            posts: [{ id: post, user_id: "a", created_at: "2026-12-20T10:00:00Z", title: "<script>x</script>", body: "", photo_path: null }],
            public_profiles: [{ user_id: "a", username: "ania" }],
            moderation_reports: [{ id: "r1", created_at: "2026-12-21T10:00:00Z", reason: `post:${post} spam`, reporter: "b", reported: "a" }],
        }), now);
        expect(o.reports?.[0]).toMatchObject({ reported: "ania", reporter: "без ника", reason: "spam", postTitle: "<script>x</script>" });
        const html = renderOverview(o, await summarizeUsage(env, log));
        expect(html).not.toContain("<script>");
        expect(html).toContain("&lt;script&gt;");
    });

    it("asks for the password first", async () => {
        const response = await handleAdmin(new Request("https://w/admin"), env, log, "/admin");
        expect(response.status).toBe(401);
    });
});
