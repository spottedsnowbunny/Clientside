"""
Builds the Discord badge catalog for Clientside.

Source art and descriptions: https://github.com/mezotv/discord-badges (MIT License, (c) Dominik K.)
Usage:  python tools/build-badges.py <path to a clone of mezotv/discord-badges>

Writes:
  badges/<id>.png          64x64 icons (the app shows these, and they're embedded in the plugin)
  badges/catalog.json      names, categories, how each badge is earned
  plugin/catalog.ts        the same catalog with icons embedded, so Discord needs no downloads

Left out on purpose: Discord Staff and Moderator Programs Alumni. Fake staff/mod badges
are a common prop in "I'm from Discord, your account is getting banned" scams.
"""

import base64
import io
import json
import os
import sys

import cairosvg
from PIL import Image

SIZE = 64

# (id, name, category, file in the source repo, how it's earned, hover text Discord shows)
BADGES = [
    # ---- Nitro ----
    ("nitro", "Discord Nitro", "Nitro", "discord-nitro.svg", "Having an active Nitro, Nitro Classic or Nitro Basic subscription.", "Subscriber since Jan 1, 2024"),
    ("nitro-bronze", "Nitro Bronze", "Nitro", "subscriptions/badges/bronze.png", "Subscribing to Nitro for 1 month.", "Subscriber since Jan 1, 2026"),
    ("nitro-silver", "Nitro Silver", "Nitro", "subscriptions/badges/silver.png", "Subscribing to Nitro for 3 months.", "Subscriber since Sep 1, 2025"),
    ("nitro-gold", "Nitro Gold", "Nitro", "subscriptions/badges/gold.png", "Subscribing to Nitro for 6 months.", "Subscriber since Jun 1, 2025"),
    ("nitro-platinum", "Nitro Platinum", "Nitro", "subscriptions/badges/platinum.png", "Subscribing to Nitro for 12 months.", "Subscriber since Dec 1, 2024"),
    ("nitro-diamond", "Nitro Diamond", "Nitro", "subscriptions/badges/diamond.png", "Subscribing to Nitro for 24 months.", "Subscriber since Dec 1, 2023"),
    ("nitro-emerald", "Nitro Emerald", "Nitro", "subscriptions/badges/emerald.png", "Subscribing to Nitro for 36 months.", "Subscriber since Dec 1, 2022"),
    ("nitro-ruby", "Nitro Ruby", "Nitro", "subscriptions/badges/ruby.png", "Subscribing to Nitro for 60 months.", "Subscriber since Dec 1, 2020"),
    ("nitro-opal", "Nitro Opal", "Nitro", "subscriptions/badges/opal.png", "Subscribing to Nitro for 72+ months.", "Subscriber since Dec 1, 2019"),

    # ---- Server Boosting ----
    ("boost-1", "Server Booster (1 month)", "Server Boosting", "boosts/discord-boost-1.svg", "Boosting a server.", "Server boosting since Nov 1, 2026"),
    ("boost-2", "Server Booster (2 months)", "Server Boosting", "boosts/discord-boost-2.svg", "Boosting a server for 2 months straight.", "Server boosting since Oct 1, 2026"),
    ("boost-3", "Server Booster (3 months)", "Server Boosting", "boosts/discord-boost-3.svg", "Boosting a server for 3 months straight.", "Server boosting since Sep 1, 2026"),
    ("boost-4", "Server Booster (6 months)", "Server Boosting", "boosts/discord-boost-4.svg", "Boosting a server for 6 months straight.", "Server boosting since Jun 1, 2026"),
    ("boost-5", "Server Booster (9 months)", "Server Boosting", "boosts/discord-boost-5.svg", "Boosting a server for 9 months straight.", "Server boosting since Mar 1, 2026"),
    ("boost-6", "Server Booster (1 year)", "Server Boosting", "boosts/discord-boost-6.svg", "Boosting a server for 1 year straight.", "Server boosting since Dec 1, 2025"),
    ("boost-7", "Server Booster (1 year 3 months)", "Server Boosting", "boosts/discord-boost-7.svg", "Boosting a server for 15 months straight.", "Server boosting since Sep 1, 2025"),
    ("boost-8", "Server Booster (1 year 6 months)", "Server Boosting", "boosts/discord-boost-8.svg", "Boosting a server for 18 months straight.", "Server boosting since Jun 1, 2025"),
    ("boost-9", "Server Booster (2 years)", "Server Boosting", "boosts/discord-boost-9.svg", "Boosting a server for 2 years straight.", "Server boosting since Dec 1, 2024"),
]

def tiers(category, folder, rows, how):
    for slug, label, amount in rows:
        BADGES.append((f"{folder}-{slug}", f"{category}: {label}", category, f"{folder}/{slug}.svg", how.format(amount), f"{category}: {label}"))

