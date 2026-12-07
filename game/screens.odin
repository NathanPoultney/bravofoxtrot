package bravofoxtrot

import "core:fmt"
import "core:math"

import slate "../slate/src"

ease_out :: proc(t: f32) -> f32 {
    x := clamp(t, 0, 1)
    return 1 - (1 - x) * (1 - x) * (1 - x)
}

// =============================================================================
// Widgets (Slate has no UI toolkit, so: rectangles and hit tests)
// =============================================================================

button :: proc(rect: Rectangle, label: string, primary := false) -> bool {
    hovered := point_in_rect(g.mouse, rect)
    base := primary ? COL_ACCENT : Colour{52, 58, 66, 255}
    if hovered {
        base = primary ? Colour{255, 165, 100, 255} : Colour{70, 78, 88, 255}
    }
    slate.draw_rectangle_rounded(rect, 0.3, 10, base)
    text_colour := primary ? Colour{30, 20, 10, 255} : COL_TEXT
    text_centred(font_bold, label, {rect.x + rect.width * 0.5, rect.y + rect.height * 0.5 - 10}, 18, text_colour)

    clicked := hovered && slate.is_mouse_button_pressed(.LEFT)
    if clicked {
        audio_play(.Click)
    }
    return clicked
}

panel :: proc(rect: Rectangle) {
    slate.draw_rectangle_rounded({rect.x + 4, rect.y + 6, rect.width, rect.height}, 0.06, 10, {0, 0, 0, 90})
    slate.draw_rectangle_rounded(rect, 0.06, 10, {34, 38, 44, 255})
    slate.draw_rectangle_rounded_outline(rect, 0.06, 10, 1, {74, 80, 90, 255})
}

dim_screen :: proc(alpha: u8 = 170) {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {10, 12, 14, alpha})
}

// =============================================================================
// Title
// =============================================================================

title_ticker: [14]string

draw_title :: proc() {
    if len(title_ticker[0]) == 0 {
        for i in 0 ..< len(title_ticker) {
            title_ticker[i] = fill_template(TAKES[(i * 5) % len(TAKES)], context.allocator)
        }
    }

    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 18, 22, 255})

    // Drifting fake messages in the background
    for i in 0 ..< 14 {
        y := f32(VIRTUAL_H) - math.mod(g.time * 30 + f32(i) * 60, f32(VIRTUAL_H) + 60)
        text := title_ticker[i % len(title_ticker)]
        draw_label(font_regular, text, {80 + f32(i % 3) * 330, y}, 15, {52, 58, 66, 255})
    }

    cx := f32(VIRTUAL_W) * 0.5
    wobble := math.sin(g.time * 1.5) * 4
    text_centred(font_black, "#bravofoxtrot", {cx, 130 + wobble}, 104, {255, 244, 214, 255})
    text_centred(font_bold, "DON'T QUOTE ME ON THAT", {cx, 262}, 26, COL_ACCENT)
    text_centred(font_regular, "the gaming news channel where nothing you say is ever forgotten", {cx, 300}, 17, COL_DIM)

    bw: f32 = 300
    y: f32 = 360
    // Not a "primary" button here: the title's mandatory max bloom would melt it
    if button({cx - bw * 0.5, y, bw, 50}, "Start the week") {
        start_week()
    }
    y += 62
    if button({cx - bw * 0.5, y, bw, 46}, "Settings (bloom)") {
        open_settings()
    }
    when ODIN_OS != .JS {
        y += 58
        if button({cx - bw * 0.5, y, bw, 46}, "Log off") {
            slate.set_window_should_close()
        }
    }

    unlocked, total := achievement_count()
    footer := fmt.tprintf("Powered by Slate   |   best week: %d pts   |   achievements %d/%d", save.high_score, unlocked, total)
    text_centred(font_regular, footer, {cx, f32(VIRTUAL_H) - 34}, 14, COL_DIM)
}

// =============================================================================
// Day intro
// =============================================================================

