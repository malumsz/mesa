# Recipe import setup

## Backend environment

Configure these variables in Vercel in addition to the existing Gemini and Mesa keys:

- `APIFY_API_TOKEN`: optional; the same token is used for TikTok and Instagram. When absent, Mesa goes directly to user-provided content whenever a platform needs Apify.
- `APIFY_ENABLED=true`: optional emergency switch. The backend automatically pauses TikTok and Instagram Apify imports for 15 minutes after a payment/quota response.
- `SUPABASE_URL`: the project URL.
- `SUPABASE_PUBLISHABLE_KEY`: the public/publishable project key used to validate the signed-in user and enforce Storage RLS.

Never configure a Supabase service-role key for this flow. The backend downloads and deletes the temporary object using the user's own access token.

## Supabase Storage

Apply `supabase/migrations/202608300001_recipe_import_storage.sql` in the Supabase SQL editor or through the Supabase CLI. It creates a private `recipe-imports` bucket with a 100 MB limit and policies restricted to the signed-in user's folder.

## Import order

The backend uses a shared evidence-first pipeline, but each platform has its own adapter:

1. YouTube: oEmbed metadata and captions first; Gemini analyzes the public video only when that evidence is missing or incomplete.
2. TikTok: oEmbed caption first; Apify video only when the caption is incomplete and the provider is available.
3. Instagram: the Apify Reel Scraper reads the caption first. Only when it is incomplete does Mesa download the original temporary `videoUrl` and analyze it with Gemini.
4. Recipe websites: Schema.org `Recipe` JSON-LD is prioritized over visible page text, including recipes nested in `@graph` or lists.
5. User fallback: text, up to six compressed screenshots, or an authenticated local video.

This ordering keeps provider costs and full-video processing to a minimum. Apify remains an implementation detail: it is automatically paused for 15 minutes after a quota/payment response and never appears as a user setting.

The Instagram Actor input always sets `includeTranscript`, `includeDownloadedVideo`, and `includeSharesCount` to `false`. These add-ons must remain disabled because transcription and stored downloads have additional charges. The basic Actor currently costs US$2.60 per 1,000 results on Apify's Free plan; re-check the Actor pricing page before changing this integration. TikTok and Instagram share the account's monthly Apify credit.

Local videos are checked in the app and backend for a 3-minute/100 MB maximum. The backend deletes the Supabase object after the request, including failed analyses when cleanup is possible.

## Manual release check

After deploying the backend and applying the migration:

1. Import a YouTube video with complete captions and confirm the full-video fallback is not used.
2. Import a YouTube video without usable captions and confirm the public-video fallback is used.
3. Import a TikTok whose caption contains a full recipe and confirm Apify is not used.
4. Import an incomplete TikTok and confirm the fallback asks for text, screenshots, or video when Apify is unavailable.
5. Import a public Instagram Reel with a complete recipe in its caption and confirm the video is not analyzed.
6. Import a public Instagram Reel with an incomplete caption and confirm the video fallback is used when its original URL is available.
7. Open a private or unavailable Instagram Reel and confirm it offers text, screenshots, or saved video rather than reporting an invalid URL.
8. Import a recipe website and verify its Schema.org recipe is preferred over unrelated page text.
9. Sign in, upload a short local video, and confirm the Storage object disappears afterward.
10. Share a supported URL to “Importar no Mesa” and confirm the import sheet opens with the URL filled in.
