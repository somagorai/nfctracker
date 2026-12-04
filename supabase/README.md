# Watto! on Supabase

Everything here works on Supabase's free plan.

## How accounts work

- **No sign-up.** The first time someone opens Watto!, the app calls `signInAnonymously()`, which creates an account for that browser with no email or password. The account is kept in the browser's storage.
- **Each person only sees their own data.** Row level security on every table checks `auth.uid()`. Anonymous users get the `authenticated` role, so the same rules apply to them.
- **Stickers and widgets don't sign in.** They call two database functions with the publishable key:
  - `log_tap(p_tag, p_source)` logs a tap. The 10-character tag code is the secret, so only someone holding the sticker's code can log to it.
  - `today_status(p_key, p_module)` returns what a widget shows. It reads only one module, using the person's widget key from the Profile tab.
- **Limits are enforced in the database**: at most 2 active bottles and 4 active vitamins per person.
- **Trade-off of having no sign-up:** if someone clears their browser data or switches phones, Watto! starts a fresh account. On iPhone, a site added to the Home Screen may keep its own storage separate from Safari. So add Watto! to the Home Screen first, then do the onboarding inside the Home Screen app.

## Set up (about 10 minutes)

1. **Create a project** at supabase.com (the free plan is fine).
2. **Turn on anonymous sign-ins:** Authentication → Sign In / Providers → turn on **Allow anonymous sign-ins**.
3. **Create the tables:** open the SQL Editor, paste all of `migrations/20261203000000_watto_init.sql` and run it.
4. **Copy your keys:** in Project Settings → API Keys, copy the **Project URL** and the **publishable key** (`sb_publishable_...`). The legacy `anon` key also works. Paste both into `config.js` at the root of this repo. Both are safe to commit, because the security rules do the protecting. Never put the secret or `service_role` key in the app.
5. **Host the app.** The app has to be served over https; it won't work as a file opened from your computer. GitHub Pages works: Settings → Pages → deploy from the `main` branch.
6. **Recommended:** Supabase strongly recommends turning on CAPTCHA (Authentication → Attack Protection) when anonymous sign-ins are on, to stop bots from creating accounts. It's optional for a small class study.

The claude.ai preview of Watto! can't reach Supabase. It always runs in "this browser only" mode.

## Connect a sticker: iPhone Shortcut

Make one shortcut called **Watto Log** that receives the tag code as its input:

1. **Get Contents of URL**
   - URL: `https://YOUR-PROJECT.supabase.co/rest/v1/rpc/log_tap`
   - Method: **POST**
   - Headers:
     - `apikey`: your publishable key
     - `Content-Type`: `application/json`
     - Only if you use the legacy `anon` key (it starts with `eyJ`), also add `Authorization`: `Bearer` + the same key. Don't send a `sb_publishable_` key in `Authorization`.
   - Request Body: **JSON**, with one field `p_tag` (Text) set to **Shortcut Input**.
2. Optional: **Show Notification** with the `name` from the result, so a tap shows "Desk bottle".
3. **Share it once:** open the shortcut's share menu → **Copy iCloud Link**, and paste the link into `shortcutUrl` in `config.js`. The app then shows an **Add Watto Log shortcut** button in onboarding, in the Connect tag pop-up and in Profile, next to a short safety note and Soma's contact (sgorai@uw.edu).

Then, for each sticker: Shortcuts → **Automation → New → NFC** → scan the sticker → **Run Shortcut: Watto Log**, with that item's tag code (from the Watto! app) as the input → turn on **Run Immediately**.

What the function returns:

```json
{ "ok": true, "kind": "water", "name": "Desk bottle", "amount_ml": 125, "taken_at": "..." }
{ "ok": true, "kind": "vitamin", "name": "Vitamin D3", "doses_today": 2, "doses_per_day": 1, "extra": true }
{ "ok": false, "reason": "duplicate" }    // same sticker read twice within 15 seconds
{ "ok": false, "reason": "unknown_tag" }  // deleted item or a mistyped code
```

The first successful tap also marks the item's tag as **Connected** in the app.

## Connect a sticker: Android

Write this link onto the sticker with the free NFC Tools app (Write → Add a record → URL):

```
https://YOUR-SITE/?tap=TAG_CODE
```

Tapping the sticker opens Watto!, which logs the tap (`p_source = 'link'`) and removes the code from the address bar.

## Widgets: what `today_status` returns

```json
{ "ok": true, "module": "water", "glasses": 4.5, "goal_glasses": 8, "done": false, "has_items": true }
{ "ok": true, "module": "vitamins", "done": false, "has_items": true,
  "items": [ { "name": "Vitamin D3", "doses": 1, "taken": 1, "overdue": false } ] }
```

The Scriptable widget script calls `POST /rest/v1/rpc/today_status` with `{"p_key": "...", "p_module": "water"}` or `"vitamins"`, using the same headers as the Shortcut.

## Tables

| Module | Table | What it holds |
|---|---|---|
| Core | `profiles` | name, widget key, time zone, onboarded |
| Water | `water_settings` | daily goal in ml (4 to 16 glasses of 250 ml) |
| Water | `bottles` | up to 2 per person: name, amount per tap, tag code, connected |
| Water | `water_logs` | one row per tap |
| Vitamins | `vitamins` | up to 4 per person: name, dose, unit, 1 to 3 times a day, on-time window, tag code |
| Vitamins | `vitamin_logs` | one row per tap |

- **Deleting** an item sets `deleted_at`, so its history stays in the trends. "Clear all data" in the app deletes the rows for real.
- **On time, off time, missed and extra** are worked out from the logs, never stored. Changing a vitamin's time re-scores past days.
- **For the paper:** Table Editor → choose a table → Export to CSV.
