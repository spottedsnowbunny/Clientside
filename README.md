# Clientside

Change how **your own** Discord profile looks: display name, @username, name color, pronouns, animated avatar and banner, Nitro profile theme, shop decorations, effects, nameplates and frames, and badges. It's all **client-side**, so only you see it. Everyone else still sees your real profile.

It comes as a Windows app with a box for each option, and you can also use commands inside Discord or in a terminal. It's built on [Vencord](https://github.com/Vendicated/Vencord), the open-source Discord client mod, and uses Vencord's built-in **EditUsers** plugin for most fields.

## Install

Open **PowerShell** and paste:

```powershell
irm https://raw.githubusercontent.com/spottedsnowbunny/Clientside/main/install.ps1 | iex
```

The installer:

1. installs Git and Node.js with winget if you don't have them
2. downloads Vencord and Clientside into `%LOCALAPPDATA%\Clientside`
3. builds them and patches the Discord desktop app
4. adds the **Clientside** app to your Start Menu and desktop, plus the `cs` command

The first install takes a few minutes. Discord and the Clientside app open when it's done.

## The app

```
Clientside                                          [ Apply ]
Only you can see these changes.
[ Profile ] [ Nitro Looks ] [ Badges ]
```

**Profile**: Display Name, @Username, Name Color (with "use over role colors"), Pronouns, Banner Color.

**Nitro Looks**:

```
Avatar (image link)  [ https://...gif      ] [Preview]
Banner (image link)  [ https://...gif      ] [Preview]
[avatar]  [ animated banner preview          ]
Profile theme   Primary [ff66cc][Pick]   Accent [5865f2][Pick]
[ gradient preview                             ]
Shop items                          [Open Discord Shop]
Decoration      [ shop link ]  Cozy Cat
Profile Effect  [ shop link ]  Galaxy
Nameplate       [ shop link ]
Profile Frame   [ shop link ]
Copy someone's look [ 1234... ] [Copy their look]
                    [x] Badges  [x] Shop items  [x] Profile theme
```

- **Animated avatar and banner**: paste a GIF link and it animates in Discord. **Preview** plays it right in the app.
- **Profile theme**: the Nitro two-color profile. Pick a primary and an accent color, and the strip under them previews the gradient. Leave both empty to turn it off.
- **Shop items**: wear any avatar decoration, profile effect, nameplate or profile frame from the Discord Shop. Click **Open Discord Shop**, open an item, click **Share**, then paste the link in the matching box. Clear a box to remove that item.
- **Copy someone's look**: paste a user ID (Settings > Advanced > Developer Mode, then right-click them > Copy User ID) and tick what to copy:
  - **Badges**: every badge they show, using Discord's real icons and their real hover text. Discord only shows dates on Nitro and Server Boost badges, such as "Subscriber since Mar 5, 2019" or "Server boosting since...", so those are the dates you get. This replaces your badge list.
  - **Shop items**: their decoration, profile effect, nameplate and frame.
  - **Profile theme**: their two profile colors.

  It never copies their display name, @username or avatar. It also leaves out Staff, Moderator and "Originally known as" badges, so your profile can't be made to pass as theirs. You usually need to share a server with them for Discord to load their profile.

**Badges**: your badge list with pictures, **Browse Discord badges...**, and custom emoji or image badges.

**Bottom row**:

- **Apply** (top-right corner) sends everything straight into the Discord you have open, and it updates instantly.
- **Restore Default** removes every Clientside change.
- **Reload Discord** refreshes the open Discord window, the same as pressing Ctrl+R.
- **Repair Discord** re-patches Discord if an update removed the mod.

### Discord badges

Click **Browse Discord badges...** to open a picker with all 84 current Discord profile badges. Each one has a picture.

- **Nitro**: Nitro, plus Bronze through Opal tenure
- **Server Boosting**: all 9 levels, 1 month to 2 years
- **Account Age, Game Time, Game Variety, Streaming**: all 10 tiers of each (from Discord's November 2026 badge update)
- **Gifting**: Patron to Legend
- **Quests & Orbs, Developer & Apps, Bug Hunter, HypeSquad**
- **Legacy & Events**: Early Supporter, Partnered Server Owner, Originally Known As, Last Meadow Online, and the April Fools clown

Search or filter by category, then click a badge to see a big preview, what it is and how it's normally earned. You can also edit its **hover text**, for example `Subscriber since Mar 5, 2019`. Double-click or press **Add to my badges**, then **Apply**. You can show up to 25 badges.

The icons are built into the plugin, so Discord never has to download anything.

*Not included: Discord Staff and Moderator Programs Alumni. Fake staff and mod badges are a common prop in "I'm from Discord, your account is getting banned" scams, so Clientside doesn't offer them.*

### How Apply reaches Discord

The app writes your changes to `%LOCALAPPDATA%\Clientside\bridge\pending.json`. The plugin running inside Discord checks for that file every second. It applies the changes live, then writes `applied.json` so the app knows it worked.

- The plugin also keeps its own copy of your look in `bridge\state.json` and restores it every time Discord starts. Your changes stick even if something on your PC (like antivirus) stops Vencord from saving its own settings file. The app reads your current look and account ID from this file too.
- If Discord **isn't open**, the app opens it. The plugin waits until Discord has fully loaded, then applies your changes. Shop items need Discord running to look them up, which is why it works this way.
- If Discord **doesn't answer** (within 15 seconds, or 90 while it's starting), a Discord update probably removed the mod. The app then closes Discord, saves what it can directly and reopens it. Click **Repair Discord** after that.

