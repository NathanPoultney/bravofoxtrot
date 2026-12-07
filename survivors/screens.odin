package bloomsurvivors

import "core:fmt"
import "core:math"

import slate "../slate/src"

// =============================================================================
// Title, comfort prompt, pause, settings, achievements and results
// =============================================================================

draw_title :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})

    // Shadows drifting past in the background
    for i in 0 ..< 18 {
        x := math.mod(g.time * (20 + f32(i % 5) * 6) + f32(i) * 173, f32(VIRTUAL_W) + 80) - 40
        y := 380 + math.sin(g.time * 0.7 + f32(i)) * 30 + f32(i % 6) * 52
        slate.draw_circle({x, y}, 13, {38, 28, 58, 255})
        slate.draw_circle({x - 4, y - 2}, 2.2, {230, 220, 255, 255})
        slate.draw_circle({x + 4, y - 2}, 2.2, {230, 220, 255, 255})
    }

    cx := SCREEN_CENTRE.x
    // The sun, rising behind the logo
    slate.draw_circle_gradient({cx, 190}, 240, {255, 236, 170, 140}, {255, 180, 90, 0})
    draw_emoji("sunny", {cx, 112}, 72)

    text_centred(font_bold, "#bravofoxtrot presents", {cx, 150}, 18, COL_DIM)
    wobble := math.sin(g.time * 1.5) * 3
    text_centred(font_black, "BLOOM SURVIVORS", {cx, 176 + wobble}, 84, {255, 246, 220, 255})
    text_centred(font_regular, "the shadows are coming. turn the bloom up.", {cx, 276}, 18, COL_SUN)

    bx := cx - 140
    when ONLINE_SUPPORTED {
        // Web: solo, online, settings, achievements, how to play
        menu_begin(5)
        if menu_button({bx, 316, 280, 46}, "Play solo", 0, true) {
            run_start()
            return
        }
        if menu_button({bx, 368, 280, 42}, "Play online", 1) {
            set_screen(.Online)
            return
        }
        if menu_button({bx, 416, 280, 38}, "Settings", 2) {
            g.settings_return = .Title
            set_screen(.Settings)
            return
        }
        if menu_button({bx, 460, 280, 38}, "Achievements", 3) {
            set_screen(.Achievements)
            return
        }
        // There's nothing to quit to in a browser tab
        if menu_button({bx, 504, 280, 38}, "How to play", 4) {
            show_how_to = !show_how_to
        }
    } else {
        menu_begin(4)
        if menu_button({bx, 330, 280, 48}, "Play", 0, true) {
            run_start()
            return
        }
        if menu_button({bx, 388, 280, 42}, "Settings", 1) {
            g.settings_return = .Title
            set_screen(.Settings)
            return
        }
        if menu_button({bx, 440, 280, 42}, "Achievements", 2) {
            set_screen(.Achievements)
            return
        }
        if menu_button({bx, 492, 280, 42}, "Quit", 3) {
            slate.set_window_should_close(true)
        }
    }

    stats: [160]u8
    unlocked, total := achievement_count()
    best: [16]u8
    text_centred(font_regular, fmt.bprintf(stats[:], "High score %d   |   Best time %s   |   Achievements %d/%d", save.high_score, format_clock(save.best_time, best[:]), unlocked, total), {cx, 560}, 15, COL_DIM)
    if touch.used {
        text_centred(font_regular, "Move: drag anywhere with your thumb   |   Weapons fire on their own   |   Pause: the II button", {cx, 590}, 14, COL_DIM)
    } else {
        text_centred(font_regular, "Move: WASD / arrows / left stick   |   Weapons fire on their own   |   Pause: Esc / Start", {cx, 590}, 14, COL_DIM)
    }
    when ONLINE_SUPPORTED {
        text_centred(font_regular, "Extra controllers can drop in with Start, or play online with friends using a code", {cx, 612}, 14, COL_DIM)
    } else {
        text_centred(font_regular, "Extra controllers can drop in at any time with Start", {cx, 612}, 14, COL_DIM)
    }
    if save.reduced_effects {
        text_centred(font_bold, "Reduced effects is on (change it in Settings)", {cx, 640}, 13, COL_LINK)
    }

    if show_how_to {
        draw_how_to()
    }
}

