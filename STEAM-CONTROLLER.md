# Steam Controller (2026) support for NX2Apple

This fork adds support for the **2026 Valve Steam Controller** to the iOS builds of
[NX2Apple](https://github.com/LNPANDY/NX2Apple). It is a fork with a small set of changes on top of
upstream. Everything else is upstream's work.

## What it adds

- The Steam Controller connects over **Bluetooth** and plays as a normal gamepad in the NX2Apple shell
  (menus) and inside games.
- A **Steam Controller (2026)** switch in the shell's **Controllers** screen. It is on by default.
  Other controllers keep working as before.
- A small MIT-licensed Swift package, [`SteamControllerKit`](SteamControllerKit/), that reads the controller
  and turns off its keyboard-and-mouse ("lizard") mode so iOS sees a gamepad.
- A Bluetooth permission text in the app that mentions the Steam Controller.
- Builds started with `swift run` from a source checkout now use that checkout's own `frontend-ios` folder.

It was tested with the 2026 Steam Controller on an iPhone running iOS 26.

## Pairing

1. Turn the controller off.
2. Hold **RB + B + Steam** for about 10 seconds while turning it on.
3. Pair it in **Settings > Bluetooth** on the iPhone.
4. Open NX2Apple and check the **Controllers** screen. Leave **Steam Controller (2026)** switched on.

If it types letters instead of acting like a gamepad, turn the controller off and on again beside the
phone and leave the switch on.

## Build notes

- Use Xcode 27.2 on a Mac.
- Start the frontend from this checkout with `swift run`. Do not use a separately installed
  `/Applications/NX2Apple.app`, because it builds upstream's code, not these changes.
- Install on the iPhone with **Install on device** over a USB cable.
- General build steps are in [BUILDING.md](BUILDING.md), as upstream has them.

You need your own legally obtained game files. This fork does not include any games or links to them.

## Credits and license

- Upstream project: [LNPANDY/NX2Apple](https://github.com/LNPANDY/NX2Apple), MIT license. Its `LICENSE` and
  `NOTICE` files are kept unchanged.
- `SteamControllerKit` follows the report layout of the zlib-licensed Triton driver in
  [SDL 3](https://github.com/libsdl-org/SDL). No SDL source is copied. See
  [SteamControllerKit/CREDITS.md](SteamControllerKit/CREDITS.md).
- Steam Controller is a trademark of Valve. This fork is not affiliated with Valve or Nintendo.
