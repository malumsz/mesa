# Mesa

[![CI](https://github.com/malumsz/mesa/actions/workflows/ci.yml/badge.svg)](https://github.com/malumsz/mesa/actions/workflows/ci.yml)

Mesa is a bilingual iOS recipe organizer built with SwiftUI and SwiftData. It lets users create and manage recipes, mark favorites, sync them with an account, and turn public cooking videos into structured recipes with AI.

The project is designed as a small, zero-cost application. Its current services and architecture are intentionally kept within free tiers, without mandatory billing or automatic paid overages.

## Project status

Mesa is under active development. The main recipe experience, local persistence, AI-assisted social video import, localization, account authentication, profiles, recipe lists, sharing, and cloud synchronization (including recipe images) are working.

## Features

- Create, edit, and delete recipes.
- Store recipes, ingredients, instructions, images, and favorites locally with SwiftData.
- Import structured recipes from public YouTube, TikTok, and Instagram videos through a protected backend.
- Generate imported recipe content in either English or Brazilian Portuguese.
- Search recipes and filter them by category.
- Prevent duplicate imports from the same video.
- Handle offline states, unavailable videos, cancelled imports, and exhausted AI quotas.
- Disable AI import temporarily when the free quota is unavailable.
- Switch between English and Brazilian Portuguese inside the app.
- Switch between system, light, and dark appearance.
- Create an account, confirm an email address, sign in, and restore an existing session with Supabase Auth.
- Create a deterministic Lorelei profile avatar and save its configuration in the account metadata.
- Synchronize recipe text, ingredients, instructions, favorites, and deletions with the signed-in account.
- Keep SwiftData as an offline cache and show the current cloud-sync state in the recipe list.
- Open authentication callbacks directly in the app through `mesa://auth-callback`.

## Technology stack

### iOS app

- Swift
- SwiftUI
- SwiftData
- String Catalogs (`Localizable.xcstrings`)
- Supabase Swift SDK and Supabase Auth

### Backend

- Python 3.13
- FastAPI
- Pydantic
- Google Gemini API
- Vercel Functions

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
├── backend/                         # FastAPI endpoints and backend tests
├── docs/                            # Setup guides and email templates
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

The HTTPS page confirms the result visibly, then tries to open the installed app. Keeping the
custom-scheme URL in the allow list supports the final handoff and future authentication flows.

To brand the signup message, open **Authentication → Email Templates → Confirm signup**
and use [`docs/supabase-confirmation-email.html`](docs/supabase-confirmation-email.html) as
the body. The template follows the language selected in Mesa when the account is created.
Keep `{{ .ConfirmationURL }}` unchanged so Supabase can verify the account and return to
the app. New Free-plan projects using Supabase's default email provider may need a custom
SMTP provider before template editing is enabled.

### 5. Run Mesa

Select an iOS simulator or connected device in Xcode and run the `mesa` scheme with `⌘R`.

## Testing

Run the backend test suite:

```bash
python -m unittest backend/test_main.py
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

## Localization

Mesa currently supports:

- English (`en`)
- Brazilian Portuguese (`pt-BR`)

UI copy is stored in `mesa/Localizable.xcstrings`. The selected language is applied inside the app instead of relying only on the device language. AI-imported recipes also use the selected app language as their output language.

New user-facing text, validation messages, and errors should always be added in both languages.

## Security notes

- `GEMINI_API_KEY` must exist only in the backend environment.
- `APIFY_API_TOKEN` must exist only in the backend environment.
- `MESA_API_KEY` must never be committed, even though a value distributed inside an iOS app can ultimately be extracted.
- The Supabase publishable key is designed for client applications. Database security must still be enforced with Row Level Security before cloud recipe data is introduced.
- Never use Supabase `service_role` or secret keys in the iOS target.
- `.env`, `.vercel`, `BackendConfiguration.swift`, and `SupabaseConfiguration.swift` are ignored by Git.
- Review staged files before every push to avoid publishing local credentials.

## Free-tier constraint

Every dependency, hosted service, and product decision in Mesa must remain usable without monetary cost. Do not enable mandatory billing, automatic paid overages, or paid-only infrastructure.

Current AI imports depend on the free quotas offered by Vercel, Gemini, and Apify. When a provider's quota is exhausted, Mesa reports the condition instead of creating paid overages. Supabase free projects may also pause after a period of low activity and can be resumed from the dashboard.

Pricing and quota behavior can change, so they should be verified before replacing or adding any external service.

## Roadmap

- More advanced conflict handling and offline deletion retries
- Additional accessibility and localization review
- Broader automated test coverage

## License

Mesa is released under the [MIT License](LICENSE).
