// SARP YED: user administration for the System Administrator.
// Creates accounts with a temporary password (no email needed) and resets passwords.
// The caller's own sign-in token is checked here: only an active System Administrator (role AD) may call it.
// The service-role key never leaves the server.
import { createClient } from "npm:@supabase/supabase-js@2";

const ROLES = ["FO", "ST", "FL", "RV", "MG", "SL", "GO", "MIN", "PMU", "AD"];
const DISTRICTS = ["VAV", "MAN", "PUT", "ANU", "KUR", "MAT"];
const ORIGINS = ["https://indo-lanka.net", "https://www.indo-lanka.net", "https://sarp-yed.vercel.app"];

function cors(req: Request) {
  const o = req.headers.get("origin") || "";
  return {
    "Access-Control-Allow-Origin": ORIGINS.includes(o) ? o : ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}
function tempPassword() {
  // 14 characters without look-alikes (0/O, 1/l/I), always with upper, lower and a digit
  const up = "ABCDEFGHJKLMNPQRSTUVWXYZ", lo = "abcdefghijkmnpqrstuvwxyz", di = "23456789", all = up + lo + di;
  const r = new Uint32Array(14); crypto.getRandomValues(r);
  const pick = (s: string, i: number) => s[r[i] % s.length];
  const chars = [pick(up, 0), pick(lo, 1), pick(di, 2), ...Array.from({ length: 11 }, (_, i) => pick(all, i + 3))];
  for (let i = chars.length - 1; i > 0; i--) { const j = r[i] % (i + 1); [chars[i], chars[j]] = [chars[j], chars[i]]; }
  return chars.join("");
}

Deno.serve(async (req) => {
  const H = { ...cors(req), "Content-Type": "application/json" };
  const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: H });
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return reply(405, { error: "Use POST" });

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false, autoRefreshToken: false } });
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return reply(401, { error: "Not signed in" });
  const { data: who, error: we } = await admin.auth.getUser(token);
  if (we || !who?.user) return reply(401, { error: "Your sign-in has expired. Sign in again." });
  const { data: me } = await admin.from("profiles").select("user_id, full_name, email, role, active").eq("user_id", who.user.id).maybeSingle();
  if (!me || !me.active || me.role !== "AD") return reply(403, { error: "Only the System Administrator can manage users" });
  const audit = (action: string, ref: string) => admin.from("audit_log").insert({ action, ref, user_name: me.full_name || me.email, role: "AD", user_id: me.user_id });

  let b: Record<string, unknown>;
  try { b = await req.json(); } catch { return reply(400, { error: "Bad request" }); }

  if (b.action === "create") {
    const email = String(b.email || "").trim().toLowerCase(), full_name = String(b.full_name || "").trim().replace(/\s+/g, " ");
    const roles = [...new Set((Array.isArray(b.roles) ? b.roles : b.role ? [b.role] : []).map(String))];
    // districts: "all" (or null) = all districts; otherwise one or more district codes
    const districts = b.districts === "all" || (b.districts == null && !b.district_scope) ? null : [...new Set((Array.isArray(b.districts) ? b.districts : [b.district_scope]).map(String))];
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(400, { error: "Enter a valid email address" });
    if (full_name.length < 3) return reply(400, { error: "Enter the person's full name" });
    if (!roles.length || !roles.every((r) => ROLES.includes(r))) return reply(400, { error: "Choose at least one role" });
    if (districts && (!districts.length || !districts.every((d) => DISTRICTS.includes(d)))) return reply(400, { error: "Choose one or more districts, or All districts" });
    const password = tempPassword();
    const { data: cu, error: ce } = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { full_name, must_change_password: true } });
    if (ce || !cu?.user) return reply(400, { error: /already/i.test(ce?.message || "") ? "An account with this email already exists" : (ce?.message || "Could not create the account") });
    const { error: pe } = await admin.from("profiles").upsert({ user_id: cu.user.id, email, full_name, roles, role: null, districts, active: true });
    if (pe) { await admin.auth.admin.deleteUser(cu.user.id); return reply(500, { error: "Could not save the profile: " + pe.message }); }
    await audit(`User created: ${full_name} (${email}), roles ${roles.join(", ")}, districts ${districts ? districts.join(", ") : "all"}`, email);
    return reply(200, { ok: true, user_id: cu.user.id, email, password });
  }

  if (b.action === "reset_password") {
    const id = String(b.user_id || "");
    if (id === me.user_id) return reply(400, { error: "Change your own password from the sign-in page (Forgot password?)" });
    const { data: p } = await admin.from("profiles").select("email, full_name").eq("user_id", id).maybeSingle();
    if (!p) return reply(404, { error: "User not found" });
    const password = tempPassword();
    const { data: u } = await admin.auth.admin.getUserById(id);
    const { error } = await admin.auth.admin.updateUserById(id, { password, user_metadata: { ...(u?.user?.user_metadata || {}), must_change_password: true } });
    if (error) return reply(400, { error: error.message });
    await audit(`Temporary password issued for ${p.full_name || p.email}`, p.email);
    return reply(200, { ok: true, email: p.email, password });
  }

  return reply(400, { error: "Unknown action" });
});