show_how_to: bool

draw_how_to :: proc() {
    r := Rectangle{SCREEN_CENTRE.x - 330, 140, 660, 400}
    panel(r)
    draw_label(font_black, "How to play", {r.x + 24, r.y + 20}, 24, COL_TEXT)
    lines := [?]string {
        "Move with WASD, the arrow keys, a left stick, or on a touch screen by dragging your thumb. Your weapons fire by themselves.",
        "Defeated enemies drop lumens. Collect them to level up and pick a graphics setting to turn up.",
        "Every level-up also turns the bloom up, and the score multiplier with it. By level 30 you're staring into the sun.",
        "Elites and bosses drop GPUs. Max a weapon and its partner setting, then open a GPU to evolve it.",
        "Sunglasses turn the bloom down for a bit. Patch notes nerf it. Legal sends letters.",
        "Survive 15 minutes until Showcase Friday.",
        "Friends can drop in with a second controller, or online: Play online > Host a game, then share the code.",
    }
    y := r.y + 66
    for line in lines {
        draw_label(font_regular, line, {r.x + 24, y}, 15, COL_TEXT, r.width - 48)
        _, h := slate.measure_text(font_regular, line, 15, -1, r.width - 48)
        y += h + 10
    }
}

// First launch: ask before the bloom goes up
draw_effects_prompt :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})
    r := Rectangle{SCREEN_CENTRE.x - 360, 160, 720, 400}
    panel(r)
    draw_emoji("sunglasses", {r.x + 50, r.y + 52}, 44)
    draw_label(font_black, "Before we turn the bloom up", {r.x + 88, r.y + 34}, 26, COL_TEXT)
    body := [?]string {
        "Bloom Survivors is a game about bloom. As you level up the screen gets brighter and glowier, on purpose.",
        "There are no strobing or rapidly flashing effects, but it does get very bright, and there's screen shake.",
        "Reduced effects keeps a gentle glow and turns off the bright overlays, white-outs, hit glows and screen shake. Your score multiplier is the same either way.",
        "You can change this at any time in Settings.",
    }
    y := r.y + 94
    for line in body {
        draw_label(font_regular, line, {r.x + 40, y}, 16, COL_TEXT, r.width - 80)
        _, h := slate.measure_text(font_regular, line, 16, -1, r.width - 80)
        y += h + 12
    }

    menu_begin(2)
    if menu_button({r.x + 40, r.y + r.height - 80, 300, 50}, "Full effects", 0, true) {
        save.reduced_effects = false
        save.asked_effects = true
        save_write()
        set_screen(.Title)
    }
    if menu_button({r.x + r.width - 340, r.y + r.height - 80, 300, 50}, "Reduced effects", 1) {
        save.reduced_effects = true
        save.asked_effects = true
        save_write()
        set_screen(.Title)
    }
}

draw_paused :: proc() {
    dim_screen(190)
    cx := SCREEN_CENTRE.x
    if is_online() {
        text_centred(font_black, "Away (not paused)", {cx, 170}, 44, COL_TEXT)
        text_centred(font_regular, "it's an online game, so the shadows keep coming. you can't move while you're away", {cx, 228}, 16, COL_DIM)
    } else {
        text_centred(font_black, "Away (paused)", {cx, 170}, 44, COL_TEXT)
        text_centred(font_regular, "your status is set to away. the shadows are being polite about it", {cx, 228}, 16, COL_DIM)
    }
    menu_begin(3)
    if menu_button({cx - 140, 290, 280, 48}, "Resume", 0, true) || g.nav.back {
        ui_consume()
        set_screen(.Playing)
        return
    }
    if menu_button({cx - 140, 350, 280, 44}, "Settings", 1) {
        g.settings_return = .Paused
        set_screen(.Settings)
        return
    }
    if is_online() {
        if menu_button({cx - 140, 406, 280, 44}, is_host() ? "End the game for everyone" : "Leave the game", 2) {
            net_leave()
            set_screen(.Title)
        }
    } else if menu_button({cx - 140, 406, 280, 44}, "Quit to title", 2) {
        end_run(false)
        set_screen(.Title)
    }
}

