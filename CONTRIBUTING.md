# Contributing

## Tell me what went wrong

Perch is new, and a problem you report is a real help. [Fill in the short form](https://github.com/saifahmeddd/perch/issues/new?template=problem.yml), or open an empty issue for an idea or a question.

## Make a bird

You need any pixel editor, and no code.

1. Copy the folder `Birds/pip` to `Birds/<your bird>`.
2. Draw over `sheet.png`. It is one row of frames, each 16 pixels wide and 15 high, on a transparent background. Use as many frames as you like. The bird looks **left**; Perch turns her round when she goes right. Her feet touch the bottom row.
3. Change `bird.json`: the name, your name, and which frames belong to which pose. The first frame is 0.

| Pose | When | Frames |
|---|---|---|
| `sit` | Most of the time | 1 |
| `blink` | Now and then while sitting | 1 |
| `walk` | Wandering | 2 or more |
| `nap` | When you are away, or it is late | 2 or more |
| `fly` | On her way to you, in your hand, and trying to get off the ground | 2 or more |
| `hop` | "It is finished!" | 2: in the air, on the ground |
| `note` | Waiting with news | 1 |
| `beg` | You are dragging a file | 1 |

To see her on your own screen, put the folder in `~/Library/Application Support/Perch/Birds`, open Perch again, right-click the bird and choose **Bird**.

Then open a pull request with the folder and a line for the table in the README. `swift test` checks that every bird loads.

## Change the code

```sh
swift test
scripts/build-app.sh --quick && open dist/Perch.app
```

- `Sources/PerchCore` is everything she does, without a single window. All of it is tested.
- `Sources/Perch` draws it.
- `Sources/perch-notify` is the small program that Claude, Codex and your shell call.

Perch stays small on purpose: five switches, at most four buttons, no settings window, no internet, no other packages. The best changes make something she already does better.

Good first changes: a new bird, or keeping watch on another coding agent.
