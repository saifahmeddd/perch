# Security

Found a way to make Perch do something it should not? Please tell me in private first: open the **Security** tab of this repository and choose **Report a vulnerability**. You will get an answer within a week.

Worth knowing while you look:

- Perch never connects to the internet, and asks for no special permissions.
- `perch-notify` talks to the app through a socket in `~/Library/Application Support/Perch` that only your own user can open.
- Perch changes two files that are not its own, `~/.claude/settings.json` and `~/.codex/hooks.json`, and only after you agree.
