/// <reference types="@cloudflare/workers-types" />

import type { Env } from "./env";
import type { Logger } from "./log";
import { fetchTrialOutcomes, type TrialOutcome } from "./subscriptions";

/**
 * Read-only numbers for the admin overview (`/admin`).
 *
 * Sources: Supabase (accounts, timestamps of synced records, posts, open
 * reports) and D1 (AI usage, verified subscriptions). Synced records hold
 * health data, so only their owner and time are requested, never `payload`.
 * Finished onboarding is a filter the database applies itself, returning ids.
 */

const DAY_MS = 24 * 3600 * 1000;
/** Days shown on the charts. */
export const WINDOW_DAYS = 30;
/** How far back activity is read: the retention cohort plus its 30-day tail. */
const LOOKBACK_DAYS = 90;
const PAGE = 1000;
const MAX_PAGES = 12;
/** One Apple request per subscription; the free Workers plan allows 50 requests per page view. */
const MAX_TRIAL_LOOKUPS = 25;
/** Things a person does in the app; profile, streak and similar rows also change on their own. */
const ACTIVITY_KINDS = ["meal", "water", "weight", "workout", "recipe", "food", "favorite"];
/** Accounts we created ourselves (demo friends, App Review). */
const INTERNAL_DOMAIN = "@fitgram.space";

export interface Account {
    id: string;
    email: string | null;
    provider: string;
    createdAt: number;
}

export interface Activity {
    userID: string;
    at: number;
    meal: boolean;
}

export interface SubscriptionRow {
    userID: string;
    transactionID: string;
    productID: string;
    expiresAt: number;
    revokedAt: number | null;
}

export interface Report {
    id: string;
    createdAt: number;
    reason: string;
    reporter: string;
    reported: string;
    postID: string | null;
    postTitle: string | null;
    postBody: string | null;
    postHasPhoto: boolean;
}

export interface Profile {
    userID: string;
    username: string;
}

export interface DayCount {
    day: string;
    count: number;
}

export interface RetentionRow {
    label: string;
    /** Accounts old enough for the whole period to have passed. */
    eligible: number;
    returned: number;
}

export interface NewAccount {
    createdAt: number;
    provider: string;
    username: string | null;
    /** Null when the onboarding source did not answer. */
    onboarded: boolean | null;
    lastActiveDay: string | null;
    mealDays: number;
    isPro: boolean;
}

export interface PeopleStats {
    total: number;
    internal: number;
    new7d: number;
    newPrevious7d: number;
    signupsByDay: DayCount[];
    byProvider: { provider: string; count: number }[];
}

/** How far accounts registered in the last 30 days got. */
export interface FirstSteps {
    registered: number;
    /** Null when the onboarding source did not answer. */
    onboarded: number | null;
    loggedMeal: number;
    /** Finished onboarding, but never saved a meal. */
    onboardedWithoutMeal: number | null;
}

export interface ActivityStats {
    active24h: number;
    active7d: number;
    active30d: number;
    activeByDay: DayCount[];
    firstSteps: FirstSteps;
    retention: RetentionRow[];
}

export interface SubscriptionStats {
    active: number;
    monthly: number;
    yearly: number;
    ended: number;
}

export interface TrialStats {
    /** Trials started on each day of the window. */
    startedByDay: DayCount[];
    /** On the free week right now. */
    active: number;
    finished: number;
    /** Paid after the trial. */
    bought: number;
}

/** A null section means its source did not answer, which is not the same as zero. */
export interface Overview {
    people: PeopleStats | null;
    activity: ActivityStats | null;
    subscriptions: SubscriptionStats | null;
    trials: TrialStats | null;
    reports: Report[] | null;
    newest: NewAccount[] | null;
    posts30d: number | null;
    failures: string[];
    truncated: string[];
    generatedAt: number;
}

interface Paged<T> {
    rows: T[];
    truncated: boolean;
}

export interface OverviewSources {
    accounts: Account[] | null;
    records: Activity[] | null;
    /** Ids of accounts that finished onboarding. */
    onboarded: string[] | null;
    posts: Activity[] | null;
    ai: Activity[] | null;
    subscriptions: SubscriptionRow[] | null;
    trials: (TrialOutcome & { userID: string })[] | null;
    profiles: Profile[] | null;
    reports: Report[] | null;
}

