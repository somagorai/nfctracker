# Watto!

A behavioral-design prototype: NFC stickers on your water bottle and vitamin jars, tapped with your phone to log intake, plus a mobile web app that shows quiet status widgets and trends.

## What's here

- `index.html` – the Watto! web app (single file, no build step). Open it in a browser or host it on any static host (GitHub Pages, Vercel, Netlify).

## The app

- **Onboarding**: add up to 2 bottles and up to 4 vitamins, then connect each one's NFC tag. No sign-up.
- **Home**: two quiet widgets (water: done or not; vitamins: one dot per vitamin) and a weekly view with two rings per day. The outer ring is water. The inner ring has one section per scheduled vitamin dose.
- **Water**: today's progress in glasses, bottles and their tags, a daily goal (default 8 glasses), and trends for 7 or 30 days.
- **Vitamins**: today's status per dose, the user's own vitamins (name, dose, times a day, on-time window), and trends for on-time, off-time, missed and extra doses.
- **Profile**: tag status, widget setup, CSV export, sample data, and prototype tools for simulating a tag tap.

## Current state

This is a prototype. Data is stored in the browser's localStorage on one device. The planned next step is a Supabase backend so that:

- an iPhone Shortcuts NFC automation (or an Android tag link) logs each tap through a `log_tap(tag_code)` function,
- two Scriptable widgets read `today_status(widget_key, module)` for the home screen,
- classmates' data can be collected for the study and exported as CSV.

Water and vitamins are separate modules with separate data, so either works without the other.
