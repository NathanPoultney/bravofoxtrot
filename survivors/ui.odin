package bloomsurvivors

import "core:math"

import slate "../slate/src"

// =============================================================================
// Immediate-mode widgets that work with the mouse, keyboard and gamepads.
// Menus keep a focus index; arrows/d-pad/stick move it, Enter/Space/A pick.
// =============================================================================

stick_prev: [MAX_PLAYERS]Vector2
ui_consumed: bool

update_nav :: proc() {
    nav := Nav{}
    nav.up = slate.is_key_pressed(.UP) || slate.is_key_pressed(.W)
    nav.down = slate.is_key_pressed(.DOWN) || slate.is_key_pressed(.S)
    nav.left = slate.is_key_pressed(.LEFT) || slate.is_key_pressed(.A)
    nav.right = slate.is_key_pressed(.RIGHT) || slate.is_key_pressed(.D)
    nav.confirm = slate.is_key_pressed(.ENTER) || slate.is_key_pressed(.SPACE)
    nav.back = slate.is_key_pressed(.ESCAPE) || slate.is_key_pressed(.BACKSPACE)
    nav.pause = slate.is_key_pressed(.ESCAPE) || slate.is_key_pressed(.P)

    for pad in i32(0) ..< MAX_PLAYERS {
        if !slate.is_gamepad_connected(pad) {
            continue
        }
        nav.up |= slate.is_gamepad_button_pressed(.LEFT_FACE_UP, pad)
        nav.down |= slate.is_gamepad_button_pressed(.LEFT_FACE_DOWN, pad)
        nav.left |= slate.is_gamepad_button_pressed(.LEFT_FACE_LEFT, pad)
        nav.right |= slate.is_gamepad_button_pressed(.LEFT_FACE_RIGHT, pad)
        nav.confirm |= slate.is_gamepad_button_pressed(.RIGHT_FACE_DOWN, pad)
        nav.back |= slate.is_gamepad_button_pressed(.RIGHT_FACE_RIGHT, pad)
        nav.pause |= slate.is_gamepad_button_pressed(.MIDDLE_RIGHT, pad)

        // Flicking the left stick counts as a d-pad press
        stick := Vector2{slate.get_gamepad_axis(.LEFT_X, 0.2, pad), slate.get_gamepad_axis(.LEFT_Y, 0.2, pad)}
        prev := stick_prev[pad]
        nav.up |= stick.y < -0.6 && prev.y >= -0.6
        nav.down |= stick.y > 0.6 && prev.y <= 0.6
        nav.left |= stick.x < -0.6 && prev.x >= -0.6
        nav.right |= stick.x > 0.6 && prev.x <= 0.6
        stick_prev[pad] = stick
    }
    g.nav = nav
    ui_consumed = false
}

// Call before drawing a menu's items
menu_begin :: proc(count: int) {
    g.menu_count = count
    if count <= 0 {
        return
    }
    if g.nav.up {
        g.menu_index = (g.menu_index - 1 + count) % count
        audio_play(.Click, 0.5)
    }
    if g.nav.down {
        g.menu_index = (g.menu_index + 1) % count
        audio_play(.Click, 0.5)
    }
    g.menu_index = clamp(g.menu_index, 0, count - 1)
}

// Stops one press from activating two widgets in the same frame
ui_consume :: proc() {
    ui_consumed = true
    g.nav = {}
}

mouse_clicked :: proc() -> bool {
    // A finger tap, or a real click (raylib also turns touches into clicks, so
    // those are ignored while the screen is being touched)
    return !ui_consumed && (touch.tap || (slate.is_mouse_button_pressed(.LEFT) && !touch_recent()))
}

menu_button :: proc(rect: Rectangle, label: string, index: int, primary := false) -> bool {
    hovered := point_in_rect(g.mouse, rect)
    if hovered && g.mouse_moved {
        g.menu_index = index
    }
    focused := g.menu_index == index

    base := primary ? COL_ACCENT : Colour{52, 58, 66, 255}
    if focused {
        base = primary ? Colour{255, 170, 105, 255} : Colour{74, 82, 94, 255}
    }
    slate.draw_rectangle_rounded(rect, 0.3, 10, base)
    if focused {
        slate.draw_rectangle_rounded_outline(rect, 0.3, 10, 2, COL_SUN)
    }
    text_colour := primary ? Colour{30, 20, 10, 255} : COL_TEXT
    text_centred(font_bold, label, {rect.x + rect.width * 0.5, rect.y + rect.height * 0.5 - 10}, 18, text_colour)

    clicked := (hovered && mouse_clicked()) || (focused && g.nav.confirm && !ui_consumed)
    if clicked {
        audio_play(.Click)
        ui_consume()
    }
    return clicked
}

