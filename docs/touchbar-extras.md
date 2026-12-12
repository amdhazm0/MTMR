# Touch Bar extras: guide

This guide covers the "Touch Bar extras" build of MTMR and the ready-made config
[`presets/touchbar-extras.json`](../presets/touchbar-extras.json).

[العربي تحت ⬇](#بالعربي)

- [Install the app](#install-the-app)
- [Install the config](#install-the-config)
- [What's on the bar](#whats-on-the-bar)
- [Change it to suit you](#change-it-to-suit-you)
- [Troubleshooting](#troubleshooting)

## Install the app

1. Download `MTMR-touchbar-extras.zip` from the [release page](https://github.com/amdhazm0/MTMR/releases/tag/v0.29.1-touchbar-extras.1),
   unzip it and move `MTMR.app` to **Applications**. If stock MTMR is running, quit it first.
2. The build is ad-hoc signed and **not notarized**. The first time, right-click `MTMR.app`,
   choose **Open**, then **Open** again. Or run this in Terminal:
   ```
   xattr -dr com.apple.quarantine /Applications/MTMR.app
   ```
3. Open **System Settings → Privacy & Security → Accessibility** and turn **MTMR** on. Key buttons
   (F1–F12, shortcuts), command buttons and typing mode need it.
4. Leave **automatic updates off**. Don't use *Check for Updates…*: the official updater would
   replace this build with stock MTMR.
5. Optional: in the MTMR menu, turn on **Start at login**.

## Install the config

You have two options.

- **Load Preset (easiest):** click the MTMR icon in the menu bar, then **Load Preset → Developer**.
  This is the same bar in a general form. It covers more editors and terminals, uses `npm run dev`
  instead of `pnpm dev`, and has no folder button.
- **This exact config:** download
  [`touchbar-extras.json`](../presets/touchbar-extras.json) (it is also attached to the release).
  Then, in Terminal:
  ```
  cp ~/Library/Application\ Support/MTMR/items.json ~/Library/Application\ Support/MTMR/items.before-extras.json
  cp ~/Downloads/touchbar-extras.json ~/Library/Application\ Support/MTMR/items.json
  ```
  MTMR reloads the file by itself. The first command keeps a copy of your old bar.

Then turn on **Native Touch Bar while typing** in the MTMR menu (see [Typing mode](#typing-mode)).

## What's on the bar

The bar changes with the app in front. Each item can carry a `matchAppId` regular expression
that says in which apps it shows.

### In normal apps

| Item | What it does |
|---|---|
| **Greeting** | "☀️ Good morning, *name*" by time of day: morning from 5:00, afternoon from 12:00, evening from 17:00, night from 22:00. |
| **Dock** | Your running apps. Tap one to switch to it. |
| **Music + pet** | The song playing in Music, Spotify or a browser tab (YouTube and others). While nothing plays, a pixel cat lives here with its house (see [Pet and house](#pet-and-house)). |
| **Battery** | Battery level. |

### In code editors (Antigravity, VS Code)

| Button | Shortcut | Does |
|---|---|---|
| ▶ | ⌃F5 | Run without debugging |
| 🐞 (panel) | | Opens the debug panel: Start/Continue (F5), Step Over (F10), Into (F11), Out (⇧F11), Breakpoint (F9), Stop (⇧F5). Long press = F5 |
| ■ | ⇧F5 | Stop |
| ↻ | ⇧⌘F5 | Restart |
| 📄🔍 | ⌘P | Quick open a file |
| 🔍 | ⇧⌘F | Search in all files |
| ⌘ | ⇧⌘P | Command palette |
| 💾 | ⌘S | Save |
| ✨ (panel) | | Opens the code panel: Format (⇧⌥F), Go to Definition (F12), References (⇧F12), Rename (F2), Select next (⌘D), Move line up and down (⌥↑ ⌥↓), Split (⌘\\), Sidebar (⌘B). Long press = Format |
| 💬 | ⌘/ | Comment or uncomment the line |
| >_ | ⌃` | Show or hide the terminal |
| ⑂ | ⌃⇧G | Source control (git) |

### In terminals (Tabby, Terminal)

| Button | Does |
|---|---|
| **Ctrl+C** | Stops the running command |
| **Clear** | ⌘K, clears the screen |
| **Tab** | ⌘T, new tab |
| **pnpm dev**, **git status**, **git pull** | Type the command and press Return |
| 📁 | Opens `~/workspace` in Finder |

### Always on the right

| Item | What it does |
|---|---|
| **fn** | Tap to open F1–F12. ✕ closes it. |
| **Language** | 🌐 plus the current keyboard language: "عربي" for Arabic, "EN" for English. Tap to switch. |
| **‹ (controls)** | Opens brightness and keyboard-light sliders, previous / play / next, mute and a volume slider. |
| **Clock** | 12-hour time (`h:mm`). |

### Pet and house

- The cat walks around the yard, sits, eats from its bowl (it refills after about 2 minutes),
  kicks its ball and visits the house.
- The chimney smokes. By day there is a sun and sometimes a butterfly; at night there is a moon
  with stars, and the window lights up.
- After 1 minute without using the Mac, the cat goes home to sleep ("z Z" at the window). It
  comes out when you are back.
- Tap it and it hops with a ❤️.
- It is cheap: it moves 6 times a second, once a second while it sleeps, and stops when it is
  not on screen.

### Typing mode

With **Native Touch Bar while typing** on (MTMR menu), the app's own Touch Bar shows while you
type in a text field: suggestions, emoji and formatting. This works in apps and in web pages in
Chrome, Edge, Brave and Arc, such as WhatsApp Web or Gmail. When you leave the field, MTMR's bar
comes back.

In apps where you want MTMR's bar even while typing (editors and terminals), bring the app to the
front and choose **Keep MTMR while typing in current app** in the menu.

## Change it to suit you

The easiest way is **Customize Touch Bar…** (⌘, in the MTMR menu). Pick an item to change it,
drag to reorder, **+** to add, then **Save**. Or edit `items.json` directly (**Edit Preset File…**).

### Your name in the greeting

The config has no name, so the greeting uses the first name of your Mac account. To set one,
change the greeting item:

```json
{ "type": "greeting", "name": "Sam", "language": "en", "emoji": true }
```

`"language": "ar"` gives an Arabic greeting ("صباح الخير يا Sam").

### The pet

On the `music` item:

```json
"pet": "cat",       // "cat", "dog", "dino", or leave it out for no pet
"petHouse": true    // false = only the pet, without the house and yard
```

Give the music item a `"width"` (the config uses 200) so the pet has room to walk.

### Which apps get the editor and terminal bars

Every editor button has:

```json
"matchAppId": "^(com\\.google\\.antigravity-ide|com\\.microsoft\\.VSCode)$"
```

and every terminal button has:

```json
"matchAppId": "^(org\\.tabby|com\\.apple\\.Terminal)$"
```

The normal-app items (greeting, dock, music, battery) use the opposite, "every app except these":

```json
"matchAppId": "^(?!(com\\.google\\.antigravity-ide|com\\.microsoft\\.VSCode|org\\.tabby|com\\.apple\\.Terminal)$).*"
```

To add an app, add its bundle id to all three lists. Remember that the `.` must be written `\\.`.
To find an app's bundle id:

```
osascript -e 'id of app "Cursor"'
```

Common ids: Cursor `com.todesktop.230313mzl4w4u92`, VSCodium `com.vscodium`,
iTerm2 `com.googlecode.iterm2`, Warp `dev.warp.Warp-Stable`, Ghostty `com.mitchellh.ghostty`.

### Your own command buttons

A button that types a command:

```json
{
  "type": "staticButton",
  "title": "npm test",
  "matchAppId": "^(org\\.tabby|com\\.apple\\.Terminal)$",
  "actions": [ { "trigger": "singleTap", "action": "typeText", "text": "npm test" } ]
}
```

`"pressReturn": false` types the text without running it. The text is typed correctly even while
the keyboard is set to Arabic.

A button with a keyboard shortcut:

```json
{ "type": "staticButton", "title": "", "image": { "systemName": "square.and.arrow.down" },
  "actions": [ { "trigger": "singleTap", "action": "keyCombo", "keycode": 1, "modifiers": ["command"] } ] }
```

- Key codes: A 0, S 1, D 2, F 3, B 11, K 40, P 35, T 17, / 44, ` 50, G 5, C 8, F5 96, F9 101,
  F10 109, F11 103, F12 111, ↑ 126, ↓ 125.
- Modifiers: `command`, `shift`, `option`, `control`.
- `image.systemName` is any SF Symbols name.

Open a folder or a website:

```json
"actions": [ { "trigger": "singleTap", "action": "openUrl", "url": "~/Projects" } ]
```

Triggers: `singleTap`, `doubleTap`, `tripleTap`, `longTap`.

### The language label

```json
{ "type": "inputsource", "style": "label", "labels": { "ar": "عربي" } }
```

Key `ar`, `en`, `fr`…: the label shown for that language. Without `labels` it shows the language
code ("EN", "AR"). Without `"style": "label"` it shows the flag/icon, like stock MTMR.

### A GIF

```json
{ "type": "animatedImage", "source": { "filePath": "~/Pictures/cat.gif" }, "width": 60 }
```

More item types and options are in the [README](../README.md).

## Troubleshooting

| Problem | Fix |
|---|---|
| "MTMR can't be opened" | Right-click → Open, or the `xattr` command in [Install the app](#install-the-app). |
| Buttons for keys or commands do nothing; typing mode doesn't switch | Accessibility: turn MTMR off and on again in Privacy & Security → Accessibility. The MTMR menu shows "(needs Accessibility)" when it is missing. |
| The bar shows "bad preset" | `items.json` has a JSON mistake. Fix it with **Edit Preset File…**, or put your backup back. |
| Editor buttons don't show | Your editor's bundle id isn't in the `matchAppId` lists. See [above](#which-apps-get-the-editor-and-terminal-bars). |
| MTMR turned into the old version | An automatic update installed stock MTMR. Download this build again and keep updates off. |

---

## بالعربي

**التثبيت**

1. نزّل `MTMR-touchbar-extras.zip` من [صفحة الإصدار](https://github.com/amdhazm0/MTMR/releases/tag/v0.29.1-touchbar-extras.1)، وفكّه، وانقل `MTMR.app` لمجلد Applications.
2. أول مرة: كليك يمين على البرنامج ← **Open** ← **Open**، لأن البرنامج مش موقّع من Apple. أو شغّل في Terminal الأمر ده: `xattr -dr com.apple.quarantine /Applications/MTMR.app`
3. فعّل MTMR من **System Settings ← Privacy & Security ← Accessibility**. من غير الإذن ده زراير F1–F12 والاختصارات والأوامر ووضع الكتابة مش هتشتغل.
4. سيب **التحديث التلقائي مقفول**، لأن التحديث الرسمي هيرجّع النسخة القديمة ويشيل الإضافات دي.

**تركيب الإعدادات**

- **الأسهل:** من أيقونة MTMR فوق ← **Load Preset ← Developer**.
- **نفس ملفي بالظبط:** نزّل [`touchbar-extras.json`](../presets/touchbar-extras.json) وحطه مكان `~/Library/Application Support/MTMR/items.json`. الأوامر مكتوبة فوق في قسم "Install the config".

**اللي على الـ Touch Bar**

- **في البرامج العادية:** تحية باسمك حسب الوقت، والـ Dock، والأغنية اللي شغالة، ولما مفيش أغنية بتظهر قطة ليها بيت. القطة بتاكل وبتلعب بالكورة، ولما تسيب الجهاز دقيقة بتنام جوه البيت. لو دوست عليها بتنط.
- **في محرر الأكواد (VS Code و Antigravity):** تشغيل، ولوحة Debug، وإيقاف، وإعادة تشغيل، وفتح ملف، وبحث، وCommand Palette، وحفظ، ولوحة كود (Format و Rename و Definition…)، وتعليق، وTerminal، وGit.
- **في التيرمنال:** Ctrl+C، وClear، وتاب جديد، وزراير بتكتب `pnpm dev` و`git status` و`git pull` وتشغّلها، وزرار بيفتح فولدر المشاريع.
- **على اليمين دايمًا:**
  - fn (F1–F12)
  - زرار اللغة (عربي/EN)، دوسة عليه بتغيّر اللغة
  - ‹ لوحة الإضاءة والصوت والموسيقى
  - الساعة
- **وضع الكتابة:** من قايمة MTMR شغّل **Native Touch Bar while typing**. ساعتها لما تكتب في أي خانة، حتى لو في واتساب ويب على Chrome، هيظهر الـ Touch Bar الأصلي بتاع البرنامج بالاقتراحات والإيموجي.

**التعديل**

- افتح **Customize Touch Bar…** من القايمة. تقدر تغيّر أي حاجة من غير ما تلمس الملف:
  - اسمك في التحية: خانة **Name**
  - نوع الحيوان: قطة أو كلب أو ديناصور
  - البيت: شغّال أو مقفول
  - أوامر التيرمنال
- عشان تضيف محرر أو تيرمنال تاني، حط الـ bundle id بتاعه في `matchAppId`. تعرفه بالأمر ده: `osascript -e 'id of app "اسم البرنامج"'`. التفاصيل في قسم "Which apps get the editor and terminal bars" فوق.
