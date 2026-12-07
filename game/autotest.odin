package bravofoxtrot

import "core:math"

// Dev-only: build with -define:BF_AUTOTEST=true to have the game play itself
// (auto-snips quotable messages and types keyword messages) for testing.
BF_AUTOTEST :: #config(BF_AUTOTEST, false)
// Dev-only: -define:BF_CANYON=true drops straight into Bravo Canyon a second into Monday.
BF_CANYON :: #config(BF_CANYON, false)

autotest_canyon_done: bool

autotest_typed: int

AUTOTEST_LINES := [?]string {
    "honestly halo was better with more bloom",
    "is GTA VI out yet? don't quote me on that",
    "the definitive edition is powered by slate",
    "you wouldn't download a car. also bmw heated seats",
    "nintendo, please, it's just a fan game. fair use! (it's a mario rom)",
}

autotest_step :: proc() {
    when BF_CANYON {
        if !autotest_canyon_done && g.day_time > 1 {
            autotest_canyon_done = true
            canyon_enter()
            return
        }
    }
    when BF_AUTOTEST {
        if g.snip.active {
            return
        }
        for &message in g.messages {
            if (message.kind == .DQMOT || message.kind == .Fan_Game) && message.state == .Live && message.timer < message.timer_max - 0.8 {
                r := message_quote_rect(&message)
                evaluate_snip({r.x - 2, r.y - 2, r.width + 4, r.height + 4})
                return
            }
        }
        if autotest_typed < len(AUTOTEST_LINES) && g.day_time > 8 + f32(autotest_typed) * 9 {
            text := AUTOTEST_LINES[autotest_typed]
            sent := post_message(AUTHOR_YOU, .Chat, text)
            handle_player_message(text, sent.id)
            autotest_typed += 1
        }
    }
}

// BF_CANYON: once a second, snap the aim onto the nearest drone and fire
autotest_canyon_step :: proc(dt: f32) {
    when BF_CANYON {
        @(static) cooldown: f32
        cooldown -= dt
        if cooldown > 0 {
            return
        }
        cooldown = 1
        best := -1
        best_d: f32 = 1e9
        for drone, index in canyon.drones {
            d := drone.pos - canyon.pos
            dist := d.x * d.x + d.y * d.y + d.z * d.z
            if drone.alive && dist < best_d {
                best, best_d = index, dist
            }
        }
        if best < 0 {
            return
        }
        d := canyon.drones[best].pos - canyon.pos
        canyon.yaw = math.atan2(d.x, -d.z)
        canyon.pitch = math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z))
        canyon_fire()
    }
}
