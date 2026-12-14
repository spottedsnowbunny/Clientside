/*
 * Vencord, a Discord client mod
 * Copyright (c) 2026 spottedsnowbunny
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Clientside: a Vencord userplugin by spottedsnowbunny
// Change how YOUR profile looks on YOUR screen only (display name, @username,
// name color, pronouns, avatar, banner, custom badges). Nobody else sees any of this.

import { addProfileBadge, BadgePosition, BadgeUserArgs, ProfileBadge, removeProfileBadge } from "@api/Badges";
import { ApplicationCommandInputType, ApplicationCommandOptionType, findOption, sendBotMessage } from "@api/Commands";
import { definePluginSettings, Settings } from "@api/Settings";
import definePlugin, { PluginNative } from "@utils/types";
import { UserStore } from "@webpack/common";

import { CATALOG } from "./catalog";
import { CopiedLook, copyCosmeticsFrom, copyLookFrom, COSMETIC_SLOTS, CosmeticKey, CosmeticValue, resolveShopItem } from "./cosmetics";

interface CustomBadge {
    /** emoji/text, an https image URL, or "discord:<id>" for a badge from the built-in catalog */
    icon: string;
    /** hover text */
    name: string;
}

/** What the Clientside app sends over the bridge */
interface BridgeRequest {
    id: string;
    reset?: boolean;
    reload?: boolean;
    profile?: Record<string, string>;
    handle?: string;
    badges?: CustomBadge[];
    overrideRoleColor?: boolean;
    /** shop link / SKU per slot; "" removes it */
    cosmetics?: Partial<Record<CosmeticKey, string>>;
    /** user ID to copy decoration/effect/nameplate/frame from */
    copyCosmeticsFrom?: string;
    /** copy another user's style: badges, profile theme and/or shop items */
    copyLookFrom?: { userId: string; badges?: boolean; cosmetics?: boolean; theme?: boolean; };
    /** [primary, accent] hex colors for the Nitro profile theme, or null to turn it off */
    themeColors?: [string, string] | null;
}

const settings = definePluginSettings({}).withPrivateSettings<{
    /** your user ID, saved so the app and `cs` command know who "you" are */
    myId?: string;
    /** fake @username (the handle under your display name) */
    handle?: string;
    badges?: CustomBadge[];
    /** Nitro profile theme [primary, accent] as numbers */
    themeColors?: [number, number] | null;
}>();

const Native = (VencordNative.pluginHelpers.Clientside ?? null) as PluginNative<typeof import("./native")> | null;

const PREFIX = "$";
const MAX_BADGES = 25;
const DISCORD_PREFIX = "discord:";
const OVERRIDE_ROLE_COLOR = 1 << 6; // EditUsers flag
const PROFILE_FIELDS = ["username", "usernameColor", "pronouns", "avatarUrl", "bannerUrl", "bannerColor"] as const;

const HELP = [
    "**Clientside commands** (only you see the changes):",
    "`$display <name>`: change your display name",
    "`$username <name>`: change your @username",
    "`$color <hex>`: name color, e.g. `$color ff66cc`",
    "`$avatar <image url>`: change your avatar",
    "`$banner <image url>`: change your banner",
    "`$pronouns <text>`: change your pronouns",
    "`$badge discord <name>`: add a real Discord badge, e.g. `$badge discord nitro opal`",
    "`$badge add <emoji or image url> <badge name>`: add a custom badge",
    "`$badge remove <badge name>` / `$badge clear`",
    "Browse every Discord badge with pictures in the Clientside app.",
    "`$theme <hex> <hex>`: Nitro profile theme colors, e.g. `$theme ff66cc 5865f2` (`$theme off` to remove)",
    "`$decoration` / `$effect` / `$nameplate` / `$frame <shop link>`: wear any shop item (`off` to remove)",
    "`$copy <user id>`: copy someone's look: their badges (with hover text), profile theme, decoration, effect, nameplate and frame",
    "Avatars and banners can be GIF links, which animate.",
    "`$reset`: restore everything to default",
    "`$cshelp`: show this list",
    "You can also use `/cs` followed by the same command, e.g. `/cs display 13x`."
].join("\n");

