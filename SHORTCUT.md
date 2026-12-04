# Building the Watto Log shortcut (once, by Soma)

Everyone else adds this shortcut from the **Add Watto Log shortcut** button in Watto!. It only has to be built once, on an iPhone or a Mac, then shared as an iCloud link.

1. **Open Shortcuts.** It's Apple's app, with an icon of two overlapping squares. If it's missing, get it from the App Store (search "Shortcuts").
2. **Start a new shortcut.** In the **Shortcuts** tab, tap **+** at the top right. Don't add a trigger: this one has to work with anyone's stickers.
3. **Name it.** Tap "New Shortcut" at the top → **Rename** → type `Watto Log` exactly.
4. **Add the request.** Tap **Add Action** (or the search bar at the bottom), search **Get Contents of URL** and add it.
   - URL: `https://bxuplbpzlradtkcgbeqx.supabase.co/rest/v1/rpc/log_tap`
   - Tap the small arrow on the action to show more options.
   - **Method:** POST
   - **Headers** → Add new header → key `apikey`, value `sb_publishable_nxY-eEk8TKsOic4Gv9hlXg_gpUUGLmp`
   - **Request Body:** JSON → Add new field → **Text** → key `p_tag`. For the value, tap it and choose the **Shortcut Input** variable.
   - If Shortcuts adds a line at the top such as "Receive Any input", leave it.
5. **Read the result.** Search **Get Dictionary Value** and add it under the request. Set it to: Get **Value** for **`name`** in **Contents of URL**.
6. **Show a message.** Search **Show Notification** and add it. Type `Logged ` and then insert the **Dictionary Value** variable, so a tap shows "Logged Desk bottle".
7. **Tap Done.**
8. **Share it.** Long-press Watto Log in the Shortcuts tab → **Share** → **Copy iCloud Link**. Put the link into `shortcutUrl` in `config.js` (or send it to Claude to add).

The publishable key is designed to be public. It can only call Watto!'s two public functions, and row level security keeps everyone's data private.