tiers("Account Age", "account-age", [
    ("seed", "Seed", "1 year"), ("sprout", "Sprout", "2 years"), ("bud", "Bud", "3 years"),
    ("sapling", "Sapling", "4 years"), ("blossom", "Blossom", "5 years"), ("redwood", "Redwood", "6 years"),
    ("sequoia", "Sequoia", "7 years"), ("bristlecone", "Bristlecone", "8 years"),
    ("stromatolite", "Stromatolite", "9 years"), ("primordial", "Primordial", "10+ years"),
], "Having a Discord account for {}.")

tiers("Game Time", "game-time", [
    ("casual", "Casual", "1 hour"), ("recreational", "Recreational", "5 hours"), ("dedicated", "Dedicated", "20 hours"),
    ("committed", "Committed", "75 hours"), ("serious", "Serious", "150 hours"), ("devoted", "Devoted", "300 hours"),
    ("seasoned", "Seasoned", "500 hours"), ("ironclad", "Ironclad", "1,000 hours"),
    ("unshakeable", "Unshakeable", "2,000 hours"), ("eternal", "Eternal", "5,000+ hours"),
], "Playing {} of detectable PC games with Discord open.")

tiers("Game Variety", "game-variety", [
    ("sampler", "Sampler", "2"), ("dabbler", "Dabbler", "5"), ("enthusiast", "Enthusiast", "10"),
    ("ranger", "Ranger", "15"), ("explorer", "Explorer", "20"), ("adventurer", "Adventurer", "30"),
    ("voyager", "Voyager", "40"), ("maverick", "Maverick", "60"), ("polymath", "Polymath", "80"),
    ("universalist", "Universalist", "100+"),
], "Playing {} different detectable PC games with Discord open.")

tiers("Streaming", "streaming", [
    ("newcomer", "Newcomer", "1 hour"), ("fledgling", "Fledgling", "5 hours"), ("breakout", "Breakout", "20 hours"),
    ("standout", "Standout", "75 hours"), ("trendsetter", "Trendsetter", "150 hours"), ("headliner", "Headliner", "300 hours"),
    ("star", "Star", "500 hours"), ("sensation", "Sensation", "1,000 hours"), ("visionary", "Visionary", "2,000 hours"),
    ("phenomenon", "Phenomenon", "5,000+ hours"),
], "Streaming to other people for {}.")

for slug, label, n in [("patron", "Patron", 1), ("champion", "Champion", 2), ("luminary", "Luminary", 3),
                       ("icon", "Icon", 6), ("hero", "Hero", 10), ("legend", "Legend", 20)]:
    BADGES.append((f"gifting-{slug}", f"Gifting: {label}", "Gifting", f"gifting/{slug}.png",
                   f"Sending {n} gift{'s' if n > 1 else ''} from the Shop or someone's Wishlist.", f"Gifting: {label}"))

