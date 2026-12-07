package bloomsurvivors

import "core:fmt"
import "core:math"

import slate "../slate/src"
import "vendor:raylib/rlgl"

// =============================================================================
// Drawing the arena (world space -> 1280x720 layout space) and the HUD
// =============================================================================

to_screen :: proc(world: Vector2) -> Vector2 {
    return world - view_cam + SCREEN_CENTRE
}

on_screen :: proc(world: Vector2, margin: f32) -> bool {
    // Zoomed out (Field of View), more of the world fits on screen
    d := world - view_cam
    hw := f32(VIRTUAL_W) * 0.5 / view_zoom + margin
    hh := f32(VIRTUAL_H) * 0.5 / view_zoom + margin
    return abs(d.x) < hw && abs(d.y) < hh
}

// Field of View: each level zooms out 6%
world_zoom_for :: proc(fov: int) -> f32 {
    return 1 / (1 + 0.06 * f32(fov))
}

widest_fov :: proc() -> int {
    best := 0
    for p in run.players {
        if p.active {
            best = max(best, p.passives[.Field_Of_View])
        }
    }
    return best
}

view_zoom: f32 = 1

update_view_zoom :: proc(dt: f32) {
    fov := widest_fov()
    if is_online() {
        fov = run.players[net.slot].passives[.Field_Of_View]
    }
    target := world_zoom_for(fov)
    view_zoom += (target - view_zoom) * min(dt * 2, 1)
}

draw_world :: proc() {
    // Everything in the world is drawn around the screen centre, scaled by the zoom
    rlgl.DrawRenderBatchActive()
    rlgl.PushMatrix()
    rlgl.Translatef(SCREEN_CENTRE.x, SCREEN_CENTRE.y, 0)
    rlgl.Scalef(view_zoom, view_zoom, 1)
    rlgl.Translatef(-SCREEN_CENTRE.x, -SCREEN_CENTRE.y, 0)
    draw_world_scaled()
    rlgl.DrawRenderBatchActive()
    rlgl.PopMatrix()
}

