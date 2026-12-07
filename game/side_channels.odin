package bravofoxtrot

// The rest of the workspace: the other channels, #achievements as an AchievementBot
// feed, direct messages with the regulars, and your status. #bravofoxtrot keeps
// running while you're elsewhere, which is exactly how quotes get away.

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strings"

import slate "../slate/src"

CHANNEL_ANNOUNCEMENTS :: 0
CHANNEL_MAIN          :: 1
CHANNEL_GENERAL       :: 2
CHANNEL_RANDOM        :: 3
CHANNEL_ACHIEVEMENTS  :: 4

CHANNEL_TOPICS := [len(SIDEBAR_CHANNELS)]string {
    "company-wide. read-only for most of you. yes, you.",
    "gaming news, takes, and receipts  |  don't quote me on that",
    "work chat. the kitchen is a shared space, Andy",
    "off-topic, but it always comes back to games",
    "AchievementBot's trophy cabinet. it does not take questions.",
}

View_Kind :: enum {
    Channel,
    DM,
}

Thread :: struct {
    messages: [dynamic]Message,
    unread:   int,
    scroll:   f32,
}

Side_Event :: struct {
    at:     f32,
    dm:     int, // -1 for a channel
    thread: int,
    author: int,
    text:   string,
}

side: struct {
    view_kind:    View_Kind,
    view_index:   int,
    channels:     [len(SIDEBAR_CHANNELS)]Thread,
    dms:          [len(CAST)]Thread,
    achievements: Thread,
    ach_count:    int,
    main_unread:  int,
    trickle:      f32,
    pending:      [dynamic]Side_Event,
    status_open:  bool,
    next_id:      int,
}

// -----------------------------------------------------------------------------
// Content (all fictional)
// -----------------------------------------------------------------------------

ANNOUNCEMENT_LINES := [?]string {
    "reminder: the fridge gets cleared out on Friday. that includes your 'aged' yoghurt.",
    "the 3rd floor printer is out of toner again. please stop printing patch notes.",
    "all-hands moved to 3pm. there will be cake. the cake is real. probably.",
    "IT says please stop installing game launchers on the shared laptops :rotating_light:",
    "new channel etiquette: screenshots are fine. screenshots of screenshots are a lot.",
    "the office wifi password has changed. it's not 'bloom' anymore, Bloom Bro.",
    "fire drill at 11. no, you can't finish your match first.",
    "welcome to the newest member of the team! please don't quote them yet.",
    "the meeting room booking system is down. it's a free-for-all. godspeed :salute:",
    "friendly reminder that #bravofoxtrot is not an official source. at all. ever.",
}

ANNOUNCEMENT_AUTHORS := [?]int {MORGAN, AUTHOR_NEWSBOT}

GENERAL_LINES := [?]string {
    "who took my stapler. i'm not mad. i'm just going to find it.",
    "anyone else's laptop fan sound like a jet engine today",
    "lunch order going in at 12, add yourself to the sheet :sandwich:",
    "the coffee machine is making a new noise :coffee:",
    "can we please stop reply-all-ing the calendar invite",
    "my 1:1 got moved to the 1:2. it's a 2:1 now. i don't know anymore.",
    "standup is in 5, everyone pretend you were already working",
    "is it just me or is the office freezing",
    "i've been in 'quick sync' meetings for three hours",
    "who keeps putting the milk back with a teaspoon of milk left :milk_glass:",
    "my keyboard is 40% crumbs at this point",
    "if anyone needs me i'll be in the quiet room pretending it's a nap pod",
    "the elevator is doing the thing again",
    "happy birthday to whoever's cake that is in the kitchen :sparkles:",
    "does anyone actually know what the Q3 synergy deck is for",
}

RANDOM_LINES := [?]string {
    "ranking every loading screen tip i've ever read. thread incoming",
    "my cat stepped on the controller and beat the boss i was stuck on :skull:",
    "hot take: the best part of any game is the menu music",
    "is it a backlog if i'm never going to play it, or is it a collection",
    "i bought a game on sale yesterday. i already own it. twice.",
    "anyone want to start a book club where the book is patch notes",
    "my save file is older than my car :red_car:",
    "just spent 40 minutes in a character creator and then picked the default",
    "the real endgame is reorganising your game library by colour",
    "touch grass? i've got a grass texture pack, does that count",
    "watched a 3 hour video essay about a door in a game. no regrets.",
    "my controller drift has developed a personality :ghost:",
    "fact: every game is better at 3am",
    "i keep a spreadsheet of my spreadsheets. it's a game. i'm winning.",
    "goose game rewatch tonight? :goose:",
}