BADGES += [
    # ---- Quests & Orbs ----
    ("quest", "Completed a Quest", "Quests & Orbs", "quest.png", "Completing a Discord Quest.", "Completed a Quest"),
    ("orbs", "Orbs Apprentice", "Quests & Orbs", "orb.svg", "Buying it from the Orbs shop with Orbs earned from Quests.", "Orbs Apprentice"),

    # ---- Developer & Apps ----
    ("active-developer", "Active Developer", "Developer & Apps", "active-developer.svg", "Owning an app that ran a global command in the last 30 days.", "Active Developer"),
    ("early-bot-dev", "Early Verified Bot Developer", "Developer & Apps", "discord-bot-dev.svg", "Owning a verified bot before August 19, 2020. No longer obtainable.", "Early Verified Bot Developer"),
    ("supports-commands", "Supports Commands", "Developer & Apps", "supports-commands.svg", "Shown on apps that use slash commands.", "Supports Commands"),
    ("automod", "Uses AutoMod", "Developer & Apps", "automod.svg", "Shown on apps with 100+ active AutoMod rules.", "Uses AutoMod"),
    ("premium-app", "Premium App", "Developer & Apps", "premium-bot.png", "Shown on apps a server bought premium for.", "This server has premium"),

    # ---- Bug Hunter ----
    ("bug-hunter", "Discord Bug Hunter", "Bug Hunter", "discord-bug-hunter-green.svg", "Being one of the most active Bug Hunters in Discord Testers.", "Discord Bug Hunter"),
    ("bug-hunter-gold", "Discord Bug Hunter (Gold)", "Bug Hunter", "discord-bug-hunter-gold.svg", "Reaching the highest Bug Hunter level in Discord Testers.", "Discord Bug Hunter"),

    # ---- HypeSquad ----
    ("hypesquad-events", "HypeSquad Events", "HypeSquad", "hype-squad-events.svg", "Attending or representing Discord at events. No longer obtainable.", "HypeSquad Events"),
    ("hypesquad-bravery", "HypeSquad Bravery", "HypeSquad", "hype-squad-bravery.svg", "Being sorted into House Bravery by the HypeSquad quiz.", "HypeSquad Bravery"),
    ("hypesquad-brilliance", "HypeSquad Brilliance", "HypeSquad", "hype-squad-brilliance.svg", "Being sorted into House Brilliance by the HypeSquad quiz.", "HypeSquad Brilliance"),
    ("hypesquad-balance", "HypeSquad Balance", "HypeSquad", "hype-squad-balance.svg", "Being sorted into House Balance by the HypeSquad quiz.", "HypeSquad Balance"),
    ("hypesquad-balance-golden", "HypeSquad Balance (Golden)", "HypeSquad", "golden-hype-squad-balance.svg", "House Balance members' badge turned gold for Snowsgiving 2019.", "HypeSquad Balance"),
    ("hypesquad-balance-koth", "HypeSquad Balance (King of the Hat)", "HypeSquad", "koth-hype-squad-balance.svg", "A King of the Hat themed Balance badge from February 2019.", "HypeSquad Balance"),

    # ---- Legacy & Events ----
    ("early-supporter", "Early Supporter", "Legacy & Events", "discord-early-supporter.svg", "Buying Nitro before October 10, 2018. No longer obtainable.", "Early Supporter"),
    ("partner", "Partnered Server Owner", "Legacy & Events", "discord-partner.svg", "Owning a partnered server. No longer obtainable.", "Partnered Server Owner"),
    ("legacy-username", "Originally Known As", "Legacy & Events", "username.png", "Keeping your old name#0000 username when Discord switched to new usernames.", "Originally known as user#0001"),
    ("last-meadow", "Last Meadow Online", "Legacy & Events", "last-meadow.png", "Playing Last Meadow Online between April 1 and 7, 2026.", "Last Meadow Online"),
    ("clown", "A Clown, For a Limited Time", "Legacy & Events", "special/discord-lootbox.svg", "Unlocking every Lootbox reward in Discord's April Fools 2024 event.", "A clown, for a limited time"),
]


def to_png(path):
    if path.endswith(".svg"):
        raw = cairosvg.svg2png(url=path, output_width=SIZE * 4)
        img = Image.open(io.BytesIO(raw)).convert("RGBA")
    else:
        img = Image.open(path).convert("RGBA")

    # trim empty edges, then fit into a square so every badge sits the same way
    box = img.getbbox()
    if box:
        img = img.crop(box)
    scale = SIZE / max(img.width, img.height)   # fit, scaling small art up too
    img = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.paste(img, ((SIZE - img.width) // 2, (SIZE - img.height) // 2), img)
    buf = io.BytesIO()
    out.save(buf, "PNG", optimize=True)
    return buf.getvalue()


def main():
    src = os.path.join(sys.argv[1], "assets")
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(here, "badges")
    os.makedirs(out_dir, exist_ok=True)

    ids = [b[0] for b in BADGES]
    assert len(ids) == len(set(ids)), "duplicate badge id"

    catalog, ts_rows = [], []
    for bid, name, cat, file, how, tip in BADGES:
        png = to_png(os.path.join(src, file))
        with open(os.path.join(out_dir, f"{bid}.png"), "wb") as f:
            f.write(png)
        catalog.append({"id": bid, "name": name, "category": cat, "earned": how, "tooltip": tip, "file": f"{bid}.png"})
        uri = "data:image/png;base64," + base64.b64encode(png).decode()
        ts_rows.append(f"    {json.dumps(bid)}: {{ name: {json.dumps(name, ensure_ascii=False)}, category: {json.dumps(cat)}, tooltip: {json.dumps(tip, ensure_ascii=False)}, icon: {json.dumps(uri)} }},")

    with open(os.path.join(out_dir, "catalog.json"), "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2, ensure_ascii=False)

    with open(os.path.join(here, "plugin", "catalog.ts"), "w", encoding="utf-8") as f:
        f.write("/*\n * Vencord, a Discord client mod\n * Copyright (c) 2026 spottedsnowbunny\n"
                " * SPDX-License-Identifier: GPL-3.0-or-later\n */\n\n"
                "// Generated by tools/build-badges.py. Don't edit by hand.\n"
                "// Badge art: https://github.com/mezotv/discord-badges (MIT License, (c) Dominik K.)\n\n"
                "export interface CatalogBadge { name: string; category: string; tooltip: string; icon: string; }\n\n"
                "export const CATALOG: Record<string, CatalogBadge> = {\n" + "\n".join(ts_rows) + "\n};\n")

    print(f"{len(BADGES)} badges written")


if __name__ == "__main__":
    main()
