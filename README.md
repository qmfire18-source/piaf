<p align="center"><img src="assets/icon.png" width="132" alt="Piaf, a small white bird in flight on a black tile"></p>

<h1 align="center">Piaf</h1>

<p align="center"><strong>Talk to Claude Code from anywhere on your Mac, even when VS Code is closed.</strong><br>
A small bar that floats over your apps or lies on your desktop like a widget.<br>
Type, dictate as long as you want, and let the bird tell you when Claude is done.</p>

<p align="center">
<img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple&logoColor=white">
<img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-black">
<img alt="Plain Swift, no dependency" src="https://img.shields.io/badge/Swift-no%20dependency-black?logo=swift&logoColor=white">
<img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-black">
</p>

<p align="center"><img src="assets/demo.gif" width="820" alt="A message is typed in the bar, the bird flies over a line of dots while Claude works, then it comes out of the notch: Claude is done"></p>

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/qmfire18-source/piaf/main/install.sh | sh
```

That is all: no account, no password, nothing to compile ([read the script first](install.sh) if you like, it is short). Piaf goes in `~/Applications`, opens, and comes back at each login: macOS tells you that it added a login item. You need macOS 14 or later and [Claude Code](https://code.claude.com), already signed in.

Press <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>C</kbd> from any app to call it.

## What it does

- **One bar for all your sessions.** The ones open in VS Code, in the Claude app or in a terminal, and the recent ones you closed. Pick one from the menu and write. Open or closed, your text goes straight into it: a closed session answers in the bar, and an open one takes it where it lives, after you [turn on direct sending](#sending-straight-into-an-open-session), once.
- **Works with VS Code closed.** A closed session goes on where it stopped, in its own folder, and keeps its plan, accept-edits or auto mode. In the default mode nobody is there to click Allow: Claude can read and answer, but it cannot do what you have not already allowed, and the bar says so. You can start a new session too.
- **Dictation that does not stop at the end of a sentence.** It listens from the click on. Think, pause, go on, even correct a word by hand meanwhile: the text is written as you speak, and the sound never leaves your Mac (macOS 26; earlier versions use the dictation of macOS).
- **A bird that keeps watch.** It lives beside the notch, or in the middle of the menu bar on a Mac without one, and it is always there. Still: nothing happens. Grey light: Claude works. When Claude is done, it opens with the start of the answer, then keeps a green light until you write again, even if tasks go on in the background. Click it to see your last sessions, what they are doing and what Claude answered.
- **Lives with your widgets.** Close the bar and it glides back to its place on the desktop, under your windows. Drag it, and it floats above everything again.
- **Answers you can read.** Titles, lists, tables and code are laid out, and a button copies the answer. A link to a file opens it in VS Code, at the right line.
- **Light and quiet.** Plain Swift, no third-party code, about 70 MB of memory and 1% of one core at rest. It never takes the keyboard until you call it.

| | |
|---|---|
| <img src="assets/desktop.png" alt="Piaf at rest on the desktop, like a widget: the conversation and a field to write to Claude"> | <img src="assets/bird.png" alt="The bird comes out of the notch and says that Claude is done, and the bar shows the answer above the text field"> |

<p align="center"><img src="assets/sessions.png" width="560" alt="The bird opened by a click: the last sessions, what they are doing, and the last answer of one of them, with a button to answer"></p>

## How to use it

| To | Do |
|---|---|
| Call the bar, or send it back | <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>C</kbd> |
| Send | <kbd>Return</kbd> |
| New line | <kbd>⇧</kbd> <kbd>Return</kbd> |
| Dictate, then stop | the microphone, or <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>V</kbd> from any app (<kbd>⌘</kbd> <kbd>D</kbd> in the bar) |
| See the last messages | the arrow, or <kbd>⌘</kbd> <kbd>E</kbd> |
| Open the session where it lives | the arrow in a square, or <kbd>⌘</kbd> <kbd>O</kbd> |
| Stop an answer the bar started | the square, in place of the send button |
| Put it on the desktop | <kbd>✕</kbd> |
| Take it off the desktop | drag it, or its window button |
| Choose its place on the desktop | drag it there, then right-click it: *Make this its place on the desktop* |
| Make it a small widget, or a tall one | pull its edges once it lies on the desktop |
| Give the keyboard back to your app | <kbd>Esc</kbd> |
| Answer when the bird calls | click its message |
| See your last sessions and their answers | click the bird; again, or anywhere else, to fold it |
| Everything else: direct sending, another shortcut, hide the bar or the bird, quit | right-click the bar or the bird, or the **…** of the bar |

### Sending straight into an open session

A **closed** session, or a new one, answers right in the bar.

For a session that is **open** somewhere, in VS Code for instance, Piaf needs three [hooks](https://code.claude.com/docs/en/hooks) in `~/.claude/settings.json`. The first time you write to one, your text stays in the bar and Piaf asks: click *Turn on and send*, once and for all. It adds its hooks next to yours, keeps a copy of the file, and sends your text.

- **Claude is working:** it takes your message after its current step, or at the end of its answer.
- **Claude is at rest:** your message wakes the session up, in a second or two.
- **The session was already open, and at rest, when you turned direct sending on:** Claude Code starts to listen at the end of its next answer. Your text waits in the bar; write one word in that session, only once, and it leaves by itself.

A text never leaves the bar before it is really on its way, and one that no session took comes back. Claude Code shows your message to Claude as a note from a hook, not as a bubble of yours, so Piaf asks Claude to begin its answer with a copy of it: in VS Code you see your words as a quote, then the answer.

## How it works

Everything happens on your Mac, with what Claude Code already writes there:

1. **Which sessions exist** comes from `~/.claude/sessions` and `~/.claude/projects`. Piaf only reads them.
2. **A closed session** goes on with the documented command `claude --print --resume <session>`, using your own login. Piaf never asks for a key.
3. **An open session**, once direct sending is on, gets the message from a file in `~/Library/Application Support/Piaf/inbox`. The hook hands it over after the next tool call, or wakes the session up if it was waiting.
4. **The end of an answer** is read in the conversation itself: Claude Code calls a session busy as long as a task runs in the background, even when it is your turn.
5. **The button that opens a session** uses the documented link of the VS Code extension, `vscode://anthropic.claude-code/open`.