draw_settings :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 245})
    cx := SCREEN_CENTRE.x
    text_centred(font_black, "Settings", {cx, 70}, 36, COL_TEXT)
    w: f32 = 640
    x := cx - w * 0.5
    menu_begin(5)

    if setting_row({x, 140, w, 52}, "Reduced effects", save.reduced_effects ? "On" : "Off", 0) != 0 {
        save.reduced_effects = !save.reduced_effects
        save_write()
    }
    draw_label(font_regular, "Gentle glow only. No white-outs, glare, hit glows or screen shake.", {x + 18, 196}, 13, COL_DIM)

    cap_label := bloom_name(f32(save.bloom_cap))
    if change := setting_row({x, 226, w, 52}, "Bloom (cosmetic cap)", cap_label, 1); change != 0 {
        save.bloom_cap = clamp(save.bloom_cap + change, 0, BLOOM_LEVEL_COUNT - 1)
        save_write()
    }
    note := save.bloom_cap < BLOOM_LEVEL_COUNT - 1 ? "Bloom Bro respects your eyes. Your score multiplier still climbs." : "The full experience. Bloom Bro salutes you."
    draw_label(font_regular, note, {x + 18, 282}, 13, COL_DIM)

    if setting_row({x, 312, w, 52}, "Screen shake", save.no_shake ? "Off" : "On", 2) != 0 {
        save.no_shake = !save.no_shake
        save_write()
    }

    vol: [16]u8
    if change := setting_row({x, 380, w, 52}, "Volume", fmt.bprintf(vol[:], "%d%%", int(math.round(save.volume * 100))), 3); change != 0 {
        save.volume = clamp(save.volume + f32(change) * 0.1, 0, 1)
        save_write()
        audio_play(.Pickup)
    }

    if menu_button({cx - 140, 470, 280, 46}, "Back", 4, true) || g.nav.back {
        ui_consume()
        set_screen(g.settings_return)
        g.menu_index = 1
    }
}

draw_achievements :: proc() {
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, {14, 16, 22, 255})
    cx := SCREEN_CENTRE.x
    unlocked, total := achievement_count()
    buf: [64]u8
    text_centred(font_black, "Achievements", {cx, 30}, 32, COL_TEXT)
    text_centred(font_regular, fmt.bprintf(buf[:], "%d of %d unlocked", unlocked, total), {cx, 72}, 15, COL_DIM)

    cols := 2
    cell_w: f32 = 540
    cell_h: f32 = 52
    x0 := cx - cell_w - 10
    y0: f32 = 104
    for a, i in Achievement {
        col := int(i) % cols
        row := int(i) / cols
        r := Rectangle{x0 + f32(col) * (cell_w + 20), y0 + f32(row) * (cell_h + 6), cell_w, cell_h}
        got := save.unlocked[int(a)]
        slate.draw_rectangle_rounded(r, 0.25, 8, got ? Colour{48, 52, 44, 255} : Colour{34, 38, 44, 255})
        if got {
            draw_emoji("trophy", {r.x + 26, r.y + cell_h * 0.5}, 28)
        } else {
            slate.draw_circle({r.x + 26, r.y + cell_h * 0.5}, 12, {54, 58, 66, 255})
        }
        info := ACHIEVEMENTS[a]
        draw_label(font_bold, info.name, {r.x + 50, r.y + 8}, 16, got ? COL_WARN : COL_DIM)
        draw_label(font_regular, info.description, {r.x + 50, r.y + 29}, 13, got ? COL_TEXT : {110, 116, 126, 255})
    }

    menu_begin(1)
    if menu_button({cx - 120, f32(VIRTUAL_H) - 66, 240, 44}, "Back", 0, true) || g.nav.back {
        ui_consume()
        set_screen(.Title)
        g.menu_index = 2
    }
}

