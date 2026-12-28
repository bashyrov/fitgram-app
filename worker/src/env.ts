/// <reference types="@cloudflare/workers-types" />

export interface Env {
    // Secrets — set via `wrangler secret put`.
    SUPABASE_JWT_SECRET?: string; // legacy HS256 fallback
    SUPABASE_URL?: string; // e.g. https://xyz.supabase.co — required for JWKS verification
    // Lets the Worker write public_profiles.premium_until, the only Premium
    // source the social layer trusts. Clients cannot set that column.
    SUPABASE_SERVICE_ROLE_KEY?: string;
    GEMINI_API_KEY?: string;
    ANTHROPIC_API_KEY?: string;
    ANTHROPIC_BASE_URL?: string;
    ANTHROPIC_AUTH_MODE?: string;
    AI_PROVIDER?: string;
    APPLE_ISSUER_ID?: string;
    APPLE_KEY_ID?: string;
    APPLE_PRIVATE_KEY?: string;
    // Sign in with Apple key (Keys → "Sign in with Apple"), used to revoke
    // Apple tokens when an account is deleted. Not the In-App Purchase key.
    APPLE_SIWA_KEY_ID?: string;
    APPLE_SIWA_PRIVATE_KEY?: string;
    // RevenueCat v2 secret key (customers: read & write), used only to delete
    // the customer when an account is deleted.
    REVENUECAT_SECRET_KEY?: string;
    REVENUECAT_PROJECT_ID?: string;
    UPSTASH_REDIS_URL: string;
    UPSTASH_REDIS_TOKEN: string;

    // Non-secret bindings.
    GEMINI_VISION_MODEL: string;
    GEMINI_PREMIUM_MODEL: string;
    CLAUDE_TEXT_MODEL: string;
    CLAUDE_VISION_MODEL: string;
    CACHE_TTL_SECONDS: string;
    LOG_LEVEL: string;
    APPLE_BUNDLE_ID?: string;
    APPLE_TEAM_ID?: string;

    // Optional KV — falls back to in-memory when missing.
    SCAN_CACHE?: KVNamespace;

    // Optional D1 — accounting falls silent if not bound. Provisioned via
    // `wrangler d1 create fitgram-usage`. See worker/migrations/0001_ai_usage.sql.
    USAGE_DB?: D1Database;

    // Shared secret for every /admin page. Set via `wrangler secret put ADMIN_TOKEN`.
    ADMIN_TOKEN?: string;
    // Optional: comma-separated emails or account ids of our own accounts,
    // left out of the /admin numbers (@fitgram.space accounts always are).
    ADMIN_INTERNAL_USERS?: string;
}
