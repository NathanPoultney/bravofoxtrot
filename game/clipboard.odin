package bravofoxtrot

import "core:fmt"
import "core:math/rand"
import "core:strings"

import slate "../slate/src"

// =============================================================================
// Screenshot clipboard: every snip still posts itself automatically, but it is
// also copied here. Ctrl+V in the chat box attaches it, you add a caption, and
// Enter posts it again for a caption bonus (once per screenshot).
// =============================================================================

CAPTION_BONUS :: 150

clip: struct {
    has:      bool,
    scored:   bool, // a real receipt (only those earn the caption bonus)
    attached: bool,
    pasted:   bool,
    author:   int,
    text:     string,
    minute:   int,
    label:    string,
}

clipboard_copy :: proc(author: int, text: string, minute: int, label: string, scored: bool) {
    // A scored receipt copies the same message a second time; only announce it once
    repeat := clip.has && !clip.pasted && clip.author == author && clip.minute == minute && clip.text == text
    clip = {
        has    = true,
        scored = scored,
        author = author,
        text   = strings.clone(text, g.day_alloc),
        minute = minute,
        label  = strings.clone(label, g.day_alloc),
    }
    if !repeat {
        float_text("copied! Ctrl+V to repost it with a caption", {TEXT_X + 300, input_rect().y - 100}, COL_LINK)
    }
}

clipboard_reset :: proc() {
    clip = {}
}

paste_pressed :: proc() -> bool {
    modifier := slate.is_key_down(.LEFT_CONTROL) || slate.is_key_down(.RIGHT_CONTROL) || slate.is_key_down(.LEFT_SUPER) || slate.is_key_down(.RIGHT_SUPER)
    return modifier && slate.is_key_pressed(.V)
}

// Called from the chat box while it has focus
update_clipboard_input :: proc() {
    if paste_pressed() {
        clipboard_paste()
    }
    // Backspace on an empty box takes the attachment off again
    if clip.attached && chat.length == 0 && slate.is_key_pressed(.BACKSPACE) {
        clip.attached = false
    }
}

clipboard_paste :: proc() {
    {
        if !clip.has {
            float_text("clipboard is empty: drag over a message to snip it first", {TEXT_X + 200, input_rect().y - 30}, COL_DIM)
        } else if !viewing_main() {
            float_text("screenshots go in #bravofoxtrot", {TEXT_X + 200, input_rect().y - 30}, COL_DIM)
        } else if !clip.attached {
            clip.attached = true
            audio_play(.Blip)
        }
    }
}

// -----------------------------------------------------------------------------
// Right-click menu on the chat box
// -----------------------------------------------------------------------------

MENU_W :: 230
MENU_ROW_H :: 30

Menu_Item :: struct {
    label:    string,
    shortcut: string,
    enabled:  bool,
    action:   proc(),
}

input_menu: struct {
    open:     bool,
    pos:      Vector2,
    consumed: bool, // a click this frame went to the menu, not the feed
}

input_menu_items :: proc() -> [dynamic]Menu_Item {
    items := make([dynamic]Menu_Item, context.temp_allocator)
    if clip.attached {
        append(&items, Menu_Item{"Remove screenshot", "Backspace", true, proc() { clip.attached = false }})
    } else {
        append(&items, Menu_Item{"Paste screenshot", "Ctrl+V", clip.has && viewing_main(), clipboard_paste})
    }
    append(&items, Menu_Item{"Clear message", "", chat.length > 0, proc() { chat.length = 0 }})
    append(&items, Menu_Item{"Copy", "nothing to copy", false, nil})
    append(&items, Menu_Item{"Paste as plain text", "it's a screenshot", false, nil})
    return items
}

input_menu_rect :: proc(count: int) -> Rectangle {
    h := f32(count) * MENU_ROW_H + 12
    x := min(input_menu.pos.x, f32(VIRTUAL_W) - MENU_W - 8)
    return Rectangle{x, input_menu.pos.y - h - 4, MENU_W, h}
}

input_menu_row :: proc(count, row: int) -> Rectangle {
    rect := input_menu_rect(count)
    return Rectangle{rect.x + 6, rect.y + 6 + f32(row) * MENU_ROW_H, rect.width - 12, MENU_ROW_H}
}

// Returns true when the menu took this frame's input
update_input_menu :: proc() -> bool {
    input_menu.consumed = false
    if !input_menu.open {
        if slate.is_mouse_button_pressed(.RIGHT) && point_in_rect(g.mouse, input_rect()) {
            input_menu.open = true
            input_menu.pos = g.mouse
            chat.focused = true
            audio_play(.Click)
            input_menu.consumed = true
            return true
        }
        return false
    }

    items := input_menu_items()
    if slate.is_key_pressed(.ESCAPE) || slate.is_mouse_button_pressed(.RIGHT) {
        input_menu.open = false
        input_menu.consumed = true
        return true
    }
    if slate.is_mouse_button_pressed(.LEFT) {
        input_menu.open = false
        input_menu.consumed = true
        for item, row in items {
            if item.enabled && item.action != nil && point_in_rect(g.mouse, input_menu_row(len(items), row)) {
                item.action()
                audio_play(.Click)
            }
        }
        chat.focused = true
        return true
    }
    return true
}

