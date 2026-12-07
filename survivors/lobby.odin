package bloomsurvivors

import "core:fmt"

import slate "../slate/src"

// =============================================================================
// Online menus: host or join, type a code, and the lobby
// =============================================================================

CODE_ALPHABET :: "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

draw_online :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})
    cx := SCREEN_CENTRE.x
    draw_emoji("wave", {cx, 110}, 56)
    text_centred(font_black, "Play online", {cx, 150}, 40, COL_TEXT)
    text_centred(font_regular, "up to four Bloom Bros, one shared sun. your browser hosts the game; friends join with a code", {cx, 204}, 16, COL_DIM)

    menu_begin(3)
    if menu_button({cx - 150, 270, 300, 50}, "Host a game", 0, true) {
        net_host_start()
        return
    }
    if menu_button({cx - 150, 334, 300, 46}, "Join with a code", 1) {
        net.code_len = 0
        set_screen(.Join_Code)
        return
    }
    if menu_button({cx - 150, 394, 300, 46}, "Back", 2) || g.nav.back {
        ui_consume()
        set_screen(.Title)
        g.menu_index = 1
        return
    }
    text_centred(font_regular, "Keep the tab open while you play. The host's computer runs the game, so a good connection helps.", {cx, 480}, 14, COL_DIM)
}

draw_join_code :: proc() {
    // Letters are for typing here, not for moving around the menu
    g.nav.up = false
    g.nav.down = false
    g.nav.left = false
    g.nav.right = false
    g.nav.back = slate.is_key_pressed(.ESCAPE)

    for ch := slate.get_char_pressed(); ch > 0; ch = slate.get_char_pressed() {
        c := ch
        if c >= 'a' && c <= 'z' {
            c -= 'a' - 'A'
        }
        if c == '0' {c = 'O'} // close enough: 0 and O are the same key on the code
        if c == '1' {c = 'I'}
        if net.code_len < 4 && c < 128 && contains_byte(CODE_ALPHABET, u8(c)) {
            net.code_entry[net.code_len] = u8(c)
            net.code_len += 1
            audio_play(.Click, 0.6)
        }
    }
    if (slate.is_key_pressed(.BACKSPACE) || slate.is_key_pressed_repeat(.BACKSPACE)) && net.code_len > 0 {
        net.code_len -= 1
    }

    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})
    cx := SCREEN_CENTRE.x
    // Touch screens have no keyboard, so the layout makes room for a keypad
    keypad := touch.used
    title_y: f32 = keypad ? 30 : 130
    box_y: f32 = keypad ? 124 : 240
    join_y: f32 = keypad ? 560 : 380
    text_centred(font_black, "Join a game", {cx, title_y}, 40, COL_TEXT)
    text_centred(font_regular, keypad ? "tap in the 4-character code your host is showing" : "type the 4-character code your host is showing", {cx, title_y + 54}, 16, COL_DIM)

    // Four boxes
    box: f32 = 84
    gap: f32 = 18
    x0 := cx - (box * 4 + gap * 3) * 0.5
    if keypad {
        draw_code_keypad(cx, box_y, x0 + box * 4 + gap * 3)
    }
    for i in 0 ..< 4 {
        r := Rectangle{x0 + f32(i) * (box + gap), box_y, box, box + 10}
        current := i == net.code_len
        slate.draw_rectangle_rounded(r, 0.2, 8, COL_PANEL)
        slate.draw_rectangle_rounded_outline(r, 0.2, 8, 2, current ? COL_SUN : COL_LINE)
        if i < net.code_len {
            ch := net.code_entry[i : i + 1]
            text_centred(font_black, string(ch), {r.x + box * 0.5, r.y + 18}, 52, COL_SUN)
        } else if current && int(g.time * 2) % 2 == 0 {
            slate.draw_rectangle({r.x + box * 0.5 - 14, r.y + r.height - 22, 28, 3}, COL_SUN)
        }
    }

    menu_begin(2)
    ready := net.code_len == 4
    if (menu_button({cx - 150, join_y, 300, 50}, ready ? "Join" : "Join (type the code)", 0, true) || (slate.is_key_pressed(.ENTER) && !ui_consumed)) && ready {
        ui_consume()
        net_join_start()
        return
    }
    if menu_button({cx - 150, join_y + 64, 300, 46}, "Back", 1) || g.nav.back {
        ui_consume()
        set_screen(.Online)
        g.menu_index = 1
        return
    }
}

// Letter keys under the code boxes, plus a delete key beside them
draw_code_keypad :: proc(cx, box_y, boxes_right: f32) {
    key_w: f32 = 70
    key_h: f32 = 52
    key_gap: f32 = 10
    columns :: 8
    kx := cx - (key_w * columns + key_gap * (columns - 1)) * 0.5
    ky := box_y + 124
    letters := CODE_ALPHABET
    for i in 0 ..< len(letters) {
        r := Rectangle{kx + f32(i % columns) * (key_w + key_gap), ky + f32(i / columns) * (key_h + key_gap), key_w, key_h}
        pressed := point_in_rect(g.mouse, r) && mouse_clicked()
        slate.draw_rectangle_rounded(r, 0.25, 8, pressed ? Colour{74, 82, 94, 255} : COL_PANEL)
        slate.draw_rectangle_rounded_outline(r, 0.25, 8, 1, COL_LINE)
        text_centred(font_black, letters[i:i + 1], {r.x + key_w * 0.5, r.y + 12}, 26, COL_TEXT)
        if pressed && net.code_len < 4 {
            net.code_entry[net.code_len] = letters[i]
            net.code_len += 1
            audio_play(.Click, 0.6)
            ui_consume()
        }
    }
    del := Rectangle{boxes_right + 22, box_y + 20, 84, 54}
    slate.draw_rectangle_rounded(del, 0.25, 8, COL_PANEL)
    slate.draw_rectangle_rounded_outline(del, 0.25, 8, 1, COL_LINE)
    text_centred(font_bold, "Delete", {del.x + del.width * 0.5, del.y + 17}, 18, COL_TEXT)
    if point_in_rect(g.mouse, del) && mouse_clicked() && net.code_len > 0 {
        net.code_len -= 1
        audio_play(.Click, 0.5)
        ui_consume()
    }
}