draw_intro :: proc() {
    draw_game_world()
    dim_screen()

    cx := f32(VIRTUAL_W) * 0.5
    rect := Rectangle{cx - 330, 130, 660, g.day == 0 ? 440 : 300}
    panel(rect)
    text_centred(font_black, DAY_NAMES[g.day], {cx, rect.y + 28}, 52, COL_TEXT)
    text_centred(font_regular, DAY_SUBTITLES[g.day], {cx, rect.y + 92}, 18, COL_DIM)

    y := rect.y + 136
    if g.day == 0 {
        lines := [?]string {
            "People will post hot takes and add \"don't quote me on that\".",
            "DRAG a box around the message to screenshot it, before they edit or delete it.",
            "Tight crops score more. Including the sidebar is sloppy.",
            "Don't screenshot people who say \"DO quote me\". It's what they want.",
            "Some rumours come true later in the week. Keep your receipts.",
            "Press T or Enter to type in the channel. Esc pauses.",
        }
        for line in lines {
            draw_label(font_regular, line, {rect.x + 50, y}, 16, COL_TEXT, rect.width - 100)
            y += 32
        }
    } else {
        text_centred(font_regular, fmt.tprintf("week so far: %d pts   |   receipts on file: %d", g.week_stats.score, len(g.receipts)), {cx, y}, 17, COL_TEXT)
        y += 34
    }

    text_centred(font_regular, fmt.tprintf("Simulated Bloom: %s (score x%.2f)", bloom_label(), bloom_multiplier()), {cx, y + 4}, 15, COL_WARN)
    if button({cx - 140, rect.y + rect.height - 66, 280, 48}, "Clock in", true) {
        g.screen = .Playing
    }
}

// =============================================================================
// In-game world
// =============================================================================

draw_game_world :: proc() {
    shake := Vector2{}
    if g.shake > 0 {
        shake = {math.sin(g.time * 90) * g.shake * 14, math.cos(g.time * 70) * g.shake * 10}
    }
    _ = shake

    if viewing_main() {
        draw_feed()
        draw_header("# bravofoxtrot", channel_topic(), true)
        draw_input("Message #bravofoxtrot   (press T to type)")
    } else {
        draw_side_view()
    }
    draw_sidebar(g.screen == .Playing)
}

draw_snip_overlay :: proc() {
    if g.snip.active {
        r := snip_rectangle()
        // Dim everything except the selection
        dark := Colour{0, 0, 0, 120}
        slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), r.y}, dark)
        slate.draw_rectangle(Rectangle{0, r.y + r.height, f32(VIRTUAL_W), f32(VIRTUAL_H) - r.y - r.height}, dark)
        slate.draw_rectangle(Rectangle{0, r.y, r.x, r.height}, dark)
        slate.draw_rectangle(Rectangle{r.x + r.width, r.y, f32(VIRTUAL_W) - r.x - r.width, r.height}, dark)
        slate.draw_rectangle_outline(r, 2, {255, 255, 255, 230})
        draw_label(font_bold, fmt.tprintf("%d x %d", int(r.width), int(r.height)), {r.x, r.y + r.height + 4}, 13, {255, 255, 255, 220})
        draw_label(font_bold, "SNIP MODE (time slowed)", {SIDEBAR_W + 20, FEED_Y + 8}, 14, COL_WARN)
    }

    if g.snip.fly_t > 0 {
        t := ease_out(1 - g.snip.fly_t)
        from := g.snip.fly_from
        to := Rectangle{TEXT_X, FEED_Y + FEED_H - 120, CARD_W * 0.5, 60}
        r := Rectangle{
            math.lerp(from.x, to.x, t),
            math.lerp(from.y, to.y, t),
            math.lerp(from.width, to.width, t),
            math.lerp(from.height, to.height, t),
        }
        slate.draw_rectangle_outline(r, 3, {255, 255, 255, u8(255 * g.snip.fly_t)})
    }

    if g.snip.flash > 0 {
        slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {255, 255, 255, u8(160 * g.snip.flash)})
    }

    if g.snip.verdict_t > 0 {
        alpha := u8(255 * min(g.snip.verdict_t, 1))
        colour := g.snip.verdict_colour
        colour.a = alpha
        w, _ := slate.measure_text(font_black, g.snip.verdict, 22)
        x := clamp(g.snip.verdict_pos.x - w * 0.5, SIDEBAR_W + 10, f32(VIRTUAL_W) - w - 10)
        y := max(g.snip.verdict_pos.y - 30 - (1.8 - g.snip.verdict_t) * 20, FEED_Y + 6)
        slate.draw_rectangle_rounded({x - 10, y - 4, w + 20, 32}, 0.4, 8, {16, 18, 22, u8(f32(alpha) * 0.85)})
        draw_label(font_black, g.snip.verdict, {x, y}, 22, colour)
    }
}

draw_juice :: proc() {
    for floater in floaters {
        alpha := u8(255 * clamp(1.6 - floater.t, 0, 1))
        colour := floater.colour
        colour.a = alpha
        text_centred(font_black, floater.text, floater.pos, 22, colour)
    }
    for c in confetti {
        slate.draw_rectangle_rotated({c.pos.x, c.pos.y, 10, 6}, {5, 3}, c.spin, c.colour)
    }
}