draw_results :: proc() {
    dim_screen(200)
    cx := SCREEN_CENTRE.x
    if run.won {
        text_centred(font_black, "Showcase Friday survived!", {cx, 70}, 44, COL_SUN)
        text_centred(font_regular, "the sun came out and every shadow went home", {cx, 124}, 17, COL_DIM)
    } else {
        text_centred(font_black, "Disconnected", {cx, 70}, 44, COL_BAD)
        text_centred(font_regular, "the shadows got you. Bloom Bro is setting your status to 'away'", {cx, 124}, 17, COL_DIM)
    }

    r := Rectangle{cx - 300, 170, 600, 250}
    panel(r)
    clock: [16]u8
    rows := [?]struct {
        label: string,
        value: string,
    } {
        {"Time survived", format_clock(run.time, clock[:])},
        {"Level", fmt.tprintf("%d", run.level)},
        {"Enemies defeated", fmt.tprintf("%d", run.kills)},
        {"Peak bloom", bloom_name(run.bloom_peak)},
        {"Bosses beaten", fmt.tprintf("%d of 3", run.bosses_beaten)},
        {"Score", fmt.tprintf("%d", int(run.score))},
    }
    for row, i in rows {
        y := r.y + 20 + f32(i) * 36
        draw_label(font_regular, row.label, {r.x + 30, y}, 18, COL_DIM)
        text_right(font_black, row.value, {r.x + r.width - 30, y}, 18, i == len(rows) - 1 ? COL_SUN : COL_TEXT)
    }
    if int(run.score) >= save.high_score && run.score > 0 {
        text_centred(font_bold, "new high score", {cx, r.y + r.height - 24}, 13, COL_GOOD)
    }

    // Quote of the run, posted by the channel
    q := quote_of_the_run()
    qr := Rectangle{cx - 300, 436, 600, 84}
    slate.draw_rectangle_rounded(qr, 0.2, 8, {30, 34, 40, 255})
    draw_label(font_bold, "QUOTE OF THE RUN", {qr.x + 16, qr.y + 10}, 12, COL_WARN)
    draw_avatar(q.author, {qr.x + 16, qr.y + 32}, 36)
    draw_label(font_bold, author_name(q.author), {qr.x + 62, qr.y + 30}, 14, COL_TEXT)
    draw_rich(font_regular, q.text, {qr.x + 62, qr.y + 50}, 15, {210, 214, 222, 255}, qr.width - 80)

    menu_begin(2)
    if is_client() {
        if net.host_left {
            text_centred(font_bold, "the host left the game", {cx, 530}, 15, COL_BAD)
        } else {
            text_centred(font_bold, "waiting for the host to start another run...", {cx, 530}, 15, COL_DIM)
        }
        if menu_button({cx - 140, 556, 280, 48}, "Leave", 0, true) {
            net_leave()
            set_screen(.Title)
        }
        return
    }
    if menu_button({cx - 290, 548, 280, 48}, "Play again", 0, true) {
        run_start()
        return
    }
    if is_host() {
        if menu_button({cx + 10, 548, 280, 48}, "Back to lobby", 1) {
            net_back_to_lobby()
        }
    } else if menu_button({cx + 10, 548, 280, 48}, "Back to title", 1) {
        set_screen(.Title)
    }
}

quote_of_the_run :: proc() -> Line {
    switch {
    case run.won && run.bloom_peak >= BLOOM_MAX:
        return {BLOOM_BRO, "i stared into the sun for fifteen minutes and i have never felt more alive :sunny:"}
    case run.won:
        return {HAYDEN, "SHOWCASE FRIDAY SURVIVED. GOTY. I CALLED IT :trophy:"}
    case run.bloom_peak >= 6:
        return {FRAN, "couldn't see a thing but the frame rate was locked. respect"}
    case run.potatoes > 150:
        return {ANDY, "well, actually, that many potato PCs is a server farm"}
    case run.time < 60:
        return {LOU, "..."}
    case run.kills > 1000:
        return {MORGAN, "pinned this run. please stop deleting the shadows, they have feelings"}
    }
    return {BLOOM_BRO, "good run. needed more bloom though"}
}