REACTION_REPLIES := [?]string {
    "lol",
    "real",
    "this is so true it hurts",
    "noted :salute:",
    "why are you like this",
    "i'm screenshotting this",
    "big if true",
    "+1",
    ":skull:",
    "posting this in #bravofoxtrot",
}

// Opening DMs from each regular, by CAST index
DM_LINES := [len(CAST)][]string {
    {   // Leaky Lenny
        "psst. got a minute? i've got a scoop. can't say from who.",
        "my source says Space Courier 2 has a secret level. source is my cousin. he's 9.",
        "don't screenshot this one ok. i'm serious this time :zipper_mouth:",
        "hypothetically, if a friend of a friend saw a dev kit, would that be a leak",
    },
    {   // Patch Notes Pam
        "did you read the 1.0.3 notes?? they fixed the thing!! the THING!!",
        "the patch notes say 'various fixes'. i need to know which ones. i NEED to know.",
        "i've annotated the changelog. it's 14 pages. want it?",
    },
    {   // FrameRate Fran
        "be honest. what's your monitor's refresh rate.",
        "i counted the frames in that trailer. it's 24. we've been lied to.",
        "do you think they'd notice if i brought my own monitor to the meeting room",
    },
    {   // Bloom Bro
        "hey. quick q. is your bloom on right now :sunny:",
        "turn it up. whatever it's on. turn it up.",
        "i dreamed in bloom last night. it was beautiful. i couldn't see anything.",
    },
    {   // Hype Train Hayden
        "SHOWCASE THIS WEEK ARE YOU READY :train:",
        "i've already pre-ordered three things i don't know the names of",
        "if they announce a remaster of a remaster i will lose it. in a good way.",
    },
    {   // Actually Andy
        "well, actually, about what you said earlier...",
        "small correction on your screenshot: the timestamp was 9:31, not 9:30.",
        "actually, technically, a 'remaster' and a 'remake' are different things. let me explain.",
    },
    {   // Lurker Lou
        "...",
        "hi",
        "nice receipt earlier",
    },
    {   // Mod Morgan
        "hey, just a friendly check-in. please don't screenshot the CEO again.",
        "reminder that the #bravofoxtrot code of conduct is 'be nice' and 'no quoting'. one of those is optional apparently.",
        "you're doing great. please calm down.",
    },
}

// What they say back when you DM them
DM_REPLIES := [len(CAST)][]string {
    {"can't confirm, can't deny :zipper_mouth:", "my source says yes. my other source says no.", "delete this after reading"},
    {"let me check the patch notes", "that's documented in 1.0.2 actually", "noted. adding it to my notes about notes"},
    {"what fps are you typing at", "ok but at what resolution", "i'll allow it"},
    {"bloom?", "more bloom would fix that", "have you tried turning the bloom up"},
    {"LET'S GOOOO :fire:", "hype hype hype", "i'm so ready for this"},
    {"well, actually...", "technically correct is the best kind of correct", "small note: that's not quite right"},
    {"...", "ok", ":eyes:"},
    {"thanks for flagging", "noted, i'll look into it", "please keep it civil :pray:"},
}

ACHIEVEBOT_DM_REPLIES := [?]string {
    "beep. i only post achievements. i do not take questions.",
    "your message has been logged. it has not unlocked anything.",
    "nice try. there's no achievement for talking to me. (or is there.)",
}

// -----------------------------------------------------------------------------
// Status (bottom-left of the sidebar)
// -----------------------------------------------------------------------------

Status_Option :: struct {
    emoji: string,
    text:  string,
    remark: string, // what someone says in #bravofoxtrot when you set it
}

STATUSES := [?]Status_Option {
    {"receipt", "archiving", "they're archiving again. everyone be careful"},
    {"sandwich", "lunch, 30 mins", "receipts is at lunch. quick, say something quotable"},
    {"calendar", "in a meeting", "they're in a meeting. the meeting is probably about us"},
    {"coffee", "coffee break", "grab me one too :coffee:"},
    {"house", "working from home", "wfh = screenshotting from home"},
    {"headphones", "heads down, focusing", "focusing on what. our messages. that's what"},
    {"bus", "commuting", "screenshotting on the bus is a choice"},
    {"thermometer_face", "out sick", "get well soon. we'll try not to say anything dumb. no promises"},
    {"palm_tree", "on holiday", "on holiday and still in the channel. respect"},
    {"zzz", "away", "they're away. this is our chance"},
}

