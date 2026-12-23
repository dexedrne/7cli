# 7cli

**[iPhone Duo](ios/README.md) · [Android](android/README.md) · [Release notes](ios/RELEASES.md) · [Downloads](https://github.com/dexedrne/7cli/releases)**

An independent mobile fork of [Sneed’s original 7CLI](https://github.com/sneedragon/7cli) (~777), the terminal for RemiliaNET global chat.

## After Hours · iPhone 0.1.6

Open **Try offline preview**, type `/draw` and call the next card. Seven hits before two misses wins the hand.

<p>
  <img src="ios/screens/draw.png" width="32%" alt="Seven Draw with higher and lower controls">
  <img src="ios/screens/daily.png" width="32%" alt="Daily Glow in the Amber theme">
  <img src="ios/screens/themes.png" width="32%" alt="Sakura terminal theme and chat size picker">
</p>

| At the prompt | What opens |
| --- | --- |
| `/play` | An arcade with 11 web games. Star a favorite to keep it first. |
| `/play saloon 4NHVM` | A table invite. Replace the example code with your own. |
| `/who` | Recent speakers and available 777 Join links |
| `/daily` or `/glow` | Today’s puzzle or your saved Glowbug board |
| `/theme` | Five palettes, three chat sizes and a timestamp switch |

[Build on iPhone](ios/README.md#install) with your own signing team. The games above live in the iPhone app. For the desktop fork with Join links, run `node bin/7cli.mjs` from a clone of this repository.

## Original desktop client

Terminal client for remilia.net global chat, built on [remilia-chat-kit](https://github.com/sneedragon/remilia-chat-kit) and connected to [777.network](https://sevensevenseven.net).

No dependencies. Node 20 or newer.

## Install and run

**Linux / macOS (no git or npm required):**
```sh
curl -fsSL https://github.com/sneedragon/7cli/releases/latest/download/install.sh | sh
7cli
```

**Windows (PowerShell):**
```powershell
irm https://github.com/sneedragon/7cli/releases/latest/download/install.ps1 | iex
7cli
```

**Or via npm:**
```sh
npm i -g github:sneedragon/7cli
7cli
```

Or run straight from a clone:

```sh
git clone https://github.com/sneedragon/7cli.git
cd 7cli
node bin/7cli.mjs
```

On first launch, 7cli prints a code and opens `sevensevenseven.net/cli/auth` in your browser so you can sign in with remilia.net. Your session is saved locally at `~/.config/7cli/session.json` (`0600`).

While 7cli is open, your name carries the **7CLI** tag and counts toward live users on [777.network/p/7cli](https://sevensevenseven.net/p/7cli). Leaving with `/quit` or `Ctrl-C` clears it right away. Pass `--no-presence` (or set `SEVENCLI_NO_PRESENCE=1`, or run `/presence off` in chat) to opt out.

## Commands

Each line has a local message number. Use it to target a specific line, for example `/r #12 good game` or `/react #12 5`. Unknown slash commands stay local. Type `//help` to send the text `/help`.

The initial history loads without replaying alerts or writing old lines to the chat log. After a break the client fetches up to three extra pages. Use `/older` to keep reading back.

| Command | What it does |
| --- | --- |
| `/r [~user] <text>` | Reply to the latest visible message from someone else or `~user`'s latest (`/reply` works too) |
| `/j [~user]` | Show the original message of the latest reply (`/jump` works too) |
| `/react [~user] <1-5\|emoji>` | Toggle a reaction (`1=😹 2=🤍 3=👍 4=😮 5=🔥`) |
| `/view [~user]` | Preview latest image inline in the terminal (`/img` works too) |
| `/open [~user]` | Open latest image or link in your browser |
| `/images [on\|off]` | Toggle auto-previewing incoming images |
| `/older` | Load older messages |
| `/who` | Show live game tags and available Join links for recent chatters |
| `/find <text>` | Search loaded chat with filters applied |
| `/u <handle>` | Show profile links, live tags and available Join links |
| `/poke <handle>` | Poke someone on remilia.net |
| `/friend <handle>` / `/accept <handle>` | Send or accept a friend request |
| `/trophy [handle]` | View BeetleGame trophy shelf inline (`/beetle` works too) |
| `/claim` / `/hunt` | Claim Beetle / Beetle Hunt |
| `/ubc` / `/junk` / `/cd` | Claim UBC cheese / Junk Faucet / show cooldowns |
| `/mute <user\|#n> [mode]` | Mute user (`hide`, `soft`, `milady`, `coal`, `bible`) |
| `/unmute <user>` | Unmute user |
| `/block [-w] <word>` | Block keyword (`-w` for whole word) |
| `/unblock <word>` | Remove blocked keyword |
| `/peek <n>` | Show original unfiltered message `#n` |
| `/muted` | List muted users, keywords, and coal avoided stats |
| `/filter mode <mode>` | Set default filtering mode |
| `/filter files [on\|off]` | Hide attachments for muted users |
| `/mute-files <user> [on\|off]` | Hide only that person’s attachments, even when filters are paused |
| `/pause` | Pause or resume filtering |
| `/export [--force] [file]` / `/import <file>` | Back up or merge filters. Use `--force` to replace an existing backup. |
| `/alert add\|del\|list` | Highlight and ping on alert words (`/bell`, `/notify`) |
| `/log [on\|off\|path]` | Append chat lines to a local log file |
| `/presence [on\|off]` | Toggle live 7CLI tag and presence reporting |
| `/roll [max]` | Roll a number from 1 to `max` (default 100) |
| `/flip` | Flip a coin |
| `/shrug [text]` | Append `¯\_(ツ)_/¯` |
| `/logout` | Revoke the CLI session and delete the local file |
| `/quit` | Leave chat and clear the 7CLI tag |

Filter backups include mute modes, attachment settings, keywords and alerts. Importing merges the lists and restores the backup’s filter mode and attachment setting. You can also import a JSON list of handles or an object containing a `users` or `handles` list. A failed import leaves your settings intact.

## Flags and environment

`--notify` and `--log` apply to the current session. Use the matching slash commands to save a preference.

- `7cli --images` (or `SEVENCLI_IMAGES=1`) auto-previews incoming images inline (native pixels in Kitty/Ghostty/WezTerm, color ANSI via `chafa` or ImageMagick in other terminals).
- `7cli --notify` turns on OS desktop notifications (`notify-send` / macOS `osascript`).
- `7cli --log` logs chat to `~/.local/share/7cli/chat.log` (`SEVENCLI_LOG` to override).
- `7cli --update` checks GitHub for a newer release (also checked quietly once a day on startup).
- `7cli --no-presence` (or `SEVENCLI_NO_PRESENCE=1`) turns off presence reporting and the 7CLI tag.
- `7cli --logout` signs out without opening chat.
- `HUB_URL` overrides `https://sevensevenseven.net`.
- `SEVENCLI_SESSION` overrides `~/.config/7cli/session.json`.
- `NO_COLOR=1` turns off ANSI colors.

## Licence

MIT, see [LICENSE](LICENSE).