draw_world_scaled :: proc() {
    draw_floor()

    // Lumens
    for gem in run.gems {
        if !gem.alive || !on_screen(gem.pos, 20) {
            continue
        }
        s := to_screen(gem.pos)
        size: f32 = gem.value >= 20 ? 9 : (gem.value >= 3 ? 7 : 5)
        colour := gem.value >= 20 ? Colour{255, 255, 255, 255} : (gem.value >= 3 ? Colour{255, 200, 110, 255} : COL_SUN)
        slate.draw_polygon_regular(s, 4, size, 45 + run.time * 90, colour)
    }

    // Pickups bob gently
    for item in run.pickups {
        if !item.alive || !on_screen(item.pos, 40) {
            continue
        }
        s := to_screen(item.pos) + {0, math.sin(item.t * 3) * 4}
        names := [Pickup_Kind]string{.Energy_Drink = "cup_with_straw", .Magnet = "magnet", .Sunglasses = "sunglasses", .GPU_Drop = "gift"}
        slate.draw_circle_gradient(s, 26, {255, 240, 200, 70}, {255, 240, 200, 0})
        draw_emoji(names[item.kind], s, item.kind == .GPU_Drop ? 38 : 30)
    }

    // Motion blur smears
    for t in run.trail {
        if !t.alive {
            continue
        }
        k := t.life / t.max
        colour := t.hue > 0 ? CHROMATIC_COLOURS[(t.hue - 1) % 3] : Colour{180, 160, 255, 255}
        slate.draw_circle(to_screen(t.pos), 14 * (0.6 + 0.4 * k), fade(colour, 0.45 * k))
    }

    // Auras under everything else
    for &p in run.players {
        if !p.active || p.down {
            continue
        }
        s := to_screen(p.pos)
        if p.weapons[.Bloom_Aura] > 0 {
            r := aura_radius(&p)
            inner := p.evolved[.Bloom_Aura] ? Colour{255, 250, 225, 120} : Colour{255, 230, 150, 70}
            slate.draw_circle_gradient(s, r, inner, {255, 210, 120, 0})
            slate.draw_circle_outline(s, r, 1.5, {255, 226, 140, 60})
            if mate := share_target(&p); mate != nil {
                ms := to_screen(mate.pos)
                slate.draw_circle_gradient(ms, r * 0.6, fade(inner, 0.7), {255, 210, 120, 0})
            }
        }
        if p.weapons[.Depth_Of_Field] > 0 {
            // The focus ring, with a soft haze just outside it
            f := focus_radius(&p)
            haze := p.evolved[.Depth_Of_Field] ? Colour{200, 220, 255, 40} : Colour{170, 200, 240, 26}
            slate.draw_ring(s, f, f + 60, 0, 360, 48, haze)
            slate.draw_circle_outline(s, f, 1.5, {170, 200, 240, 90})
        }
        if p.weapons[.Volumetric_Fog] > 0 && p.fog != {} {
            fs := to_screen(p.fog)
            r := fog_radius(&p)
            slate.draw_circle_gradient(fs, r, {200, 205, 220, 70}, {200, 205, 220, 0})
            for k in 0 ..< 5 {
                angle := p.spin * 0.3 + f32(k) * 1.26
                slate.draw_circle_gradient(fs + from_angle(angle) * r * 0.45, r * 0.5, {210, 215, 228, 40}, {210, 215, 228, 0})
            }
        }
        if p.weapons[.God_Rays] > 0 {
            level := weapon_level(&p, .God_Rays)
            count := god_ray_count(level)
            length := god_ray_length(&p)
            for k in 0 ..< count {
                angle := p.spin * 1.4 + f32(k) / f32(count) * math.TAU
                slate.draw_rectangle_rotated({s.x, s.y, length, 22}, {0, 11}, angle * math.DEG_PER_RAD, {255, 244, 200, 70})
                slate.draw_rectangle_rotated({s.x, s.y, length, 8}, {0, 4}, angle * math.DEG_PER_RAD, {255, 250, 230, 170})
            }
        }
    }

    draw_enemies()
    draw_players()

    // Hype trains and mirror copies ride above the crowd
    for &p in run.players {
        if !p.active || p.down {
            continue
        }
        if level := p.weapons[.Hype_Train]; level > 0 {
            for k := train_cars(level) - 1; k >= 0; k -= 1 {
                at := to_screen(train_car_position(&p, k))
                if k == 0 {
                    slate.draw_circle_gradient(at, 30, {187, 143, 206, 110}, {187, 143, 206, 0})
                    draw_emoji("train", at, 34)
                } else {
                    slate.draw_rectangle_rounded({at.x - 13, at.y - 10, 26, 20}, 0.3, 6, {187, 143, 206, 230})
                    slate.draw_rectangle({at.x - 8, at.y - 6, 16, 6}, {240, 230, 250, 200})
                }
            }
        }
        if p.weapons[.Reflections] > 0 {
            m := to_screen(mirror_position(&p))
            colour := PLAYER_COLOURS[player_index(&p)]
            slate.draw_rectangle_rounded({m.x - 14, m.y - 14, 28, 28}, 0.35, 8, fade(colour, 0.35))
            slate.draw_rectangle_rounded_outline({m.x - 14, m.y - 14, 28, 28}, 0.35, 8, 1.5, {170, 230, 255, 180})
            text_centred(font_black, "BB", m + {0, -6}, 12, {170, 230, 255, 200})
        }
    }

    // Projectiles
    for pr in run.projectiles {
        if !pr.alive || !on_screen(pr.pos, 60) {
            continue
        }
        s := to_screen(pr.pos)
        switch pr.kind {
        case .Flare:
            slate.draw_circle_gradient(s, pr.radius * 2.2, {160, 220, 255, 140}, {160, 220, 255, 0})
            slate.draw_polygon_regular(s, 6, pr.radius, pr.spin * 30, {220, 240, 255, 255})
        case .Grain:
            k := 1 - clamp(pr.life / 0.45, 0, 1)
            slate.draw_circle_outline(s, pr.radius * (0.4 + 0.6 * k), 2, {255, 235, 200, u8(120 + 100 * k)})
            slate.draw_circle(s, 3, {255, 240, 220, 255})
        case .Shard:
            size := pr.radius
            slate.draw_circle_gradient(s, size * 2, {120, 220, 170, 90}, {120, 220, 170, 0})
            slate.draw_polygon_regular(s, 3, size, pr.spin * 40, {170, 250, 210, 255})
        case .Halo:
            fade_in := clamp(pr.life * 2, 0, 1) * clamp((3 - pr.life) * 3, 0, 1)
            slate.draw_circle_gradient(s, pr.radius, fade({20, 14, 34, 255}, 0.75 * fade_in), {20, 14, 34, 0})
            slate.draw_circle_outline(s, pr.radius, 1.5, fade({150, 130, 190, 255}, 0.5 * fade_in))
        case .Static:
            alpha := clamp(pr.life * 2, 0, 1)
            slate.draw_circle(s, pr.radius, fade({200, 200, 210, 255}, 0.12 * alpha))
            // Slowly turning specks (calm, never a flicker)
            for k in 0 ..< 14 {
                angle := f32(k) * 2.4 + pr.spin * 0.05
                d := pr.radius * (0.2 + 0.75 * f32((k * 7) % 10) / 10)
                slate.draw_rectangle({s.x + math.cos(angle) * d, s.y + math.sin(angle) * d, 3, 3}, fade({230, 230, 235, 255}, 0.6 * alpha))
            }
        case .Leak:
            slate.draw_circle_gradient(s, pr.radius * 1.6, {236, 112, 99, 70}, {236, 112, 99, 0})
            draw_emoji("newspaper", s, pr.radius * 1.6)
        case .Letter:
            slate.draw_rectangle_rotated({s.x, s.y, 20, 14}, {10, 7}, pr.spin * 20, {235, 235, 240, 255})
            slate.draw_line(s + {-8, -5}, s + {0, 1}, 1.5, {120, 60, 60, 255})
            slate.draw_line(s + {8, -5}, s + {0, 1}, 1.5, {120, 60, 60, 255})
        }
    }

    // Effects
    for fx in run.fx {
        if !fx.alive {
            continue
        }
        k := fx.t / fx.life
        switch fx.kind {
        case .Ring:
            slate.draw_circle_outline(to_screen(fx.a), fx.radius * ease_out(k), 4, fade(fx.colour, 1 - k))
        case .Beam:
            a, b := to_screen(fx.a), to_screen(fx.b)
            slate.draw_line(a, b, fx.radius * 3, fade(fx.colour, (1 - k) * 0.35))
            slate.draw_line(a, b, fx.radius, fade({235, 255, 245, 255}, 1 - k))
        case .Burst:
            slate.draw_circle(to_screen(fx.a), fx.radius * (0.5 + 0.5 * ease_out(k)), fade(fx.colour, (1 - k) * 0.5))
        case .Spark:
            slate.draw_circle(to_screen(fx.a), 3, fade(fx.colour, 1 - k))
        case .Warning:
            slate.draw_line(to_screen(fx.a), to_screen(fx.b), fx.radius, fade(fx.colour, 0.5 + 0.3 * math.sin(k * math.PI)))
        }
    }

    // Damage numbers
    for n in run.numbers {
        if !n.alive || !on_screen(n.pos, 30) {
            continue
        }
        buf: [16]u8
        text := fmt.bprintf(buf[:], "%d", n.value)
        alpha := 1 - clamp((n.t - 0.4) / 0.3, 0, 1)
        size: f32 = n.crit ? 18 : 13
        colour := n.crit ? Colour{255, 210, 90, 255} : Colour{240, 240, 245, 255}
        s := to_screen(n.pos)
        text_centred(font_black, text, s + {1, 1}, size, fade({0, 0, 0, 255}, alpha * 0.6))
        text_centred(font_black, text, s, size, fade(colour, alpha))
    }

    // The Eclipse swallows the light: darkness everywhere except around players.
    // Your bloom pushes it back.
    if run.eclipse > 0 {
        dark := u8(clamp(run.eclipse * 200, 0, 200))
        for &p in run.players {
            if !p.active || p.down {
                continue
            }
            light := 220 + bloom_effective() * 40
            slate.draw_circle_gradient(to_screen(p.pos), light * 1.6, {8, 6, 16, 0}, {8, 6, 16, dark})
        }
        slate.draw_ring(SCREEN_CENTRE, 360 + bloom_effective() * 64, 1200, 0, 360, 48, {8, 6, 16, dark})
    }
}

