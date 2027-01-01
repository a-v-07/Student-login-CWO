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
  const { quiz_id, answers } = await req.json();
  if (!quiz_id || !answers || typeof answers !== "object" || Array.isArray(answers)) return reply({ error: "quiz_id and answers are required" }, 400);
  const { data: quiz } = await admin.from("quizzes").select("id,course_id,published,passing_score").eq("id", quiz_id).maybeSingle();
  if (!quiz || !quiz.published) return reply({ error: "Quiz not found or not published" }, 404);
  const { data: enrollment } = await admin.from("enrollments").select("status").eq("user_id", auth.user.id).eq("course_id", quiz.course_id).maybeSingle();
  if (!enrollment || !["active", "completed"].includes(enrollment.status)) return reply({ error: "Active enrolment required" }, 403);
  const { data: questions, error: qError } = await admin.from("quiz_questions").select("id,correct_option,explanation").eq("quiz_id", quiz_id).order("sort_order");
  if (qError || !questions?.length) return reply({ error: "Quiz questions are not configured" }, 409);
  let correct = 0;
  const result: Record<string, { correct: boolean; explanation: string }> = {};
  for (const q of questions) {
    const ok = Number(answers[q.id]) === Number(q.correct_option);
    if (ok) correct++;
    result[q.id] = { correct: ok, explanation: q.explanation || "" };
  }
  const score = Math.round((correct / questions.length) * 100);
  const passed = score >= quiz.passing_score;
  const { data: attempt, error: insertError } = await admin.from("quiz_attempts").insert({
    quiz_id, user_id: auth.user.id, score, answers, passed,
  }).select("id,score,passed,submitted_at").single();
  if (insertError) return reply({ error: "Could not save quiz attempt" }, 500);
  return reply({ attempt, results: result, total_questions: questions.length });
});