// =============================================================================
// Pause
// =============================================================================

draw_paused :: proc() {
    draw_game_world()
    dim_screen()
    cx := f32(VIRTUAL_W) * 0.5
    panel({cx - 200, 180, 400, 360})
    text_centred(font_black, "Away (paused)", {cx, 204}, 32, COL_TEXT)
    text_centred(font_regular, "the channel never sleeps, but it can wait", {cx, 248}, 15, COL_DIM)
    if button({cx - 140, 290, 280, 48}, "Back to the channel", true) {
        g.screen = .Playing
    }
    if button({cx - 140, 350, 280, 44}, "Settings (bloom)") {
        open_settings()
    }
    if button({cx - 140, 404, 280, 44}, "#achievements") {
        open_achievements()
    }
    if button({cx - 140, 458, 280, 44}, "Quit to title") {
        g.screen = .Title
    }
}

// =============================================================================
// Results
// =============================================================================

draw_results :: proc() {
    draw_game_world()
    dim_screen(200)
    cx := f32(VIRTUAL_W) * 0.5
    rect := Rectangle{cx - 360, 70, 720, 580}
    panel(rect)
    text_centred(font_black, fmt.tprintf("%s: clocked out", DAY_NAMES[g.day]), {cx, rect.y + 24}, 40, COL_TEXT)

    stats := g.stats
    clean_pct := stats.receipts > 0 ? stats.clean * 100 / stats.receipts : 0
    most_quoted := -100
    most_count := 0
    for count, index in stats.quoted_count {
        if count > most_count {
            most_count = count
            most_quoted = index
        }
    }

    lines := [?]string {
        fmt.tprintf("Score today: %d", stats.score),
        fmt.tprintf("Receipts collected: %d", stats.receipts),
        fmt.tprintf("Clean crops: %d%%", clean_pct),
        fmt.tprintf("Quotes that got away: %d", stats.missed),
        fmt.tprintf("Best combo: x%d", stats.best_combo),
        most_quoted >= 0 ? fmt.tprintf("Most quoted: %s (%d)", CAST[most_quoted].name, most_count) : "Most quoted: nobody. suspicious.",
    }
    y := rect.y + 90
    for line in lines {
        draw_label(font_regular, line, {rect.x + 60, y}, 19, COL_TEXT)
        y += 32
    }

    // Quote of the day card
    y += 10
    draw_label(font_bold, "QUOTE OF THE DAY", {rect.x + 60, y}, 14, COL_ACCENT)
    y += 24
    card := Rectangle{rect.x + 60, y, rect.width - 120, 110}
    slate.draw_rectangle_rounded(card, 0.1, 8, {26, 29, 33, 255})
    if stats.best_author != -100 {
        draw_avatar(stats.best_author, {card.x + 14, card.y + 14}, 32)
        draw_label(font_bold, author_name(stats.best_author), {card.x + 58, card.y + 14}, 16, COL_TEXT)
        draw_rich(font_regular, fmt.tprintf("\"%s\"", stats.best_text), {card.x + 58, card.y + 38}, 17, COL_TEXT, card.width - 80)
    } else {
        text_centred(font_regular, "no quotes today. the channel is safe. for now.", {card.x + card.width * 0.5, card.y + 44}, 17, COL_DIM)
    }

    last_day := g.day == DAY_COUNT - 1
    if button({cx - 150, rect.y + rect.height - 70, 300, 50}, last_day ? "Finish the week" : "Next day", true) {
        if last_day {
            finish_week()
        } else {
            g.day += 1
            start_day()
        }
    }
}

draw_week_over :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 18, 22, 255})
    cx := f32(VIRTUAL_W) * 0.5
    text_centred(font_black, "WEEK COMPLETE", {cx, 90}, 64, {255, 244, 214, 255})
    text_centred(font_regular, "you have been promoted to Senior Receipts Archivist", {cx, 170}, 19, COL_DIM)

    w := g.week_stats
    unlocked, total := achievement_count()
    lines := [?]string {
        fmt.tprintf("Week score: %d", w.score),
        fmt.tprintf("Best ever: %d", save.high_score),
        fmt.tprintf("Receipts: %d   |   missed: %d   |   best combo x%d", w.receipts, w.missed, w.best_combo),
        fmt.tprintf("Rumours cashed: %d", count_cashed()),
        fmt.tprintf("Achievements: %d / %d", unlocked, total),
    }
    y: f32 = 230
    for line in lines {
        text_centred(font_regular, line, {cx, y}, 21, COL_TEXT)
        y += 38
    }
    if w.best_author != -100 {
        text_centred(font_bold, fmt.tprintf("Quote of the week, by %s:", author_name(w.best_author)), {cx, y + 10}, 17, COL_ACCENT)
        text_centred(font_regular, fmt.tprintf("\"%s\"", w.best_text), {cx, y + 36}, 17, COL_TEXT)
    }

    if button({cx - 310, 600, 300, 50}, "Another week", true) {
        start_week()
    }
    if button({cx + 10, 600, 300, 50}, "Back to title") {
        g.screen = .Title
    }
}