draw_floor :: proc() {
    // The area the (possibly zoomed-out) view covers, in layout space
    hw := f32(VIRTUAL_W) * 0.5 / view_zoom
    hh := f32(VIRTUAL_H) * 0.5 / view_zoom
    left := SCREEN_CENTRE.x - hw
    top := SCREEN_CENTRE.y - hh
    slate.draw_rectangle(Rectangle{left, top, hw * 2, hh * 2}, COL_FLOOR)
    tile: f32 = 96
    world_left := view_cam.x - hw
    world_top := view_cam.y - hh
    ox := left - math.mod(world_left, tile)
    oy := top - math.mod(world_top, tile)
    if ox > left {ox -= tile}
    if oy > top {oy -= tile}
    for x := ox; x < left + hw * 2; x += tile {
        slate.draw_rectangle(Rectangle{x, top, 1, hh * 2}, COL_FLOOR_LINE)
    }
    for y := oy; y < top + hh * 2; y += tile {
        slate.draw_rectangle(Rectangle{left, y, hw * 2, 1}, COL_FLOOR_LINE)
    }
    // Scattered "dead pixels" so movement reads on an empty floor
    base_x := int(math.floor(world_left / tile))
    base_y := int(math.floor(world_top / tile))
    tiles_x := int(hw * 2 / tile) + 2
    tiles_y := int(hh * 2 / tile) + 2
    for ty in base_y - 1 ..= base_y + tiles_y {
        for tx in base_x - 1 ..= base_x + tiles_x {
            h := u32(tx * 73856093) ~ u32(ty * 19349663)
            h = h * 2654435761
            if h % 7 != 0 {
                continue
            }
            wp := Vector2{f32(tx) * tile + f32(h >> 8 % 80) + 8, f32(ty) * tile + f32(h >> 16 % 80) + 8}
            slate.draw_rectangle(Rectangle{to_screen(wp).x, to_screen(wp).y, 3, 3}, {38, 43, 50, 255})
        }
    }
}