// -----------------------------------------------------------------------------
// Setup and updates
// -----------------------------------------------------------------------------

side_reset_week :: proc() {
    for &thread in side.channels {
        clear(&thread.messages)
        thread.unread = 0
        thread.scroll = 0
    }
    for &thread in side.dms {
        clear(&thread.messages)
        thread.unread = 0
        thread.scroll = 0
    }
    clear(&side.pending)
    side.ach_count = -1
    side.main_unread = 0
    side.status_open = false
    side.view_kind = .Channel
    side.view_index = CHANNEL_MAIN

    // Backfill the other channels with the morning's chatter (8:00 - 8:59)
    backfill :: proc(thread: ^Thread, lines: []string, authors: []int, count: int) {
        minute := 8 * 60 + rand.int_max(10)
        order := rand.perm(len(lines), context.temp_allocator)
        for i in 0 ..< min(count, len(lines)) {
            author := len(authors) > 0 ? rand.choice(authors) : pick_poster()
            side_append(thread, author, lines[order[i]], minute)
            minute += 2 + rand.int_max(7)
        }
    }
    backfill(&side.channels[CHANNEL_ANNOUNCEMENTS], ANNOUNCEMENT_LINES[:], ANNOUNCEMENT_AUTHORS[:], 5)
    backfill(&side.channels[CHANNEL_GENERAL], GENERAL_LINES[:], nil, 7)
    backfill(&side.channels[CHANNEL_RANDOM], RANDOM_LINES[:], nil, 7)

    // A couple of the regulars have already slid into your DMs
    for member in 0 ..< len(CAST) {
        if rand.float32() < 0.45 {
            side_append(&side.dms[member], member, rand.choice(DM_LINES[member]), 8 * 60 + 30 + rand.int_max(29))
            side.dms[member].unread = 1
        }
    }
}

side_reset_day :: proc() {
    side.view_kind = .Channel
    side.view_index = CHANNEL_MAIN
    side.main_unread = 0
    side.trickle = 10 + rand.float32() * 8
    side.status_open = false
    clear(&side.pending)
}

side_append :: proc(thread: ^Thread, author: int, text: string, minute: int = -1) -> ^Message {
    if len(thread.messages) >= MAX_MESSAGES {
        ordered_remove(&thread.messages, 0)
    }
    side.next_id += 1
    message := Message {
        id            = -side.next_id, // negative: never collides with #bravofoxtrot ids
        author        = author,
        kind          = is_bot(author) ? .Bot : .Chat,
        state         = .Live,
        text          = strings.clone(text, g.week_alloc),
        minute        = minute >= 0 ? minute : current_minute(),
        quoted_author = -100,
        appear        = minute >= 0 ? 1 : 0,
    }
    measure_message(&message)
    append(&thread.messages, message)
    return &thread.messages[len(thread.messages) - 1]
}

viewing_main :: proc() -> bool {
    return side.view_kind == .Channel && side.view_index == CHANNEL_MAIN
}

viewing_achievements :: proc() -> bool {
    return side.view_kind == .Channel && side.view_index == CHANNEL_ACHIEVEMENTS
}

current_thread :: proc() -> ^Thread {
    if side.view_kind == .DM {
        return &side.dms[side.view_index]
    }
    if side.view_index == CHANNEL_ACHIEVEMENTS {
        return &side.achievements
    }
    return &side.channels[side.view_index]
}

// The messages on screen right now
current_view_messages :: proc() -> []Message {
    if viewing_main() {
        return g.messages[:]
    }
    return current_thread().messages[:]
}

open_view :: proc(kind: View_Kind, index: int) {
    side.view_kind = kind
    side.view_index = index
    side.status_open = false
    g.snip.active = false
    slate.set_mouse_cursor(.DEFAULT)
    if viewing_main() {
        side.main_unread = 0
        g.scroll = 0
        return
    }
    if viewing_achievements() {
        rebuild_achievement_feed()
        unlock(.Dont_Quote_This_Achievement)
    }
    thread := current_thread()
    thread.unread = 0
    thread.scroll = 0
    audio_play(.Click)
}