const warsawDay = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Warsaw", year: "numeric", month: "2-digit", day: "2-digit",
});

/** Calendar day in Poland, as YYYY-MM-DD. */
export function dayOf(ms: number): string {
    return warsawDay.format(ms);
}

/** Calendar days between two YYYY-MM-DD strings. */
function daysBetween(from: string, to: string): number {
    return Math.round((Date.parse(to) - Date.parse(from)) / DAY_MS);
}

function lastDays(now: number, count: number): string[] {
    const today = Date.parse(dayOf(now));
    return Array.from({ length: count }, (_, i) =>
        new Date(today - (count - 1 - i) * DAY_MS).toISOString().slice(0, 10)
    );
}

export function buildOverview(
    sources: OverviewSources,
    now: number,
    internalUsers: string[] = []
): Omit<Overview, "failures" | "truncated"> {
    const extra = new Set(internalUsers.map((value) => value.trim().toLowerCase()).filter(Boolean));
    const isInternal = (account: Account): boolean => {
        const email = account.email?.toLowerCase() ?? "";
        return email.endsWith(INTERNAL_DOMAIN) || extra.has(email) || extra.has(account.id);
    };
    const internalIDs = new Set((sources.accounts ?? []).filter(isInternal).map((a) => a.id));
    const accounts = sources.accounts?.filter((a) => !internalIDs.has(a.id)) ?? null;
    const window = lastDays(now, WINDOW_DAYS);

    // Subscriptions only need D1; without the account list we just can't drop our own.
    const activeSubs = (sources.subscriptions ?? []).filter(
        (s) => !internalIDs.has(s.userID) && s.revokedAt === null && s.expiresAt > now
    );
    const proIDs = new Set(activeSubs.map((s) => s.userID));

    return {
        people: accounts && peopleStats(accounts, internalIDs.size, window, now),
        ...activitySection(sources, accounts, proIDs, window, now),
        subscriptions: sources.subscriptions && {
            active: activeSubs.length,
            monthly: activeSubs.filter((s) => s.productID.endsWith("_monthly")).length,
            yearly: activeSubs.filter((s) => s.productID.endsWith("_yearly")).length,
            ended: sources.subscriptions.filter((s) => !internalIDs.has(s.userID)).length - activeSubs.length,
        },
        trials: sources.trials && trialStats(sources.trials.filter((t) => !internalIDs.has(t.userID)), window, now),
        reports: sources.reports,
        posts30d: sources.posts && accounts
            ? sources.posts.filter((p) => !internalIDs.has(p.userID) && p.at >= now - 30 * DAY_MS).length
            : null,
        generatedAt: now,
    };
}

function trialStats(outcomes: TrialOutcome[], window: string[], now: number): TrialStats {
    const trials = outcomes.filter((t) => t.trialStartedAt !== null);
    const startDays = trials.map((t) => dayOf(t.trialStartedAt!));
    const active = trials.filter((t) => !t.paid && t.trialEndsAt! > now).length;
    return {
        startedByDay: window.map((day) => ({ day, count: startDays.filter((d) => d === day).length })),
        active,
        finished: trials.length - active,
        bought: trials.filter((t) => t.paid).length,
    };
}

function peopleStats(accounts: Account[], internal: number, window: string[], now: number): PeopleStats {
    const perDay = new Map<string, number>();
    const perProvider = new Map<string, number>();
    for (const account of accounts) {
        const day = dayOf(account.createdAt);
        perDay.set(day, (perDay.get(day) ?? 0) + 1);
        perProvider.set(account.provider, (perProvider.get(account.provider) ?? 0) + 1);
    }
    const between = (from: number, to: number): number =>
        accounts.filter((a) => a.createdAt >= from && a.createdAt < to).length;
    return {
        total: accounts.length,
        internal,
        new7d: between(now - 7 * DAY_MS, now + 1),
        newPrevious7d: between(now - 14 * DAY_MS, now - 7 * DAY_MS),
        signupsByDay: window.map((day) => ({ day, count: perDay.get(day) ?? 0 })),
        byProvider: [...perProvider]
            .map(([provider, count]) => ({ provider, count }))
            .sort((a, b) => b.count - a.count),
    };
}