draw_enemies :: proc() {
    lurker_alpha := clamp(1 - (run.bloom_shown - 3) / 4, 0.18, 1)
    for &e in run.enemies {
        if !e.alive || !on_screen(e.pos, e.radius * 3) {
            continue
        }
        s := to_screen(e.pos)
        info := ENEMY_INFO[e.kind]
        pop: f32 = 1 + (e.flash > 0 ? 0.15 : 0)
        if e.tilt > 0 {
            pop *= 0.72 // Tilt-Shift miniatures
        }
        r := e.radius * pop
        if e.slow > 0 && !save.reduced_effects {
            // Out of focus: a soft double image
            slate.draw_circle(s + {3, 2}, r * 1.1, {170, 200, 240, 40})
        }

        if e.elite {
            slate.draw_circle_gradient(s, r * 2, {255, 200, 90, 90}, {255, 200, 90, 0})
            slate.draw_circle_outline(s, r + 4, 2, COL_WARN)
        }

        switch e.kind {
        case .Shadow:
            slate.draw_circle(s, r, info.colour)
            slate.draw_circle_outline(s, r, 1.5, {74, 58, 104, 255})
            look := normalise(to_screen(nearest_player_pos(e.pos)) - s) * 3
            slate.draw_circle(s + {-4, -2} + look, 2.2, {230, 220, 255, 255})
            slate.draw_circle(s + {4, -2} + look, 2.2, {230, 220, 255, 255})
        case .Perf_Mode:
            // A settings toggle stuck on "Performance"
            slate.draw_rectangle_rounded({s.x - r * 1.4, s.y - r * 0.7, r * 2.8, r * 1.4}, 1, 8, {40, 90, 60, 255})
            slate.draw_circle(s + {r * 0.7, 0}, r * 0.6, COL_GOOD)
        case .Boss_Fran, .Boss_Pam:
            member := e.kind == .Boss_Fran ? FRAN : PAM
            slate.draw_circle_gradient(s, r * 1.6, fade(info.colour, 0.35), fade(info.colour, 0))
            slate.draw_rectangle_rounded({s.x - r, s.y - r, r * 2, r * 2}, 0.35, 10, info.colour)
            text_centred(font_black, CAST[member].initials, s + {0, -r * 0.42}, r * 0.8, {20, 22, 26, 255})
            draw_emoji(e.kind == .Boss_Fran ? "snail" : "scroll", s + {r * 0.9, -r * 0.9}, r * 0.9)
            if e.kind == .Boss_Fran && e.phase == 2 {
                slate.draw_circle_outline(s, r + 8, 3, {200, 255, 210, 200})
            }
        case .Boss_Eclipse:
            slate.draw_circle_gradient(s, r * 2.2, {120, 90, 200, 90}, {60, 40, 120, 0})
            slate.draw_circle(s, r, {14, 10, 24, 255})
            slate.draw_circle_outline(s, r, 3, {170, 140, 255, 255})
            draw_emoji("new_moon", s, r * 1.3)
        case .Potato, .Fran30, .Lurker, .Patch_Scroll, .Legal:
            tint := Colour{255, 255, 255, 255}
            if e.kind == .Lurker {
                tint.a = u8(255 * lurker_alpha)
            }
            draw_emoji(info.emoji, s, r * 2.3, tint)
            if e.kind == .Fran30 {
                draw_label(font_black, "30", s + {r * 0.4, -r * 1.3}, 11, COL_GOOD)
            }
        }

        // Hit feedback: a soft glow (not a white strobe)
        if e.flash > 0 && !save.reduced_effects {
            slate.draw_circle(s, r, {255, 255, 255, 60})
        }
        if e.freeze > 0 {
            slate.draw_circle_outline(s, r + 3, 2, {150, 210, 255, 200})
        }
        if e.confuse > 0 {
            text_centred(font_black, "?", s + {r * 0.8, -r * 1.6}, 14, {220, 225, 235, 220})
        }
        if e.shred > 0 {
            slate.draw_rectangle({s.x - r, s.y + r + 3, r * 2 * f32(e.shred) / 10, 3}, {200, 230, 255, 200})
        }
    }
}