// Called every step while playing, whichever view is open
update_side :: proc(dt: f32) {
    // Scheduled replies (DMs and side channels)
    for i := 0; i < len(side.pending); {
        event := side.pending[i]
        if g.day_time < event.at {
            i += 1
            continue
        }
        thread := event.dm >= 0 ? &side.dms[event.dm] : &side.channels[event.thread]
        side_append(thread, event.author, event.text)
        if !is_open(event.dm, event.thread) {
            thread.unread += 1
        }
        audio_play(.Pop)
        ordered_remove(&side.pending, i)
    }

    // Background chatter elsewhere in the workspace
    side.trickle -= dt
    if side.trickle <= 0 {
        side.trickle = 14 + rand.float32() * 14
        roll := rand.float32()
        switch {
        case roll < 0.35:
            side_post_channel(CHANNEL_GENERAL, pick_poster(), rand.choice(GENERAL_LINES[:]))
        case roll < 0.7:
            side_post_channel(CHANNEL_RANDOM, pick_poster(), rand.choice(RANDOM_LINES[:]))
        case roll < 0.8:
            side_post_channel(CHANNEL_ANNOUNCEMENTS, rand.choice(ANNOUNCEMENT_AUTHORS[:]), rand.choice(ANNOUNCEMENT_LINES[:]))
        case:
            member := rand.int_max(len(CAST))
            side_append(&side.dms[member], member, rand.choice(DM_LINES[member]))
            if !is_open(member, -1) {
                side.dms[member].unread += 1
            }
            audio_play(.Pop)
        }
    }

    for &message in current_view_messages() {
        message.appear = min(message.appear + dt * 5, 1)
    }

    // Halo mentions work everywhere, not just #bravofoxtrot
    if !viewing_main() && !react_ui.consumed && slate.is_mouse_button_pressed(.LEFT) {
        if !canyon_portal_click() && halo_message_at(g.mouse) {
            canyon_enter()
        }
    }

    if viewing_achievements() {
        _, count := achievement_count_unlocked()
        if count != side.ach_count {
            rebuild_achievement_feed()
        }
    }
}

is_open :: proc(dm, thread: int) -> bool {
    if dm >= 0 {
        return side.view_kind == .DM && side.view_index == dm
    }
    return side.view_kind == .Channel && side.view_index == thread
}

side_post_channel :: proc(channel, author: int, text: string) {
    side_append(&side.channels[channel], author, text)
    if !is_open(-1, channel) {
        side.channels[channel].unread += 1
    }
}

// Something you typed while not in #bravofoxtrot
side_send :: proc(text: string) {
    thread := current_thread()
    side_append(thread, AUTHOR_YOU, text)

    lower := strings.to_lower(text, context.temp_allocator)
    for rule in MENTION_RULES {
        if contains_any(lower, ..rule.words) {
            unlock(rule.achievement)
        }
    }

    delay := 1.4 + rand.float32() * 1.6
    if side.view_kind == .DM {
        member := side.view_index
        append(&side.pending, Side_Event{at = g.day_time + delay, dm = member, author = member, text = rand.choice(DM_REPLIES[member])})
    } else if viewing_achievements() {
        side_append(thread, AUTHOR_ACHIEVEBOT, rand.choice(ACHIEVEBOT_DM_REPLIES[:]))
    } else if side.view_index == CHANNEL_ANNOUNCEMENTS {
        append(&side.pending, Side_Event{at = g.day_time + delay, dm = -1, thread = side.view_index, author = MORGAN, text = "please keep #announcements for announcements :pray:"})
    } else if rand.float32() < 0.6 {
        append(&side.pending, Side_Event{at = g.day_time + delay, dm = -1, thread = side.view_index, author = pick_poster(), text = rand.choice(REACTION_REPLIES[:])})
    }
}

// #achievements, as AchievementBot posts: one per unlock, then what's still locked
achievement_count_unlocked :: proc() -> (total, unlocked: int) {
    for achievement in Achievement {
        total += 1
        if save.unlocked[int(achievement)] {
            unlocked += 1
        }
    }
    return
}

