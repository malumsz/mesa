# Mesa

Mesa is a iOS recipe organizer built with SwiftUI and SwiftData. It lets users create and manage recipes, mark favorites, and turn public YouTube and TikTok cooking videos into structured recipes with AI.

The project is designed as a small, zero-cost application. Its current services and architecture are intentionally kept within free tiers, without mandatory billing or automatic paid overages.

## Project status

Mesa is under active development. The main recipe experience, local persistence, AI-assisted YouTube import, localization, and the initial account authentication flow are working. Cloud recipe synchronization has not been implemented yet.

## Features

- Create, edit, and delete recipes.
- Store recipes, ingredients, instructions, images, and favorites locally with SwiftData.
- Import structured recipes from public YouTube videos through a protected backend.
- Generate imported recipe content in either English or Brazilian Portuguese.
- Search recipes and filter them by category.
- Prevent duplicate imports from the same video.
- Handle offline states, unavailable videos, cancelled imports, and exhausted AI quotas.
- Disable AI import temporarily when the free quota is unavailable.
- Switch between English and Brazilian Portuguese inside the app.
- Switch between system, light, and dark appearance.
- Create an account, confirm an email address, sign in, and restore an existing session with Supabase Auth.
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
│      ├── Supabase Auth ── User sessions  │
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

Recipes currently remain on the device. Supabase is used only for authentication at this stage. Per-user cloud storage and synchronization are planned for a later milestone.

## Repository structure

```text
mesa/
├── backend/                         # FastAPI endpoints and backend tests
├── mesa/
│   ├── Configuration/               # Local configuration templates
│   ├── Localization/                # Explicit app-language helpers
│   ├── Models/                      # SwiftData models and recipe store
│   ├── Services/                    # Auth, Supabase, and AI import services
│   ├── Theme/                       # Shared colors and visual tokens
│   └── Views/                       # SwiftUI screens and components
├── mesa.xcodeproj/                  # Xcode project
├── requirements.txt                 # Python dependencies
└── vercel.json                      # Vercel Function configuration
```

## Localization

Mesa currently supports:

- English (`en`)
- Brazilian Portuguese (`pt-BR`)

UI copy is stored in `mesa/Localizable.xcstrings`. The selected language is applied inside the app instead of relying only on the device language. AI-imported recipes also use the selected app language as their output language.

New user-facing text, validation messages, and errors should always be added in both languages.
