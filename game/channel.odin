package bravofoxtrot

import "core:fmt"
import "core:math"
import "core:strings"
import "core:unicode/utf8"

import slate "../slate/src"

CARD_W : f32 : 560.0
CARD_TEXT_W : f32 : CARD_W - 60.0
REACTION_ROW_H : f32 : 30.0

// =============================================================================
// Author helpers
// =============================================================================

author_name :: proc(author: int) -> string {
    switch author {
    case AUTHOR_YOU:
        return YOU_NAME
    case AUTHOR_NEWSBOT:
        return "GameWire Bot"
    case AUTHOR_ACHIEVEBOT:
        return "AchievementBot"
    case AUTHOR_LEGAL:
        return "Legal Department"
    case AUTHOR_WORKBOT:
        return "Workbot"
    case 0 ..< len(CAST):
        return CAST[author].name
    }
    return "someone"
}

author_initials :: proc(author: int) -> string {
    switch author {
    case AUTHOR_YOU:
        return "ME"
    case AUTHOR_NEWSBOT:
        return "GW"
    case AUTHOR_ACHIEVEBOT:
        return "AB"
    case AUTHOR_LEGAL:
        return "LD"
    case AUTHOR_WORKBOT:
        return "WB"
    case 0 ..< len(CAST):
        return CAST[author].initials
    }
    return "??"
}

author_colour :: proc(author: int) -> Colour {
    switch author {
    case AUTHOR_YOU:
        return COL_ACCENT
    case AUTHOR_NEWSBOT:
        return COL_LINK
    case AUTHOR_ACHIEVEBOT:
        return COL_WARN
    case AUTHOR_LEGAL:
        return darken(COL_BAD, 0.85)
    case AUTHOR_WORKBOT:
        return {160, 120, 240, 255}
    case 0 ..< len(CAST):
        return CAST[author].colour
    }
    return COL_DIM
}

is_bot :: proc(author: int) -> bool {
    return author == AUTHOR_NEWSBOT || author == AUTHOR_ACHIEVEBOT || author == AUTHOR_LEGAL || author == AUTHOR_WORKBOT
}

// =============================================================================
// Measurement
// =============================================================================

message_body :: proc(message: ^Message) -> string {
    if fx.rmrf_t > 0 && message.author != AUTHOR_WORKBOT {
        return "This message was deleted."
    }
    if message.takedown && !has_card(message) {
        return "This message was removed in response to a copyright claim."
    }
    switch message.state {
    case .Deleted:
        return "This message was deleted."
    case .Edited:
        return fmt.tprintf("%s (edited)", message.text)
    case .Live, .Quoted:
    }
    return message.text
}

has_card :: proc(message: ^Message) -> bool {
    return message.kind == .Receipt || message.kind == .Called_It
}

reactions_height :: proc(message: ^Message) -> f32 {
    return message.reaction_n > 0 ? REACTION_ROW_H : 0
}

card_height :: proc(message: ^Message) -> f32 {
    _, text_h := measure_rich(font_regular, message.quoted_text, BODY_SIZE - 1, CARD_TEXT_W)
    return 14 + 22 + text_h + 14 + 20
}

message_content_width :: proc(message: ^Message) -> f32 {
    name_w, _ := slate.measure_text(font_bold, author_name(message.author), NAME_SIZE)
    body_w, _ := measure_rich(font_regular, message_body(message), BODY_SIZE, TEXT_MAX_W)
    width := max(name_w + 90, body_w)
    if has_card(message) {
        width = max(width, CARD_W)
    }
    return width
}

measure_message :: proc(message: ^Message) {
    _, body_h := measure_rich(font_regular, message_body(message), BODY_SIZE, TEXT_MAX_W)
    height := 10 + 22 + body_h + 10
    if has_card(message) {
        height += card_height(message) + 6
    }
    height += reactions_height(message)
    message.height = height
}

// =============================================================================
// Text helpers
// =============================================================================

draw_label :: proc(font: slate.Font_Handle, text: string, pos: Vector2, size: f32, colour: Colour, max_width: f32 = 0) {
    slate.draw_text(font, text, pos, size, colour, -1, max_width)
}

text_centred :: proc(font: slate.Font_Handle, text: string, centre_top: Vector2, size: f32, colour: Colour) {
    w, _ := slate.measure_text(font, text, size)
    slate.draw_text(font, text, {math.round(centre_top.x - w * 0.5), centre_top.y}, size, colour)
}