contains_byte :: proc(s: string, b: u8) -> bool {
    for i in 0 ..< len(s) {
        if s[i] == b {
            return true
        }
    }
    return false
}

draw_lobby :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})
    cx := SCREEN_CENTRE.x
    code_buf: [8]u8
    err_buf: [256]u8
    code := net_code(code_buf[:])
    if is_client() {
        code = string(net.code_entry[:])
    }

    text_centred(font_black, is_host() ? "Your game" : "Joining a game", {cx, 70}, 36, COL_TEXT)

    // Status and code
    status_y: f32 = 130
    switch {
    case net.status < 0:
        text_centred(font_bold, "Something went wrong", {cx, status_y}, 22, COL_BAD)
        text_centred(font_regular, net_error(err_buf[:]), {cx, status_y + 36}, 16, COL_DIM)
    case is_client() && net.host_left:
        text_centred(font_bold, "The host left the game", {cx, status_y}, 22, COL_BAD)
        text_centred(font_regular, "Bloom Bro has set their status to 'away'", {cx, status_y + 36}, 16, COL_DIM)
    case net.status == 1:
        dots := ".  "
        switch int(g.time * 3) % 3 {
        case 1:
            dots = ".. "
        case 2:
            dots = "..."
        }
        msg: [64]u8
        text_centred(font_bold, is_host() ? fmt.bprintf(msg[:], "Setting up%s", dots) : fmt.bprintf(msg[:], "Connecting to %s%s", code, dots), {cx, status_y}, 22, COL_TEXT)
        text_centred(font_regular, is_host() ? "getting a code from the server" : "finding the host (this can take a few seconds)", {cx, status_y + 36}, 16, COL_DIM)
    case is_host():
        text_centred(font_regular, "Game code", {cx, status_y - 4}, 16, COL_DIM)
        text_centred(font_black, code, {cx, status_y + 16}, 72, COL_SUN)
        text_centred(font_regular, "Friends open this page, choose Play online > Join with a code, and type it in", {cx, status_y + 102}, 15, COL_DIM)
    case:
        text_centred(font_bold, "Connected! Waiting for the host to start", {cx, status_y}, 22, COL_GOOD)
        text_centred(font_regular, "they can start whenever they're ready, and you can join a run in progress", {cx, status_y + 36}, 16, COL_DIM)
    }

    // Seats
    seat_w: f32 = 230
    seat_gap: f32 = 16
    x0 := cx - (seat_w * 4 + seat_gap * 3) * 0.5
    for i in 0 ..< MAX_PLAYERS {
        r := Rectangle{x0 + f32(i) * (seat_w + seat_gap), 290, seat_w, 120}
        taken := i == 0 ? net.status == 2 || is_client() : net.connected[i]
        if is_host() && i > 0 {
            taken = net.connected[i]
        }
        slate.draw_rectangle_rounded(r, 0.15, 8, taken ? COL_PANEL : Colour{24, 27, 32, 255})
        if i == net.slot && taken {
            slate.draw_rectangle_rounded_outline(r, 0.15, 8, 2, PLAYER_COLOURS[i])
        }
        centre := Vector2{r.x + seat_w * 0.5, r.y + 42}
        if taken {
            slate.draw_circle(centre, 22, PLAYER_COLOURS[i])
            draw_emoji("sunglasses", centre, 30)
            text_centred(font_bold, PLAYER_NAMES[i], {centre.x, r.y + 74}, 16, COL_TEXT)
            label := i == 0 ? "host" : "connected"
            if i == net.slot {
                label = i == 0 ? "host (you)" : "you"
            }
            text_centred(font_regular, label, {centre.x, r.y + 96}, 13, COL_DIM)
        } else {
            slate.draw_circle_outline(centre, 22, 2, COL_LINE)
            text_centred(font_regular, "empty seat", {centre.x, r.y + 74}, 15, COL_DIM)
        }
    }

    leave_label := "Leave"
    if is_host() {
        menu_begin(2)
        can_start := net.status == 2
        if menu_button({cx - 290, 460, 280, 52}, can_start ? "Start the run" : "Start (waiting...)", 0, true) && can_start {
            run_start()
            return
        }
        if menu_button({cx + 10, 460, 280, 52}, "Close the game", 1) || g.nav.back {
            ui_consume()
            net_leave()
            set_screen(.Online)
            return
        }
        players := 1
        for c in net.connected[1:] {
            if c {
                players += 1
            }
        }
        line: [96]u8
        text_centred(font_regular, fmt.bprintf(line[:], "%d of 4 in the lobby. Friends can also join after you start.", players), {cx, 540}, 14, COL_DIM)
    } else {
        menu_begin(1)
        if menu_button({cx - 140, 460, 280, 52}, leave_label, 0, true) || g.nav.back {
            ui_consume()
            net_leave()
            set_screen(.Online)
            return
        }
    }
    text_centred(font_regular, "Keep this tab open while you play (it's fine if it's in the background).", {cx, 600}, 13, COL_DIM)
}