## Privacy and safety

- No server, no account, no statistics. Piaf itself makes no network request. Claude Code talks to Anthropic as usual, and macOS may download Apple's speech model the first time you dictate.
- It never answers a permission prompt for you: when Claude waits for a choice, the bird says so, with a button to open the session. And it never uses `bypassPermissions`, even if the session or your settings do.
- The microphone is asked for the first time you dictate, and only then.
- It changes one file of Claude Code, `settings.json`, only when you turn on direct sending. Turning it off removes the three hooks and leaves the rest as it was.

## Good to know

- Piaf is not notarized by Apple. The command above works as is. If you download the zip in a browser instead, macOS blocks it the first time: open *System Settings › Privacy & Security* and choose *Open Anyway*.
- Piaf does not read your shell settings. If your terminal gives Claude Code an API key, a proxy or `CLAUDE_CONFIG_DIR`, closed sessions answered in the bar do not see them.
- On macOS 14 and 15, the voice shortcut starts the dictation of macOS, which you turn on in *System Settings › Keyboard*.
- It reads files that Claude Code keeps for itself. A new version of Claude Code may move them; if a session no longer shows up, [open an issue](https://github.com/qmfire18-source/piaf/issues).
- An answer given in the bar to a closed session appears in VS Code the next time you open that session.
- The bird takes 44 points of the menu bar, always on the left of the notch. If the menus of an app reach that far, it steps aside while they are open.
- It is a Mac app: there is no Windows or Linux version.
- The bar speaks English and French, like your Mac.

## Build it yourself

You need Apple's command line tools with the macOS 26 SDK (`xcode-select --install`), not Xcode.

```sh
git clone https://github.com/qmfire18-source/piaf && cd piaf
./install.sh          # builds and installs
sh tests/run.sh       # checks reading, sending, the bird, the voice and the hooks in a throwaway home folder
```

| File | |
|---|---|
| `Sources/Sessions.swift` | finds the sessions |
| `Sources/Transcript.swift` | reads what was said, and holds the inbox |
| `Sources/Headless.swift` | goes on with a closed session |
| `Sources/Bar.swift`, `Views.swift`, `Field.swift` | the bar, on the desktop and above the windows |
| `Sources/Blocks.swift` | lays out the answers |
| `Sources/Beacon.swift`, `Bird.swift` | the bird at the notch, and how it is drawn |
| `Sources/Dictation.swift` | long dictation, on the device |
| `hook/` | the hook, and what adds or removes it |

Ideas and fixes are welcome. If Piaf saves you a few trips to VS Code, a star helps others find it.

## Remove it

```sh
curl -fsSL https://raw.githubusercontent.com/qmfire18-source/piaf/main/uninstall.sh | sh
```

## License

[MIT](LICENSE). Piaf is an independent project, not affiliated with or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic.