function activitySection(
    sources: OverviewSources,
    accounts: Account[] | null,
    proIDs: Set<string>,
    window: string[],
    now: number
): { activity: ActivityStats | null; newest: NewAccount[] | null } {
    if (!accounts || !sources.records || !sources.posts || !sources.ai) return { activity: null, newest: null };

    const known = new Set(accounts.map((a) => a.id));
    const days = new Map<string, Set<string>>();
    const mealDays = new Map<string, Set<string>>();
    const latest = new Map<string, number>();
    const add = (map: Map<string, Set<string>>, key: string, value: string): void => {
        const set = map.get(key);
        if (set) set.add(value);
        else map.set(key, new Set([value]));
    };
    // AI rows made before sign-in carry an IP hash instead of an account id: `known` drops them.
    for (const event of [...sources.records, ...sources.posts, ...sources.ai]) {
        if (!known.has(event.userID)) continue;
        const day = dayOf(event.at);
        add(days, event.userID, day);
        if (event.meal) add(mealDays, event.userID, day);
        latest.set(event.userID, Math.max(latest.get(event.userID) ?? 0, event.at));
    }

    const activeSince = (ms: number): number => [...latest.values()].filter((at) => at >= now - ms).length;
    const recent = accounts.filter((a) => a.createdAt >= now - 30 * DAY_MS);
    const today = dayOf(now);
    // Activity older than the lookback is not loaded, so older accounts would look lost.
    const cohort = accounts.filter((a) => a.createdAt >= now - (LOOKBACK_DAYS - 1) * DAY_MS);
    const retention = (label: string, from: number, to: number): RetentionRow => {
        const eligible = cohort.filter((a) => daysBetween(dayOf(a.createdAt), today) > to);
        const returned = eligible.filter((a) => {
            const start = dayOf(a.createdAt);
            return [...(days.get(a.id) ?? [])].some((day) => {
                const offset = daysBetween(start, day);
                return offset >= from && offset <= to;
            });
        });
        return { label, eligible: eligible.length, returned: returned.length };
    };

    // A saved meal is only possible after onboarding, even if the profile has not synced since.
    const onboarded = sources.onboarded && new Set([...sources.onboarded, ...mealDays.keys()]);
    const finished = onboarded && recent.filter((a) => onboarded.has(a.id));
    const usernames = new Map((sources.profiles ?? []).map((p) => [p.userID, p.username]));
    return {
        activity: {
            active24h: activeSince(DAY_MS),
            active7d: activeSince(7 * DAY_MS),
            active30d: activeSince(30 * DAY_MS),
            activeByDay: window.map((day) => ({
                day,
                count: [...days.values()].filter((set) => set.has(day)).length,
            })),
            firstSteps: {
                registered: recent.length,
                onboarded: finished && finished.length,
                loggedMeal: recent.filter((a) => mealDays.has(a.id)).length,
                onboardedWithoutMeal: finished && finished.filter((a) => !mealDays.has(a.id)).length,
            },
            retention: [
                retention("На следующий день", 1, 1),
                retention("На 2–7 день", 2, 7),
                retention("На 8–30 день", 8, 30),
            ],
        },
        newest: [...accounts]
            .sort((a, b) => b.createdAt - a.createdAt)
            .slice(0, 20)
            .map((a) => ({
                createdAt: a.createdAt,
                provider: a.provider,
                username: usernames.get(a.id) ?? null,
                onboarded: onboarded && onboarded.has(a.id),
                lastActiveDay: latest.has(a.id) ? dayOf(latest.get(a.id)!) : null,
                mealDays: mealDays.get(a.id)?.size ?? 0,
                isPro: proIDs.has(a.id),
            })),
    };
}

// MARK: - Loading

