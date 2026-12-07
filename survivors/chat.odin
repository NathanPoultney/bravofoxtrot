package bloomsurvivors

import slate "../slate/src"

// =============================================================================
// The #bloom-survivors chat strip: the cast reacting to your run
// =============================================================================

MAX_CHAT :: 5
CHAT_LIFE : f32 : 9

Chat_Message :: struct {
    author: int,
    text:   string,
    t:      f32,
}

Pending_Chat :: struct {
    author: int,
    text:   string,
    at:     f32,
}

chat_lines: [MAX_CHAT]Chat_Message
chat_count: int
chat_pending: [8]Pending_Chat
chat_pending_count: int

chat_clear :: proc() {
    chat_count = 0
    chat_pending_count = 0
}

// Text must be a string that outlives the message (all chat lines are literals)
chat_post :: proc(author: int, text: string) {
    if len(text) == 0 {
        return
    }
    // Don't repeat the line that's already showing
    if chat_count > 0 && chat_lines[chat_count - 1].text == text {
        return
    }
    if chat_count == MAX_CHAT {
        for i in 1 ..< MAX_CHAT {
            chat_lines[i - 1] = chat_lines[i]
        }
        chat_count -= 1
    }
    chat_lines[chat_count] = {author = author, text = text}
    chat_count += 1
    if is_host() && net.run_active {
        net_broadcast_chat(author, text)
    }
}

chat_post_later :: proc(author: int, text: string, delay: f32) {
    if chat_pending_count < len(chat_pending) {
        chat_pending[chat_pending_count] = {author, text, delay}
        chat_pending_count += 1
    }
}

update_chat :: proc(dt: f32) {
    i := 0
    for i < chat_pending_count {
        chat_pending[i].at -= dt
        if chat_pending[i].at <= 0 {
            chat_post(chat_pending[i].author, chat_pending[i].text)
            chat_pending[i] = chat_pending[chat_pending_count - 1]
            chat_pending_count -= 1
            continue
        }
        i += 1
    }
    for &m in chat_lines[:chat_count] {
        m.t += dt
    }
    // Drop expired lines from the front
    for chat_count > 0 && chat_lines[0].t > CHAT_LIFE {
        for k in 1 ..< chat_count {
            chat_lines[k - 1] = chat_lines[k]
        }
        chat_count -= 1
    }
}

update_banter :: proc(dt: f32) {
    run.banter_timer -= dt
    if run.banter_timer > 0 {
        return
    }
    run.banter_timer = rng_range(&fx_rng, 18, 32)
    line := BANTER[rng_int(&fx_rng, len(BANTER))]
    chat_post(line.author, line.text)
}

BANTER := [?]Line {
    {BLOOM_BRO, "is bloom on? turn it up"},
    {BLOOM_BRO, "this would hit harder with more bloom"},
    {FRAN, "it's running at 12fps and they're calling it cinematic"},
    {FRAN, "60fps or i walk. i'm not walking but still"},
    {ANDY, "well, actually, bloom was invented in 2004 :thinking:"},
    {ANDY, "technically the shadows are just the absence of bloom"},
    {LENNY, "hearing whispers about a bloom DLC... :eyes:"},
    {LENNY, "my source says the shadows are unionising"},
    {PAM, "reminder: read the patch notes people"},
    {HAYDEN, "BEST RUN EVER (AGAIN) :fire:"},
    {LOU, "..."},
    {LOU, "lurking :ghost:"},
    {MORGAN, "friendly reminder: be nice to the potatoes"},
    {MORGAN, "pinned: the bloom can't hurt you (the shadows can)"},
    {BLOOM_BRO, "real ones play with bloom maxed :sunny: :sunglasses:"},
    {HAYDEN, "CHOO CHOO :train: :train: :train:"},
    {ANDY, "actually it's pronounced 'bloom'"},
    {LENNY, "can't say much but watch this space"},
}

// Bottom-left, over the arena, fading out as lines age
draw_chat :: proc() {
    x: f32 = 16
    y := f32(VIRTUAL_H) - 22
    for k := chat_count - 1; k >= 0; k -= 1 {
        m := chat_lines[k]
        alpha := clamp((CHAT_LIFE - m.t) / 1.5, 0, 1) * clamp(m.t * 5, 0, 1)
        if alpha <= 0 {
            continue
        }
        text := m.text
        w, h := measure_rich(font_regular, text, 15, 380)
        h = max(h, 18)
        row_h := h + 26
        y -= row_h
        slate.draw_rectangle_rounded({x - 6, y - 4, max(w, 150) + 50, row_h}, 0.25, 8, fade({16, 18, 22, 255}, 0.72 * alpha))
        draw_avatar(m.author, {x, y + 2}, 28)
        draw_label(font_bold, author_name(m.author), {x + 36, y}, 13, fade(COL_TEXT, alpha))
        draw_rich(font_regular, text, {x + 36, y + 17}, 15, fade({205, 210, 218, 255}, alpha), 380)
        y -= 6
    }
}
