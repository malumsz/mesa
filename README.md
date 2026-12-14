<p align="center">
  <img src="docs/images/icon.png" width="112" alt="Mesa app icon">
</p>

<h1 align="center">Mesa</h1>

<p align="center">
  A bilingual iOS recipe organizer that turns cooking videos and photos into structured recipes with AI.
</p>

<p align="center">
  <a href="https://github.com/malumsz/mesa/actions/workflows/ci.yml">
    <img src="https://github.com/malumsz/mesa/actions/workflows/ci.yml/badge.svg" alt="CI status">
  </a>
  <img src="https://shieldcn.dev/badge/platform-iOS%2026.2-000000.svg?logo=apple&logoColor=ffffff" alt="Platform: iOS 26.2">
  <img src="https://shieldcn.dev/badge/language-Swift%205-F05138.svg?logo=swift&logoColor=ffffff" alt="Language: Swift 5">
  <img src="https://shieldcn.dev/badge/UI-SwiftUI-0A84FF.svg?logo=swift&logoColor=ffffff" alt="UI: SwiftUI">
  <img src="https://shieldcn.dev/badge/data-SwiftData-0A84FF.svg" alt="Data: SwiftData">
  <img src="https://shieldcn.dev/badge/backend-FastAPI-009688.svg?logo=fastapi&logoColor=ffffff" alt="Backend: FastAPI">
  <img src="https://shieldcn.dev/badge/runtime-Python%203.13-3776AB.svg?logo=python&logoColor=ffffff" alt="Runtime: Python 3.13">
  <img src="https://shieldcn.dev/badge/auth-Supabase-3FCF8E.svg?logo=supabase&logoColor=ffffff" alt="Auth: Supabase">
  <img src="https://shieldcn.dev/badge/license-MIT-22c55e.svg?logo=opensourceinitiative&logoColor=ffffff" alt="License: MIT">
</p>

<p align="center">
  <a href="https://vimeo.com/1254995381">
    <img src="docs/images/splash-video.jpg" width="640" alt="Watch the Mesa splash animation on Vimeo">
  </a>
  <br>
  <sub>▶ <a href="https://vimeo.com/1254995381">Watch the splash animation on Vimeo</a></sub>
</p>

![Mesa running on iPhone](docs/images/hero.jpg)

## Overview

Mesa is a small, zero-cost recipe app for iOS. It keeps recipes local with SwiftData, syncs them per account with Supabase, and uses a protected FastAPI backend to turn public YouTube, TikTok, and Instagram cooking videos into clean, structured recipes.

The whole stack is designed to run within free tiers — Vercel Functions, Google Gemini, Apify, and Supabase — without mandatory billing or automatic paid overages.

> **Status:** under active development. The core recipe experience, AI import, authentication, profiles, recipe lists, sharing, localization, and cloud sync (including images) are working.

## Features

**Recipes**
- Create, edit, and delete recipes with ingredients, steps, servings, prep time, and categories.
- Turn photos of cookbooks or dishes into recipes with AI.
- Generate AI covers for your recipes.
- Search, filter by category, and mark favorites.
- Organize recipes into lists and share them with author attribution.

**Import from social video**
- Paste a public YouTube, TikTok, or Instagram link and let AI extract the recipe.
- Import directly from the iOS share sheet with the bundled share extension.
- Generate content in English or Brazilian Portuguese, following the app language.
- Prevent duplicate imports from the same video.
- Handle offline states, unavailable videos, cancelled imports, and exhausted AI quotas gracefully.

**Account and sync**
- Sign up, confirm an email address, sign in, and recover a password with Supabase Auth.
- Sync recipe text, ingredients, instructions, favorites, images, lists, and deletions per account.
- Keep SwiftData as the offline cache and surface the current sync state in the UI.
- Create a deterministic profile avatar stored in the account metadata.
- Open authentication callbacks directly in the app through `mesa://auth-callback`.

