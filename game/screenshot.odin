package bravofoxtrot

import "core:fmt"
import "core:math/rand"
import "core:strings"

import slate "../slate/src"

MIN_SNIP_SIZE : f32 : 10.0

snip_rectangle :: proc() -> Rectangle {
    a := g.snip.start
    b := g.snip.current
    return Rectangle{min(a.x, b.x), min(a.y, b.y), abs(b.x - a.x), abs(b.y - a.y)}
}

rect_intersection_area :: proc(a, b: Rectangle) -> f32 {
    x0 := max(a.x, b.x)
    y0 := max(a.y, b.y)
    x1 := min(a.x + a.width, b.x + b.width)
    y1 := min(a.y + a.height, b.y + b.height)
    if x1 <= x0 || y1 <= y0 {
        return 0
    }
    return (x1 - x0) * (y1 - y0)
}

point_in_rect :: proc(p: Vector2, r: Rectangle) -> bool {
    return p.x >= r.x && p.y >= r.y && p.x <= r.x + r.width && p.y <= r.y + r.height
}

feed_rect :: proc() -> Rectangle {
    return Rectangle{FEED_X, FEED_Y, FEED_W, FEED_H}
}

// The quotable "body" of a message: avatar + name + text, without reactions.
message_quote_rect :: proc(message: ^Message) -> Rectangle {
    body_h := message.height - reactions_height(message) - 6
    return Rectangle{SIDEBAR_W + 16, message.y + 6, message_content_width(message) + (TEXT_X - SIDEBAR_W - 16) + 8, body_h}
}

update_snip :: proc(dt: f32) {
    if g.snip.fly_t > 0 {
        g.snip.fly_t = max(g.snip.fly_t - dt * 2.2, 0)
    }

    mouse := g.mouse
    if !g.snip.active {
        if slate.is_mouse_button_pressed(.LEFT) && canyon_portal_click() {
            return
        }
        if slate.is_mouse_button_pressed(.LEFT) && point_in_rect(mouse, feed_rect()) {
            g.snip.active = true
            g.snip.start = mouse
            g.snip.current = mouse
            slate.set_mouse_cursor(.CROSSHAIR)
        }
        return
    }

    g.snip.current = {clamp(mouse.x, 0, f32(VIRTUAL_W)), clamp(mouse.y, 0, f32(VIRTUAL_H))}

    if slate.is_mouse_button_released(.LEFT) {
        g.snip.active = false
        slate.set_mouse_cursor(.DEFAULT)
        selection := snip_rectangle()
        if selection.width < MIN_SNIP_SIZE || selection.height < MIN_SNIP_SIZE {
            // Not a drag, just a click: clicking a Halo message drops you into the canyon
            if halo_message_at(g.snip.start) {
                canyon_enter()
            }
            return
        }
        evaluate_snip(selection)
    }
}

set_verdict :: proc(text: string, colour: Colour, at: Vector2) {
    g.snip.verdict = text
    g.snip.verdict_colour = colour
    g.snip.verdict_t = 1.8
    g.snip.verdict_pos = at
}