draw_avatar :: proc(author: int, pos: Vector2, size: f32) {
    colour := author_colour(author)
    slate.draw_rectangle_rounded({pos.x, pos.y, size, size}, 0.3, 8, colour)
    text_centred(font_black, author_initials(author), {pos.x + size * 0.5, pos.y + size * 0.5 - size * 0.24}, size * 0.42, {20, 22, 26, 255})
}

// =============================================================================
// Feed
// =============================================================================

TYPING_STRIP_H :: 24

layout_feed :: proc() {
    total: f32 = 0
    for message in g.messages {
        total += message.height
    }
    max_scroll := max(total - FEED_H + TYPING_STRIP_H + 8, 0)
    g.scroll = clamp(g.scroll, 0, max_scroll)

    // Leave a strip under the last message for the "is typing..." line
    bottom := FEED_Y + FEED_H - TYPING_STRIP_H + g.scroll
    #reverse for &message in g.messages {
        bottom -= message.height
        message.y = bottom
    }
}

draw_feed :: proc() {
    layout_feed()

    slate.draw_rectangle(Rectangle{FEED_X, FEED_Y, FEED_W, FEED_H}, COL_BG)
    begin_layout_scissor(Rectangle{FEED_X, FEED_Y, FEED_W, FEED_H})
    defer slate.end_scissor()

    for &message in g.messages {
        if message.y + message.height < FEED_Y || message.y > FEED_Y + FEED_H {
            continue
        }
        draw_message(&message)
    }
    draw_reaction_picker(g.messages[:])

    // "Typing..." tell
    if g.typing_t > 0 && g.typing_author != -100 {
        dots := strings.repeat(".", 1 + int(g.time * 3) % 3, context.temp_allocator)
        draw_label(font_regular, fmt.tprintf("%s is typing%s", author_name(g.typing_author), dots), {TEXT_X, FEED_Y + FEED_H - 19}, 14, COL_DIM)
    }
}

