/*
 * Vencord, a Discord client mod
 * Copyright (c) 2026 spottedsnowbunny
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Clientside: native helper (runs in Discord's main process, so it can read files).
// The Clientside app drops changes into %LOCALAPPDATA%\Clientside\bridge\pending.json,
// the plugin picks them up here, applies them live, and writes applied.json so the
// app knows it worked.

import { IpcMainInvokeEvent } from "electron";
import { existsSync, mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "fs";
import { join } from "path";

const base = process.env.LOCALAPPDATA;
const BRIDGE = base ? join(base, "Clientside", "bridge") : null;

export function takePending(_: IpcMainInvokeEvent): string | null {
    if (!BRIDGE) return null;
    const file = join(BRIDGE, "pending.json");
    try {
        if (!existsSync(file)) return null;
        const text = readFileSync(file, "utf8").replace(/^﻿/, "");
        unlinkSync(file);
        return text;
    } catch {
        return null;
    }
}

export function ack(_: IpcMainInvokeEvent, id: string, ok: boolean, message: string) {
    if (!BRIDGE) return;
    try {
        mkdirSync(BRIDGE, { recursive: true });
        const file = join(BRIDGE, "applied.json");
        writeFileSync(file + ".tmp", JSON.stringify({ id, ok, message, at: Date.now() }));
        renameSync(file + ".tmp", file);
    } catch { /* the app will fall back to restarting Discord */ }
}
