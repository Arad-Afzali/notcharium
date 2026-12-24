# Notcharium

A small Mac app that turns the menu bar around the MacBook's notch into a quiet
status light.

![The menu bar with soft green, blue and purple light, and two small rings beside the notch](docs/bar.png)

When the Mac is busy, the colours reach further and turn amber or red:

![The same menu bar with longer amber and red light, and a warm glow at two points](docs/busy.png)

When the chip gets warm, two points on the top edge start to glow. If a fan turns on, its waves
carry the warmth away. This is one of the points close up:

![Three close-ups: a small gold glow, then orange waves that turn blue on their way out, then only pale blue waves](docs/fans.png)

Instead of the rings, a soft glow around the corners of the notch can show the usage:

![The same menu bar with a soft light around the corners of the notch, and no rings](docs/corner.png)

Point at the notch, and it grows into three widgets:

![The open panel with the Claude, Mac and Antigravity widgets, and a gear for the settings](docs/panel.png)

The pictures are drawn by the app's own code with sample numbers.

- **Colour along the menu bar:** CPU comes in from the left corner, GPU from the
  right, and memory spreads from the notch to both sides. The colour ends at the
  number: at 50% it reaches halfway. It turns amber, then red, when the Mac is busy.
- **Soft waves while a fan is on:** pale discs of light spread from one point, like a stone
  dropped in water. The left fan's point is between CPU and memory, the right one's between
  memory and GPU. A faster fan sends them more quickly. In Low Power Mode they
  move with fewer pictures a second, and they stand still when *Reduce motion* is on.
- **Warm glow when the chip is warm:** the same two points glow, gold at 55 °C and red at
  100 °C. The fans' waves then start in that colour and are ice blue on their way out. The glow
  is there without a fan too, and you choose at which temperature it starts.
- **Two rings beside the notch:** Claude's usage on the left, Antigravity's on the
  right. The outer line is the week, the inner line the 5-hour session. The rings
  turn grey when no new numbers arrive.
- **Or a corner glow instead of the rings:** only the 5-hour session, as a soft light
  around the corner of the notch. As more is used, it goes from the notch's lower corner up
  its side and out along the top of the screen. The colours are the widget's: green, amber
  when you use it faster than the time passes, red when it is all used. It gets faint when
  no new numbers arrive.
- **Three widgets when you hover:** point at the notch or a ring and the notch grows
  into a panel with Agent Terrarium's large Claude, Mac and Antigravity widgets. It
  closes when the mouse leaves. The rings or the glow hide while it is open. The gear at its
  top right opens Settings.

All of it stays in its place, like the notch itself: it looks the same on every desktop and in
full-screen apps, and does not move while those slide past. The app never takes the
keyboard, and takes clicks only on the open panel.

## Settings

The icon in the menu bar has the main switches and *Settings*. The gear in the panel opens
Settings too, and so does opening the app again while it runs.

- Start at login. macOS starts the app from where it is now, so switch this on again after
  moving it.
- The icon: it can be hidden, for a cleaner menu bar.
- The colour: CPU, GPU and memory one by one, and how strong. The strength counts for the fans
  and the warmth too.
- Fans and temperature: the waves and the warm glow on or off, the temperature where the glow
  starts (55, 65, 75 or 85 °C), and four sizes. *Try it* shows them for a few seconds while the
  Mac is cool.
- The usage: as rings or as the corner glow, Claude's and Antigravity's one by one.
- The panel: which of the three widgets, and how soon it opens.

<img src="docs/settings.png" width="400" alt="The Settings window with all its switches">

## Needs

- A MacBook with a notch, and macOS 14 or later.
- For the waves: a MacBook with fans. A MacBook Air has none, but the warm glow is made to
  work there too (not tried on one yet).
- For the rings, the corner glow and the usage widgets: [Agent Terrarium](https://github.com/Arad-Afzali/agent-terrarium)
  running on the same Mac. The colour, the fan waves and the warm glow work without it, and
  Settings can switch the usage off.

It fits every MacBook with a notch, 13 to 16 inches, at any resolution: it asks macOS where
the notch is, and everything follows its size. It is in daily use only on a 14-inch MacBook
Pro with a dark wallpaper. The other sizes are checked by tests and drawn pictures, not yet
on the real thing, so reports are welcome.

## Install

1. Download the `.dmg` from [Releases](https://github.com/Arad-Afzali/notcharium/releases),
   open it, and drag Notcharium to Applications.
2. Open it once. macOS stops it, because the app is not signed with a paid Apple developer
   account. Choose *Done*, not *Move to Trash*.
3. Go to System Settings, Privacy & Security, scroll down, and choose *Open Anyway*.

If you would rather not, build it yourself: then there is no such question.

## Build and open

This needs Xcode.

    git clone https://github.com/Arad-Afzali/notcharium.git
    cd notcharium
    ./build.sh
    open "build/Notcharium.app"

`./dmg.sh` packs it into a disk image. Tests: `tests/run.sh`. To check the app on the real screen, from a normal desktop:
`"build/Notcharium.app/Contents/MacOS/Notcharium" --test`
(with `--login` too, it also switches start at login on and off once).

## What it reads

- The load comes from macOS itself, every 2 seconds, and needs no permission.
- The fans' speeds come from the Mac's own controller, also every 2 seconds and without a
  permission, and the chip's temperature every 6 seconds. The app only reads them and cannot
  change a fan. The temperature is the average of the processor's or the graphics' sensors,
  whichever is hotter.
- The usage comes from the file Agent Terrarium keeps on this Mac,
  `~/.agent-terrarium/state.json`. The app only reads it, and uses only the usages
  and the Mac's heat, fans and swap in it, not the chats or anything else. The working
  days for the week's pace mark come from `config.json` beside it.
- For the panel it follows where the mouse is, which needs no permission. It sees no
  clicks and no keys in other apps.
- It opens no network connection. The panel's page may not load anything either.

## Files

| File | What it does |
|---|---|
| `Sources/App.swift` | starts everything, the two-second timer, the menu bar icon |
| `Sources/Settings.swift` | what can be chosen, the Settings window, start at login |
| `Sources/Load.swift` | reads CPU, GPU and memory, and picks their colours |
| `Sources/Usage.swift` | reads the usage |
| `Sources/Screen.swift` | finds the notch; the see-through window and the fixed layer that holds it |
| `Sources/GlowWindow.swift` | draws the colour, as light, so white menu words stay white |
| `Sources/RingsWindow.swift` | draws the rings |
| `Sources/CornerWindow.swift` | draws the corner glow |
| `Sources/FansWindow.swift` | reads the fans and the temperature, and draws the waves and the warm glow |
| `Sources/PanelWindow.swift` | the panel that grows out of the notch, and the hovering |
| `Sources/Icon.swift` | draws the menu bar icon |
| `icon/build.sh` | draws the app's icon, `Resources/AppIcon.icns` |
| `pictures/make.sh` | draws the pictures in `docs/`, and one of every MacBook size in `build/sizes` |
| `panel/build.py` | builds `Resources/panel.html` from Agent Terrarium's widgets |

When a widget changes in Agent Terrarium, run `/usr/bin/python3 panel/build.py` and build
the app again. It expects the `agent-terrarium` folder beside this one.

Only Apple's own frameworks are used. The fixed layer needs a few private macOS
functions (`FixedLayer` in `Sources/Screen.swift`), so this could not go in the App
Store. If a macOS update removes them, the app still works, but slides with the desktops.

## Licence

MIT, see `LICENSE`. This is a personal project. It is not made by, or connected with,
Anthropic, Google or Apple; their product names only say whose usage is shown.