evaluate_snip :: proc(selection: Rectangle) {
    g.snip.flash = 1
    audio_play(.Shutter)

    // Find the message that the selection overlaps most
    best: ^Message = nil
    best_overlap: f32 = 0
    for &message in g.messages {
        if message.y + message.height < FEED_Y || message.y > FEED_Y + FEED_H {
            continue
        }
        overlap := rect_intersection_area(selection, message_quote_rect(&message))
        if overlap > best_overlap {
            best_overlap = overlap
            best = &message
        }
    }

    verdict_pos := Vector2{selection.x + selection.width * 0.5, selection.y - 8}

    if best == nil {
        set_verdict("a screenshot of... nothing", COL_DIM, verdict_pos)
        return
    }

    // Any snip of a message lands on the clipboard; only real receipts earn the caption bonus
    clipboard_copy(best.author, message_body(best), best.minute, fmt.tprintf(":camera_flash: Screenshot %s at %s.png", DAY_SHORT[g.day], format_clock(best.minute)), false)

    target := message_quote_rect(best)
    target_area := target.width * target.height
    selection_area := selection.width * selection.height
    // A few pixels of tolerance so a "perfect" crop is humanly possible
    padded := Rectangle{target.x + 4, target.y + 4, target.width - 8, target.height - 8}
    coverage := rect_intersection_area(selection, padded) / (padded.width * padded.height)
    tightness := clamp(target_area / selection_area, 0, 1)
    sloppy := selection.x < SIDEBAR_W - 4 || selection.y < HEADER_H - 4

    switch best.kind {
    case .Receipt, .Called_It:
        if best.author == AUTHOR_YOU {
            set_verdict("screenshotting your own screenshot. bold", COL_WARN, verdict_pos)
            unlock(.Receiptception)
            return
        }
    case .Do_Quote:
        if coverage > 0.5 {
            set_verdict("Unsolicited. They WANTED that. -50", COL_BAD, verdict_pos)
            award_points(-50)
            g.combo = 0
            unlock(.Unsolicited)
            schedule(Pending_Event{at = 0.8, kind = .Reply, author = best.author, text = "finally, someone gets it. thank you"})
            schedule(Pending_Event{at = 1.6, kind = .Reply, author = pick_poster(best.author), text = "nobody asked lol"})
            return
        }
    case .Fan_Game:
        if best.takedown || best.state != .Live {
            set_verdict("too late. the lawyers got there first", COL_DIM, verdict_pos)
            return
        }
        if coverage < 0.85 {
            set_verdict("partial preservation is still not preservation", COL_WARN, verdict_pos)
            return
        }
        best.state = .Quoted
        award_points(250)
        set_verdict(fmt.tprintf("PRESERVED. the archivists thank you  +%d", int(250 * bloom_multiplier())), COL_LINK, verdict_pos)
        unlock(.Preservation_Society)
        schedule(Pending_Event{at = 0.8, kind = .Takedown, message_id = best.id})
        schedule(Pending_Event{at = 2.2, kind = .Reply, author = ANDY, text = "well, actually, screenshots of a fan game are still... you know what, never mind"})
        return
    case .DQMOT, .Chat, .News, .Sarcasm, .Bot:
    }

    if best.kind != .DQMOT {
        if best.kind == .Sarcasm {
            set_verdict("it had a /s. you know it had a /s", COL_WARN, verdict_pos)
        } else {
            set_verdict("that's not a quote, that's just a message", COL_DIM, verdict_pos)
        }
        g.combo = 0
        return
    }

    switch best.state {
    case .Deleted:
        set_verdict("too late. it's gone. like tears in rain", COL_DIM, verdict_pos)
        return
    case .Edited:
        set_verdict(fmt.tprintf("too late, it says \"%s\" now", best.text), COL_DIM, verdict_pos)
        return
    case .Quoted:
        set_verdict("already archived. leave them alone", COL_DIM, verdict_pos)
        return
    case .Live:
    }

    if coverage < 0.85 {
        set_verdict("You cropped out the context", COL_BAD, verdict_pos)
        g.combo = 0
        unlock(.Context_Is_For_Cowards)
        return
    }

    // Successful receipt
    speed := clamp(best.timer / best.timer_max, 0, 1)
    rating: string
    rating_colour: Colour
    quality: f32
    if sloppy {
        rating = "Sloppy crop (sidebar visible)"
        rating_colour = COL_WARN
        quality = 0.45
    } else if tightness >= 0.95 {
        rating = "PIXEL PERFECT"
        rating_colour = COL_GOOD
        quality = 1.5
        unlock(.Pixel_Perfect)
    } else if tightness >= 0.6 {
        rating = "Clean crop"
        rating_colour = COL_GOOD
        quality = 1.0
    } else {
        rating = "Crop's a bit loose"
        rating_colour = COL_WARN
        quality = 0.7
    }

    g.combo += 1
    g.stats.best_combo = max(g.stats.best_combo, g.combo)
    if g.combo >= 10 {
        unlock(.Combo_Ten)
    }

    base := int(100 * quality * (1 + speed) * f32(min(g.combo, 10)))
    award_points(base)
    final_points := int(f32(base) * bloom_multiplier())

    set_verdict(fmt.tprintf("%s  +%d", rating, final_points), rating_colour, verdict_pos)
    if g.combo >= 2 {
        float_text(fmt.tprintf("combo x%d", g.combo), {verdict_pos.x, verdict_pos.y - 26}, COL_ACCENT)
    }

    if best.timer < 0.3 {
        unlock(.Deleted_But_Not_Forgotten)
    }

    best.state = .Quoted
    g.stats.receipts += 1
    if quality >= 1.0 {
        g.stats.clean += 1
    }
    if !sloppy && g.stats.clean >= 1 {
        unlock(.Receipts_Department)
    }

    if best.author >= 0 {
        g.stats.quoted_count[best.author] += 1
        g.quoted_ever[best.author] = true
        if g.stats.quoted_count[best.author] >= 3 {
            unlock(.I_Said_Dont)
        }
        if best.author == MORGAN {
            unlock(.Mod_Abuse)
        }
        all := true
        for quoted in g.quoted_ever {
            all &&= quoted
        }
        if all {
            unlock(.Quote_Collector)
        }
    }

    if final_points > g.stats.best_points {
        g.stats.best_points = final_points
        g.stats.best_author = best.author
        g.stats.best_text = best.text
    }

    if best.rumour >= 0 {
        append(&g.receipts, Receipt_Record{rumour = best.rumour, author = best.author, text = strings.clone(best.text, g.week_alloc), minute = best.minute, day = g.day})
    }

    // Copy what we need: posting below can move messages around in memory
    victim := best.author
    victim_text := best.text
    victim_minute := best.minute
    best = nil

    // Fly the "screenshot" into the feed, then post it as a receipt
    g.snip.fly_from = selection
    g.snip.fly_t = 1

    receipt := post_message(AUTHOR_YOU, .Receipt, rand.choice(RECEIPT_CAPTIONS[:]))
    receipt.quoted_author = victim
    receipt.quoted_text = victim_text
    receipt.quoted_minute = victim_minute
    receipt.quoted_label = strings.clone(fmt.tprintf(":camera_flash: Screenshot %s at %s.png", DAY_SHORT[g.day], format_clock(victim_minute)), g.day_alloc)
    receipt.appear = 0
    measure_message(receipt)
    receipt_id := receipt.id
    clipboard_copy(victim, victim_text, victim_minute, receipt.quoted_label, true)

    reaction_count := 2 + rand.int_max(4) + min(g.combo, 4)
    for i in 0 ..< reaction_count {
        schedule(Pending_Event{at = 0.5 + f32(i) * (0.25 + rand.float32() * 0.3), kind = .Add_Reaction, message_id = receipt_id, text = rand.choice(REACTIONS[:])})
    }
    schedule(Pending_Event{at = 1.4 + rand.float32() * 0.6, kind = .Reply, author = victim, text = rand.choice(VICTIM_REPLIES[:])})
    // Occasionally the Legal Department notices your screenshot
    if g.day >= 1 && rand.float32() < 0.06 {
        schedule(Pending_Event{at = 3.5 + rand.float32() * 2, kind = .Takedown, message_id = receipt_id})
    }
    if rand.float32() < 0.6 {
        schedule(Pending_Event{at = 2.4 + rand.float32(), kind = .Reply, author = pick_poster(victim), text = rand.choice(CROWD_REPLIES[:])})
    }
}

RECEIPT_CAPTIONS := [?]string {
    "they said this :eyes:",
    "for the archive",
    "quoting you on that",
    "receipts:",
    "oh you don't want to be quoted? that's crazy",
    "screenshot taken. evidence logged.",
}