const COMMANDS = new Set(["display", "displayname", "name", "username", "handle", "color", "colour", "avatar", "banner", "pronouns", "badge", "badges", "theme",
    "decoration", "effect", "nameplate", "frame", "copy", "reset", "cshelp"]);

const SLOT_COMMANDS: Record<string, CosmeticKey> = { decoration: "decoration", effect: "profileEffect", nameplate: "nameplate", frame: "profileFrame" };

const isUrl = (s: string) => /^https?:\/\/\S+$/i.test(s);
const clone = <T,>(v: T): T => JSON.parse(JSON.stringify(v));

function myId(): string | undefined {
    const id = UserStore.getCurrentUser()?.id;
    if (id && settings.store.myId !== id) settings.store.myId = id;
    return id ?? settings.store.myId;
}

function requireId(): string {
    const id = myId();
    if (!id) throw new Error("Couldn't find your account yet. Wait for Discord to finish loading.");
    return id;
}

/**
 * Changes your entry in the built-in EditUsers plugin's per-user overrides.
 * `change` gets a copy of your current override (or undefined) and returns the new one (or undefined to remove it).
 */
function updateMe(change: (current: Record<string, any> | undefined) => Record<string, any> | undefined) {
    const id = requireId();
    const editUsers = Settings.plugins.EditUsers as any;
    editUsers.enabled = true;

    const users: Record<string, any> = clone(editUsers.users ?? {});
    const next = change(users[id] ? { ...users[id] } : undefined);

    if (next && Object.keys(next).length) users[id] = next;
    else delete users[id];

    // reassign the whole object so every open name/profile re-renders right away
    editUsers.users = users;
    saveStateSoon();
}

const editMe = (patch: Record<string, unknown>) => updateMe(cur => ({ ...(cur ?? {}), ...patch }));

// ---- @username (handle) ----
// Discord has no setting for this, so we swap the name on the in-memory copy of
// your account only. Nothing is ever sent to Discord's servers.
let realHandle: string | undefined;
let appliedFake: string | undefined;

function applyHandle() {
    try {
        const me = UserStore.getCurrentUser() as any;
        if (!me) return;
        const wanted = settings.store.handle || "";

        // anything there that isn't the fake name we put in came from Discord, so it's the real one
        if (me.username !== appliedFake) realHandle = me.username;

        const next = wanted || realHandle;
        if (next && me.username !== next) {
            me.username = next;
            (UserStore as any).emitChange?.();
        }
        appliedFake = wanted || undefined;
    } catch (e) {
        console.error("[Clientside] couldn't apply @username", e);
    }
}

const applyHandleSoon = () => { setTimeout(applyHandle, 0); };

function setHandle(raw: string) {
    settings.store.handle = raw.trim().replace(/^@/, "").toLowerCase().slice(0, 32);
    applyHandle();
    saveStateSoon();
}

const catalogId = (icon: string) => icon.startsWith(DISCORD_PREFIX) ? icon.slice(DISCORD_PREFIX.length) : null;
// own keys only, so names like "constructor" don't count as badges
const inCatalog = (id: string) => Object.prototype.hasOwnProperty.call(CATALOG, id);

function isValidBadge(b: CustomBadge) {
    if (!b || typeof b.icon !== "string" || typeof b.name !== "string" || !b.icon.trim() || !b.name.trim()) return false;
    const id = catalogId(b.icon.trim());
    return id === null || inCatalog(id);
}

function setBadges(list: CustomBadge[]) {
    settings.store.badges = list
        .filter(isValidBadge)
        .slice(0, MAX_BADGES)
        .map(b => ({ icon: b.icon.trim(), name: b.name.trim().slice(0, 60) }));
    saveStateSoon();
}

/** Finds a catalog badge from what someone typed: "nitro-opal", "nitro opal", "opal", "Account Age: Sapling"... */
function findCatalogBadge(query: string): string | undefined {
    const norm = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
    const q = norm(query);
    if (!q) return;
    const entries = Object.entries(CATALOG);
    return entries.find(([id]) => norm(id) === q)?.[0]
        ?? entries.find(([, b]) => norm(b.name) === q)?.[0]
        ?? entries.find(([id, b]) => norm(id).startsWith(q) || norm(b.name).startsWith(q))?.[0]
        ?? entries.find(([id, b]) => norm(id).includes(q) || norm(b.name).includes(q))?.[0];
}