draw_message :: proc(message: ^Message) {
    slide := (1 - ease_out(message.appear)) * 24 + gravity_drop(message)
    y := message.y + slide
    x := SIDEBAR_W + 20

    hovered := point_in_rect(g.mouse, Rectangle{FEED_X, message.y, FEED_W, message.height}) && !g.snip.active
    if message.kind == .Fan_Game && message.state == .Live {
        // Fan games are always flagged: everyone can see the lawyers coming
        slate.draw_rectangle(Rectangle{FEED_X, y, FEED_W, message.height}, with_alpha(COL_LINK, 16))
        slate.draw_rectangle(Rectangle{FEED_X, y, 3, message.height}, COL_LINK)
    } else if message.kind == .DQMOT && message.state == .Live && g.day <= 1 {
        // Training wheels on Monday/Tuesday: quotable messages are highlighted
        slate.draw_rectangle(Rectangle{FEED_X, y, FEED_W, message.height}, with_alpha(COL_ACCENT, 18))
        slate.draw_rectangle(Rectangle{FEED_X, y, 3, message.height}, COL_ACCENT)
    } else if message.kind == .Called_It {
        slate.draw_rectangle(Rectangle{FEED_X, y, FEED_W, message.height}, with_alpha(COL_GOOD, 22))
    } else if hovered {
        slate.draw_rectangle(Rectangle{FEED_X, y, FEED_W, message.height}, {255, 255, 255, 6})
    }

    draw_avatar(message.author, {x, y + 10}, 38)

    name := author_name(message.author)
    name_w, _ := slate.measure_text(font_bold, name, NAME_SIZE)
    draw_label(font_bold, name, {TEXT_X, y + 9}, NAME_SIZE, COL_TEXT)
    tag_x := TEXT_X + name_w + 8
    if is_bot(message.author) {
        slate.draw_rectangle_rounded({tag_x, y + 12, 32, 16}, 0.3, 6, {70, 76, 86, 255})
        draw_label(font_bold, "APP", {tag_x + 5, y + 13}, 11, COL_DIM)
        tag_x += 40
    }
    draw_label(font_regular, format_clock(message.minute), {tag_x, y + 12}, 13, COL_DIM)
    if message.state == .Quoted {
        clock_w, _ := slate.measure_text(font_regular, format_clock(message.minute), 13)
        stamp := Rectangle{tag_x + clock_w + 10, y + 10, 74, 18}
        slate.draw_rectangle_rounded_outline(stamp, 0.3, 6, 1, COL_ACCENT)
        draw_label(font_black, "ARCHIVED", {stamp.x + 8, stamp.y + 2}, 12, COL_ACCENT)
    }

    if mentions_halo(message) {
        draw_portal_button(message, slide)
    }

    body := message_body(message)
    body_colour := COL_TEXT
    if message.takedown && !has_card(message) {
        body_colour = mix(COL_BAD, COL_TEXT, 0.35)
    } else if message.state == .Deleted {
        body_colour = COL_DIM
    } else if message.kind == .News {
        body_colour = {190, 214, 240, 255}
    }
    draw_rich(font_regular, body, {TEXT_X, y + 32}, BODY_SIZE, body_colour, TEXT_MAX_W)
    _, body_h := measure_rich(font_regular, body, BODY_SIZE, TEXT_MAX_W)

    cursor_y := y + 32 + body_h + 8

    // Fuse for quotable messages (only visible on the easy days)
    if message.kind == .Fan_Game && message.state == .Live && message.timer_max > 0 {
        fraction := clamp(message.timer / message.timer_max, 0, 1)
        slate.draw_rectangle(Rectangle{TEXT_X, cursor_y - 4, 220 * fraction, 3}, COL_LINK)
        draw_label(font_bold, "legal is typing...", {TEXT_X + 230, cursor_y - 10}, 12, COL_LINK)
    }
    if message.kind == .DQMOT && message.state == .Live && g.day <= 1 && message.timer_max > 0 {
        fraction := clamp(message.timer / message.timer_max, 0, 1)
        slate.draw_rectangle(Rectangle{TEXT_X, cursor_y - 4, 220 * fraction, 3}, fraction > 0.3 ? COL_ACCENT : COL_BAD)
    }

    if has_card(message) {
        card_h := card_height(message)
        card := Rectangle{TEXT_X, cursor_y, CARD_W, card_h - 20}
        slate.draw_rectangle_rounded(card, 0.06, 8, {36, 40, 46, 255})
        slate.draw_rectangle_rounded_outline(card, 0.06, 8, 1, {80, 86, 96, 255})
        draw_avatar(message.quoted_author, {card.x + 14, card.y + 14}, 26)
        draw_label(font_bold, author_name(message.quoted_author), {card.x + 50, card.y + 14}, 15, COL_TEXT)
        qn_w, _ := slate.measure_text(font_bold, author_name(message.quoted_author), 15)
        draw_label(font_regular, format_clock(message.quoted_minute), {card.x + 58 + qn_w, card.y + 16}, 12, COL_DIM)
        draw_rich(font_regular, message.quoted_text, {card.x + 50, card.y + 36}, BODY_SIZE - 1, COL_TEXT, CARD_TEXT_W)
        draw_rich(font_regular, message.quoted_label, {TEXT_X + 2, card.y + card.height + 3}, 12, COL_LINK)
        cursor_y += card_h + 6
    }

    draw_reaction_pills(message, slide)
    draw_reaction_toolbar(message)
}

// =============================================================================
// Chrome: sidebar, header, input
// =============================================================================

SIDEBAR_CHANNELS := [?]string {"announcements", "bravofoxtrot", "general", "random-but-also-gaming", "achievements"}

