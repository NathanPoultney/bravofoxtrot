package bloomsurvivors

import "core:fmt"

import slate "../slate/src"

// =============================================================================
// Level-up: a fake graphics settings menu. Pick one setting to turn up.
// =============================================================================

// Called when the run has level-ups queued; picks whose turn it is in co-op
begin_level_up :: proc() {
    // Round-robin between everyone still in the run
    for _ in 0 ..< MAX_PLAYERS {
        run.choosing = (run.choosing + 1) % MAX_PLAYERS
        if run.players[run.choosing].active {
            break
        }
    }
    roll_choices(&run.players[run.choosing])
    audio_play(.Level_Up)
    set_screen(.Level_Up)
}

roll_choices :: proc(p: ^Player, fresh := true) {
    pool: [len(Weapon) + len(Passive)]Choice
    n := 0
    for w in Weapon {
        owned := p.weapons[w] > 0
        if (owned && p.weapons[w] < MAX_LEVEL) || (!owned && p.weapon_count < MAX_WEAPON_SLOTS) {
            pool[n] = {kind = .Weapon, weapon = w}
            n += 1
        }
    }
    for s in Passive {
        owned := p.passives[s] > 0
        if (owned && p.passives[s] < MAX_LEVEL) || (!owned && p.passive_count < MAX_PASSIVE_SLOTS) {
            pool[n] = {kind = .Passive, passive = s}
            n += 1
        }
    }

    // Shuffle, then take the first few. Owned upgrades are a bit more likely.
    for i := n - 1; i > 0; i -= 1 {
        j := rng_int(&run.rng, i + 1)
        pool[i], pool[j] = pool[j], pool[i]
    }
    for i in 0 ..< n {
        if choice_owned(p, pool[i]) && rng_chance(&run.rng, 0.5) {
            pool[0], pool[i] = pool[i], pool[0]
        }
    }

    want := 3 + (p.passives[.HDR] >= 3 ? 1 : 0)
    if p.short_picks > 0 {
        // Pre-Order Bonus: the price is a couple of thin menus
        want = 2
        if fresh {
            p.short_picks -= 1
        }
    }
    p.choice_count = min(n, want)
    for i in 0 ..< p.choice_count {
        p.choices[i] = pool[i]
    }

    // Now and then a cursed card, and in co-op a teamwork card, takes a slot
    offer_special :: proc(p: ^Player, coop: bool, want: int) {
        options: [len(Special)]Special
        n := 0
        for s in Special {
            if SPECIAL_INFO[s].coop == coop && special_allowed(p, s) {
                options[n] = s
                n += 1
            }
        }
        if n == 0 {
            return
        }
        c := Choice{kind = .Special, special = options[rng_int(&run.rng, n)]}
        if p.choice_count < want {
            p.choices[p.choice_count] = c
            p.choice_count += 1
        } else if p.choice_count > 0 {
            // Replace the last card that isn't already special
            for i := p.choice_count - 1; i >= 0; i -= 1 {
                if p.choices[i].kind != .Special {
                    p.choices[i] = c
                    break
                }
            }
        }
    }
    if rng_chance(&run.rng, 0.22) {
        offer_special(p, false, want)
    }
    if active_players() > 1 && rng_chance(&run.rng, 0.3) {
        offer_special(p, true, want)
    }

    // Everything maxed out: offer the consolation prizes
    if p.choice_count == 0 {
        p.choices[0] = {kind = .Heal}
        p.choices[1] = {kind = .Bloom}
        p.choice_count = 2
    }
}

special_allowed :: proc(p: ^Player, s: Special) -> bool {
    info := SPECIAL_INFO[s]
    if info.once && s in p.specials {
        return false
    }
    if info.coop && active_players() < 2 {
        return false
    }
    switch s {
    case .Uncap_Bloom:
        return run.bloom < BLOOM_MAX && run.bloom_bonus < 3 && !run.perf_mode
    case .Day_One_Patch:
        return p.weapon_count >= 2
    case .Pre_Order_Bonus:
        return p.short_picks == 0
    case .Early_Access:
        return p.weapon_count < MAX_WEAPON_SLOTS
    case .Season_Pass:
        return true
    case .Performance_Mode:
        return !run.perf_mode
    case .Screen_Share:
        return p.weapons[.Bloom_Aura] > 0
    case .Party_Chat, .Revive_Token:
        return true
    case .Crossplay:
        _, ok := crossplay_weapon(p)
        return ok
    }
    return false
}

