import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const digest = async (s: string) => {
  const bytes = new TextEncoder().encode(s);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(hash)].map(b => b.toString(16).padStart(2, "0")).join("");
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return reply({ error: "Authentication required" }, 401);
  const caller = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${token}` } } });
  const { data: auth, error: authError } = await caller.auth.getUser();
  if (authError || !auth.user) return reply({ error: "Invalid session" }, 401);
  const admin = createClient(url, service);
  const { data: profile } = await admin.from("profiles").select("role,status").eq("id", auth.user.id).maybeSingle();
  if (profile?.role !== "admin" || profile.status !== "active") return reply({ error: "Active administrator access required" }, 403);
  const body = await req.json();
  const email = String(body.email || "").trim().toLowerCase();
  const role = body.role === "instructor" ? "instructor" : "learner";
  const days = Math.max(1, Math.min(30, Number(body.expires_in_days) || 7));
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply({ error: "A valid email address is required" }, 400);
  const raw = [...crypto.getRandomValues(new Uint8Array(24))].map(b => b.toString(16).padStart(2, "0")).join("");
  const tokenHash = await digest(raw);
  const expiresAt = new Date(Date.now() + days * 86400000).toISOString();
  const { error } = await admin.from("invitations").insert({
    email, role, token_hash: tokenHash, expires_at: expiresAt, created_by: auth.user.id,
  });
  if (error) return reply({ error: "Could not create invitation. Check whether an invitation already exists or inspect server logs." }, 500);
  await admin.from("audit_logs").insert({ actor_id: auth.user.id, action: "invitation.created", entity_type: "invitation", metadata: { email, role, expires_at: expiresAt } });
  // Raw token is returned only once. Share it privately with the invited learner.
  return reply({ email, role, invitation_code: raw, expires_at: expiresAt });
});
