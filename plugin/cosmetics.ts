/*
 * Vencord, a Discord client mod
 * Copyright (c) 2026 spottedsnowbunny
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Clientside: Nitro cosmetics (avatar decoration, profile effect, nameplate, profile frame).
// Shop lookups use Vencord's built-in EditUsers plugin; the copy-from-user logic is adapted from it.
// EditUsers: Copyright (c) 2024 Vendicated and contributors

import type { CosmeticOverride } from "@plugins/editUsers/data";
import { CosmeticType, getShopProduct } from "@plugins/editUsers/shop";
import { findByCodeLazy } from "@webpack";
import { SelectedGuildStore } from "@webpack/common";

export const COSMETIC_SLOTS = [
    { key: "decoration", type: CosmeticType.AvatarDecoration, label: "avatar decoration" },
    { key: "profileEffect", type: CosmeticType.ProfileEffect, label: "profile effect" },
    { key: "nameplate", type: CosmeticType.Nameplate, label: "nameplate" },
    { key: "profileFrame", type: CosmeticType.ProfileFrame, label: "profile frame" },
] as const;

export type CosmeticKey = typeof COSMETIC_SLOTS[number]["key"];
export type CosmeticValue = CosmeticOverride | string;

const snowflake = /^\d{17,20}$/;

/** "https://discord.com/shop#itemSkuId=123..." or a bare SKU id -> SKU id */
export function parseShopSku(input: string): string | undefined {
    const text = input.trim();
    if (snowflake.test(text)) return text;
    try {
        const url = new URL(text);
        const isShop = url.protocol === "https:"
            && /^(?:(?:canary|ptb|www)\.)?discord\.com$/.test(url.hostname)
            && url.pathname.replace(/\/$/, "") === "/shop";
        if (isShop) return /itemSkuId=(\d{17,20})/.exec(url.hash + url.search)?.[1];
    } catch { /* not a link */ }
    return undefined;
}

/** Looks a shop link up and returns the cosmetic for one slot */
export async function resolveShopItem(key: CosmeticKey, input: string): Promise<CosmeticOverride> {
    const slot = COSMETIC_SLOTS.find(s => s.key === key)!;
    const sku = parseShopSku(input);
    if (!sku) throw new Error("That isn't a Discord Shop link. In the Shop, open the item and copy its Share link.");

    const product = await getShopProduct(sku);
    if (!product) throw new Error("Couldn't load that shop item. Check the link and try again.");

    const exact = product.items.filter(item => item.skuId === sku);
    const item = (exact.length ? exact : product.items).find(item => item.type === slot.type);
    if (!item) throw new Error(`"${product.name}" doesn't include ${/^[aeiou]/.test(slot.label) ? "an" : "a"} ${slot.label}.`);

    return { skuId: item.skuId, name: product.name, asset: item.asset, label: item.label, palette: item.palette };
}

// ---- copy from another user (adapted from EditUsers) ----

interface EquippedCosmetic {
    sku_id?: string;
    asset?: string;
    label?: string;
    palette?: string;
    expires_at?: string | null;
}

interface ProfileCosmetics {
    collectibles?: (EquippedCosmetic & { type: CosmeticType; })[] | null;
    profile_effect?: ({ id?: string; } & EquippedCosmetic) | null;
}

interface ProfileUser {
    avatar_decoration_data?: EquippedCosmetic | null;
    collectibles?: { nameplate?: EquippedCosmetic | null; } | null;
}

interface ProfileResponse {
    user: ProfileUser;
    user_profile?: ProfileCosmetics | null;
    guild_member?: ProfileUser | null;
    guild_member_profile?: ProfileCosmetics | null;
}

const fetchProfile = findByCodeLazy('"USER_PROFILE_FETCH_SUCCESS"', '"USER_PROFILE_FETCH_START"', "join_request_id") as (
    userId: string,
    options: { guildId?: string; },
    onResponse: (profile: ProfileResponse) => void,
) => Promise<void>;

const isEquipped = (item?: EquippedCosmetic | null): item is EquippedCosmetic =>
    item != null && (!item.expires_at || Date.parse(item.expires_at) > Date.now());

function readProfileCosmetics(profile?: ProfileCosmetics | null, user?: ProfileUser | null) {
    const found: Partial<Record<CosmeticKey, CosmeticValue>> = {};
    for (const { key, type } of COSMETIC_SLOTS) {
        const item = profile?.collectibles?.find(c => c.type === type && isEquipped(c));
        const equipped = key === "decoration" ? user?.avatar_decoration_data
            : key === "nameplate" ? user?.collectibles?.nameplate : undefined;
        const meta = isEquipped(equipped) ? equipped : undefined;
        const legacyEffect = key === "profileEffect" && isEquipped(profile?.profile_effect) ? profile!.profile_effect! : undefined;
        const skuId = item?.sku_id ?? meta?.sku_id ?? legacyEffect?.sku_id ?? legacyEffect?.id;

        if (skuId) {
            const details = meta?.sku_id === skuId ? meta : item;
            found[key] = { skuId, asset: details?.asset, label: details?.label, palette: details?.palette };
        } else if (key === "decoration" && meta?.asset) {
            found.decoration = meta.asset;
        }
    }
    return found;
}

/** Everything another user has equipped (decoration, effect, nameplate, frame) */
export async function copyCosmeticsFrom(userId: string) {
    const id = userId.trim();
    if (!snowflake.test(id)) throw new Error("That isn't a Discord user ID. Turn on Developer Mode, right-click someone and pick Copy User ID.");

    const guildId = SelectedGuildStore.getGuildId();
    let found: Partial<Record<CosmeticKey, CosmeticValue>> = {};
    const receive = (res: ProfileResponse) => {
        found = { ...readProfileCosmetics(res.user_profile, res.user), ...readProfileCosmetics(res.guild_member_profile, res.guild_member) };
    };

    try {
        await fetchProfile(id, { guildId: guildId ?? undefined }, receive);
    } catch (e) {
        const { status } = e as { status?: number; };
        if (!guildId || (status !== 403 && status !== 404)) throw new Error("Couldn't load that user's profile.");
        await fetchProfile(id, {}, receive);
    }

    // nameplates need their asset from the shop
    const plate = found.nameplate;
    if (typeof plate === "object" && !plate.asset) {
        delete found.nameplate;
        try {
            found.nameplate = await resolveShopItem("nameplate", plate.skuId);
        } catch { /* leave it out */ }
    }

    if (!Object.keys(found).length) throw new Error("That user isn't wearing any decorations, effects, nameplates or frames.");
    return found;
}