// Crossplay: a weapon the furthest teammate has more levels in than you
crossplay_weapon :: proc(p: ^Player) -> (Weapon, bool) {
    far: ^Player
    far_d: f32 = -1
    for &other in run.players {
        if !other.active || &other == p {
            continue
        }
        d := length_sq(other.pos - p.pos)
        if d > far_d {
            far_d = d
            far = &other
        }
    }
    if far == nil {
        return .Bloom_Aura, false
    }
    for k in 0 ..< far.weapon_count {
        w := far.weapon_order[k]
        if far.weapons[w] > p.weapons[w] && (p.weapons[w] > 0 || p.weapon_count < MAX_WEAPON_SLOTS) {
            return w, true
        }
    }
    return .Bloom_Aura, false
}

apply_special :: proc(p: ^Player, s: Special) {
    p.specials += {s}
    switch s {
    case .Uncap_Bloom:
        run.bloom_bonus += 1
        level_up_bloom()
        chat_post(BLOOM_BRO, "UNCAPPED. i can feel it in my eyes :sunny:")
    case .Day_One_Patch:
        // Same total (plus two), shuffled between your weapons
        total := 2
        for k in 0 ..< p.weapon_count {
            total += p.weapons[p.weapon_order[k]]
            p.weapons[p.weapon_order[k]] = 1
        }
        total -= p.weapon_count
        for total > 0 {
            w := p.weapon_order[rng_int(&run.rng, p.weapon_count)]
            if p.weapons[w] < MAX_LEVEL {
                p.weapons[w] += 1
                total -= 1
            } else {
                // Is everything full?
                full := true
                for k in 0 ..< p.weapon_count {
                    if p.weapons[p.weapon_order[k]] < MAX_LEVEL {
                        full = false
                    }
                }
                if full {
                    break
                }
            }
        }
        chat_post(PAM, "patch 1.0.5: rebalanced everything. you're welcome :scroll:")
    case .Pre_Order_Bonus:
        spawn_pickup(.GPU_Drop, p.pos + {50, 0})
        p.short_picks = 2
        chat_post(HAYDEN, "PRE-ORDERED. DAY ONE. NO REGRETS :train:")
    case .Early_Access:
        options: [len(Weapon)]Weapon
        n := 0
        for w in Weapon {
            if p.weapons[w] == 0 {
                options[n] = w
                n += 1
            }
        }
        if n > 0 {
            w := options[rng_int(&run.rng, n)]
            for _ in 0 ..< 3 {
                give_weapon(p, w)
            }
            p.early = w
        }
        chat_post(LENNY, "early access build. it crashes a bit. it's fine")
    case .Season_Pass:
        p.season_timer = 0
        chat_post(HAYDEN, "SEASON PASS ACQUIRED. 100 TIERS OF HYPE :train:")
    case .Performance_Mode:
        run.perf_mode = true
        chat_post(FRAN, "performance mode. FINALLY. bloom: low. frames: many")
    case .Screen_Share:
        chat_post(BLOOM_BRO, "sharing my screen. and my glow :sunny:")
    case .Party_Chat:
        chat_post(HAYDEN, "PARTY CHAT IS LIVE :fire:")
    case .Revive_Token:
        chat_post(MORGAN, "revive tokens issued. please use them responsibly")
    case .Crossplay:
        if w, ok := crossplay_weapon(p); ok {
            give_weapon(p, w)
        }
        chat_post(ANDY, "well, actually, crossplay was always possible")
    }
}

choice_owned :: proc(p: ^Player, c: Choice) -> bool {
    switch c.kind {
    case .Weapon:
        return p.weapons[c.weapon] > 0
    case .Passive:
        return p.passives[c.passive] > 0
    case .Heal, .Bloom, .Special:
    }
    return false
}

