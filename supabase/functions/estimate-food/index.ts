/* ════════════════════════════════════════════════════════════════
   Omnikai — estimate calories and macros from free text

   The food database holds 75 items. Anything outside it — "leftover
   lasagna", "two slices of my mum's banana bread" — had no answer, and
   typing macros by hand is the thing people stop doing by day three.
   This asks a model for an estimate instead.

   It only runs when the local database has nothing, so the common foods
   stay instant and free; this is the long tail.

   Requires verify_jwt (the default) so the API key behind it can only be
   spent by someone with an account.
   ════════════════════════════════════════════════════════════════ */
import Anthropic from 'npm:@anthropic-ai/sdk';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, json } from '../_shared/cors.ts';

const anthropic = new Anthropic({ apiKey: Deno.env.get('ANTHROPIC_API_KEY')! });

// Haiku is the right size for this: a short description in, a few numbers
// out. Roughly $0.00005 a call, so it costs less to answer than to log.
const MODEL = 'claude-haiku-5-5';

// Long input is either a mistake or someone poking at the endpoint. A meal
// description does not need more than this.
const MAX_INPUT = 200;

const SYSTEM = [
  'You estimate the nutrition of food a person describes, for a fitness app.',
  '',
  'Reply with ONLY a JSON object, no prose and no code fences:',
  '{"name":string,"cals":number,"protein":number,"carbs":number,"fat":number,"assumption":string}',
  '',
  '- name: a short tidy label for what they ate, including the portion.',
  '- cals: total calories for the whole portion described, not per 100g.',
  '- protein, carbs, fat: grams for that same portion, whole numbers.',
  '- assumption: one short clause naming the portion size you assumed,',
  '  e.g. "a 350g restaurant portion". Keep it under 60 characters.',
  '',
  'Estimate the typical case. If the description is vague, pick a sensible',
  'ordinary serving and say so in assumption. Round to whole numbers.',
  '',
  'If the text does not describe food or drink at all, reply exactly:',
  '{"error":"not_food"}',
].join('\n');

/** Pull the JSON object out of a reply, tolerating stray prose or fences. */
function parseEstimate(raw: string): Record<string, unknown> | null {
  const start = raw.indexOf('{');
  const end = raw.lastIndexOf('}');
  if (start === -1 || end === -1 || end < start) return null;
  try {
    return JSON.parse(raw.slice(start, end + 1));
  } catch {
    return null;
  }
}

/** Numbers must be finite and sane before they reach someone's daily total. */
function cleanNumber(v: unknown, max: number): number | null {
  const n = typeof v === 'number' ? v : Number(v);
  if (!Number.isFinite(n) || n < 0 || n > max) return null;
  return Math.round(n);
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method not allowed' }, 405);

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) return json({ error: 'not signed in' }, 401);

    const userClient = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_ANON_KEY')!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: { user }, error: userErr } = await userClient.auth.getUser();
    if (userErr || !user) return json({ error: 'not signed in' }, 401);

    const body = await req.json().catch(() => ({}));
    const text = typeof body?.text === 'string' ? body.text.trim() : '';
    if (!text) return json({ error: 'nothing to estimate' }, 400);
    if (text.length > MAX_INPUT) return json({ error: 'description too long' }, 400);

    const message = await anthropic.messages.create({
      model: MODEL,
      max_tokens: 400,
      // Low effort: this is a lookup-shaped task, not a reasoning one, and
      // deep thinking would cost more and make the user wait for nothing.
      output_config: { effort: 'low' },
      system: SYSTEM,
      messages: [{ role: 'user', content: text }],
    });

    const raw = message.content
      .filter((b) => b.type === 'text')
      .map((b) => (b as { text: string }).text)
      .join('')
      .trim();

    const parsed = parseEstimate(raw);
    if (!parsed) {
      console.error('unparseable estimate for', JSON.stringify(text), ':', raw);
      return json({ error: 'could not estimate that' }, 502);
    }
    if (parsed.error === 'not_food') {
      return json({ error: 'not_food' }, 422);
    }

    const cals = cleanNumber(parsed.cals, 10000);
    const protein = cleanNumber(parsed.protein, 1000);
    const carbs = cleanNumber(parsed.carbs, 1000);
    const fat = cleanNumber(parsed.fat, 1000);

    // A missing or absurd number is worse than no answer: it would land in
    // someone's daily total and quietly skew the whole day.
    if (cals === null || protein === null || carbs === null || fat === null) {
      console.error('implausible estimate for', JSON.stringify(text), ':', raw);
      return json({ error: 'could not estimate that' }, 502);
    }

    const name = typeof parsed.name === 'string' && parsed.name.trim()
      ? parsed.name.trim().slice(0, 80)
      : text.slice(0, 80);
    const assumption = typeof parsed.assumption === 'string'
      ? parsed.assumption.trim().slice(0, 80)
      : '';

    return json({ name, cals, protein, carbs, fat, assumption, estimated: true });
  } catch (e) {
    console.error('estimate-food failed:', e);
    return json({ error: 'could not estimate that' }, 500);
  }
});
