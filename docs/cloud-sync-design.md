# Mesa cloud sync and recipe sharing

## Ownership model

Mesa separates authorship from a user's saved collection:

- `recipes.author_id` is the account that created the recipe and never changes.
- `recipe_saves` places an existing recipe in another user's collection without copying it and stores per-user state such as `is_favorite`.
- `profiles` contains the public-facing name and deterministic avatar configuration needed to credit an author.
- `recipe_shares` contains revocable share tokens. A later migration will add narrowly scoped database functions to redeem them safely.

This means a shared recipe can display its original author's name and Lorelei avatar in every collection.

## Local and cloud responsibilities

Supabase is the account's source of truth. SwiftData remains an offline cache so the app opens quickly and recipes remain readable without a connection.

The first synchronization version will use `updated_at` with last-write-wins conflict resolution. Local writes are saved immediately and queued for upload. On sign-in, the app downloads authored and saved recipes, merges them by UUID, and offers to upload recipes that existed locally before the account was connected.

## Sharing flow (later milestone)

1. The author creates a revocable `recipe_shares` token.
2. Mesa generates an HTTPS universal link containing only that token.
3. The recipient opens a read-only preview.
4. After the recipient chooses Save, a security-definer database function validates the token and inserts one `recipe_saves` row.
5. Normal RLS then allows the recipient to read the recipe while update/delete permissions remain with the author.

Raw tables must never be made publicly readable merely to support a share link.