function restoreDefault() {
    updateMe(() => undefined);
    settings.store.badges = [];
    settings.store.themeColors = null;
    setHandle("");
    saveStateSoon();
}

// ---- Nitro profile theme ----
function parseHex(v: unknown, what: string): number {
    const hex = typeof v === "string" ? v.trim().replace(/^#/, "").toLowerCase() : "";
    if (!/^[0-9a-f]{6}$/.test(hex)) throw new Error(`${what} should be a 6-digit hex color like ff66cc`);
    return parseInt(hex, 16);
}

function setThemeColors(colors: [string, string] | null) {
    settings.store.themeColors = colors ? [parseHex(colors[0], "Primary color"), parseHex(colors[1], "Accent color")] : null;
    saveStateSoon();
}

// ---- Clientside's own save file (bridge/state.json) ----
// Your look is also kept in Vencord's settings, but if that file can't be written (antivirus,
// permissions...) it would be lost on restart. So the plugin keeps its own copy, restores it when
// Discord connects, and the Clientside app reads your account ID and current look from it.
let restoreDone = false;
let saveTimer: ReturnType<typeof setTimeout> | undefined;

function snapshot() {
    const id = myId();
    const users = (Settings.plugins.EditUsers as any).users ?? {};
    return {
        version: 1,
        myId: id ?? null,
        override: id && users[id] ? clone(users[id]) : null,
        handle: settings.store.handle || "",
        badges: clone(settings.store.badges ?? []),
        themeColors: settings.store.themeColors ?? null,
        savedAt: Date.now()
    };
}

async function saveStateNow() {
    clearTimeout(saveTimer);
    // never save before restoring, or an empty start would overwrite your saved look
    if (!Native || !restoreDone || !myId()) return;
    try {
        await Native.writeState(JSON.stringify(snapshot()));
    } catch (e) {
        console.error("[Clientside] couldn't save state", e);
    }
}

function saveStateSoon() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(saveStateNow, 200);
}

let restoring: Promise<void> | undefined;

/** Restores your saved look once per start. Safe to call from several places at once. */
function restoreState(): Promise<void> {
    if (restoreDone || !Native) return Promise.resolve();
    restoring ??= doRestore().finally(() => { restoring = undefined; });
    return restoring;
}

async function doRestore() {
    const id = myId();
    if (!id || !Native) return; // try again once Discord knows who you are

    try {
        const text = await Native.readState();
        const saved = text ? JSON.parse(text) : null;
        if (saved && saved.myId === id) {
            const editUsers = Settings.plugins.EditUsers as any;
            editUsers.enabled = true;
            const users: Record<string, any> = clone(editUsers.users ?? {});
            if (saved.override && typeof saved.override === "object" && Object.keys(saved.override).length) users[id] = saved.override;
            else delete users[id];
            editUsers.users = users;

            settings.store.handle = typeof saved.handle === "string" ? saved.handle : "";
            settings.store.badges = Array.isArray(saved.badges) ? saved.badges.filter(isValidBadge).slice(0, MAX_BADGES) : [];
            const theme = saved.themeColors;
            settings.store.themeColors = Array.isArray(theme) && theme.length === 2 && theme.every(n => Number.isInteger(n) && n >= 0 && n <= 0xffffff)
                ? [theme[0], theme[1]]
                : null;
        }
    } catch (e) {
        console.error("[Clientside] couldn't restore state", e);
    }

    restoreDone = true;
    applyHandle();
    await saveStateNow(); // writes your account ID even when there was nothing to restore
}

const myTheme = (profile: any): [number, number] | null => {
    const colors = settings.store.themeColors;
    return colors && profile?.userId && profile.userId === myId() ? [colors[0], colors[1]] : null;
};