## Commands

### Inside Discord (instant, no restart)

Type these in any chat box. They are **never sent**, and only you see the reply.

| Command | What it does |
|---|---|
| `$display 13x` | change your display name |
| `$username 13x` | change your @username |
| `$color ff66cc` | name color (hex) |
| `$pronouns she/her` | change your pronouns |
| `$avatar https://…/pic.png` | change your avatar |
| `$banner https://…/banner.png` | change your banner |
| `$badge discord nitro opal` | add a real Discord badge (search by name) |
| `$badge discord` | list the badge categories |
| `$badge add 🔥 Fire Starter` | add an emoji badge |
| `$badge add https://…/icon.png Cool Badge` | add an image badge |
| `$badge remove Fire Starter` / `$badge clear` | remove badges |
| `$theme ff66cc 5865f2` | Nitro profile theme (primary, accent); `$theme off` removes it |
| `$decoration <shop link>` | wear a shop decoration; `$decoration off` removes it |
| `$effect` / `$nameplate` / `$frame <shop link>` | the same for effects, nameplates and frames |
| `$copy <user id>` | copy someone's look: badges (with hover text), theme and shop items |
| `$reset` | restore default |
| `$cshelp` | list commands |

`/cs display 13x` works too, if you prefer slash commands.

### From PowerShell / CMD

`$` means "variable" in PowerShell, so the terminal version uses `cs` instead:

```
cs app                      open the window
cs display 13x
cs username 13x
cs color ff66cc
cs badge discord account age sapling
cs badge discord                     (lists every badge id)
cs badge add https://example.com/icon.png Cool Badge
cs show
cs theme ff66cc 5865f2
cs effect https://discord.com/shop#itemSkuId=...
cs copy 123456789012345678
cs reset                    restore default
cs reload                   refresh the open Discord
cs help
```

Other terminal commands:

- `cs repair`: re-patches Discord if a Discord update removed the mod
- `cs update`: gets the newest version
- `cs uninstall`: unpatches Discord and deletes everything, including the shortcuts

## Good to know

- **Discord's Terms of Service don't allow client mods.** Bans for purely cosmetic mods are rare, but it's possible, so use it at your own risk.
- The @username change only swaps the name on your screen. Nothing is sent to Discord.
- Shop items and the profile theme are display-only too. Nothing is bought or equipped on your real account.
- Don't turn on Vencord's own **Fake Profile Themes** plugin at the same time. Both change the same part of Discord, so they'd clash.
- A name color won't show in servers where you have a colored role unless you tick "Use my name color even over server role colors".
- If a Discord update makes the mod disappear, click **Repair Discord** or run `cs repair`.
- Terminal commands (`cs ...`) also apply instantly when Discord is open.
- Your settings live in `%APPDATA%\Vencord\settings\settings.json`. A `.bak` copy is saved whenever the app has to write that file directly (only when Discord is closed).

## Files

```
install.ps1         one-line installer
app.ps1             the Clientside window
cs.ps1              the `cs` command (installed as clientside-cli.ps1 so Windows' script block can't stop it)
lib.ps1             shared code for the app and the command
clientside.ico      app icon
badges/             Discord badge pictures + catalog.json
tools/build-badges.py  rebuilds the badge catalog from mezotv/discord-badges
plugin/index.tsx    the Vencord plugin
plugin/native.ts    lets the plugin read the bridge files
plugin/catalog.ts   the badge catalog with icons built in (generated)
plugin/cosmetics.ts shop items + copy-from-user (uses Vencord's EditUsers)
```

## License

GPL-3.0-or-later, the same as Vencord.

Badge artwork and descriptions come from [mezotv/discord-badges](https://github.com/mezotv/discord-badges) (MIT License). See `badges/LICENSE-badge-art.txt`.
