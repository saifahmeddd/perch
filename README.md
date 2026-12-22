# Perch

A tiny pixel bird that sits on your windows. She comes to get you when Claude, Codex, a download or a long command finishes, and holds the files you hand her.

<img src="docs/perch.svg" width="640" alt="A small green pixel bird sleeps on a window. Claude finishes in another window, and the bird flies over, hops and says: Claude finished in shop">

You start something slow, look at something else, and come back twenty minutes after it needed you. A notification is easy to miss. A bird hopping on the window you are reading is not.

## What she does

- **Comes to get you.** Three hops, one chirp and a few words. Click her and the right app comes forward. Ignore her and she holds a note until you have time.
- **Holds things.** Drag a file and she flies to your cursor. Drop it on her, find where it goes, and drag it out again. She lets go after a day. Your files stay where they are.
- **Does small jobs.** Drop one thing and she asks what to do with it.
- **Otherwise wanders a little, and sleeps** when you are away or it is late.

| You drop | She offers |
|---|---|
| A picture | Make smaller, Convert, Copy the text, Rename or move |
| A PDF | Make smaller, Convert to images, Copy the text, Rename or move |
| Text | Clean formatting, Save as a file |
| Anything else | Rename or move, Zip it |

Jobs never change your file, except "Rename or move". New files appear next to the old one, and copied text goes to the clipboard.

## Install

Needs macOS 14 or later.

```sh
curl -fsSL https://raw.githubusercontent.com/saifahmeddd/perch/main/install.sh | sh
```

Or download `Perch.zip` from the [releases](https://github.com/saifahmeddd/perch/releases), and move Perch to your Applications folder. This project does not pay for an Apple developer account, so macOS stops it the first time. Open **System Settings > Privacy & Security**, scroll down and choose **Open Anyway**.

Or build it yourself: `scripts/build-app.sh --quick`, then open `dist/Perch.app`.

## Set up

Right-click the bird. That menu is all there is.

- **Claude and Codex Alerts** adds a line to the hooks in `~/.claude/settings.json` and `~/.codex/hooks.json`. Perch shows you the line first, saves a dated copy of each file, and leaves everything else in them alone. Switch it off and the line is gone. Codex asks you to approve it once: type `/hooks`.
- **Alerts for Long Commands** gives you one line for `.zshrc`. Commands that take more than 30 seconds then send the bird. Editors, `ssh` and other programs you sit in front of do not count.
- **Downloads** need no set-up. She only mentions the ones that took more than 30 seconds.

## When she stays out of sight

- During a full-screen video or presentation. She brings the news afterwards.
- In other full-screen apps she is out of sight, and only flies in with news or for a file you drag.
- When the app that finished is already in front of you. She cannot see which tab or project you are looking at in it.
- Looking for her? Open Perch again and her panel appears.
- With "Reduce motion" switched on she never flies or hops. She is simply there, holding a note.

## Remove

Switch off **Claude and Codex Alerts** first, so that they do not call a bird who has left. Then quit Perch, and move the app and `~/Library/Application Support/Perch` to the Trash. If you added the line to `.zshrc`, take it out.

## Your data

Perch never connects to the internet. There is no account and no tracking. Reading text from pictures happens on your Mac.

It needs no special permissions. macOS lets it see where windows are, but not what is in them. It may ask once to use your Desktop, Documents or Downloads folder, when it saves a new file there.

What she holds is listed in `~/Library/Application Support/Perch`, readable only by you.

On an M1 she uses about 0.7% of one processor core while she is up, 0.2% asleep, and about 50 MB of memory.

## Make a bird

A bird is one small picture and one small text file. Pip is the first. [Here is how to make the second.](CONTRIBUTING.md)

| Bird | By |
|---|---|
| <img src="docs/poses.png" width="400" alt="Pip in ten poses"><br>Pip | Saif Ahmed |

MIT licence.
