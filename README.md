# Pip & Friends · 3D desktop pets for macOS

![Pip the elephant, a Maine Coon kitten, a golden retriever puppy and bluebirds on a grassy Mac desktop](docs/pip-and-friends.png)

Pip & Friends is a native Mac menu bar app that gives an elephant, a kitten and a puppy a little stretch of grass along the bottom of your screen. They roam on their own, chase butterflies, share a soccer ball and curl up for naps. Bluebirds fly in and sometimes settle on a sleeping pet. Three ducklings swim in a little pond at the left edge of the grass.

**[Download Pip for Apple silicon](https://github.com/Athyuth/pip-and-friends/releases/latest/download/Pip.zip)** · [Build from source](#build-from-source) · [Report a bug](https://github.com/Athyuth/pip-and-friends/issues)

## Getting started

1. On an Apple silicon Mac running macOS 14 or later, download and unzip `Pip.zip`.
2. Move `Pip.app` to Applications and open it. The release is ad hoc signed and has no Apple notarization. If macOS blocks it, you can [build locally](#build-from-source).
3. Look for the **paw print** in the menu bar. Open it and choose **Together → Soccer** to start a game.

## Meet the team

![Pip, the kitten and the puppy play soccer as three bluebirds fly overhead and a butterfly flutters nearby](docs/soccer-with-bluebirds-and-butterfly.gif)

Pip sweeps the ball with his trunk. The kitten bats it with a front paw, and the puppy pushes it forward. When a butterfly floats by, any nearby pet can join the chase. Watch what happens when it lands on Pip’s trunk.

At snack time, **Feed All** brings Pip sugarcane, the kitten a bowl of milk and the puppy a bowl of food. Choose **Cuddle** to watch them settle down together, then wake up one at a time.

## Menu bar controls

<img align="right" src="docs/menu-bar.png" width="310" alt="Pip and Friends menu bar controls for pet size, feeding, sleep, bluebird count and group activities">

- **Portrait** — Show or hide that pet.
- **Heart, fork and moon** — Pet, feed or put a friend to sleep.
- **More (…)** — Choose activities or enable cursor following. Free roaming is the default.
- **− / +** at the top — Resize the pets together.
- **Bluebirds − / +** — Choose one to six birds. The power button hides the flock.
- **Ducklings − / +** — Choose one to five ducklings. They follow Pip in single file, play tag with the kitten and puppy, and snuggle up for naps. When they wake, one slides down Pip’s trunk. He walks them back to the pond and gives them a playful shower. Use the walking figure to start a trip, the waves to call them back, the leaf to feed peas, and power to hide the pond.
- **Together** — Play soccer, start a chase, cuddle or feed everyone.
- **Hide All** — Clear the desktop and bring everyone back later.

You can also drag a pet to move it, right-click for its menu or Shift-click to toss a ball.

<br clear="right">

![Three ducklings in the pond at the left end of the grass](docs/pond.png)

## Automatic exit under high load

Pip checks total Mac CPU usage and available GPU utilization once a second. If either stays above 85% for three seconds, the characters dissolve into particles and Pip quits. Other apps can trigger this even when Pip is idle. Reopen Pip to bring the pets back.

On Macs that do not report GPU utilization, CPU monitoring still works. The readings stay on the Mac.

## Build from source

Use macOS with a recent Swift compiler and the macOS SDK from Xcode or its Command Line Tools. The build targets macOS 14 and compiles for the current Mac’s architecture.

```sh
git clone https://github.com/Athyuth/pip-and-friends.git
cd pip-and-friends
bash Source/build.sh
open Pip.app
```

The script creates `Pip.app` and `Pip.zip` in the project directory. All runtime assets are included. Python is only needed to regenerate them.

## Inside the app

| Source | What it does |
| --- | --- |
| [main.swift](Source/main.swift) | AppKit windows, Pip’s SceneKit rig, butterfly flight and soccer physics |
| [Companion.swift](Source/Companion.swift) | Kitten and puppy poses, paw movement and tails |
| [Family.swift](Source/Family.swift) | Shared chases, passes, cuddles and wake-up timing |
| [Birds.swift](Source/Birds.swift) | Independent bird flight, perching and the animated lawn |
| [Pond.swift](Source/Pond.swift) | Duckling walks, tag, naps, swimming, feeding and splashes |
| [LoadGuard.swift](Source/LoadGuard.swift) | CPU and GPU sampling, particle effect and automatic exit |
| [Popover.swift](Source/Popover.swift) | Menu bar controls and live pet status |

The app uses transparent panels, reads pointer position for cursor following and checks window geometry to locate the Dock. Preferences are stored locally. No account or network service is needed to play.

To regenerate the characters and sneeze sound with Python 3 and NumPy installed, run these commands from the project root.

```sh
cd Source
python3 elephant.py
python3 characters.py
python3 sneeze.py
```

## Test on macOS

Run `bash Tests/run.sh` from the repository root in a logged-in Mac desktop session. A temporary build opens the pets using separate preferences, simulates interactions and closes when the checks finish.

Use `bash Tests/run.sh --all` to include a performance check. It reports the median of five 120-update batches after a warm-up, first with three birds and then without birds. Both runs include the three ducklings. These timings measure animation updates, excluding display refresh and GPU completion.

Run `bash Tests/run.sh --overload` to simulate high GPU readings and watch the test app dissolve and quit. This does not generate a heavy workload.