apply_choice :: proc(p: ^Player, c: Choice) {
    switch c.kind {
    case .Weapon:
        give_weapon(p, c.weapon)
    case .Passive:
        give_passive(p, c.passive)
    case .Heal:
        p.hp = p.max_hp
    case .Bloom:
        run.score += 1000 * f64(score_multiplier())
    case .Special:
        apply_special(p, c.special)
    }
    // Shader Precompile: a burst of speed after every pick
    if p.passives[.Shader_Precompile] > 0 {
        p.precompile = 10
    }
}

choice_title :: proc(c: Choice) -> string {
    switch c.kind {
    case .Weapon:
        return WEAPON_INFO[c.weapon].name
    case .Passive:
        return PASSIVE_INFO[c.passive].name
    case .Heal:
        return "Clear Shader Cache"
    case .Bloom:
        return "Bloom Bro's Blessing"
    case .Special:
        return SPECIAL_INFO[c.special].name
    }
    return ""
}

choice_description :: proc(c: Choice) -> string {
    switch c.kind {
    case .Weapon:
        return WEAPON_INFO[c.weapon].description
    case .Passive:
        return PASSIVE_INFO[c.passive].description
    case .Heal:
        return "Restores all your health. Stutters for a second, then smooth."
    case .Bloom:
        return "+1,000 score (times your bloom multiplier)."
    case .Special:
        return SPECIAL_INFO[c.special].description
    }
    return ""
}

// "Low -> Medium"
choice_change :: proc(p: ^Player, c: Choice, buf: []u8) -> string {
    from, to: int
    max_name := ""
    switch c.kind {
    case .Weapon:
        from = p.weapons[c.weapon]
    case .Passive:
        from = p.passives[c.passive]
        max_name = PASSIVE_INFO[c.passive].max_name
    case .Heal, .Bloom:
        return "Apply"
    case .Special:
        info := SPECIAL_INFO[c.special]
        return info.cursed ? "Cursed" : "Co-op"
    }
    to = from + 1
    to_name := QUALITY_NAMES[to]
    if to == MAX_LEVEL && max_name != "" {
        to_name = max_name
    }
    if from == 0 {
        return fmt.bprintf(buf, "Off  >  %s  (new)", to_name)
    }
    return fmt.bprintf(buf, "%s  >  %s", QUALITY_NAMES[from], to_name)
}

choice_colour :: proc(c: Choice) -> Colour {
    switch c.kind {
    case .Weapon:
        return WEAPON_INFO[c.weapon].colour
    case .Passive:
        return COL_LINK
    case .Heal:
        return COL_GOOD
    case .Bloom:
        return COL_SUN
    case .Special:
        return SPECIAL_INFO[c.special].cursed ? COL_BAD : Colour{110, 200, 255, 255}
    }
    return COL_TEXT
}

// -----------------------------------------------------------------------------
// The screen
// -----------------------------------------------------------------------------

// Offline: the game is paused on the Level_Up screen
draw_level_up_screen :: proc() {
    p := &run.players[run.choosing]
    pick, reroll := draw_level_up(p, run.choosing, 150)
    if pick >= 0 {
        pick_choice(pick)
    } else if reroll {
        p.rerolls -= 1
        unlock(.Reset_To_Defaults)
        roll_choices(p, false)
        g.menu_index = 0
    }
}

