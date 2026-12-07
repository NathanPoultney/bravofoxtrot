package bravofoxtrot

import "core:fmt"
import "core:math/rand"

import slate "../slate/src"

// =============================================================================
// Reacting yourself: click a reaction pill to add (or take back) yours, or hover
// a message for a quick-reaction toolbar with a "+" picker, like at work.
// =============================================================================

QUICK_REACTIONS := [?]string {":joy:", ":eyes:", ":receipt:", ":skull:", ":fire:"}
REACT_BTN :: 32
PICKER_COLS :: 7
PICKER_CELL :: 34

react_ui: struct {
    hover_id:    int,
    has_hover:   bool,
    picker_open: bool,
    picker_id:   int,
    consumed:    bool, // this frame's click went to a reaction control
}

// --- Geometry ----------------------------------------------------------------

reaction_row_y :: proc(message: ^Message) -> f32 {
    return message.y + message.height - REACTION_ROW_H - 2
}

reaction_pill_width :: proc(reaction: Reaction) -> f32 {
    _, has_sprite := emoji_sprite(reaction.label)
    text := has_sprite ? fmt.tprintf("%d", reaction.count) : fmt.tprintf("%s %d", reaction.label, reaction.count)
    w, _ := slate.measure_text(font_bold, text, 13)
    return w + (has_sprite ? 18 : 0) + 20
}

reaction_pill_rect :: proc(message: ^Message, index: int) -> Rectangle {
    x := TEXT_X
    y := reaction_row_y(message)
    for i in 0 ..< index {
        x += reaction_pill_width(message.reactions[i]) + 8
    }
    return Rectangle{x, y, reaction_pill_width(message.reactions[index]), 24}
}

toolbar_rect :: proc(message: ^Message) -> Rectangle {
    w := f32(len(QUICK_REACTIONS) + 1) * REACT_BTN + 8
    return Rectangle{FEED_X + FEED_W - 24 - w, max(message.y - 14, FEED_Y + 2), w, REACT_BTN + 4}
}

toolbar_button :: proc(message: ^Message, index: int) -> Rectangle {
    bar := toolbar_rect(message)
    return Rectangle{bar.x + 4 + f32(index) * REACT_BTN, bar.y + 2, REACT_BTN, REACT_BTN}
}

picker_rect :: proc(message: ^Message) -> Rectangle {
    bar := toolbar_rect(message)
    rows := (len(REACTIONS) + PICKER_COLS - 1) / PICKER_COLS
    w := f32(PICKER_COLS) * PICKER_CELL + 12
    h := f32(rows) * PICKER_CELL + 34
    y := bar.y + bar.height + 4
    if y + h > FEED_Y + FEED_H - 4 {
        y = bar.y - h - 4
    }
    return Rectangle{bar.x + bar.width - w, y, w, h}
}

picker_cell :: proc(message: ^Message, index: int) -> Rectangle {
    rect := picker_rect(message)
    col := index % PICKER_COLS
    row := index / PICKER_COLS
    return Rectangle{rect.x + 6 + f32(col) * PICKER_CELL, rect.y + 28 + f32(row) * PICKER_CELL, PICKER_CELL, PICKER_CELL}
}

can_react :: proc(message: ^Message) -> bool {
    return message.state != .Deleted && !message.takedown && fx.rmrf_t <= 0
}

find_in :: proc(messages: []Message, id: int) -> ^Message {
    for &message in messages {
        if message.id == id {
            return &message
        }
    }
    return nil
}

// --- Behaviour ---------------------------------------------------------------

toggle_my_reaction :: proc(message: ^Message, label: string) {
    for i in 0 ..< message.reaction_n {
        reaction := &message.reactions[i]
        if reaction.label != label {
            continue
        }
        if reaction.mine {
            reaction.mine = false
            reaction.count -= 1
            if reaction.count <= 0 {
                for j in i ..< message.reaction_n - 1 {
                    message.reactions[j] = message.reactions[j + 1]
                }
                message.reaction_n -= 1
                measure_message(message)
            }
            audio_play(.Click)
        } else {
            reaction.mine = true
            reaction.count += 1
            reaction.pop = 1
            audio_play(.Blip)
            react_side_effects(message, label)
        }
        return
    }
    if message.reaction_n < len(message.reactions) {
        message.reactions[message.reaction_n] = Reaction{label = label, count = 1, pop = 1, mine = true}
        message.reaction_n += 1
        measure_message(message)
        audio_play(.Blip)
        react_side_effects(message, label)
    }
}

