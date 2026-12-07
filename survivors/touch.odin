package bloomsurvivors

import slate "../slate/src"

// =============================================================================
// Touch screens (phones and tablets in the browser). Wherever your thumb lands
// during a run becomes a joystick; a quick tap anywhere else acts as a click,
// so every menu works by tapping. The JS side is web/touch_library.js.
// =============================================================================

TOUCH_MAX :: 8
STICK_RADIUS :: f32(70)
STICK_DEADZONE :: f32(0.15)
TAP_TIME :: f32(0.5)
TAP_SLOP :: f32(26)

Touch_Track :: struct {
    id:         i32,
    alive:      bool,
    start:      Vector2,
    pos:        Vector2,
    start_time: f32,
    button:     bool, // started on the pause button
}

Touch :: struct {
    used:          bool, // someone has touched the screen this session
    last_time:     f32,
    last_pos:      Vector2,
    tracks:        [TOUCH_MAX]Touch_Track,
    stick_active:  bool,
    stick_id:      i32,
    stick_base:    Vector2,
    stick_pos:     Vector2,
    stick:         Vector2,
    tap:           bool,
    tap_pos:       Vector2,
    pause_pressed: bool,
}

touch: Touch

when ODIN_OS == .JS {
    foreign import bstouch "env"

    @(default_calling_convention = "c")
    foreign bstouch {
        bs_touch_poll :: proc(out: [^]f32, capacity: i32) -> i32 ---
    }
}

// Screen pixels to 1280x720 layout units. Not clamped: thumbs often rest on the
// letterbox bars either side of the game
screen_to_layout :: proc(p: Vector2) -> Vector2 {
    top_left := slate.canvas_virtual_to_screen({0, 0}, scene_canvas)
    bottom_right := slate.canvas_virtual_to_screen({f32(scene_w), f32(scene_h)}, scene_canvas)
    size := bottom_right - top_left
    if size.x <= 0 || size.y <= 0 {
        return {}
    }
    return (p - top_left) / size * Vector2{f32(VIRTUAL_W), f32(VIRTUAL_H)}
}

// The mouse ignores raylib's own touch-as-mouse clicks while fingers are in use
touch_recent :: proc() -> bool {
    return touch.used && g.real_time - touch.last_time < 1
}

pause_button_rect :: proc() -> Rectangle {
    return {92, 12, 52, 44}
}

touch_find :: proc(id: i32) -> ^Touch_Track {
    for &t in touch.tracks {
        if t.alive && t.id == id {
            return &t
        }
    }
    return nil
}

// Steps and draws don't line up one to one, and menus run in the draw, so a tap
// stays set until a frame has been drawn (see touch_frame_done)
update_touch :: proc() {
    touch.pause_pressed = false
    when ODIN_OS == .JS {
        buf: [TOUCH_MAX * 4]f32
        n := int(bs_touch_poll(&buf[0], TOUCH_MAX))
        for i in 0 ..< n {
            id := i32(buf[i * 4])
            pos := screen_to_layout({buf[i * 4 + 1], buf[i * 4 + 2]})
            phase := int(buf[i * 4 + 3])
            touch.used = true
            touch.last_time = g.real_time
            touch.last_pos = pos
            if phase == 0 || phase == 3 {
                touch_begin(id, pos)
            }
            t := touch_find(id)
            if t == nil {
                continue
            }
            t.pos = pos
            if phase == 2 || phase == 3 {
                touch_end(t)
            }
        }
    }

    // A floating stick: the base follows the thumb if it slides too far away
    touch.stick = {}
    if touch.stick_active {
        t := touch_find(touch.stick_id)
        if t == nil || g.screen != .Playing {
            touch.stick_active = false
        } else {
            offset := t.pos - touch.stick_base
            if length(offset) > STICK_RADIUS {
                touch.stick_base = t.pos - normalise(offset) * STICK_RADIUS
                offset = t.pos - touch.stick_base
            }
            touch.stick_pos = t.pos
            v := offset / STICK_RADIUS
            if length(v) > STICK_DEADZONE {
                touch.stick = v
            }
        }
    }

    if touch_recent() {
        g.mouse = touch.last_pos
    }
}

touch_begin :: proc(id: i32, pos: Vector2) {
    slot := -1
    for t, i in touch.tracks {
        if !t.alive {
            slot = i
            break
        }
    }
    if slot < 0 {
        return
    }
    t := &touch.tracks[slot]
    t^ = {id = id, alive = true, start = pos, pos = pos, start_time = g.real_time}
    if g.screen != .Playing {
        return
    }
    if point_in_rect(pos, pause_button_rect()) {
        t.button = true
    } else if !touch.stick_active {
        touch.stick_active = true
        touch.stick_id = id
        touch.stick_base = pos
        touch.stick_pos = pos
    }
}

touch_end :: proc(t: ^Touch_Track) {
    quick := g.real_time - t.start_time < TAP_TIME && length(t.pos - t.start) < TAP_SLOP
    if quick {
        if t.button {
            touch.pause_pressed = point_in_rect(t.pos, pause_button_rect())
        } else {
            touch.tap = true
            touch.tap_pos = t.pos
            g.mouse = t.pos
        }
    }
    if touch.stick_active && touch.stick_id == t.id {
        touch.stick_active = false
    }
    t.alive = false
}

touch_frame_done :: proc() {
    touch.tap = false
}

// Drawn over the HUD during a run once the screen has been touched
draw_touch_controls :: proc() {
    if !touch.used || g.screen != .Playing {
        return
    }
    r := pause_button_rect()
    slate.draw_rectangle_rounded(r, 0.3, 8, {20, 22, 28, 170})
    slate.draw_rectangle_rounded_outline(r, 0.3, 8, 2, COL_LINE)
    slate.draw_rectangle({r.x + r.width * 0.5 - 9, r.y + 12, 6, r.height - 24}, COL_TEXT)
    slate.draw_rectangle({r.x + r.width * 0.5 + 3, r.y + 12, 6, r.height - 24}, COL_TEXT)

    if touch.stick_active {
        // Keep the drawing on screen even when the thumb is on the letterbox bar
        base := Vector2{clamp(touch.stick_base.x, 40, f32(VIRTUAL_W) - 40), clamp(touch.stick_base.y, 40, f32(VIRTUAL_H) - 40)}
        knob := base + (touch.stick_pos - touch.stick_base)
        slate.draw_circle(base, STICK_RADIUS, {255, 255, 255, 28})
        slate.draw_circle_outline(base, STICK_RADIUS, 2, {255, 255, 255, 90})
        slate.draw_circle(knob, 30, {255, 233, 199, 120})
    }
}

// Phones held upright get a tiny letterboxed game: suggest turning sideways
draw_rotate_hint :: proc() {
    if !touch.used {
        return
    }
    w, h := slate.get_window_size()
    if h <= w {
        return
    }
    r := Rectangle{SCREEN_CENTRE.x - 260, f32(VIRTUAL_H) - 64, 520, 44}
    slate.draw_rectangle_rounded(r, 0.4, 8, {20, 22, 28, 220})
    text_centred(font_bold, "Turn your phone sideways for a bigger view", {SCREEN_CENTRE.x, r.y + 12}, 18, COL_SUN)
}