/** Puts a copied look on your profile. Returns a short summary. */
function applyCopiedLook(look: CopiedLook): string {
    const done: string[] = [];
    if (look.cosmetics) {
        const next: Partial<Record<CosmeticKey, CosmeticValue | "">> = {};
        for (const { key } of COSMETIC_SLOTS) next[key] = look.cosmetics[key] ?? "";
        setCosmetics(next);
        const got = COSMETIC_SLOTS.filter(s => look.cosmetics![s.key]).map(s => s.label);
        if (got.length) done.push(got.join(", "));
    }
    if (look.badges) {
        setBadges(look.badges);
        const n = look.badges.length;
        done.push(n ? `${n} badge${n === 1 ? "" : "s"}` : "badges (they have none, so yours were cleared)");
    }
    if (look.themeColors !== undefined) {
        settings.store.themeColors = look.themeColors;
        saveStateSoon();
        if (look.themeColors) done.push("profile theme");
    }
    let text = done.length ? `Copied their ${done.join(" + ")}.` : "They don't have any badges, theme or shop items to copy.";
    if (look.skippedBadges) text += ` (${look.skippedBadges} badge${look.skippedBadges === 1 ? "" : "s"} left out: staff, moderator and old-username badges aren't copied.)`;
    return text;
}

// ---- Nitro cosmetics ----
function setCosmetics(values: Partial<Record<CosmeticKey, CosmeticValue | "">>) {
    updateMe(cur => {
        const next = { ...(cur ?? {}) };
        for (const [key, value] of Object.entries(values)) {
            if (value) next[key] = value;
            else delete next[key];
        }
        return next;
    });
}