// The channel notices: the first time you react to a message, others may pile on
react_side_effects :: proc(message: ^Message, label: string) {
    if message.you_reacted || !viewing_main() {
        return
    }
    message.you_reacted = true
    if rand.float32() < 0.4 {
        for i in 0 ..< 1 + rand.int_max(3) {
            schedule(Pending_Event{at = 0.7 + f32(i) * 0.4 + rand.float32() * 0.3, kind = .Add_Reaction, message_id = message.id, text = label})
        }
    }
    if label == ":receipt:" && message.author >= 0 && message.kind == .DQMOT && message.state == .Live && rand.float32() < 0.5 {
        schedule(Pending_Event{at = 1.0, kind = .Reply, author = message.author, text = "why did you react with a receipt. what does that mean. delete it"})
    }
}

// Returns true when the click this frame went to a reaction control (so it
// doesn't also start a snip)
update_reaction_input :: proc() -> bool {
    messages := current_view_messages()
    if g.snip.active || side.status_open || input_menu.open {
        react_ui.has_hover = false
        react_ui.picker_open = false
        return false
    }
    mouse := g.mouse
    clicked := slate.is_mouse_button_pressed(.LEFT)

    if react_ui.picker_open {
        message := find_in(messages, react_ui.picker_id)
        if message == nil {
            react_ui.picker_open = false
            return false
        }
        react_ui.hover_id = message.id
        react_ui.has_hover = true
        if slate.is_key_pressed(.ESCAPE) {
            react_ui.picker_open = false
            return true
        }
        if clicked || slate.is_mouse_button_pressed(.RIGHT) {
            react_ui.picker_open = false
            for label, i in REACTIONS {
                if point_in_rect(mouse, picker_cell(message, i)) {
                    toggle_my_reaction(message, label)
                }
            }
            return true
        }
        return false
    }

    // Keep the toolbar while the mouse is on it, even though it pokes above the message
    hovered: ^Message = nil
    if react_ui.has_hover {
        if message := find_in(messages, react_ui.hover_id); message != nil && point_in_rect(mouse, toolbar_rect(message)) {
            hovered = message
        }
    }
    if hovered == nil && point_in_rect(mouse, feed_rect()) {
        for &message in messages {
            if mouse.y >= message.y && mouse.y < message.y + message.height {
                hovered = &message
                break
            }
        }
    }
    react_ui.has_hover = hovered != nil
    if hovered == nil {
        return false
    }
    react_ui.hover_id = hovered.id

    if !clicked {
        return false
    }
    for i in 0 ..< hovered.reaction_n {
        if point_in_rect(mouse, reaction_pill_rect(hovered, i)) {
            toggle_my_reaction(hovered, hovered.reactions[i].label)
            return true
        }
    }
    if can_react(hovered) && point_in_rect(mouse, toolbar_rect(hovered)) {
        for label, i in QUICK_REACTIONS {
            if point_in_rect(mouse, toolbar_button(hovered, i)) {
                toggle_my_reaction(hovered, label)
            }
        }
        if point_in_rect(mouse, toolbar_button(hovered, len(QUICK_REACTIONS))) {
            react_ui.picker_open = true
            react_ui.picker_id = hovered.id
            audio_play(.Click)
        }
        return true
    }
    return false
}

// --- Drawing -----------------------------------------------------------------