// interactive: highlight the open view, show unread badges; clicks are handled in
// update_sidebar_input. forced_channel highlights a channel outside of play.
draw_sidebar :: proc(interactive: bool, forced_channel := -1) {
    slate.draw_rectangle(Rectangle{0, 0, SIDEBAR_W, f32(VIRTUAL_H)}, COL_SIDEBAR)
    draw_label(font_black, "Gaming Gossip HQ", {18, 16}, 19, {240, 240, 240, 255})
    slate.draw_line(Vector2{0, HEADER_H}, Vector2{SIDEBAR_W, HEADER_H}, 1, {40, 70, 78, 255})

    hover :: proc(interactive: bool, rect: Rectangle) -> bool {
        return interactive && !side.status_open && point_in_rect(g.mouse, rect)
    }

    y: f32 = 72
    draw_label(font_bold, "Channels", {18, y}, 13, {150, 180, 186, 255})
    y += 24
    for channel, index in SIDEBAR_CHANNELS {
        active := forced_channel >= 0 ? index == forced_channel : (interactive && side.view_kind == .Channel && side.view_index == index)
        row := Rectangle{8, y - 3, SIDEBAR_W - 16, 26}
        if active {
            slate.draw_rectangle_rounded(row, 0.25, 6, COL_SIDEBAR_HI)
        } else if hover(interactive, row) {
            slate.draw_rectangle_rounded(row, 0.25, 6, {255, 255, 255, 14})
        }
        unread := 0
        urgent := false
        if interactive && !active {
            if index == CHANNEL_MAIN {
                unread = side.main_unread
                urgent = live_quotable_in_main()
            } else if index != CHANNEL_ACHIEVEMENTS {
                unread = side.channels[index].unread
            }
        }
        bold := active || unread > 0
        colour := bold ? Colour{255, 255, 255, 255} : Colour{170, 196, 200, 255}
        draw_label(bold ? font_bold : font_regular, fmt.tprintf("# %s", channel), {20, y}, 16, colour)
        draw_unread_badge(unread, y, urgent)
        y += 28
    }

    y += 14
    draw_label(font_bold, "Direct messages", {18, y}, 13, {150, 180, 186, 255})
    y += 24
    for member, index in CAST {
        active := interactive && side.view_kind == .DM && side.view_index == index
        row := Rectangle{8, y - 2, SIDEBAR_W - 16, 22}
        if active {
            slate.draw_rectangle_rounded(row, 0.25, 6, COL_SIDEBAR_HI)
        } else if hover(interactive, row) {
            slate.draw_rectangle_rounded(row, 0.25, 6, {255, 255, 255, 14})
        }
        unread := interactive && !active ? side.dms[index].unread : 0
        slate.draw_circle(Vector2{25, y + 9}, 4, member_online(index) ? COL_GOOD : Colour{90, 100, 104, 255})
        bold := active || unread > 0
        draw_label(bold ? font_bold : font_regular, member.name, {38, y}, 15, bold ? Colour{255, 255, 255, 255} : Colour{170, 196, 200, 255})
        draw_unread_badge(unread, y, false)
        y += 24
    }

    // Settings cog, just above your profile
    if interactive {
        settings := settings_row_rect()
        if hover(interactive, settings) {
            slate.draw_rectangle_rounded(settings, 0.25, 6, {255, 255, 255, 14})
        }
        draw_cog({settings.x + 17, settings.y + 15}, 8, {170, 196, 200, 255}, COL_SIDEBAR)
        draw_label(font_regular, "Settings", {settings.x + 34, settings.y + 6}, 15, {170, 196, 200, 255})
    }

    // You, and your status (click to change)
    profile := status_rect()
    slate.draw_rectangle(profile, {12, 28, 34, 255})
    if hover(interactive, profile) || (interactive && side.status_open) {
        slate.draw_rectangle(profile, {255, 255, 255, 12})
    }
    draw_avatar(AUTHOR_YOU, {14, f32(VIRTUAL_H) - 38}, 28)
    draw_label(font_bold, YOU_NAME, {50, f32(VIRTUAL_H) - 37}, 14, COL_TEXT)
    status := STATUSES[save.status]
    draw_rich(font_regular, fmt.tprintf(":%s: %s", status.emoji, status.text), {50, f32(VIRTUAL_H) - 21}, 12, COL_DIM)
}

draw_header :: proc(title, topic: string, show_hud: bool) {
    slate.draw_rectangle(Rectangle{SIDEBAR_W, 0, FEED_W, HEADER_H}, COL_HEADER)
    slate.draw_line(Vector2{SIDEBAR_W, HEADER_H}, Vector2{f32(VIRTUAL_W), HEADER_H}, 1, COL_LINE)
    draw_label(font_black, title, {SIDEBAR_W + 20, 10}, 20, COL_TEXT)
    draw_label(font_regular, topic, {SIDEBAR_W + 20, 33}, 13, COL_DIM)

    if !show_hud {
        return
    }

    hud := fmt.tprintf("%s %s   |   %d pts   |   combo x%d   |   bloom x%.2f", DAY_SHORT[g.day], format_clock(current_minute()), g.stats.score, g.combo, bloom_multiplier())
    w, _ := slate.measure_text(font_bold, hud, 15)
    draw_label(font_bold, hud, {f32(VIRTUAL_W) - w - 20, 19}, 15, COL_TEXT)

    // Day progress
    progress := clamp(g.day_time / DAY_LENGTH, 0, 1)
    slate.draw_rectangle(Rectangle{SIDEBAR_W, HEADER_H - 3, FEED_W * progress, 3}, g.showcase_live ? COL_BAD : COL_ACCENT)

    if g.showcase_live {
        pulse := u8(160 + 90 * math.sin(g.time * 6))
        slate.draw_rectangle_rounded({SIDEBAR_W + 250, 14, 120, 26}, 0.4, 8, {200, 40, 40, pulse})
        draw_label(font_black, "SHOWCASE LIVE", {SIDEBAR_W + 260, 19}, 14, {255, 255, 255, 255})
    }
}

