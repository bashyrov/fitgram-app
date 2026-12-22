import type { Env } from "./env";
import type { Logger } from "./log";

/**
 * Free Supabase projects pause after a week without database activity, and a
 * paused project fails every sign-in (App Review rejected 1.0 (39) for that).
 * A daily cron reads one row through PostgREST so the project stays awake.
 */
export async function pingSupabase(env: Env, log: Logger, fetcher: typeof fetch = fetch): Promise<boolean> {
  if (!env.SUPABASE_URL || !env.SUPABASE_SERVICE_ROLE_KEY) {
    log.warn("keepalive skipped: Supabase not configured");
    return false;
  }
  const url = `${env.SUPABASE_URL.replace(/\/$/, "")}/rest/v1/public_profiles?select=user_id&limit=1`;
  try {
    const response = await fetcher(url, {
      headers: {
        apikey: env.SUPABASE_SERVICE_ROLE_KEY,
        Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      },
    });
    if (!response.ok) {
      log.error("keepalive: Supabase answered an error", { status: response.status });
      return false;
    }
    log.info("keepalive: Supabase awake");
    return true;
  } catch (error) {
    log.error("keepalive: Supabase unreachable", { error: String(error) });
    return false;
  }
}