**Experience**
- English (`en`) and Brazilian Portuguese (`pt-BR`) localization.
- System, light, and dark appearance.
- Rounded, warm visual identity built around the Mesa bowl mark.

## Screenshots

![Discover the features](docs/images/features.jpg)

![Recipe details, ingredients, and collection](docs/images/screenshots.jpg)

## Technology stack

### iOS app

- Swift 5 and SwiftUI
- SwiftData for local persistence
- String Catalogs (`Localizable.xcstrings`)
- Supabase Swift SDK and Supabase Auth
- Share extension for importing links from other apps

### Backend

- Python 3.13
- FastAPI and Pydantic
- Google Gemini API for recipe extraction
- Apify for social video metadata and media
- Cloudflare Workers AI for recipe covers
- Vercel Functions for hosting

### Data

- Supabase Postgres with Row Level Security
- Supabase Storage for recipe images
- Versioned SQL migrations in `supabase/migrations/`

## Architecture

```text
┌──────────────────────────────────────────┐
│                Mesa iOS                  │
│                                          │
│  SwiftUI UI                              │
│      │                                   │
│      ├── SwiftData ── Local recipes      │
│      │                                   │
│      ├── Supabase ── Auth + recipe sync  │
│      │                                   │
│      └── HTTPS + X-API-Key               │
└──────────────────┬───────────────────────┘
                   │
                   ▼
┌──────────────────────────────────────────┐
│          FastAPI on Vercel               │
│  Validates requests and protects the     │
│  Gemini API key                          │
└──────────────────┬───────────────────────┘
                   │
                   ▼
┌──────────────────────────────────────────┐
│          Google Gemini API               │
│  Analyzes the video and returns a        │
│  structured recipe response              │
└──────────────────────────────────────────┘
```

Recipe data and images are synchronized per account with Supabase, while SwiftData remains the local offline cache.

## Repository structure

```text
mesa/
├── .github/workflows/               # CI: backend tests and iOS build
├── backend/                         # FastAPI endpoints and backend tests
├── docs/                            # Guides, email templates, and images
├── MesaShareExtension/              # Share extension target
├── mesa/
│   ├── Configuration/               # Local configuration templates
│   ├── Localization/                # Explicit app-language helpers
│   ├── Models/                      # SwiftData models and recipe store
│   ├── Services/                    # Auth, Supabase, and AI import services
│   ├── Theme/                       # Shared colors and visual tokens
│   └── Views/                       # SwiftUI screens and components
├── mesa.xcodeproj/                  # Xcode project
├── supabase/migrations/             # Database schema and RLS policies
├── requirements.txt                 # Python dependencies
└── vercel.json                      # Vercel Function configuration
```

## Requirements

- macOS with Xcode 26.2 or newer
- iOS 26.2 simulator or device
- Python 3.13 for local backend development
- A free Supabase project
- A Gemini API key with free-tier access
- A Vercel account for the hosted backend, or a local FastAPI server
- Optional: Apify for video metadata and Cloudflare Workers AI for recipe covers

## Getting started

### 1. Clone and open the project

```bash
git clone https://github.com/malumsz/mesa.git
cd mesa
open mesa.xcodeproj
```

Xcode resolves the Supabase Swift package through Swift Package Manager.

### 2. Configure the backend

Create a local environment file from the provided example:

```bash
cp backend/.env.example backend/.env
```

Set the following values in `backend/.env`:

```dotenv
GEMINI_API_KEY=your_gemini_api_key
GEMINI_MODEL=your_supported_gemini_model
MESA_API_KEY=a_long_random_app_to_backend_key
APIFY_API_TOKEN=your_apify_api_token
```

Install the dependencies and run FastAPI locally:

```bash
python -m venv backend/.venv
source backend/.venv/bin/activate
pip install -r requirements.txt
uvicorn backend.main:app --reload
```

The backend exposes a public health endpoint at `/api/health` and protects recipe-import endpoints with the `X-API-Key` header.

For Vercel deployment, add the same environment variables listed in `backend/.env.example` under **Project Settings → Environment Variables**. Do not commit `backend/.env`.

