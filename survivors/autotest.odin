package bloomsurvivors

import "core:fmt"
import "core:math"

import slate "../slate/src"

// =============================================================================
// -define:BS_AUTOTEST=true plays a whole run by itself at 4x speed: it circles,
// takes the first upgrade on offer and logs performance and progress. Used to
// check frame rate with a full crowd, every weapon firing and each boss.
// =============================================================================

BS_AUTOTEST :: #config(BS_AUTOTEST, false)
BS_AUTOTEST_SPEED :: #config(BS_AUTOTEST_SPEED, 4)
BS_AUTOTEST_MORTAL :: #config(BS_AUTOTEST_MORTAL, false)
// Dev: start every run with every weapon and evolution, to see them all at once
BS_SHOWCASE :: #config(BS_SHOWCASE, false)

autotest_next_log: f32
autotest_worst_fps: int = 1000
autotest_done: bool

autotest_enabled :: proc() -> bool {
    return BS_AUTOTEST
}

autotest_speed :: proc() -> f32 {
    return BS_AUTOTEST ? f32(BS_AUTOTEST_SPEED) : 1
}

autotest_init :: proc() {
    when BS_AUTOTEST {
        save.asked_effects = true
        set_screen(.Title)
        fmt.println("[autotest] starting")
    }
}

// Plays like a cautious human: back off when crowded, grab nearby lumens,
// otherwise drift towards the nearest enemy so the weapons have something to hit
autotest_move :: proc(p: ^Player) -> Vector2 {
    if t := nearest_enemy(p.pos, 70); t >= 0 {
        away := normalise(p.pos - run.enemies[t].pos)
        return normalise(away + from_angle(run.time * 0.7) * 0.6)
    }
    best := -1
    best_d: f32 = 300 * 300
    for gem, i in run.gems {
        if gem.alive {
            d := length_sq(gem.pos - p.pos)
            if d < best_d {
                best_d = d
                best = i
            }
        }
    }
    if best >= 0 {
        return normalise(run.gems[best].pos - p.pos)
    }
    if t := nearest_enemy(p.pos, 600); t >= 0 {
        return normalise(run.enemies[t].pos - p.pos) * 0.5
    }
    return from_angle(run.time * 0.3) * 0.5
}

autotest_step :: proc() {
    when BS_AUTOTEST {
        #partial switch g.screen {
        case .Title:
            run_start()
            autotest_next_log = 0
        case .Level_Up:
            // Prefer things we don't have yet, so every weapon gets exercised
            // Prefer cursed cards, then new weapons, then new passives, so
            // everything gets exercised
            pick := 0
            p := &run.players[run.choosing]
            best := -1
            for i in 0 ..< p.choice_count {
                c := p.choices[i]
                score := 0
                switch {
                case c.kind == .Special:
                    score = 3
                case c.kind == .Weapon && !choice_owned(p, c):
                    score = 2
                case c.kind == .Passive && !choice_owned(p, c):
                    score = 1
                }
                if score > best {
                    best = score
                    pick = i
                }
            }
            c := p.choices[pick]
            #partial switch c.kind {
            case .Special:
                fmt.printf("[autotest] picked special %v\n", c.special)
            case .Weapon:
                fmt.printf("[autotest] picked weapon %v\n", c.weapon)
            case .Passive:
                fmt.printf("[autotest] picked passive %v\n", c.passive)
            }
            pick_choice(pick)
        case .Results:
            if !autotest_done {
                autotest_done = true
                fmt.printf("[autotest] finished: won=%v time=%.0f level=%d kills=%d score=%d bosses=%d worst_fps=%d\n", run.won, run.time, run.level, run.kills, int(run.score), run.bosses_beaten, autotest_worst_fps)
                when ODIN_OS != .JS {
                    slate.set_window_should_close(true)
                }
            }
        case .Playing:
            fps := slate.get_fps()
            if run.time > 5 && fps > 0 {
                autotest_worst_fps = min(autotest_worst_fps, fps)
            }
            if run.time >= autotest_next_log {
                autotest_next_log += 30
                projectiles := 0
                for pr in run.projectiles {
                    if pr.alive {
                        projectiles += 1
                    }
                }
                p := &run.players[0]
                weapons := 0
                for w in Weapon {
                    if p.weapons[w] > 0 {
                        weapons += 1
                    }
                }
                fmt.printf("[autotest] t=%.0f fps=%d enemies=%d projectiles=%d gems=%d level=%d bloom=%.2f weapons=%d hp=%.0f kills=%d\n", run.time, fps, run.enemy_count, projectiles, run.gem_count, run.level, run.bloom, weapons, p.hp, run.kills)
            }
            // Keep the bot alive so a full run gets tested
            for &pl in run.players {
                if BS_AUTOTEST_MORTAL {
                    break
                }
                if pl.active {
                    pl.hp = max(pl.hp, pl.max_hp * 0.5)
                }
            }
        }
    }
}

showcase_loadout :: proc(p: ^Player) {
    when BS_SHOWCASE {
        for w in Weapon {
            p.weapons[w] = MAX_LEVEL
            p.evolved[w] = WEAPON_INFO[w].evolves
        }
        p.weapon_count = 0
        p.passives[.Draw_Calls] = 3
        p.passives[.Field_Of_View] = 3
    }
}
