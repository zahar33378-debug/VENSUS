// Deploy with: supabase functions deploy push-message
// Invoke from a Database Webhook on INSERT public.messages.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
Deno.serve(async (req) => {
  const expected = Deno.env.get('WEBHOOK_SECRET');
  if (!expected || req.headers.get('x-webhook-secret') !== expected) return new Response('Unauthorized', { status: 401 });
  const payload = await req.json();
  const row = payload.record;
  if (!row?.receiver_id || !row?.sender_id || !row?.body) return new Response('Ignored', { status: 200 });
  const supabase = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const [{ data: recipient }, { data: sender }] = await Promise.all([
    supabase.from('push_tokens').select('expo_push_token').eq('user_id', row.receiver_id).maybeSingle(),
    supabase.from('profiles').select('display_name,username').eq('id', row.sender_id).maybeSingle(),
  ]);
  if (!recipient?.expo_push_token) return new Response('No push token', { status: 200 });
  const response = await fetch('https://exp.host/--/api/v2/push/send', {
    method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
    body: JSON.stringify({ to: recipient.expo_push_token, sound: 'default', title: sender?.display_name || sender?.username || 'Новое сообщение', body: String(row.body).slice(0, 160), data: { conversationWith: row.sender_id } }),
  });
  return new Response(await response.text(), { status: response.ok ? 200 : 502 });
});