### 3. Configure the iOS backend client

Create the local Swift configuration file:

```bash
cp mesa/Configuration/BackendConfiguration.swift.example \
   mesa/Configuration/BackendConfiguration.swift
```

Update it with the deployed backend URL, or the URL of your local server, and the same `MESA_API_KEY` configured on the backend.

### 4. Configure Supabase

Create the local Supabase configuration file:

```bash
cp mesa/Configuration/SupabaseConfiguration.swift.example \
   mesa/Configuration/SupabaseConfiguration.swift
```

In the Supabase dashboard, open the project's **Connect** panel and copy:

- Project URL
- Publishable key

Add those values to `SupabaseConfiguration.swift`. Never place a `service_role` key or any `sb_secret_...` key inside the iOS app.

Then open **Authentication → URL Configuration** in Supabase and configure:

```text
Site URL:      https://mesa-puce.vercel.app
Redirect URL:  https://mesa-puce.vercel.app/auth/confirmed
Redirect URL:  mesa://auth-callback
```

The HTTPS page confirms the result visibly, then tries to open the installed app. Keeping the custom-scheme URL in the allow list supports the final handoff and future authentication flows.

To brand the signup message, open **Authentication → Email Templates → Confirm signup** and use [`docs/supabase-confirmation-email.html`](docs/supabase-confirmation-email.html) as the body. The template follows the language selected in Mesa when the account is created. Keep `{{ .ConfirmationURL }}` unchanged so Supabase can verify the account and return to the app. New Free-plan projects using Supabase's default email provider may need a custom SMTP provider before template editing is enabled.

### 5. Run Mesa

Select an iOS simulator or connected device in Xcode and run the `mesa` scheme with `⌘R`.

## Testing

Run the backend test suite:

```bash
python -m unittest backend.test_main backend.test_recipe_covers
```

Build the iOS project from the command line:

```bash
xcodebuild \
  -project mesa.xcodeproj \
  -scheme mesa \
  -sdk iphonesimulator \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Both checks run in CI on every push to `main` and on every pull request. The CI build excludes the `AppIcon.icon` Icon Composer bundle, which requires a newer Xcode than GitHub's macOS runners currently provide; local builds use it normally.

## Localization

Mesa currently supports:

- English (`en`)
- Brazilian Portuguese (`pt-BR`)

UI copy is stored in `mesa/Localizable.xcstrings`. The selected language is applied inside the app instead of relying only on the device language. AI-imported recipes also use the selected app language as their output language.

New user-facing text, validation messages, and errors should always be added in both languages.

## Security notes

- `GEMINI_API_KEY` must exist only in the backend environment.
- `APIFY_API_TOKEN` must exist only in the backend environment.
- `CLOUDFLARE_API_TOKEN` must exist only in the backend environment.
- `MESA_API_KEY` must never be committed, even though a value distributed inside an iOS app can ultimately be extracted.
- The Supabase publishable key is designed for client applications. Database security is enforced with Row Level Security.
- Never use Supabase `service_role` or secret keys in the iOS target.
- `.env`, `.vercel`, `BackendConfiguration.swift`, and `SupabaseConfiguration.swift` are ignored by Git.
- Review staged files before every push to avoid publishing local credentials.

## Free-tier constraint

Every dependency, hosted service, and product decision in Mesa must remain usable without monetary cost. Do not enable mandatory billing, automatic paid overages, or paid-only infrastructure.

Current AI imports depend on the free quotas offered by Vercel, Gemini, Apify, Cloudflare, and Supabase. When a provider's quota is exhausted, Mesa reports the condition instead of creating paid overages. Supabase free projects may also pause after a period of low activity and can be resumed from the dashboard.

Pricing and quota behavior can change, so they should be verified before replacing or adding any external service.

## Roadmap

- More advanced conflict handling and offline deletion retries
- Additional accessibility and localization review
- Broader automated test coverage
- iPhone and iPad layout polish

## License

Mesa is released under the [MIT License](LICENSE).
