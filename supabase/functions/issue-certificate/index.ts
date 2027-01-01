import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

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
  const { user_id, course_id } = await req.json();
  if (!user_id || !course_id) return reply({ error: "user_id and course_id are required" }, 400);
  const { data: enrollment } = await admin.from("enrollments").select("status").eq("user_id", user_id).eq("course_id", course_id).maybeSingle();
  if (enrollment?.status !== "completed") return reply({ error: "The learner must have a completed enrolment before a certificate can be issued" }, 409);
  const { data: course } = await admin.from("courses").select("title").eq("id", course_id).maybeSingle();
  if (!course) return reply({ error: "Course not found" }, 404);
  const { data: existing } = await admin.from("certificates").select("id,verification_code,title,issued_at").eq("user_id", user_id).eq("course_id", course_id).maybeSingle();
  if (existing) return reply({ certificate: existing, already_issued: true });
  const { data: certificate, error } = await admin.from("certificates").insert({
    user_id, course_id, title: `${course.title} — Certificate of Completion`, issued_by: auth.user.id,
  }).select("id,verification_code,title,issued_at").single();
  if (error) return reply({ error: "Could not issue certificate" }, 500);
  await admin.from("audit_logs").insert({ actor_id: auth.user.id, action: "certificate.issued", entity_type: "certificate", entity_id: certificate.id, metadata: { user_id, course_id } });
  return reply({ certificate });
});