count_cashed :: proc() -> int {
    n := 0
    for record in g.receipts {
        if record.cashed {
            n += 1
        }
    }
    return n
}

// =============================================================================
// Settings
// =============================================================================

open_settings :: proc() {
    g.previous_screen = g.screen
    g.screen = .Settings
}

bloom_label :: proc() -> string {
    name := bloom_level_name(save.bloom_level)
    if save.rtx {
        return fmt.tprintf("%s (raytraced)", name)
    }
    return name
}

draw_settings :: proc() {
    if g.previous_screen == .Paused || g.previous_screen == .Playing {
        draw_game_world()
    } else {
        draw_title_backdrop()
    }
    dim_screen(150)

    cx := f32(VIRTUAL_W) * 0.5
    rect := Rectangle{cx - 360, 20, 720, 680}
    panel(rect)
    text_centred(font_black, "Settings", {cx, rect.y + 18}, 36, COL_TEXT)
    draw_label(font_bold, "GRAPHICS", {rect.x + 50, rect.y + 72}, 14, COL_ACCENT)

    // Simulated bloom selector
    y := rect.y + 96
    draw_label(font_bold, "Simulated Bloom", {rect.x + 50, y + 12}, 19, COL_TEXT)
    if button({rect.x + 300, y, 44, 44}, "<") {
        set_bloom_level(save.bloom_level - 1)
    }
    if button({rect.x + 626, y, 44, 44}, ">") {
        set_bloom_level(save.bloom_level + 1)
    }
    text_centred(font_black, bloom_label(), {rect.x + 485, y + 10}, 20, {255, 244, 214, 255})

    // Level pips
    for i in 0 ..< BLOOM_LEVEL_COUNT {
        px := rect.x + 360 + f32(i) * 32
        filled := i <= save.bloom_level
        slate.draw_rectangle_rounded({px, y + 54, 24, 8}, 0.5, 4, filled ? COL_WARN : Colour{70, 76, 86, 255})
    }
    level := BLOOM_LEVELS[save.bloom_level]
    draw_label(font_regular, level.blurb, {rect.x + 50, y + 80}, 16, COL_DIM)
    draw_label(font_bold, fmt.tprintf("Score multiplier: x%.2f", level.multiplier), {rect.x + 50, y + 106}, 16, COL_WARN)

    // RTX-ish checkbox (does nothing)
    y += 132
    box := Rectangle{rect.x + 50, y, 26, 26}
    slate.draw_rectangle_rounded(box, 0.2, 6, {52, 58, 66, 255})
    if save.rtx {
        slate.draw_rectangle_rounded({box.x + 6, box.y + 6, 14, 14}, 0.2, 6, COL_GOOD)
    }
    draw_label(font_bold, "RTX-ish Bloom", {rect.x + 90, y + 3}, 18, COL_TEXT)
    draw_label(font_regular, "(requires a GPU. or not. we didn't check.)", {rect.x + 230, y + 6}, 14, COL_DIM)
    if slate.is_mouse_button_pressed(.LEFT) && point_in_rect(g.mouse, {box.x, box.y, 360, 26}) {
        save.rtx = !save.rtx
        audio_play(.Click)
        if save.rtx {
            unlock(.Raytraced)
        }
        save_write()
    }

    // Volume
    y += 42
    draw_label(font_bold, "AUDIO", {rect.x + 50, y}, 14, COL_ACCENT)
    y += 24
    draw_label(font_bold, "Volume", {rect.x + 50, y + 12}, 19, COL_TEXT)
    if button({rect.x + 300, y, 44, 44}, "-") {
        save.volume = max(save.volume - 0.1, 0)
        save_write()
    }
    if button({rect.x + 626, y, 44, 44}, "+") {
        save.volume = min(save.volume + 0.1, 1)
        save_write()
    }
    text_centred(font_black, fmt.tprintf("%d%%", int(math.round(save.volume * 100))), {rect.x + 485, y + 10}, 20, COL_TEXT)

    // Accessibility
    y += 54
    draw_label(font_bold, "ACCESSIBILITY", {rect.x + 50, y}, 14, COL_ACCENT)
    y += 26
    shake_box := Rectangle{rect.x + 50, y, 26, 26}
    slate.draw_rectangle_rounded(shake_box, 0.2, 6, {52, 58, 66, 255})
    if !save.no_shake {
        slate.draw_rectangle_rounded({shake_box.x + 6, shake_box.y + 6, 14, 14}, 0.2, 6, COL_GOOD)
    }
    draw_label(font_bold, "Screen shake", {rect.x + 90, y + 3}, 18, COL_TEXT)
    draw_label(font_regular, save.no_shake ? "(off: the channel stays perfectly still)" : "(on: deletes and quakes rattle the screen)", {rect.x + 220, y + 6}, 14, COL_DIM)
    if slate.is_mouse_button_pressed(.LEFT) && point_in_rect(g.mouse, {shake_box.x, shake_box.y, 420, 26}) {
        save.no_shake = !save.no_shake
        if save.no_shake {
            g.shake = 0
        }
        audio_play(.Click)
        save_write()
    }

    y += 38
    draw_label(font_bold, "Message speed", {rect.x + 50, y + 2}, 19, COL_TEXT)
    speed := MESSAGE_SPEEDS[message_speed_index()]
    draw_label(font_regular, speed.blurb, {rect.x + 50, y + 26}, 13, COL_DIM)
    if button({rect.x + 300, y, 44, 44}, "<") {
        set_message_speed(message_speed_index() - 1)
    }
    if button({rect.x + 626, y, 44, 44}, ">") {
        set_message_speed(message_speed_index() + 1)
    }
    text_centred(font_black, speed.name, {rect.x + 485, y + 10}, 20, COL_TEXT)

    y += 52
    draw_label(font_bold, "Colour-blind mode", {rect.x + 50, y + 12}, 19, COL_TEXT)
    if button({rect.x + 300, y, 44, 44}, "<") {
        set_colour_mode(save.colour_mode - 1)
    }
    if button({rect.x + 626, y, 44, 44}, ">") {
        set_colour_mode(save.colour_mode + 1)
    }
    mode := COLOUR_MODES[save.colour_mode]
    text_centred(font_black, mode.name, {rect.x + 485, y + 10}, 20, COL_TEXT)
    y += 52
    draw_label(font_regular, mode.blurb, {rect.x + 50, y}, 16, COL_DIM)
    // Swatches: what each colour means
    swatches := [?]struct{label: string, colour: Colour}{{"clean crop", COL_GOOD}, {"bad crop", COL_BAD}, {"warning", COL_WARN}, {"you", COL_ACCENT}, {"link", COL_LINK}}
    sx := rect.x + 50
    for swatch in swatches {
        slate.draw_rectangle_rounded({sx, y + 28, 14, 14}, 0.3, 6, swatch.colour)
        draw_label(font_regular, swatch.label, {sx + 20, y + 26}, 14, swatch.colour)
        w, _ := slate.measure_text(font_regular, swatch.label, 14)
        sx += w + 46
    }

    if button({cx - 120, rect.y + rect.height - 58, 240, 48}, "Done", true) || slate.is_key_pressed(.ESCAPE) {
        g.screen = g.previous_screen
    }
}