// -----------------------------------------------------------------------------
// Chat input box (type things; some words unlock achievements)
// -----------------------------------------------------------------------------

CHAT_MAX :: 140

chat: struct {
    buffer:   [CHAT_MAX * 4]u8,
    length:   int,
    focused:  bool,
    cooldown: f32,
}

chat_text :: proc() -> string {
    return string(chat.buffer[:chat.length])
}

input_rect :: proc() -> Rectangle {
    return Rectangle{SIDEBAR_W + 20, f32(VIRTUAL_H) - INPUT_H + 10, FEED_W - 40, INPUT_H - 22}
}

update_chat_input :: proc(dt: f32) {
    chat.cooldown = max(chat.cooldown - dt, 0)

    if update_input_menu() {
        return
    }

    if slate.is_mouse_button_pressed(.LEFT) && !(chat.focused && click_command_suggest()) {
        chat.focused = point_in_rect(g.mouse, input_rect())
    }

    if !chat.focused {
        // Ctrl+V right after a snip: open the box and attach the screenshot
        if paste_pressed() {
            chat.focused = true
            for slate.get_char_pressed() != 0 {}
            update_clipboard_input()
            return
        }
        if slate.is_key_pressed(.ENTER) || slate.is_key_pressed(.T) || slate.is_key_pressed(.SLASH) {
            chat.focused = true
            // swallow the 't' that opened the box; '/' starts a command, like it does at work
            for slate.get_char_pressed() != 0 {}
            if slate.is_key_pressed(.SLASH) && chat.length == 0 {
                chat.buffer[0] = '/'
                chat.length = 1
            }
        }
        return
    }

    for {
        character := slate.get_char_pressed()
        if character == 0 {
            break
        }
        if character < 32 {
            continue
        }
        encoded, size := utf8.encode_rune(character)
        if chat.length + size <= len(chat.buffer) && utf8.rune_count(chat_text()) < CHAT_MAX {
            copy(chat.buffer[chat.length:], encoded[:size])
            chat.length += size
        }
    }

    update_clipboard_input()

    if slate.is_key_pressed_repeat(.BACKSPACE) || slate.is_key_pressed(.BACKSPACE) {
        for chat.length > 0 {
            chat.length -= 1
            if chat.buffer[chat.length] & 0xC0 != 0x80 {
                break
            }
        }
    }

    if slate.is_key_pressed(.ESCAPE) {
        chat.focused = false
        return
    }

    enter_runs := update_command_suggest()

    if slate.is_key_pressed(.ENTER) {
        text := strings.trim_space(chat_text())
        if enter_runs >= 0 {
            _, args := split_command(text)
            text = fmt.tprintf("/%s %s", COMMANDS[enter_runs].name, args)
        }
        if len(text) > 1 && text[0] == '/' {
            chat.length = 0
            chat.focused = false
            run_command(strings.trim_space(text))
            return
        }
        if clip.attached && viewing_main() {
            chat.length = 0
            chat.focused = false
            post_pasted_receipt(text)
            return
        }
        if len(text) > 0 && chat.cooldown <= 0 {
            if viewing_main() {
                sent := post_message(AUTHOR_YOU, .Chat, text)
                handle_player_message(text, sent.id)
            } else {
                side_send(text)
            }
            chat.cooldown = 0.6
        }
        chat.length = 0
        chat.focused = false
    }
}

draw_input :: proc(placeholder: string) {
    rect := input_rect()
    slate.draw_rectangle(Rectangle{SIDEBAR_W, f32(VIRTUAL_H) - INPUT_H, FEED_W, INPUT_H}, COL_BG)
    slate.draw_rectangle_rounded(rect, 0.25, 8, {34, 38, 44, 255})
    slate.draw_rectangle_rounded_outline(rect, 0.25, 8, 1, chat.focused ? COL_LINK : Colour{70, 76, 86, 255})

    if chat.length == 0 && !chat.focused {
        draw_label(font_regular, placeholder, {rect.x + 14, rect.y + 11}, 16, COL_DIM)
    } else {
        text := chat_text()
        draw_label(font_regular, text, {rect.x + 14, rect.y + 11}, 16, COL_TEXT)
        if chat.focused && int(g.time * 2) % 2 == 0 {
            w, _ := slate.measure_text(font_regular, text, 16)
            slate.draw_rectangle(Rectangle{rect.x + 16 + w, rect.y + 10, 2, 20}, COL_TEXT)
        }
    }
    draw_clipboard_attachment()
    draw_command_suggest()
    draw_input_menu()
}