rebuild_achievement_feed :: proc() {
    clear(&side.achievements.messages)
    total, unlocked := achievement_count_unlocked()
    side.ach_count = unlocked

    side_append(&side.achievements, AUTHOR_ACHIEVEBOT, fmt.tprintf(":trophy: welcome to the trophy cabinet. you have unlocked %d of %d achievements. i am very proud of you. (i am a bot.)", unlocked, total), 9 * 60)
    minute := 9 * 60 + 1
    for achievement in Achievement {
        if !save.unlocked[int(achievement)] {
            continue
        }
        info := ACHIEVEMENTS[achievement]
        side_append(&side.achievements, AUTHOR_ACHIEVEBOT, fmt.tprintf(":trophy: unlocked: %s - %s", info.name, info.description), minute)
        minute += 3
    }

    if unlocked < total {
        builder := strings.builder_make(context.temp_allocator)
        fmt.sbprintf(&builder, "still locked (%d): ", total - unlocked)
        first := true
        for achievement in Achievement {
            if save.unlocked[int(achievement)] {
                continue
            }
            info := ACHIEVEMENTS[achievement]
            if !first {
                strings.write_string(&builder, ", ")
            }
            strings.write_string(&builder, info.hidden ? "???" : info.name)
            first = false
        }
        side_append(&side.achievements, AUTHOR_ACHIEVEBOT, strings.to_string(builder), minute)
    } else {
        side_append(&side.achievements, AUTHOR_ACHIEVEBOT, "that's all of them. go outside. (don't quote me on that.)", minute)
    }
}

// -----------------------------------------------------------------------------
// Drawing
// -----------------------------------------------------------------------------

// A scrollable list of messages in the feed area (same look as #bravofoxtrot)
draw_message_list :: proc(messages: []Message, scroll: ^f32) {
    total: f32 = 0
    for message in messages {
        total += message.height
    }
    max_scroll := max(total - FEED_H + 16, 0)
    scroll^ = clamp(scroll^, 0, max_scroll)
    bottom := FEED_Y + FEED_H - 8 + scroll^
    #reverse for &message in messages {
        bottom -= message.height
        message.y = bottom
    }

    slate.draw_rectangle(Rectangle{FEED_X, FEED_Y, FEED_W, FEED_H}, COL_BG)
    begin_layout_scissor(Rectangle{FEED_X, FEED_Y, FEED_W, FEED_H})
    defer slate.end_scissor()
    for &message in messages {
        if message.y + message.height < FEED_Y || message.y > FEED_Y + FEED_H {
            continue
        }
        draw_message(&message)
    }
    draw_reaction_picker(messages)
}

// The main area when you're somewhere other than #bravofoxtrot
draw_side_view :: proc() {
    thread := current_thread()
    if !chat.focused {
        thread.scroll = max(thread.scroll + slate.get_mouse_wheel() * 40, 0)
    }
    draw_message_list(thread.messages[:], &thread.scroll)

    if side.view_kind == .DM {
        member := CAST[side.view_index]
        draw_header(member.name, fmt.tprintf("direct message  |  status: %s", member.status), true)
        draw_input(fmt.tprintf("Message %s   (press T to type)", member.name))
    } else {
        name := SIDEBAR_CHANNELS[side.view_index]
        draw_header(fmt.tprintf("# %s", name), CHANNEL_TOPICS[side.view_index], true)
        draw_input(fmt.tprintf("Message #%s   (press T to type)", name))
    }

    // Nudge: quotable things are happening without you
    if live_quotable_in_main() {
        pulse := 0.5 + 0.5 * sin32(g.time * 6)
        rect := Rectangle{FEED_X + FEED_W * 0.5 - 190, FEED_Y + 10, 380, 30}
        slate.draw_rectangle_rounded(rect, 0.5, 8, {150, 50, 40, u8(170 + 70 * pulse)})
        text_centred(font_bold, "someone in #bravofoxtrot is saying something quotable", {rect.x + rect.width * 0.5, rect.y + 6}, 14, COL_TEXT)
        if slate.is_mouse_button_pressed(.LEFT) && point_in_rect(g.mouse, rect) {
            open_view(.Channel, CHANNEL_MAIN)
        }
    }
}

live_quotable_in_main :: proc() -> bool {
    for message in g.messages {
        if (message.kind == .DQMOT || message.kind == .Fan_Game) && message.state == .Live {
            return true
        }
    }
    return false
}

