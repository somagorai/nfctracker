# Watto!

A behavioral-design prototype: NFC stickers on your water bottle and vitamin jars, tapped with your phone to log intake, plus a mobile web app that shows quiet status widgets and trends.

## What's here

- **`index.html`**: the Watto! web app. It's one file with no build step.
- **`config.js`**: your Supabase URL and publishable key. Leave them empty and the app keeps data in the browser only.
- **`supabase/migrations/`**: the database. It holds the tables, row level security, the 2-bottle and 4-vitamin limits, and the `log_tap` and `today_status` functions.
- **`supabase/README.md`**: setup steps, the iPhone Shortcut and Android link for the stickers, and what the widgets read.

## The app

- **Onboarding**: add up to 2 bottles and up to 4 vitamins, then connect each one's NFC tag. No sign-up.
- **Home**: two quiet widgets (water: done or not; vitamins: one dot per vitamin) and a weekly view with two rings per day. The outer ring is water. The inner ring has one section per scheduled vitamin dose.
- **Water**: today's progress in glasses, bottles and their tags, a daily goal (default 8 glasses), and trends for 7 or 30 days.
- **Vitamins**: today's status per dose, the user's own vitamins (name, dose, times a day, on-time window), and trends for on-time, off-time, missed and extra doses.
- **Profile**: tag status, widget setup, CSV export, sample data, and prototype tools for simulating a tag tap.

## Accounts

There's no sign-up. Each browser gets an anonymous Supabase account the first time it opens Watto!, and row level security keeps each person's data private. Stickers log taps through `log_tap(tag_code)`, and the home screen widgets read `today_status(widget_key, module)`. Neither one needs a session.

Water and vitamins are separate modules with separate tables, so either one works without the other.

See `supabase/README.md` to set it up.