// A settings row with a value; left/right (or clicking) changes it.
// Returns -1, 0 or +1.
setting_row :: proc(rect: Rectangle, label, value: string, index: int) -> int {
    hovered := point_in_rect(g.mouse, rect)
    if hovered && g.mouse_moved {
        g.menu_index = index
    }
    focused := g.menu_index == index
    slate.draw_rectangle_rounded(rect, 0.25, 10, focused ? Colour{58, 64, 74, 255} : Colour{44, 49, 56, 255})
    if focused {
        slate.draw_rectangle_rounded_outline(rect, 0.25, 10, 2, COL_SUN)
    }
    draw_label(font_bold, label, {rect.x + 18, rect.y + rect.height * 0.5 - 10}, 18, COL_TEXT)
    vw, _ := slate.measure_text(font_bold, value, 18)
    vx := rect.x + rect.width - vw - 50
    draw_label(font_bold, value, {vx, rect.y + rect.height * 0.5 - 10}, 18, COL_SUN)
    draw_label(font_bold, "<", {vx - 24, rect.y + rect.height * 0.5 - 10}, 18, COL_DIM)
    draw_label(font_bold, ">", {rect.x + rect.width - 30, rect.y + rect.height * 0.5 - 10}, 18, COL_DIM)

    change := 0
    if focused && !ui_consumed {
        if g.nav.left {
            change = -1
        } else if g.nav.right || g.nav.confirm {
            change = 1
        }
    }
    if hovered && mouse_clicked() {
        change = g.mouse.x < rect.x + rect.width * 0.5 ? -1 : 1
    }
    if change != 0 {
        audio_play(.Click)
        ui_consume()
    }
    return change
}

panel :: proc(rect: Rectangle) {
    slate.draw_rectangle_rounded({rect.x + 4, rect.y + 6, rect.width, rect.height}, 0.06, 10, {0, 0, 0, 90})
    slate.draw_rectangle_rounded(rect, 0.06, 10, COL_PANEL)
    slate.draw_rectangle_rounded_outline(rect, 0.06, 10, 1, COL_LINE)
}

dim_screen :: proc(alpha: u8 = 170) {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {10, 12, 14, alpha})
}

draw_label :: proc(font: slate.Font_Handle, text: string, pos: Vector2, size: f32, colour: Colour, max_width: f32 = 0) {
    slate.draw_text(font, text, pos, size, colour, -1, max_width)
}

text_centred :: proc(font: slate.Font_Handle, text: string, centre_top: Vector2, size: f32, colour: Colour) {
    w, _ := slate.measure_text(font, text, size)
    slate.draw_text(font, text, {math.round(centre_top.x - w * 0.5), centre_top.y}, size, colour)
}

text_right :: proc(font: slate.Font_Handle, text: string, right_top: Vector2, size: f32, colour: Colour) {
    w, _ := slate.measure_text(font, text, size)
    slate.draw_text(font, text, {math.round(right_top.x - w), right_top.y}, size, colour)
}

draw_avatar :: proc(author: int, pos: Vector2, size: f32) {
    colour := COL_DIM
    initials := "?"
    switch author {
    case AUTHOR_ACHIEVEBOT:
        colour = COL_WARN
        initials = "AB"
    case AUTHOR_LEGAL:
        colour = {200, 200, 210, 255}
        initials = "LG"
    case AUTHOR_SYSTEM:
        colour = {90, 96, 106, 255}
        initials = "#"
    case:
        if author >= 0 && author < len(CAST) {
            colour = CAST[author].colour
            initials = CAST[author].initials
        }
    }
    slate.draw_rectangle_rounded({pos.x, pos.y, size, size}, 0.3, 8, colour)
    text_centred(font_black, initials, {pos.x + size * 0.5, pos.y + size * 0.5 - size * 0.24}, size * 0.42, {20, 22, 26, 255})
}

author_name :: proc(author: int) -> string {
    switch author {
    case AUTHOR_ACHIEVEBOT:
        return "AchievementBot"
    case AUTHOR_LEGAL:
        return "Legal Department"
    case AUTHOR_SYSTEM:
        return "#bloom-survivors"
    }
    if author >= 0 && author < len(CAST) {
        return CAST[author].name
    }
    return "?"
}

draw_emoji :: proc(name: string, centre: Vector2, size: f32, tint: Colour = {255, 255, 255, 255}, rotation: f32 = 0) {
    if sprite, ok := emoji_sprite(name); ok {
        slate.draw_sprite_rect(sprite, {centre.x, centre.y, size, size}, 0, {size * 0.5, size * 0.5}, rotation, tint)
    }
}
