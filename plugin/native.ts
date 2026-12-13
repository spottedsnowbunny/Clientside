/*
 * Vencord, a Discord client mod
 * Copyright (c) 2026 spottedsnowbunny
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Clientside: native helper (runs in Discord's main process, so it can read and write files).
// Everything lives in %LOCALAPPDATA%\Clientside\bridge:
//   pending.json  the Clientside app drops changes here; the plugin picks them up and deletes it
//   applied.json  the plugin's answer, so the app knows it worked
//   state.json    the plugin's own copy of your look (and your account ID). The app reads it,
//                 and the plugin restores your look from it when Discord starts. This doesn't
//                 depend on Vencord's own settings file being writable.

import { IpcMainInvokeEvent } from "electron";
import { existsSync, mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "fs";
import { join } from "path";

const base = process.env.LOCALAPPDATA;
const BRIDGE = base ? join(base, "Clientside", "bridge") : null;

function writeAtomic(name: string, text: string) {
    if (!BRIDGE) return;
    mkdirSync(BRIDGE, { recursive: true });
    const file = join(BRIDGE, name);
    writeFileSync(file + ".tmp", text);
    renameSync(file + ".tmp", file);
}

function readText(name: string): string | null {
    if (!BRIDGE) return null;
    const file = join(BRIDGE, name);
    if (!existsSync(file)) return null;
    return readFileSync(file, "utf8").replace(/^﻿/, "");
}

export function takePending(_: IpcMainInvokeEvent): string | null {
    try {
        const text = readText("pending.json");
        if (text === null) return null;
        unlinkSync(join(BRIDGE!, "pending.json"));
        return text;
    } catch {
        return null;
    }
}

export function ack(_: IpcMainInvokeEvent, id: string, ok: boolean, message: string) {
    try {
        writeAtomic("applied.json", JSON.stringify({ id, ok, message, at: Date.now() }));
    } catch { /* the app will fall back to restarting Discord */ }
}

export function writeState(_: IpcMainInvokeEvent, json: string): boolean {
    try {
        writeAtomic("state.json", json);
        return true;
    } catch {
        return false;
    }
}

export function readState(_: IpcMainInvokeEvent): string | null {
    try {
        return readText("state.json");
    } catch {
        return null;
    }
}
