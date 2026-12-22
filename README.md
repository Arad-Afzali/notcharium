# Terrarium Notch

A small Mac app that turns the menu bar around the MacBook's notch into a quiet
status light.

- **Colour along the menu bar:** CPU comes in from the left corner, GPU from the
  right, and memory spreads from the notch to both sides. The colour ends at the
  number: at 50% it reaches halfway. It turns amber, then red, when the Mac is busy.
- **Two rings beside the notch:** Claude's usage on the left, Antigravity's on the
  right. The outer line is the week, the inner line the 5-hour session. The rings
  turn grey when no new numbers arrive.

Both stand still, like the notch itself: they look the same on every desktop and in
full-screen apps, and do not move while those slide past. The app never takes a click
or the keyboard. The leaf in the menu bar switches the rings and the colour on and off.

## Needs

- A MacBook with a notch, macOS 14 or later, and Xcode to build it.
- For the rings: [Agent Terrarium](https://github.com/Arad-Afzali/agent-terrarium)
  running on the same Mac. The colour works without it.

## Build and open

    ./build.sh
    open "build/Terrarium Notch.app"

Tests: `tests/run.sh`. To check the app on the real screen, from a normal desktop:
`"build/Terrarium Notch.app/Contents/MacOS/TerrariumNotch" --test`

## What it reads

- The load comes from macOS itself, every 2 seconds, and needs no permission.
- The usage comes from the file Agent Terrarium keeps on this Mac,
  `~/.agent-terrarium/state.json`. The app only reads it, and uses only the two
  usages in it, not the chats or anything else.
- It opens no network connection.

## Files

| File | What it does |
|---|---|
| `Sources/App.swift` | starts everything, the two-second timer, the menu bar icon |
| `Sources/Load.swift` | reads CPU, GPU and memory, and picks their colours |
| `Sources/Usage.swift` | reads the usage |
| `Sources/Screen.swift` | finds the notch; the see-through window and the fixed layer that holds it |
| `Sources/GlowWindow.swift` | draws the colour, as light, so white menu words stay white |
| `Sources/RingsWindow.swift` | draws the rings |

Only Apple's own frameworks are used. The fixed layer needs a few private macOS
functions (`FixedLayer` in `Sources/Screen.swift`), so this could not go in the App
Store. If a macOS update removes them, the app still works, but slides with the desktops.