// ---- requests from the Clientside app ----
function cleanField(key: string, value: unknown): string {
    let v = typeof value === "string" ? value.trim() : "";
    if (key.endsWith("Color")) {
        v = v.replace(/^#/, "").toLowerCase();
        if (v && !/^[0-9a-f]{6}$/.test(v)) throw new Error(`${key} should be a 6-digit hex color`);
    }
    if (key.endsWith("Url") && v && !isUrl(v)) throw new Error(`${key} should be a link starting with https://`);
    if (key === "username") v = v.slice(0, 64);
    if (key === "pronouns") v = v.slice(0, 40);
    return v;
}

async function applyRequest(req: BridgeRequest) {
    if (req.reset === true) {
        restoreDefault();
        return;
    }

    // look up anything slow or fallible first, so a bad link changes nothing at all
    const cosmetics: Partial<Record<CosmeticKey, CosmeticValue | "">> = {};
    if (typeof req.copyCosmeticsFrom === "string" && req.copyCosmeticsFrom.trim()) {
        const copied = await copyCosmeticsFrom(req.copyCosmeticsFrom);
        for (const { key } of COSMETIC_SLOTS) cosmetics[key] = copied[key] ?? "";
    }
    if (req.cosmetics && typeof req.cosmetics === "object") {
        for (const { key } of COSMETIC_SLOTS) {
            const value = req.cosmetics[key];
            if (typeof value !== "string") continue;
            cosmetics[key] = value.trim() ? await resolveShopItem(key, value) : "";
        }
    }
    let copied: CopiedLook | undefined;
    const copy = req.copyLookFrom;
    if (copy && typeof copy === "object" && typeof copy.userId === "string") {
        copied = await copyLookFrom(copy.userId, { badges: copy.badges === true, cosmetics: copy.cosmetics === true, theme: copy.theme === true });
    }
    let theme: [string, string] | null | undefined;
    if (req.themeColors === null) theme = null;
    else if (Array.isArray(req.themeColors)) {
        parseHex(req.themeColors[0], "Primary color");
        parseHex(req.themeColors[1], "Accent color");
        theme = [req.themeColors[0], req.themeColors[1]];
    }

    const profile = req.profile && typeof req.profile === "object" ? req.profile : null;
    if (profile || typeof req.overrideRoleColor === "boolean") {
        // validate everything before changing anything
        const cleaned: Record<string, string> = {};
        if (profile) {
            for (const key of PROFILE_FIELDS) {
                if (key in profile) cleaned[key] = cleanField(key, profile[key]);
            }
        }

        updateMe(cur => {
            const next = { ...(cur ?? {}) };
            for (const [key, value] of Object.entries(cleaned)) {
                if (value) next[key] = value;
                else delete next[key];
            }
            if (typeof req.overrideRoleColor === "boolean") {
                const flags = (Number(next.flags) || 0) & ~OVERRIDE_ROLE_COLOR;
                next.flags = flags | (req.overrideRoleColor ? OVERRIDE_ROLE_COLOR : 0);
                if (!next.flags) delete next.flags;
            }
            return next;
        });
    }

    if (typeof req.handle === "string") setHandle(req.handle);
    if (Array.isArray(req.badges)) setBadges(req.badges);
    if (Object.keys(cosmetics).length) setCosmetics(cosmetics);
    if (theme !== undefined) setThemeColors(theme);
    if (copied) lastCopySummary = applyCopiedLook(copied);
}

let lastCopySummary = "";

let polling = false;
// Don't touch the bridge until Discord has fully connected, so shop lookups and
// profile fetches work. Anything sent while Discord was starting just waits.
let ready = false;

async function checkBridge() {
    if (polling || !Native) return;
    if (!ready) {
        if (!UserStore.getCurrentUser()) return;
        ready = true;
    }
    if (!restoreDone) await restoreState();
    polling = true;
    try {
        const text = await Native.takePending();
        if (!text) return;

        let req: BridgeRequest;
        try {
            req = JSON.parse(text);
        } catch {
            return; // half-written or broken file, nothing we can do
        }
        if (!req || typeof req.id !== "string") return;

        try {
            if (req.reload !== true) requireId();
            lastCopySummary = "";
            await applyRequest(req);
            await saveStateNow(); // so the app reads the new look right after this answer
            await Native.ack(req.id, true, lastCopySummary || "applied");
            if (req.reload === true) setTimeout(() => location.reload(), 250);
        } catch (e) {
            await Native.ack(req.id, false, e instanceof Error ? e.message : String(e));
        }
    } catch (e) {
        console.error("[Clientside] bridge error", e);
    } finally {
        polling = false;
    }
}

let bridgeTimer: ReturnType<typeof setInterval> | undefined;

// ---- chat commands ----
function run(input: string): string | Promise<string> {
    const [rawCmd, ...rest] = input.trim().split(/\s+/);
    const cmd = (rawCmd ?? "").toLowerCase();
    const arg = rest.join(" ").trim();

    switch (cmd) {
        case "display":
        case "displayname":
        case "name":
            if (!arg) return "Usage: `$display <name>`";
            editMe({ username: cleanField("username", arg) });
            return `Your display name now shows as **${arg}** (only on your screen).`;

        case "username":
        case "handle":
            setHandle(arg);
            return settings.store.handle
                ? `Your @username now shows as **@${settings.store.handle}** (only on your screen).`
                : "@username is back to your real one.";

        case "color":
        case "colour": {
            const hex = arg.replace(/^#/, "").toLowerCase();
            if (!/^[0-9a-f]{6}$/.test(hex)) return "Usage: `$color ff66cc` (a 6-digit hex color)";
            editMe({ usernameColor: hex });
            return `Name color set to #${hex}.`;
        }

        case "avatar":
            if (!isUrl(arg)) return "Usage: `$avatar https://...` (a direct image link)";
            editMe({ avatarUrl: arg });
            return "Avatar changed.";

        case "banner":
            if (!isUrl(arg)) return "Usage: `$banner https://...` (a direct image link)";
            editMe({ bannerUrl: arg });
            return "Banner changed.";

        case "pronouns":
            updateMe(cur => {
                const next = { ...(cur ?? {}) };
                if (arg) next.pronouns = arg.slice(0, 40);
                else delete next.pronouns;
                return next;
            });
            return arg ? `Pronouns set to **${arg}**.` : "Pronouns cleared.";

        case "badge":
        case "badges":
            return runBadge(rest);

        case "theme": {
            if (!arg) return "Usage: `$theme ff66cc 5865f2` (primary, accent) or `$theme off`";
            if (/^(off|none|clear|reset)$/i.test(arg)) {
                setThemeColors(null);
                return "Profile theme removed.";
            }
            const [primary, accent = rest[0]] = rest;
            setThemeColors([primary, accent]);
            return `Profile theme set to #${primary.replace(/^#/, "")} and #${accent.replace(/^#/, "")}. Open your profile to see it.`;
        }

        case "decoration":
        case "effect":
        case "nameplate":
        case "frame": {
            const key = SLOT_COMMANDS[cmd];
            const { label } = COSMETIC_SLOTS.find(s => s.key === key)!;
            if (!arg) return `Usage: \`$${cmd} <Discord Shop link>\` or \`$${cmd} off\`. In the Shop, open an item and copy its Share link.`;
            if (/^(off|none|clear|reset)$/i.test(arg)) {
                setCosmetics({ [key]: "" });
                return `Your ${label} is back to your real one.`;
            }
            return resolveShopItem(key, arg).then(item => {
                setCosmetics({ [key]: item });
                return `Now wearing **${typeof item === "object" ? item.name : arg}** as your ${label} (only on your screen).`;
            });
        }

        case "copy":
            if (!arg) return "Usage: `$copy <user id>`. Turn on Developer Mode, right-click someone and pick Copy User ID.";
            return copyLookFrom(arg, { badges: true, cosmetics: true, theme: true }).then(applyCopiedLook);

        case "reset":
            restoreDefault();
            return "Everything is back to default.";

        case "cshelp":
        default:
            return HELP;
    }
}

function runBadge(args: string[]): string {
    const [sub, icon, ...nameParts] = args;
    const badges: CustomBadge[] = clone(settings.store.badges ?? []);

    switch ((sub ?? "").toLowerCase()) {
        case "add": {
            const name = nameParts.join(" ").trim();
            if (!icon || !name) return "Usage: `$badge add 🔥 Fire Starter` or `$badge add https://.../icon.png Cool Badge`";
            if (badges.length >= MAX_BADGES) return `You already have ${MAX_BADGES} badges. Remove one first.`;
            setBadges([...badges, { icon, name }]);
            return `Added badge **${name}**. Open your profile to see it.`;
        }
        case "discord": {
            const query = [icon, ...nameParts].join(" ").trim();
            if (!query) {
                const cats = [...new Set(Object.values(CATALOG).map(b => b.category))];
                return "Usage: `$badge discord <badge name>`, e.g. `$badge discord nitro opal`, `$badge discord boost 9`, `$badge discord sapling`.\n"
                    + "Categories: " + cats.join(", ") + ".\nOpen the Clientside app to browse them all with pictures.";
            }
            const id = findCatalogBadge(query);
            if (!id) return `No Discord badge matches **${query}**. Try \`$badge discord\` for ideas.`;
            if (badges.length >= MAX_BADGES) return `You already have ${MAX_BADGES} badges. Remove one first.`;
            const hover = CATALOG[id].tooltip;
            setBadges([...badges, { icon: DISCORD_PREFIX + id, name: hover }]);
            return `Added **${CATALOG[id].name}**. Open your profile to see it.`;
        }
        case "remove": {
            const name = [icon, ...nameParts].join(" ").trim().toLowerCase();
            const kept = badges.filter(b => b.name.toLowerCase() !== name && b.icon.toLowerCase() !== DISCORD_PREFIX + name);
            if (kept.length === badges.length) return `No badge called **${name}**.`;
            setBadges(kept);
            return "Badge removed.";
        }
        case "clear":
            setBadges([]);
            return "All custom badges removed.";
        default:
            return badges.length
                ? "Your badges: " + badges.map(b => {
                    const id = catalogId(b.icon);
                    return id ? `${CATALOG[id]?.name ?? id} (${b.name})` : `${b.icon} ${b.name}`;
                }).join(", ")
                : "No custom badges yet. Try `$badge add 🔥 Fire Starter`.";
    }
}

const errorText = (e: unknown) => `Clientside error: ${e instanceof Error ? e.message : String(e)}`;

async function runSafely(input: string): Promise<string> {
    try {
        return await run(input);
    } catch (e) {
        return errorText(e);
    }
}

function reply(channelId: string, input: string) {
    runSafely(input).then(content => sendBotMessage(channelId, { content }));
}

// ---- badges on your profile ----
function EmojiBadge({ icon, name }: { icon: string; name: string; }) {
    return (
        <span
            title={name}
            aria-label={name}
            style={{ fontSize: 16, lineHeight: "22px", display: "inline-block", width: 22, textAlign: "center", cursor: "default" }}
        >
            {icon}
        </span>
    );
}

function toProfileBadge(b: CustomBadge, i: number): ProfileBadge | null {
    const base = { id: `clientside-${i}`, position: BadgePosition.START } as const;
    const id = catalogId(b.icon);

    if (id) {
        if (!inCatalog(id)) return null;
        const entry = CATALOG[id];
        return { ...base, description: b.name, name: entry.name, detail: b.name, infoLabel: entry.category, iconSrc: entry.icon, largeIconSrc: entry.icon };
    }
    if (isUrl(b.icon)) {
        return { ...base, description: b.name, name: b.name, iconSrc: b.icon, largeIconSrc: b.icon, props: { style: { borderRadius: 4 } } };
    }
    return { ...base, key: `clientside-${i}`, description: b.name, component: () => <EmojiBadge icon={b.icon} name={b.name} /> };
}

const badgeProvider: ProfileBadge = {
    id: "clientside-badges",
    position: BadgePosition.START,
    getBadges({ userId }: BadgeUserArgs) {
        if (!userId || userId !== myId()) return [];
        return (settings.store.badges ?? [])
            .map(toProfileBadge)
            .filter((b): b is ProfileBadge => b !== null);
    }
};

export default definePlugin({
    name: "Clientside",
    description: "Change your own display name, @username, color, avatar, banner, pronouns and badges on your screen only. Type $cshelp in any chat.",
    authors: [{ name: "spottedsnowbunny", id: 0n }],
    dependencies: ["EditUsers", "MessageEventsAPI", "CommandsAPI"],
    enabledByDefault: true,
    settings,

    // Nitro profile theme colors on your own profile, on your screen only.
    // Same hooks as Vencord's FakeProfileThemes plugin (so don't turn both on).
    patches: [
        {
            find: "}getPreviewThemeColors(",
            replacement: [
                {
                    match: /(}getPreviewThemeColors\(.+?)this\.themeColors/,
                    replace: "$1$self.themeColorsFor(this)"
                },
                {
                    match: /(?<=canEditThemes\(\){return )/,
                    replace: "$self.hasClientsideTheme(this)||"
                }
            ]
        }
    ],

    themeColorsFor(profile: any) {
        try {
            return myTheme(profile) ?? profile?.themeColors;
        } catch {
            return profile?.themeColors;
        }
    },

    hasClientsideTheme(profile: any) {
        try {
            return myTheme(profile) !== null;
        } catch {
            return false;
        }
    },

    start() {
        myId();
        addProfileBadge(badgeProvider);
        applyHandle();
        checkBridge(); // pick up anything sent while Discord was closed
        bridgeTimer = setInterval(checkBridge, 1000);
    },

    stop() {
        clearInterval(bridgeTimer);
        removeProfileBadge(badgeProvider);
        const me = UserStore.getCurrentUser() as any;
        if (me && appliedFake && realHandle && me.username === appliedFake) me.username = realHandle;
        appliedFake = undefined;
    },

    flux: {
        CONNECTION_OPEN() {
            myId();
            applyHandleSoon();
            ready = true;
            restoreState();
        },
        CURRENT_USER_UPDATE: applyHandleSoon,
        USER_UPDATE: applyHandleSoon
    },

    // "$display 13x" typed in chat runs here and never gets sent to Discord.
    onBeforeMessageSend(channelId, msg) {
        const text = msg.content?.trim() ?? "";
        if (!text.startsWith(PREFIX)) return;

        const cmd = text.slice(PREFIX.length).split(/\s+/)[0]?.toLowerCase();
        if (!COMMANDS.has(cmd)) return; // not ours, e.g. "$5 pizza", so send normally

        reply(channelId, text.slice(PREFIX.length));
        return { cancel: true };
    },

    commands: [{
        name: "cs",
        description: "Clientside: change how your profile looks on your screen only",
        inputType: ApplicationCommandInputType.BUILT_IN,
        options: [{
            name: "command",
            description: "e.g. display 13x, username 13x, color ff66cc, badge add 🔥 Fire Starter, reset",
            type: ApplicationCommandOptionType.STRING,
            required: true
        }],
        execute(args, { channel }) {
            reply(channel.id, findOption<string>(args, "command", "cshelp"));
        }
    }]
});