export async function loadOverview(
    env: Env,
    log: Logger,
    fetcher: typeof fetch = fetch,
    now: number = Date.now()
): Promise<Overview> {
    const since = now - LOOKBACK_DAYS * DAY_MS;
    const sinceISO = encodeURIComponent(new Date(since).toISOString());
    const failures: string[] = [];
    const truncated: string[] = [];
    const load = async <T>(name: string, work: () => Promise<Paged<T>>): Promise<T[] | null> => {
        try {
            const result = await work();
            if (result.truncated) truncated.push(name);
            return result.rows;
        } catch (err) {
            log.error("admin overview source failed", { source: name, err: String(err) });
            failures.push(name);
            return null;
        }
    };
    const rest = <Raw>(path: string): Promise<Paged<Raw>> => fetchRows<Raw>(env, fetcher, path);

    const loadSubscriptions = load("подписки", () => fetchSubscriptions(env));
    const loadTrials = loadSubscriptions.then((rows) =>
        rows && load("пробные периоды", async () => {
            const checked = rows.slice(0, MAX_TRIAL_LOOKUPS);
            const outcomes = await fetchTrialOutcomes(env, checked.map((r) => r.transactionID), fetcher);
            return {
                rows: outcomes.map((outcome, i) => ({ ...outcome, userID: checked[i]!.userID })),
                truncated: rows.length > checked.length,
            };
        })
    );

    const [accounts, records, onboarded, posts, ai, subscriptions, trials, profiles, reports] = await Promise.all([
        load("аккаунты", () => fetchAccounts(env, fetcher)),
        load("записи в дневнике", async () => {
            const page = await rest<{ user_id: string; kind: string; updated_at: string }>(
                `user_records?select=user_id,kind,updated_at&deleted=is.false&kind=in.(${ACTIVITY_KINDS.join(",")})` +
                    `&updated_at=gte.${sinceISO}&order=updated_at.desc,user_id.asc,id.asc`
            );
            return {
                ...page,
                rows: page.rows.map((r) => ({
                    userID: r.user_id, at: Date.parse(r.updated_at), meal: r.kind === "meal",
                })),
            };
        }),
        load("онбординг", async () => {
            // The app writes this key only once onboarding is finished.
            const page = await rest<{ user_id: string }>(
                "user_records?select=user_id&kind=eq.profile&deleted=is.false" +
                    "&payload=like.*onboardingCompletedAt*&order=user_id.asc"
            );
            return { ...page, rows: page.rows.map((r) => r.user_id) };
        }),
        load("посты", async () => {
            const page = await rest<{ user_id: string; created_at: string }>(
                `posts?select=user_id,created_at&created_at=gte.${sinceISO}&order=created_at.desc,id.asc`
            );
            return {
                ...page,
                rows: page.rows.map((r) => ({ userID: r.user_id, at: Date.parse(r.created_at), meal: false })),
            };
        }),
        load("запросы к ИИ", () => fetchAIActivity(env, since)),
        loadSubscriptions,
        loadTrials,
        load("никнеймы", async () => {
            const page = await rest<{ user_id: string; username: string }>(
                "public_profiles?select=user_id,username&order=created_at.desc,user_id.asc"
            );
            return { ...page, rows: page.rows.map((r) => ({ userID: r.user_id, username: r.username })) };
        }),
        load("жалобы", () => fetchReports(env, fetcher)),
    ]);

    return {
        ...buildOverview(
            { accounts, records, onboarded, posts, ai, subscriptions, trials, profiles, reports },
            now,
            (env.ADMIN_INTERNAL_USERS ?? "").split(",")
        ),
        failures,
        truncated,
    };
}

async function supabaseGet(env: Env, fetcher: typeof fetch, path: string): Promise<Response> {
    if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_ROLE_KEY) throw new Error("Supabase not configured");
    const response = await fetcher(`${env.SUPABASE_URL.replace(/\/$/, "")}${path}`, {
        headers: {
            apikey: env.SUPABASE_SERVICE_ROLE_KEY,
            Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
        },
        signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) throw new Error(`Supabase answered ${response.status}`);
    return response;
}

/** Reads PostgREST pages until an empty one, so a lower server row cap can't cut the data short. */
async function fetchRows<Raw>(env: Env, fetcher: typeof fetch, path: string): Promise<Paged<Raw>> {
    const rows: Raw[] = [];
    for (let page = 0; page < MAX_PAGES; page++) {
        const response = await supabaseGet(
            env, fetcher, `/rest/v1/${path}&limit=${PAGE}&offset=${rows.length}`
        );
        const batch = (await response.json()) as Raw[];
        if (batch.length === 0) return { rows, truncated: false };
        rows.push(...batch);
    }
    return { rows, truncated: true };
}

interface RawAccount {
    id: string;
    email?: string | null;
    created_at: string;
    app_metadata?: { provider?: string };
}