// Small unread pill on the right of a sidebar row
draw_unread_badge :: proc(count: int, y: f32, urgent := false) {
    if count <= 0 {
        return
    }
    label := count > 99 ? "99+" : fmt.tprintf("%d", count)
    w, _ := slate.measure_text(font_bold, label, 12)
    rect := Rectangle{SIDEBAR_W - 22 - w, y + 1, w + 12, 18}
    slate.draw_rectangle_rounded(rect, 0.5, 6, urgent ? COL_BAD : Colour{205, 70, 90, 255})
    draw_label(font_bold, label, {rect.x + 6, rect.y + 2}, 12, {255, 255, 255, 255})
}

draw_cog :: proc(centre: Vector2, radius: f32, colour, hole: Colour) {
    for i in 0 ..< 6 {
        slate.draw_rectangle_rotated({centre.x, centre.y, radius * 0.5, radius * 2.5}, {radius * 0.25, radius * 1.25}, f32(i) * 30, colour)
    }
    slate.draw_circle(centre, radius * 0.8, colour)
    slate.draw_circle(centre, radius * 0.4, hole)
}

status_rect :: proc() -> Rectangle {
    return Rectangle{0, f32(VIRTUAL_H) - 48, SIDEBAR_W, 48}
}

settings_row_rect :: proc() -> Rectangle {
    return Rectangle{8, f32(VIRTUAL_H) - 84, SIDEBAR_W - 16, 30}
}

STATUS_ROW_H : f32 : 30

status_menu_rect :: proc() -> Rectangle {
    h := f32(len(STATUSES)) * STATUS_ROW_H + 40
    return Rectangle{10, f32(VIRTUAL_H) - 56 - h, 280, h}
}

// Drawn last so it sits over the feed; handles its own clicks
draw_status_menu :: proc() {
    if !side.status_open {
        return
    }
    rect := status_menu_rect()
    panel(rect)
    draw_label(font_bold, "Set a status", {rect.x + 14, rect.y + 10}, 14, COL_DIM)
    clicked := slate.is_mouse_button_pressed(.LEFT)
    for option, index in STATUSES {
        row := Rectangle{rect.x + 6, rect.y + 32 + f32(index) * STATUS_ROW_H, rect.width - 12, STATUS_ROW_H - 2}
        hovered := point_in_rect(g.mouse, row)
        if hovered || index == save.status {
            slate.draw_rectangle_rounded(row, 0.3, 6, hovered ? Colour{60, 90, 130, 255} : Colour{44, 50, 58, 255})
        }
        draw_rich(font_regular, fmt.tprintf(":%s: %s", option.emoji, option.text), {row.x + 8, row.y + 5}, 15, COL_TEXT)
        if clicked && hovered {
            set_status(index)
            clicked = false
        }
    }
    // Clicking anywhere else closes it (the profile row toggles it in update_sidebar_input)
    if clicked && !point_in_rect(g.mouse, rect) && !point_in_rect(g.mouse, status_rect()) {
        side.status_open = false
    }
}

set_status :: proc(index: int) {
    side.status_open = false
    if index == save.status {
        return
    }
    save.status = index
    save_write()
    audio_play(.Click)
    if g.screen == .Playing && rand.float32() < 0.7 {
        schedule(Pending_Event{at = 1.5, kind = .Reply, author = pick_poster(), text = STATUSES[index].remark})
    }
}

// Sidebar clicks (channels, DMs, settings cog, status). Only live while playing.
update_sidebar_input :: proc() {
    if !slate.is_mouse_button_pressed(.LEFT) {
        return
    }
    mouse := g.mouse
    if side.status_open {
        if point_in_rect(mouse, status_rect()) {
            side.status_open = false
        }
        return
    }
    if mouse.x >= SIDEBAR_W {
        return
    }

    if point_in_rect(mouse, status_rect()) {
        side.status_open = true
        audio_play(.Click)
        return
    }
    if point_in_rect(mouse, settings_row_rect()) {
        open_settings()
        return
    }

    y: f32 = 96
    for _, index in SIDEBAR_CHANNELS {
        if point_in_rect(mouse, {8, y - 3, SIDEBAR_W - 16, 26}) {
            open_view(.Channel, index)
            return
        }
        y += 28
    }
    y += 14 + 24
    for _, index in CAST {
        if point_in_rect(mouse, {8, y - 2, SIDEBAR_W - 16, 22}) {
            open_view(.DM, index)
            return
        }
        y += 24
    }
}

// Day-progress tick used by the sidebar so offline dots drift over time
member_online :: proc(index: int) -> bool {
    return (index + int(g.time * 0.05)) % 5 != 0 && !(index == LOU && math.mod(g.time, 40) < 30)
}
