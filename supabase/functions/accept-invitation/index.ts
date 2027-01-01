import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const digest = async (s: string) => {
  const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(hash)].map(b => b.toString(16).padStart(2, "0")).join("");
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return reply({ error: "Sign in before accepting an invitation" }, 401);
  const caller = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${token}` } } });
  const { data: auth, error: authError } = await caller.auth.getUser();
  if (authError || !auth.user?.email) return reply({ error: "Invalid session or missing email" }, 401);
  const { invitation_code } = await req.json();
  if (typeof invitation_code !== "string" || invitation_code.length < 32) return reply({ error: "Invalid invitation code" }, 400);
  const admin = createClient(url, service);
  const hash = await digest(invitation_code.trim());
  const { data: invitation } = await admin.from("invitations").select("id,email,role,expires_at,accepted_at").eq("token_hash", hash).maybeSingle();
  if (!invitation || invitation.accepted_at || new Date(invitation.expires_at).getTime() <= Date.now()) return reply({ error: "Invitation is invalid, expired, or already used" }, 400);
  if (invitation.email.toLowerCase() !== auth.user.email.toLowerCase()) return reply({ error: "Sign in with the email address this invitation was sent to" }, 403);
  const { error: updateError } = await admin.from("profiles").update({ status: "active", role: invitation.role }).eq("id", auth.user.id);
  if (updateError) return reply({ error: "Could not activate profile" }, 500);
  const { error: acceptError } = await admin.from("invitations").update({ accepted_at: new Date().toISOString() }).eq("id", invitation.id).is("accepted_at", null);
  if (acceptError) return reply({ error: "Could not mark invitation as accepted" }, 500);
  await admin.from("audit_logs").insert({ actor_id: auth.user.id, action: "invitation.accepted", entity_type: "invitation", entity_id: invitation.id });
  return reply({ success: true, role: invitation.role, status: "active" });
});