async function fetchAccounts(env: Env, fetcher: typeof fetch): Promise<Paged<Account>> {
    const rows: Account[] = [];
    for (let page = 1; page <= MAX_PAGES; page++) {
        const response = await supabaseGet(env, fetcher, `/auth/v1/admin/users?page=${page}&per_page=${PAGE}`);
        const { users } = (await response.json()) as { users: RawAccount[] };
        if (users.length === 0) return { rows, truncated: false };
        rows.push(...users.map((u) => ({
            id: u.id.toLowerCase(),
            email: u.email ?? null,
            provider: u.app_metadata?.provider ?? "email",
            createdAt: Date.parse(u.created_at),
        })));
    }
    return { rows, truncated: true };
}

async function fetchAIActivity(env: Env, since: number): Promise<Paged<Activity>> {
    if (!env.USAGE_DB) throw new Error("USAGE_DB not bound");
    // One row per user and hour is enough to place activity on a Polish calendar day.
    const result = await env.USAGE_DB
        .prepare("SELECT user_id, MAX(ts) AS at FROM ai_usage WHERE ts >= ? GROUP BY user_id, ts / 3600000")
        .bind(since)
        .all<{ user_id: string; at: number }>();
    return {
        rows: result.results.map((r) => ({ userID: r.user_id.toLowerCase(), at: r.at, meal: false })),
        truncated: false,
    };
}

async function fetchSubscriptions(env: Env): Promise<Paged<SubscriptionRow>> {
    if (!env.USAGE_DB) throw new Error("USAGE_DB not bound");
    const result = await env.USAGE_DB
        .prepare(
            `SELECT user_id, original_transaction_id, product_id, expires_at_ms, revoked_at_ms
             FROM subscription_entitlements WHERE environment = 'Production'
             ORDER BY updated_at_ms DESC`
        )
        .all<{ user_id: string; original_transaction_id: string; product_id: string; expires_at_ms: number; revoked_at_ms: number | null }>();
    return {
        rows: result.results.map((r) => ({
            userID: r.user_id.toLowerCase(),
            transactionID: r.original_transaction_id,
            productID: r.product_id,
            expiresAt: r.expires_at_ms,
            revokedAt: r.revoked_at_ms,
        })),
        truncated: false,
    };
}

const POST_REASON = /^post:([0-9a-f-]{36})/i;

async function fetchReports(env: Env, fetcher: typeof fetch): Promise<Paged<Report>> {
    const response = await supabaseGet(
        env, fetcher,
        "/rest/v1/moderation_reports?select=id,created_at,reason,reporter,reported" +
            "&handled_at=is.null&order=created_at.asc&limit=50"
    );
    const raw = (await response.json()) as {
        id: string; created_at: string; reason: string; reporter: string; reported: string;
    }[];
    if (raw.length === 0) return { rows: [], truncated: false };

    const postIDs = [...new Set(raw.map((r) => POST_REASON.exec(r.reason)?.[1]?.toLowerCase()).filter((id) => id !== undefined))];
    const userIDs = [...new Set(raw.flatMap((r) => [r.reporter, r.reported]))];
    const get = async <T>(path: string): Promise<T[]> =>
        (await (await supabaseGet(env, fetcher, path)).json()) as T[];
    const [posts, profiles] = await Promise.all([
        postIDs.length === 0
            ? []
            : get<{ id: string; title: string; body: string; photo_path: string | null }>(
                `/rest/v1/posts?select=id,title,body,photo_path&id=in.(${postIDs.join(",")})`
            ),
        get<{ user_id: string; username: string }>(
            `/rest/v1/public_profiles?select=user_id,username&user_id=in.(${userIDs.join(",")})`
        ),
    ]);
    const postByID = new Map(posts.map((p) => [p.id, p]));
    const nameByID = new Map(profiles.map((p) => [p.user_id, p.username]));
    return {
        rows: raw.map((r) => {
            const postID = POST_REASON.exec(r.reason)?.[1]?.toLowerCase() ?? null;
            const post = postID ? postByID.get(postID) : undefined;
            return {
                id: r.id,
                createdAt: Date.parse(r.created_at),
                reason: r.reason.replace(POST_REASON, "").replace(/^[\s:·—-]+/, ""),
                reporter: nameByID.get(r.reporter) ?? "без ника",
                reported: nameByID.get(r.reported) ?? "без ника",
                postID,
                postTitle: post?.title ?? null,
                postBody: post?.body ?? null,
                postHasPhoto: Boolean(post?.photo_path),
            };
        }),
        truncated: raw.length === 50,
    };
}
