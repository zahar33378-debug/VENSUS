# VENSUS — cross-platform messenger MVP

VENSUS is an Expo / React Native app targeting iOS and Android. This repository contains the mobile client, Supabase database schema, storage policies, server-side collectible-drop RPCs, and an Edge Function for message push notifications.

## What is implemented in this codebase

- Email/password sign-up and sign-in with Supabase Auth.
- Case-insensitive unique `@username` enforced by a PostgreSQL unique index.
- Profile editing and avatar upload to a private-user-folder path in the public `avatars` bucket (5 MB image limit).
- Username search, outgoing friend requests, incoming request acceptance, and accepted-friend list.
- Direct messages persisted in Supabase and delivered live through Supabase Realtime.
- Server-generated fictional collectible plate drops with rarity tiers, server-side inventory persistence, a 15-second free-spin cooldown, and server-side equip operation.
- Expo push-token registration (requires an EAS project ID) and an Edge Function that sends a push notification for a message webhook.
- An authenticated account-deletion Edge Function and in-app delete-account action.
- Dark VENSUS interface and animated drop screen.

## What must be configured by the app owner

This cannot be completed automatically from this workspace: creating a Supabase project, accepting its terms, choosing the region, generating production credentials, creating an Expo/EAS project, signing iOS/Android builds, and submitting to App Store / Google Play require the owner's accounts and approval. Do not send service-role keys, Apple certificates, or Google Play credentials in chat.

### 1. Supabase backend

1. Create a Supabase project at https://supabase.com/dashboard.
2. In **Project Settings → API**, copy the Project URL and anon/public key.
3. Open **SQL Editor**, paste and run `supabase/schema.sql`.
4. In **Authentication → Providers → Email**, configure email confirmation and your desired password policy. For local testing, add the app's redirect URLs if you enable deep links.
5. In **Authentication → URL Configuration**, set the site URL and allowed redirect URLs for your app/site.
6. In **Database → Replication**, ensure `public.messages` is enabled for Realtime. The SQL attempts to add it to `supabase_realtime` automatically.
7. In **Storage**, confirm the `avatars` bucket and its policies exist. The SQL creates them.
8. In `src/supabase.ts`, credentials are read from `.env`.

Create `.env` from `.env.example`:

```env
EXPO_PUBLIC_SUPABASE_URL=https://YOUR_PROJECT.supabase.co
EXPO_PUBLIC_SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

Only the anon/public key belongs in the mobile app. Never put the `service_role` key in Expo environment variables or client code.

### 2. Push notifications

1. Create/link the Expo project: `npx eas-cli@latest login` then `npx eas-cli@latest init`.
2. Copy the EAS project ID into `app.json` at `expo.extra.eas.projectId` (replace `REPLACE_WITH_EAS_PROJECT_ID`).
3. Deploy the Edge Function:

```bash
npx supabase login
npx supabase link --project-ref YOUR_PROJECT_REF
npx supabase functions deploy push-message
npx supabase functions deploy delete-account
```

4. Set a long random webhook secret (the platform provides the Supabase URL and service-role key to Edge Functions automatically):

```bash
npx supabase secrets set WEBHOOK_SECRET=YOUR_LONG_RANDOM_WEBHOOK_SECRET
```

5. In Supabase **Database → Webhooks**, create an INSERT webhook on `public.messages` targeting the `push-message` Edge Function. Add the same value in an `x-webhook-secret` header. For production, also validate webhook signatures and handle Expo push receipts / invalid tokens.
6. Push notifications require a physical device and a development/production build; they are not fully testable in a basic simulator or Expo Go configuration.

### 3. Run the app locally

```bash
npm install
npx expo start
```

Scan the QR code with Expo Go where supported, or use a development build. For native builds:

```bash
npx eas-cli@latest build --platform android --profile preview
npx eas-cli@latest build --platform ios --profile preview
```

For store release, configure Apple Developer and Google Play developer accounts, signing, privacy disclosures, app screenshots, age rating, and store metadata, then use the production EAS profile and submit workflow.

## Important product and safety notes

- The collectible plate strings are fictional game collectibles, not proof of ownership and not real vehicle-registration records. Do not upload or expose real people's vehicle registration data.
- The current drop is free and has no cash value, payment, trading, or cash-out. Displayed odds are 58% common, 30% rare, 10% epic, and 2% legendary. Adding paid random drops can trigger gambling/loot-box and app-store rules; obtain legal review and publish odds before considering it.
- Before public launch, commission a security review and test RLS policies, email verification, password reset/deep links, blocking/reporting, spam limits, privacy policy, moderation, abuse response, backups, and data retention. The delete-account Edge Function must be deployed before enabling the in-app delete action in a public release.
- Push notifications are an optional deployable integration; they do not work until the owner links EAS and configures the Supabase webhook.
- This is an MVP implementation, not a claim of completed production certification or store publication.