draw_input_menu :: proc() {
    if !input_menu.open {
        return
    }
    items := input_menu_items()
    rect := input_menu_rect(len(items))
    slate.draw_rectangle_rounded({rect.x + 3, rect.y + 5, rect.width, rect.height}, 0.08, 8, {0, 0, 0, 120})
    slate.draw_rectangle_rounded(rect, 0.08, 8, {36, 40, 47, 255})
    slate.draw_rectangle_rounded_outline(rect, 0.08, 8, 1, {74, 80, 90, 255})
    for item, row in items {
        row_rect := input_menu_row(len(items), row)
        if item.enabled && point_in_rect(g.mouse, row_rect) {
            slate.draw_rectangle_rounded(row_rect, 0.25, 6, COL_SIDEBAR_HI)
        }
        colour := item.enabled ? COL_TEXT : Colour{100, 106, 116, 255}
        draw_label(font_regular, item.label, {row_rect.x + 10, row_rect.y + 7}, 15, colour)
        if len(item.shortcut) > 0 {
            w, _ := slate.measure_text(font_regular, item.shortcut, 12)
            draw_label(font_regular, item.shortcut, {row_rect.x + row_rect.width - w - 10, row_rect.y + 9}, 12, COL_DIM)
        }
    }
}

// Posts the attached screenshot with whatever's typed as the caption
post_pasted_receipt :: proc(caption: string) {
    clip.attached = false
    text := len(caption) > 0 ? caption : "reposting this for visibility :eyes:"

    receipt := post_message(AUTHOR_YOU, .Receipt, text)
    receipt.quoted_author = clip.author
    receipt.quoted_text = clip.text
    receipt.quoted_minute = clip.minute
    receipt.quoted_label = clip.label
    measure_message(receipt)
    receipt_id := receipt.id

    if clip.pasted {
        // Same screenshot twice: the channel notices
        schedule(Pending_Event{at = 1.2, kind = .Reply, author = pick_poster(clip.author), text = rand.choice(REPASTE_REPLIES[:])})
        schedule(Pending_Event{at = 0.7, kind = .Add_Reaction, message_id = receipt_id, text = ":clown:"})
        return
    }
    clip.pasted = true

    reactions := 3 + rand.int_max(4)
    if len(caption) > 0 && clip.scored {
        award_points(CAPTION_BONUS)
        float_text(fmt.tprintf("CAPTIONED +%d", int(f32(CAPTION_BONUS) * bloom_multiplier())), {TEXT_X + 260, FEED_Y + FEED_H - 80}, COL_GOOD)
        unlock(.Paste_Captioned)
        reactions += 3
    }
    for i in 0 ..< reactions {
        schedule(Pending_Event{at = 0.4 + f32(i) * 0.25, kind = .Add_Reaction, message_id = receipt_id, text = rand.choice(REACTIONS[:])})
    }
    if clip.author >= 0 {
        schedule(Pending_Event{at = 1.5, kind = .Reply, author = clip.author, text = rand.choice(PASTED_VICTIM_REPLIES[:])})
    }
    if len(caption) > 0 {
        handle_player_message(caption, receipt_id)
    }
}

REPASTE_REPLIES := [?]string {
    "we've seen this one",
    "you already posted that. twice now",
    "the receipt is not getting funnier the more you post it",
    "this is a repost. i have the receipt for your receipt",
}

PASTED_VICTIM_REPLIES := [?]string {
    "you posted it AGAIN? with a CAPTION?",
    "the caption is slander",
    "i did not consent to being captioned",
    "ok the caption is kind of funny. still deleting my account",
}

// The attachment preview above the chat box, plus a paste hint
draw_clipboard_attachment :: proc() {
    input := input_rect()
    text := chat_text()
    if len(text) > 0 && text[0] == '/' {
        return
    }

    if clip.attached {
        card := Rectangle{input.x, input.y - 74, 460, 66}
        slate.draw_rectangle_rounded(card, 0.15, 8, {30, 34, 40, 255})
        slate.draw_rectangle_rounded_outline(card, 0.15, 8, 1, COL_LINK)
        slate.draw_rectangle_rounded({card.x + 10, card.y + 10, 46, 46}, 0.2, 6, {50, 56, 66, 255})
        draw_avatar(clip.author, {card.x + 16, card.y + 16}, 34)
        draw_label(font_bold, fmt.tprintf("%s said:", author_name(clip.author)), {card.x + 68, card.y + 10}, 14, COL_TEXT)
        snippet := clip.text
        if len(snippet) > 48 {
            snippet = fmt.tprintf("%s...", snippet[:45])
        }
        draw_label(font_regular, snippet, {card.x + 68, card.y + 30}, 13, COL_DIM)
        bonus := !clip.pasted && clip.scored
        hint := clip.pasted ? "already posted once (no bonus)" : clip.scored ? fmt.tprintf("add a caption for +%d", CAPTION_BONUS) : "not a quote (no bonus)"
        draw_label(font_bold, hint, {card.x + 280, card.y + 10}, 12, bonus ? COL_GOOD : COL_DIM)
        draw_label(font_regular, "Backspace to remove", {card.x + 330, card.y + 46}, 11, COL_DIM)
    } else if clip.has && chat.focused && chat.length == 0 && viewing_main() {
        draw_label(font_regular, "Ctrl+V to paste your last screenshot", {input.x + input.width - 260, input.y + 13}, 13, COL_DIM)
    }
}