draw_reaction_pills :: proc(message: ^Message, y_offset: f32) {
    for i in 0 ..< message.reaction_n {
        reaction := message.reactions[i]
        rect := reaction_pill_rect(message, i)
        rect.y += y_offset
        pop := reaction.pop * 3
        pill := Rectangle{rect.x - pop, rect.y - pop, rect.width + pop * 2, rect.height + pop * 2}
        hovered := g.screen == .Playing && !g.snip.active && point_in_rect(g.mouse, rect)
        fill := reaction.mine ? Colour{40, 84, 130, 255} : Colour{44, 60, 80, 255}
        if hovered {
            fill = reaction.mine ? Colour{52, 100, 150, 255} : Colour{56, 74, 98, 255}
        }
        slate.draw_rectangle_rounded(pill, 0.5, 8, fill)
        slate.draw_rectangle_rounded_outline(pill, 0.5, 8, reaction.mine ? 2 : 1, reaction.mine ? COL_LINK : Colour{80, 130, 190, 255})
        sprite, has_sprite := emoji_sprite(reaction.label)
        text := fmt.tprintf("%d", reaction.count)
        icon_w: f32 = 0
        if has_sprite {
            slate.draw_sprite_rect(sprite, {rect.x + 7, rect.y + 3 - pop, 18 + pop, 18 + pop})
            icon_w = 18
        } else {
            text = fmt.tprintf("%s %d", reaction.label, reaction.count)
        }
        draw_label(font_bold, text, {rect.x + 10 + icon_w, rect.y + 4}, 13, COL_TEXT)
    }
}

draw_reaction_toolbar :: proc(message: ^Message) {
    if g.screen != .Playing || !react_ui.has_hover || message.id != react_ui.hover_id || !can_react(message) || g.snip.active {
        return
    }
    bar := toolbar_rect(message)
    slate.draw_rectangle_rounded({bar.x + 2, bar.y + 3, bar.width, bar.height}, 0.3, 8, {0, 0, 0, 110})
    slate.draw_rectangle_rounded(bar, 0.3, 8, {34, 38, 45, 255})
    slate.draw_rectangle_rounded_outline(bar, 0.3, 8, 1, {74, 80, 90, 255})
    for label, i in QUICK_REACTIONS {
        cell := toolbar_button(message, i)
        if point_in_rect(g.mouse, cell) {
            slate.draw_rectangle_rounded({cell.x + 2, cell.y + 2, cell.width - 4, cell.height - 4}, 0.3, 6, {60, 66, 76, 255})
        }
        if sprite, ok := emoji_sprite(label); ok {
            slate.draw_sprite_rect(sprite, {cell.x + 6, cell.y + 6, 20, 20})
        }
    }
    plus := toolbar_button(message, len(QUICK_REACTIONS))
    if point_in_rect(g.mouse, plus) || react_ui.picker_open {
        slate.draw_rectangle_rounded({plus.x + 2, plus.y + 2, plus.width - 4, plus.height - 4}, 0.3, 6, {60, 66, 76, 255})
    }
    text_centred(font_bold, "+", {plus.x + plus.width * 0.5, plus.y + 3}, 22, COL_TEXT)
}

// Drawn after every message so it sits on top
draw_reaction_picker :: proc(messages: []Message) {
    if g.screen != .Playing || !react_ui.picker_open {
        return
    }
    message := find_in(messages, react_ui.picker_id)
    if message == nil {
        return
    }
    rect := picker_rect(message)
    slate.draw_rectangle_rounded({rect.x + 3, rect.y + 5, rect.width, rect.height}, 0.1, 8, {0, 0, 0, 120})
    slate.draw_rectangle_rounded(rect, 0.1, 8, {34, 38, 45, 255})
    slate.draw_rectangle_rounded_outline(rect, 0.1, 8, 1, {74, 80, 90, 255})
    draw_label(font_bold, "ADD REACTION", {rect.x + 10, rect.y + 8}, 12, COL_DIM)
    for label, i in REACTIONS {
        cell := picker_cell(message, i)
        if point_in_rect(g.mouse, cell) {
            slate.draw_rectangle_rounded({cell.x + 2, cell.y + 2, cell.width - 4, cell.height - 4}, 0.3, 6, {60, 66, 76, 255})
        }
        if sprite, ok := emoji_sprite(label); ok {
            slate.draw_sprite_rect(sprite, {cell.x + 6, cell.y + 6, 22, 22})
        }
    }
}