nearest_player_pos :: proc(from: Vector2) -> Vector2 {
    p := nearest_player(from)
    return p == nil ? from : p.pos
}

draw_players :: proc() {
    for &p, i in run.players {
        if !p.active {
            continue
        }
        s := to_screen(p.pos)
        colour := PLAYER_COLOURS[i]
        if p.down {
            slate.draw_circle_outline(s, 18, 2, fade(colour, 0.5))
            buf: [16]u8
            text_centred(font_bold, fmt.bprintf(buf[:], "away %d", int(p.down_timer) + 1), s + {0, -8}, 13, COL_DIM)
            continue
        }

        // Chromatic aberration copies
        if p.weapons[.Chromatic] > 0 {
            count := orbital_count(weapon_level(&p, .Chromatic))
            for k in 0 ..< count {
                at := to_screen(orbital_position(&p, k, count))
                c := CHROMATIC_COLOURS[k]
                slate.draw_circle_gradient(at, 26, fade(c, 0.5), fade(c, 0))
                slate.draw_rectangle_rounded({at.x - 12, at.y - 12, 24, 24}, 0.35, 8, fade(c, 0.85))
            }
        }

        // Blink while invulnerable, at a calm 4Hz, and not at all with reduced effects
        visible := p.iframes <= 0 || save.reduced_effects || math.mod(p.iframes, 0.25) > 0.1
        if is_hidden(&p) {
            colour = fade(colour, 0.35) // Lurker Mode
        }
        if visible {
            slate.draw_circle_gradient(s, 34, fade(colour, 0.35), fade(colour, 0))
            slate.draw_rectangle_rounded({s.x - 15, s.y - 15, 30, 30}, 0.35, 8, colour)
            text_centred(font_black, "BB", s + {0, -6}, 12, {20, 22, 26, 255})
            draw_emoji("sunglasses", s + {0, -21}, 20)
            if p.hurt_flash > 0 {
                slate.draw_rectangle_rounded({s.x - 15, s.y - 15, 30, 30}, 0.35, 8, {255, 80, 80, u8(p.hurt_flash / 0.35 * 120)})
            }
        }

        // Health bar under the player
        bar := Rectangle{s.x - 20, s.y + 22, 40, 5}
        slate.draw_rectangle(bar, {20, 20, 24, 220})
        slate.draw_rectangle(Rectangle{bar.x, bar.y, bar.width * clamp(p.hp / p.max_hp, 0, 1), bar.height}, COL_BAD)
        if active_players() > 1 {
            text_centred(font_bold, i == 0 ? "P1" : (i == 1 ? "P2" : (i == 2 ? "P3" : "P4")), s + {0, 28}, 11, colour)
        }
        if is_online() && p.menu_open && i != net.slot {
            text_centred(font_bold, "picking a setting...", s + {0, -46}, 11, COL_DIM)
        }
    }
}