draw_title_backdrop :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 18, 22, 255})
    text_centred(font_black, "#bravofoxtrot", {f32(VIRTUAL_W) * 0.5, 20}, 40, {255, 244, 214, 255})
}

// =============================================================================
// #achievements channel
// =============================================================================

open_achievements :: proc() {
    g.previous_screen = g.screen
    g.screen = .Achievements
    side.achievements.scroll = 0
    unlock(.Dont_Quote_This_Achievement)
    rebuild_achievement_feed()
}

draw_achievements :: proc() {
    total, unlocked := achievement_count_unlocked()
    if unlocked != side.ach_count {
        rebuild_achievement_feed()
    }
    side.achievements.scroll = max(side.achievements.scroll + slate.get_mouse_wheel() * 40, 0)
    draw_message_list(side.achievements.messages[:], &side.achievements.scroll)
    slate.draw_rectangle(Rectangle{SIDEBAR_W, f32(VIRTUAL_H) - INPUT_H, FEED_W, INPUT_H}, COL_BG)

    draw_sidebar(false, CHANNEL_ACHIEVEMENTS)
    draw_header("# achievements", fmt.tprintf("%d / %d unlocked  |  scroll to see more  |  Esc to go back", unlocked, total), false)

    if button({f32(VIRTUAL_W) - 140, 10, 120, 36}, "Back") || slate.is_key_pressed(.ESCAPE) {
        g.screen = g.previous_screen
    }
}
