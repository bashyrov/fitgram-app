import { describe, expect, it } from "vitest";

import type { Env } from "./env";
import { pingSupabase } from "./keepalive";
import { makeLogger } from "./log";

const log = makeLogger("error");

describe("Supabase keep-alive", () => {
  it("reads one row with the service role key", async () => {
    let seen: { url: string; key: string | null } | undefined;
    const ok = await pingSupabase(
      { SUPABASE_URL: "https://x.supabase.co/", SUPABASE_SERVICE_ROLE_KEY: "svc" } as Env,
      log,
      (async (input: RequestInfo | URL, init?: RequestInit) => {
        seen = { url: String(input), key: new Headers(init?.headers).get("apikey") };
        return new Response("[]", { status: 200 });
      }) as typeof fetch,
    );
    expect(ok).toBe(true);
    expect(seen?.url).toBe("https://x.supabase.co/rest/v1/public_profiles?select=user_id&limit=1");
    expect(seen?.key).toBe("svc");
  });

  it("reports failure without throwing", async () => {
    const down = await pingSupabase(
      { SUPABASE_URL: "https://x.supabase.co", SUPABASE_SERVICE_ROLE_KEY: "svc" } as Env,
      log,
      (async () => new Response("", { status: 526 })) as typeof fetch,
    );
    expect(down).toBe(false);
    expect(await pingSupabase({} as Env, log)).toBe(false);
  });
});