// -----------------------------------------------------------------------------
// HUD
// -----------------------------------------------------------------------------

draw_hud :: proc() {
    // XP bar across the top
    slate.draw_rectangle(Rectangle{0, 0, f32(VIRTUAL_W), 10}, {12, 14, 18, 230})
    fill := f32(VIRTUAL_W) * clamp(f32(run.xp) / f32(max(run.xp_next, 1)), 0, 1)
    slate.draw_rectangle(Rectangle{0, 0, fill, 10}, COL_SUN)

    buf: [64]u8
    draw_label(font_black, fmt.bprintf(buf[:], "LV %d", run.level), {14, 16}, 20, COL_SUN)

    clock: [16]u8
    remaining := max(RUN_LENGTH - run.time, 0)
    text_centred(font_black, format_clock(run.time, clock[:]), {SCREEN_CENTRE.x, 16}, 28, COL_TEXT)
    sub: [48]u8
    text_centred(font_regular, fmt.bprintf(sub[:], "Showcase Friday in %d:%02d", int(remaining) / 60, int(remaining) % 60), {SCREEN_CENTRE.x, 48}, 13, COL_DIM)

    score_buf: [48]u8
    text_right(font_black, fmt.bprintf(score_buf[:], "%d", int(run.score)), {f32(VIRTUAL_W) - 14, 16}, 22, COL_TEXT)
    kills: [48]u8
    text_right(font_regular, fmt.bprintf(kills[:], "%d defeated", run.kills), {f32(VIRTUAL_W) - 14, 42}, 13, COL_DIM)

    // Bloom meter: the whole point
    bloom: [64]u8
    level := bloom_level_at(bloom_effective())
    label := fmt.bprintf(bloom[:], "Bloom: %s  x%.2f", bloom_name(bloom_effective()), level.multiplier)
    text_right(font_bold, label, {f32(VIRTUAL_W) - 14, 60}, 14, COL_SUN)
    if run.sunglasses > 0 {
        text_right(font_bold, "sunglasses on (-3 bloom)", {f32(VIRTUAL_W) - 14, 78}, 12, COL_LINK)
    } else if run.patch > 0 {
        text_right(font_bold, "day-one patch: bloom -40%", {f32(VIRTUAL_W) - 14, 78}, 12, COL_LINK)
    } else if run.perf_mode {
        text_right(font_bold, "performance mode: bloom held at Low", {f32(VIRTUAL_W) - 14, 78}, 12, COL_GOOD)
    }

    // Loadout for each player
    y: f32 = 44
    for &p, i in run.players {
        if !p.active {
            continue
        }
        if active_players() > 1 {
            draw_label(font_bold, PLAYER_NAMES[i], {14, y}, 12, PLAYER_COLOURS[i])
            y += 16
        }
        for k in 0 ..< p.weapon_count {
            w := p.weapon_order[k]
            info := WEAPON_INFO[w]
            name := p.evolved[w] ? info.evolution : info.name
            line: [64]u8
            nerfed := p.nerf_timer > 0 && p.nerfed == w
            crashed := early_crashed(&p, w)
            colour := nerfed || crashed ? COL_BAD : info.colour
            note := nerfed ? " (nerfed)" : (crashed ? " (crashed)" : "")
            slate.draw_rectangle_rounded({14, y + 3, 6, 10}, 0.5, 4, colour)
            draw_label(font_bold, fmt.bprintf(line[:], "%s  %s%s", name, QUALITY_NAMES[p.weapons[w]], note), {26, y}, 12, fade(COL_TEXT, 0.85))
            y += 16
        }
        if p.passive_count > 0 {
            line: [128]u8
            n := 0
            for k in 0 ..< p.passive_count {
                s := p.passive_order[k]
                if k > 0 {
                    n += len(fmt.bprintf(line[n:], ", "))
                }
                n += len(fmt.bprintf(line[n:], "%s %d", PASSIVE_INFO[s].name, p.passives[s]))
            }
            draw_label(font_regular, string(line[:n]), {14, y}, 11, COL_DIM, 300)
            y += 30
        }
        y += 6
    }

    // Boss health
    if run.boss_index >= 0 && run.enemies[run.boss_index].alive {
        e := run.enemies[run.boss_index]
        info := ENEMY_INFO[e.kind]
        w: f32 = 520
        x := SCREEN_CENTRE.x - w * 0.5
        text_centred(font_black, info.name, {SCREEN_CENTRE.x, 70}, 16, info.colour)
        slate.draw_rectangle_rounded({x, 92, w, 12}, 0.5, 6, {20, 20, 24, 230})
        slate.draw_rectangle_rounded({x, 92, w * clamp(e.hp / e.max_hp, 0, 1), 12}, 0.5, 6, info.colour)
    }

    // Banner for big moments
    if run.banner.t < 4 && len(run.banner.title) > 0 {
        k := run.banner.t
        alpha := clamp(k * 3, 0, 1) * clamp((4 - k) * 2, 0, 1)
        slate.draw_rectangle(Rectangle{0, 180, f32(VIRTUAL_W), 84}, fade({10, 12, 16, 255}, 0.75 * alpha))
        text_centred(font_black, run.banner.title, {SCREEN_CENTRE.x, 192}, 30, fade(run.banner.colour, alpha))
        text_centred(font_regular, run.banner.text, {SCREEN_CENTRE.x, 230}, 16, fade(COL_TEXT, alpha))
    }

    // Drop-in hint while there are free seats and spare controllers
    if active_players() < MAX_PLAYERS {
        for pad in i32(1) ..< MAX_PLAYERS {
            if slate.is_gamepad_connected(pad) {
                text_right(font_regular, "Controller connected: press Start to drop in", {f32(VIRTUAL_W) - 14, f32(VIRTUAL_H) - 24}, 12, COL_DIM)
                break
            }
        }
    }
}