// The menu for one player. Returns the choice picked (or -1), or a reroll.
draw_level_up :: proc(p: ^Player, index: int, dim: u8) -> (pick: int, reroll: bool) {
    pick = -1
    dim_screen(dim)

    w: f32 = 640
    rows := p.choice_count
    h := 150 + f32(rows) * 86 + 70
    x := (f32(VIRTUAL_W) - w) * 0.5
    y := (f32(VIRTUAL_H) - h) * 0.5
    panel({x, y, w, h})

    // Title bar like an options menu
    slate.draw_rectangle_rounded({x, y, w, 46}, 0.2, 8, {44, 49, 56, 255})
    draw_label(font_black, "GRAPHICS SETTINGS", {x + 20, y + 12}, 20, COL_TEXT)
    buf: [64]u8
    text_right(font_bold, fmt.bprintf(buf[:], "Level %d", run.level), {x + w - 20, y + 14}, 17, COL_SUN)

    sub: [128]u8
    who := active_players() > 1 ? PLAYER_NAMES[index] : "Bloom Bro"
    draw_label(font_regular, fmt.bprintf(sub[:], "%s, pick a setting to turn up. Bloom is now %s (x%.2f score).", who, bloom_name(run.bloom), bloom_level_at(run.bloom).multiplier), {x + 20, y + 60}, 15, COL_DIM, w - 40)

    // Tabs, purely decorative
    tabs := [?]string{"Display", "Graphics", "Post-Processing", "Bloom (locked on)"}
    tx := x + 20
    for tab, i in tabs {
        tw, _ := slate.measure_text(font_bold, tab, 14)
        colour := i == 1 ? COL_SUN : COL_DIM
        draw_label(font_bold, tab, {tx, y + 92}, 14, colour)
        if i == 1 {
            slate.draw_rectangle({tx, y + 110, tw, 2}, COL_SUN)
        }
        tx += tw + 24
    }

    menu_begin(rows + 1)
    for i in 0 ..< rows {
        c := p.choices[i]
        r := Rectangle{x + 20, y + 126 + f32(i) * 86, w - 40, 76}
        hovered := point_in_rect(g.mouse, r)
        if hovered && g.mouse_moved {
            g.menu_index = i
        }
        focused := g.menu_index == i
        slate.draw_rectangle_rounded(r, 0.2, 10, focused ? Colour{58, 64, 74, 255} : Colour{44, 49, 56, 255})
        if focused {
            slate.draw_rectangle_rounded_outline(r, 0.2, 10, 2, COL_SUN)
        }
        colour := choice_colour(c)
        slate.draw_rectangle_rounded({r.x + 12, r.y + 14, 8, r.height - 28}, 0.5, 6, colour)
        draw_label(font_black, choice_title(c), {r.x + 32, r.y + 10}, 19, COL_TEXT)
        if c.kind == .Special {
            tw, _ := slate.measure_text(font_black, choice_title(c), 19)
            info := SPECIAL_INFO[c.special]
            tag := info.cursed ? "CURSED" : "CO-OP"
            tag_colour := info.cursed ? COL_BAD : Colour{110, 200, 255, 255}
            slate.draw_rectangle_rounded({r.x + 42 + tw, r.y + 12, 58, 18}, 0.4, 6, fade(tag_colour, 0.25))
            text_centred(font_black, tag, {r.x + 71 + tw, r.y + 14}, 11, tag_colour)
        }
        if c.kind == .Weapon && p.weapons[c.weapon] == MAX_LEVEL - 1 && WEAPON_INFO[c.weapon].evolves {
            hint: [96]u8
            draw_label(font_bold, fmt.bprintf(hint[:], "max with %s + a GPU drop = evolution", PASSIVE_INFO[WEAPON_INFO[c.weapon].partner].name), {r.x + 32, r.y + 54}, 12, COL_WARN)
        }
        draw_label(font_regular, choice_description(c), {r.x + 32, r.y + 34}, 14, COL_DIM, r.width - 240)
        change: [64]u8
        text_right(font_bold, choice_change(p, c, change[:]), {r.x + r.width - 16, r.y + 28}, 16, colour)

        if (hovered && mouse_clicked()) || (focused && g.nav.confirm && !ui_consumed) {
            ui_consume()
            audio_play(.Click)
            pick = i
            return
        }
    }

    // Reroll, dressed up as the classic button
    reroll_label: [48]u8
    label := p.rerolls > 0 ? fmt.bprintf(reroll_label[:], "Reset to defaults (%d left)", p.rerolls) : "Reset to defaults (none left)"
    if menu_button({x + w * 0.5 - 150, y + h - 58, 300, 40}, label, rows) && p.rerolls > 0 {
        reroll = true
    }
    if is_online() {
        draw_label(font_regular, "the game keeps going while you pick", {x + 20, y + h - 14}, 12, COL_DIM)
    }
    return
}

pick_choice :: proc(i: int) {
    p := &run.players[run.choosing]
    apply_choice(p, p.choices[i])
    run.pending_levels -= 1
    if run.pending_levels > 0 {
        begin_level_up()
    } else {
        set_screen(.Playing)
    }
}
