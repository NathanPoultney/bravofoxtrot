package bravofoxtrot

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:mem"
import "core:strings"

import slate "../slate/src"

Colour :: slate.Colour
Vector2 :: slate.Vector2
Rectangle :: slate.Rectangle

// =============================================================================
// Layout (virtual 1280x720 canvas)
// =============================================================================

VIRTUAL_W :: 1280
VIRTUAL_H :: 720
SIDEBAR_W : f32 : 240.0
HEADER_H : f32 : 56.0
INPUT_H : f32 : 64.0
FEED_X : f32 : SIDEBAR_W
FEED_Y : f32 : HEADER_H
FEED_W :: f32(VIRTUAL_W) - SIDEBAR_W
FEED_H :: f32(VIRTUAL_H) - HEADER_H - INPUT_H
TEXT_X : f32 : SIDEBAR_W + 68.0
TEXT_MAX_W :: f32(VIRTUAL_W) - TEXT_X - 40.0

NAME_SIZE : f32 : 17.0
BODY_SIZE : f32 : 18.0

DAY_LENGTH : f32 : 90.0
DAY_COUNT :: 5
MAX_MESSAGES :: 70

// =============================================================================
// Palette (original dark chat theme, not any real product's branding)
// =============================================================================

COL_BG :: Colour{26, 29, 33, 255}
COL_SIDEBAR :: Colour{16, 35, 42, 255}
COL_SIDEBAR_HI :: Colour{28, 64, 74, 255}
COL_HEADER :: Colour{30, 34, 39, 255}
COL_LINE :: Colour{50, 55, 62, 255}
COL_TEXT :: Colour{220, 223, 228, 255}
COL_DIM :: Colour{140, 146, 156, 255}
COL_ACCENT := Colour{255, 138, 61, 255}
COL_GOOD := Colour{88, 214, 141, 255}
COL_BAD := Colour{236, 92, 92, 255}
COL_WARN := Colour{247, 200, 80, 255}
COL_LINK := Colour{110, 180, 255, 255}

// =============================================================================
// Types
// =============================================================================

Message_Kind :: enum {
    Chat,
    News,
    DQMOT,
    Do_Quote,
    Sarcasm,
    Receipt,
    Bot,
    Called_It,
    Fan_Game,
}

Message_State :: enum {
    Live,
    Edited,
    Deleted,
    Quoted,
}

Reaction :: struct {
    label: string,
    count: int,
    pop:   f32,
    mine:  bool, // you reacted with this one
}

Message :: struct {
    id:            int,
    author:        int,
    kind:          Message_Kind,
    state:         Message_State,
    text:          string,
    minute:        int,
    timer:         f32,
    timer_max:     f32,
    rumour:        int,
    // Receipt payload (a "screenshot" of another message)
    quoted_author: int,
    quoted_text:   string,
    quoted_minute: int,
    quoted_label:  string,
    reactions:     [6]Reaction,
    reaction_n:    int,
    appear:        f32,
    takedown:      bool,
    you_reacted:   bool,
    height:        f32,
    y:             f32,
}

Event_Kind :: enum {
    Spawn_Message,
    Add_Reaction,
    Reply,
    Typing,
    Post_Receipt,
    Takedown,
}

Pending_Event :: struct {
    at:         f32,
    kind:       Event_Kind,
    message_id: int,
    author:     int,
    text:       string,
    msg_kind:   Message_Kind,
    rumour:     int,
}

Screen :: enum {
    Title,
    Intro,
    Playing,
    Paused,
    Results,
    Week_Over,
    Settings,
    Achievements,
    Canyon,
}

Snip :: struct {
    active:   bool,
    start:    Vector2,
    current:  Vector2,
    flash:    f32,
    fly_t:    f32,
    fly_from: Rectangle,
    verdict:  string,
    verdict_colour: Colour,
    verdict_t: f32,
    verdict_pos: Vector2,
}

Receipt_Record :: struct {
    rumour:  int,
    author:  int,
    text:    string,
    minute:  int,
    day:     int,
    cashed:  bool,
}

Day_Stats :: struct {
    score:          int,
    receipts:       int,
    clean:          int,
    missed:         int,
    best_combo:     int,
    quoted_count:   [len(CAST)]int,
    best_points:    int,
    best_author:    int,
    best_text:      string,
    bloom_min:      int,
}

Game :: struct {
    screen:         Screen,
    previous_screen: Screen,
    day:            int,
    day_time:       f32,
    spawn_timer:    f32,
    messages:       [dynamic]Message,
    events:         [dynamic]Pending_Event,
    next_id:        int,
    scroll:         f32,
    typing_author:  int,
    typing_t:       f32,
    score:          int,
    combo:          int,
    stats:          Day_Stats,
    week_stats:     Day_Stats,
    snip:           Snip,
    receipts:       [dynamic]Receipt_Record,
    rumour_truth:   [len(RUMOURS)]bool,
    rumour_used:    [len(RUMOURS)]bool,
    rumour_resolved: [len(RUMOURS)]bool,
    quoted_ever:    [len(CAST)]bool,
    shake:          f32,
    time:           f32,
    day_arena:      mem.Dynamic_Arena,
    week_arena:     mem.Dynamic_Arena,
    day_alloc:      mem.Allocator,
    week_alloc:     mem.Allocator,
    bloom_remark_t: f32,
    mouse:          Vector2,
    ach_scroll:     f32,
    showcase_live:  bool,
}

g: Game

font_regular: slate.Font_Handle
font_bold: slate.Font_Handle
font_black: slate.Font_Handle

// =============================================================================
// Setup
// =============================================================================

game_init :: proc() {
    font_regular = slate.get_font_handle("bravofoxtrot:lato_regular") or_else slate.get_default_font_handle()
    font_bold = slate.get_font_handle("bravofoxtrot:lato_bold") or_else font_regular
    font_black = slate.get_font_handle("bravofoxtrot:lato_black") or_else font_bold

    mem.dynamic_arena_init(&g.day_arena)
    mem.dynamic_arena_init(&g.week_arena)
    g.day_alloc = mem.dynamic_arena_allocator(&g.day_arena)
    g.week_alloc = mem.dynamic_arena_allocator(&g.week_arena)

    g.messages = make([dynamic]Message)
    g.events = make([dynamic]Pending_Event)
    g.receipts = make([dynamic]Receipt_Record)
    g.typing_author = -100

    save_load()
    bloom_init()
    emoji_init()
    audio_init()

    g.screen = .Title
}

start_week :: proc() {
    mem.dynamic_arena_free_all(&g.week_arena)
    reset_command_fx()
    clear(&g.receipts)
    g.week_stats = {}
    g.week_stats.best_author = -100
    g.week_stats.bloom_min = save.bloom_level
    g.quoted_ever = {}
    for i in 0 ..< len(RUMOURS) {
        g.rumour_truth[i] = rand.float32() < 0.6
        g.rumour_used[i] = false
        g.rumour_resolved[i] = false
    }
    g.day = 0
    side_reset_week()
    start_day()
}

start_day :: proc() {
    mem.dynamic_arena_free_all(&g.day_arena)
    clipboard_reset()
    clear(&g.messages)
    clear(&g.events)
    g.day_time = 0
    g.spawn_timer = 1.2
    g.scroll = 0
    g.combo = 0
    g.stats = {}
    g.stats.best_author = -100
    g.stats.bloom_min = save.bloom_level
    g.typing_author = -100
    g.snip = {}
    g.bloom_remark_t = 12 + rand.float32() * 10
    side_reset_day()
    g.showcase_live = false

    post_message(AUTHOR_NEWSBOT, .Bot, fmt.tprintf("Good morning #bravofoxtrot. It's %s. %s", DAY_NAMES[g.day], DAY_SUBTITLES[g.day]))
    post_message(MORGAN, .Chat, "reminder: if you say \"don't quote me on that\" someone WILL quote you on that")

    // Resolve any receipts from earlier days whose rumour now has an outcome
    if g.day > 0 {
        schedule_rumour_resolutions()
    }

    g.screen = .Intro
}

// =============================================================================
// Difficulty curve
// =============================================================================

day_spawn_interval :: proc() -> f32 {
    base := math.lerp(f32(2.3), f32(1.05), f32(g.day) / f32(DAY_COUNT - 1))
    if g.showcase_live {
        base *= 0.55
    }
    return base * (0.75 + rand.float32() * 0.5) / message_rate()
}

day_dqmot_chance :: proc() -> f32 {
    chance := math.lerp(f32(0.22), f32(0.33), f32(g.day) / f32(DAY_COUNT - 1))
    if g.showcase_live {
        chance += 0.08
    }
    return chance
}

day_edit_timer :: proc() -> f32 {
    longest := math.lerp(f32(6.5), f32(3.2), f32(g.day) / f32(DAY_COUNT - 1))
    return longest * (0.8 + rand.float32() * 0.4) / message_rate()
}

current_minute :: proc() -> int {
    return 9 * 60 + int(g.day_time / DAY_LENGTH * 480.0)
}

format_clock :: proc(minute: int) -> string {
    hour := minute / 60
    mins := minute % 60
    suffix := hour >= 12 ? "PM" : "AM"
    display_hour := hour > 12 ? hour - 12 : hour
    return fmt.tprintf("%d:%02d %s", display_hour, mins, suffix)
}

// =============================================================================
// Text generation
// =============================================================================

fill_template :: proc(template: string, allocator: mem.Allocator) -> string {
    text := template
    if strings.contains(text, "{G}") {
        text, _ = strings.replace_all(text, "{G}", rand.choice(GAMES[:]), context.temp_allocator)
    }
    if strings.contains(text, "{S}") {
        text, _ = strings.replace_all(text, "{S}", rand.choice(STUDIOS[:]), context.temp_allocator)
    }
    if strings.contains(text, "{C}") {
        text, _ = strings.replace_all(text, "{C}", rand.choice(CONSOLES[:]), context.temp_allocator)
    }
    return strings.clone(text, allocator)
}

pick_poster :: proc(exclude: int = -100) -> int {
    for _ in 0 ..< 8 {
        index := rand.int_max(len(CAST))
        if index == exclude {
            continue
        }
        // Lurker Lou and Mod Morgan post rarely
        if (index == LOU || index == MORGAN) && rand.float32() < 0.75 {
            continue
        }
        return index
    }
    return HAYDEN
}

// Decides what the next message will be, and schedules it (with a typing
// indicator in front of quotable ones as a tell).
plan_next_message :: proc() {
    roll := rand.float32()
    dq := day_dqmot_chance()

    if roll < dq {
        author := pick_poster()
        text: string
        rumour := -1

        // Some quotables are trackable rumours (from Tuesday onwards)
        if g.day < DAY_COUNT - 1 && rand.float32() < 0.35 {
            for attempt in 0 ..< 6 {
                candidate := rand.int_max(len(RUMOURS))
                if !g.rumour_used[candidate] {
                    rumour = candidate
                    break
                }
                _ = attempt
            }
        }

        if rumour >= 0 {
            g.rumour_used[rumour] = true
            text = fmt.aprintf("%s. %s", RUMOURS[rumour].take, rand.choice(DQMOT_SUFFIXES[:]), allocator = g.day_alloc)
            author = LENNY if rand.float32() < 0.5 else author
        } else {
            take := fill_template(rand.choice(TAKES[:]), context.temp_allocator)
            text = fmt.aprintf("%s. %s", take, rand.choice(DQMOT_SUFFIXES[:]), allocator = g.day_alloc)
        }

        g.typing_author = author
        g.typing_t = 0.9
        schedule(Pending_Event{at = 0.9, kind = .Spawn_Message, author = author, text = text, msg_kind = .DQMOT, rumour = rumour})
        return
    }

    roll = rand.float32()
    switch {
    case g.day >= 1 && roll < 0.05:
        // Fan games: screenshot them before Legal takes them down
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = pick_poster(), text = fill_template(rand.choice(FAN_GAME_LINES[:]), g.day_alloc), msg_kind = .Fan_Game, rumour = -1})
    case roll < 0.07:
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = pick_poster(), text = fill_template(rand.choice(DO_QUOTE_LINES[:]), g.day_alloc), msg_kind = .Do_Quote, rumour = -1})
    case roll < 0.13:
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = pick_poster(), text = fill_template(rand.choice(SARCASM_LINES[:]), g.day_alloc), msg_kind = .Sarcasm, rumour = -1})
    case roll < 0.30:
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = AUTHOR_NEWSBOT, text = fill_template(rand.choice(NEWS_LINES[:]), g.day_alloc), msg_kind = .News, rumour = -1})
    case roll < 0.60:
        author := pick_poster()
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = author, text = fill_template(rand.choice(CAST_LINES[author]), g.day_alloc), msg_kind = .Chat, rumour = -1})
    case:
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = pick_poster(), text = fill_template(rand.choice(FILLER_LINES[:]), g.day_alloc), msg_kind = .Chat, rumour = -1})
    }
}

schedule :: proc(event: Pending_Event) {
    queued := event
    queued.at = g.day_time + event.at
    append(&g.events, queued)
}

post_message :: proc(author: int, kind: Message_Kind, text: string, rumour: int = -1) -> ^Message {
    if !viewing_main() && author != AUTHOR_YOU {
        side.main_unread += 1
    }
    if len(g.messages) >= MAX_MESSAGES {
        ordered_remove(&g.messages, 0)
    }

    body := text
    if fx.caps_t > 0 && (author >= 0 || author == AUTHOR_YOU) {
        body = shout(text)
    }

    message := Message {
        id            = g.next_id,
        author        = author,
        kind          = kind,
        state         = .Live,
        text          = strings.clone(body, g.day_alloc),
        minute        = current_minute(),
        rumour        = rumour,
        quoted_author = -100,
        appear        = 0,
    }
    g.next_id += 1

    if kind == .DQMOT || kind == .Fan_Game {
        message.timer_max = day_edit_timer()
        message.timer = message.timer_max
    }

    append(&g.messages, message)
    measure_message(&g.messages[len(g.messages) - 1])
    audio_play(.Pop)
    return &g.messages[len(g.messages) - 1]
}

find_message :: proc(id: int) -> ^Message {
    for &message in g.messages {
        if message.id == id {
            return &message
        }
    }
    return nil
}

add_reaction :: proc(message: ^Message, label: string) {
    for i in 0 ..< message.reaction_n {
        if message.reactions[i].label == label {
            message.reactions[i].count += 1
            message.reactions[i].pop = 1
            return
        }
    }
    if message.reaction_n < len(message.reactions) {
        message.reactions[message.reaction_n] = Reaction{label = label, count = 1, pop = 1}
        message.reaction_n += 1
        measure_message(message)
    }
}

// =============================================================================
// Rumour callbacks ("Receipt Cashed")
// =============================================================================

schedule_rumour_resolutions :: proc() {
    delay: f32 = 6
    for &record in g.receipts {
        if record.cashed || record.rumour < 0 || g.rumour_resolved[record.rumour] {
            continue
        }
        if rand.float32() < 0.65 || g.day == DAY_COUNT - 1 {
            g.rumour_resolved[record.rumour] = true
            rumour := RUMOURS[record.rumour]
            headline := g.rumour_truth[record.rumour] ? rumour.confirmed : rumour.debunked
            schedule(Pending_Event{at = delay, kind = .Spawn_Message, author = AUTHOR_NEWSBOT, text = headline, msg_kind = .News, rumour = record.rumour})
            schedule(Pending_Event{at = delay + 1.6, kind = .Post_Receipt, rumour = record.rumour})
            delay += 9 + rand.float32() * 8
        }
    }
}

cash_receipt :: proc(rumour: int) {
    for &record in g.receipts {
        if record.rumour != rumour || record.cashed {
            continue
        }
        record.cashed = true

        confirmed := g.rumour_truth[rumour]
        label := confirmed ? "CALLED IT. receipt from earlier this week:" : "aged like milk. receipt from earlier this week:"
        message := post_message(AUTHOR_YOU, .Called_It, label)
        message.quoted_author = record.author
        message.quoted_text = strings.clone(record.text, g.day_alloc)
        message.quoted_minute = record.minute
        message.quoted_label = strings.clone(fmt.tprintf("%s, %s", DAY_NAMES[record.day], format_clock(record.minute)), g.day_alloc)
        measure_message(message)

        points := confirmed ? 750 : 75
        award_points(points, message)
        if confirmed {
            unlock(.Called_It)
            float_text(fmt.tprintf("RECEIPT CASHED +%d", int(f32(points) * bloom_multiplier())), {TEXT_X + 200, FEED_Y + FEED_H - 60}, COL_GOOD)
            schedule(Pending_Event{at = 1.2, kind = .Reply, author = record.author, text = "how do you STILL have that"})
            spawn_confetti()
        } else {
            unlock(.Aged_Like_Milk)
            float_text("aged like milk +75", {TEXT_X + 200, FEED_Y + FEED_H - 60}, COL_WARN)
            schedule(Pending_Event{at = 1.2, kind = .Reply, author = record.author, text = "see, this is why i said don't quote me"})
        }
        for i in 0 ..< 3 + rand.int_max(4) {
            schedule(Pending_Event{at = 0.4 + f32(i) * 0.35, kind = .Add_Reaction, message_id = message.id, text = confirmed ? ":100:" : ":milk_glass:"})
        }
        return
    }
}

// =============================================================================
// Scoring helpers
// =============================================================================

award_points :: proc(base: int, message: ^Message = nil) {
    points := int(f32(base) * bloom_multiplier())
    g.score += points
    g.stats.score += points
    g.week_stats.score += points
}

// =============================================================================
// Per-frame update while playing
// =============================================================================

update_playing :: proc(raw_dt: f32) {
    time_scale: f32 = g.snip.active ? 0.3 : 1.0
    dt := raw_dt * time_scale

    g.day_time += dt

    if !g.snip.active {
        g.spawn_timer -= dt
        if g.spawn_timer <= 0 {
            plan_next_message()
            g.spawn_timer = day_spawn_interval()
        }
    }

    // Friday showcase burst
    if g.day == DAY_COUNT - 1 && !g.showcase_live && g.day_time > DAY_LENGTH * 0.4 && g.day_time < DAY_LENGTH * 0.75 {
        g.showcase_live = true
        post_message(AUTHOR_NEWSBOT, .Bot, "LIVE NOW: The Somewhat Summer Showcase. Brace for takes.")
    } else if g.showcase_live && g.day_time >= DAY_LENGTH * 0.75 {
        g.showcase_live = false
        post_message(AUTHOR_NEWSBOT, .Bot, "The showcase has ended. 3 games announced, 40 minutes of ads. Classic.")
    }

    // Bloom Bro has opinions about your settings
    g.bloom_remark_t -= dt
    if g.bloom_remark_t <= 0 {
        g.bloom_remark_t = 25 + rand.float32() * 20
        line: string
        if save.bloom_level < BLOOM_ULTRA {
            line = rand.choice(BLOOM_LOW_LINES[:])
        } else if save.bloom_level >= BLOOM_BRO_MODE {
            line = rand.choice(BLOOM_HIGH_LINES[:])
        } else {
            line = rand.choice(BLOOM_ANY_LINES[:])
        }
        schedule(Pending_Event{at = 0, kind = .Spawn_Message, author = BLOOM_BRO, text = line, msg_kind = .Chat, rumour = -1})
    }

    // Process due events (in order)
    for i := 0; i < len(g.events); {
        event := g.events[i]
        if event.at > g.day_time {
            i += 1
            continue
        }
        ordered_remove(&g.events, i)
        run_event(event)
    }

    if g.typing_t > 0 {
        g.typing_t -= dt
    }

    // DQMOT timers
    for &message in g.messages {
        message.appear = min(message.appear + raw_dt * 5, 1)
        for i in 0 ..< message.reaction_n {
            message.reactions[i].pop = max(message.reactions[i].pop - raw_dt * 4, 0)
        }

        if (message.kind != .DQMOT && message.kind != .Fan_Game) || message.state != .Live {
            continue
        }
        message.timer -= dt
        if message.timer <= 0 {
            expire_message(&message)
        }
    }

    reacted := g.screen == .Playing && !chat.focused && update_reaction_input()
    react_ui.consumed = reacted
    if viewing_main() && !side.status_open && !input_menu.open && !input_menu.consumed && !reacted {
        update_snip(raw_dt)
    }
    update_side(raw_dt)
    autotest_step()

    if g.day_time >= DAY_LENGTH && !g.snip.active && len(g.events) == 0 || g.day_time >= DAY_LENGTH + 8 {
        end_day()
    }
}

run_event :: proc(event: Pending_Event) {
    switch event.kind {
    case .Spawn_Message:
        if event.author == g.typing_author {
            g.typing_t = 0
        }
        post_message(event.author, event.msg_kind, event.text, event.rumour)
    case .Add_Reaction:
        if message := find_message(event.message_id); message != nil {
            add_reaction(message, event.text)
            award_points(5)
            audio_play(.Blip)
        }
    case .Reply:
        post_message(event.author, is_bot(event.author) ? .Bot : .Chat, event.text)
    case .Typing:
        g.typing_author = event.author
        g.typing_t = 1.0
    case .Post_Receipt:
        cash_receipt(event.rumour)
    case .Takedown:
        if message := find_message(event.message_id); message != nil {
            take_down(message)
        }
    }
}

// The Legal Department removes a message (or the screenshot inside a receipt).
take_down :: proc(message: ^Message) {
    if message.takedown {
        return
    }
    message.takedown = true
    is_your_receipt := has_card(message) && message.author == AUTHOR_YOU
    if has_card(message) {
        message.quoted_text = "(screenshot removed: copyright claim) :scales:"
    }
    measure_message(message)
    // Posting can shift the message array, so 'message' is not touched after this
    if is_your_receipt {
        unlock(.Content_IDd)
        post_message(AUTHOR_LEGAL, .Bot, CONTENT_ID_LINE)
        float_text("CONTENT ID'D (you keep the points)", {TEXT_X + 260, FEED_Y + FEED_H - 80}, COL_BAD)
    } else if !has_card(message) {
        post_message(AUTHOR_LEGAL, .Bot, rand.choice(LEGAL_TAKEDOWN_LINES[:]))
    }
    g.shake = 0.25
    audio_play(.Whoosh)
}

expire_message :: proc(message: ^Message) {
    if message.kind == .Fan_Game {
        message.state = .Deleted
        take_down(message)
        return
    }
    if rand.float32() < 0.5 {
        message.state = .Deleted
        g.shake = 0.35
        audio_play(.Whoosh)
    } else {
        message.state = .Edited
        message.text = strings.clone(rand.choice(EDIT_LINES[:]), g.day_alloc)
    }
    measure_message(message)

    g.stats.missed += 1
    if g.combo >= 3 {
        float_text(fmt.tprintf("combo lost (x%d)", g.combo), {TEXT_X + 300, message.y + 10}, COL_BAD)
    }
    g.combo = 0

    if rand.float32() < 0.45 {
        replier := rand.float32() < 0.5 ? LOU : pick_poster(message.author)
        schedule(Pending_Event{at = 1.0 + rand.float32(), kind = .Reply, author = replier, text = rand.choice(MISS_LINES[:])})
    }
}

end_day :: proc() {
    g.snip = {}
    if g.stats.receipts == 0 {
        unlock(.Lurker_Energy)
    }
    if save.bloom_level == BLOOM_LEVEL_COUNT - 1 && g.stats.bloom_min == BLOOM_LEVEL_COUNT - 1 {
        unlock(.Staring_Into_The_Sun)
    }
    if g.day == DAY_COUNT - 1 {
        unlock(.TGIF)
    }

    g.week_stats.receipts += g.stats.receipts
    g.week_stats.clean += g.stats.clean
    g.week_stats.missed += g.stats.missed
    g.week_stats.best_combo = max(g.week_stats.best_combo, g.stats.best_combo)
    g.week_stats.bloom_min = min(g.week_stats.bloom_min, g.stats.bloom_min)
    for i in 0 ..< len(CAST) {
        g.week_stats.quoted_count[i] += g.stats.quoted_count[i]
    }
    if g.stats.best_points > g.week_stats.best_points {
        g.week_stats.best_points = g.stats.best_points
        g.week_stats.best_author = g.stats.best_author
        g.week_stats.best_text = strings.clone(g.stats.best_text, g.week_alloc)
    }
    // Copy the day's best quote into week memory before the day arena resets
    g.stats.best_text = strings.clone(g.stats.best_text, g.week_alloc)

    g.screen = .Results
    audio_play(.Whoosh)
}

finish_week :: proc() {
    unlock(.Full_Week)
    if g.week_stats.bloom_min >= BLOOM_ULTRA {
        unlock(.Bloom_Bro_Approved)
    }
    if g.week_stats.score > save.high_score {
        save.high_score = g.week_stats.score
    }
    save.weeks_played += 1
    save_write()
    g.screen = .Week_Over
}

// =============================================================================
// Floating text + confetti (juice)
// =============================================================================

Floater :: struct {
    text:   string,
    pos:    Vector2,
    colour: Colour,
    t:      f32,
}

Confetti :: struct {
    pos, vel: Vector2,
    colour:   Colour,
    t:        f32,
    spin:     f32,
}

floaters: [dynamic]Floater
confetti: [dynamic]Confetti

float_text :: proc(text: string, pos: Vector2, colour: Colour) {
    append(&floaters, Floater{text = strings.clone(text), pos = pos, colour = colour, t = 0})
}

spawn_confetti :: proc() {
    colours := [?]Colour{COL_ACCENT, COL_GOOD, COL_LINK, COL_WARN, {236, 112, 99, 255}, {187, 143, 206, 255}}
    for _ in 0 ..< 140 {
        append(&confetti, Confetti{
            pos    = {f32(VIRTUAL_W) * 0.5 + (rand.float32() - 0.5) * 300, f32(VIRTUAL_H) + 10},
            vel    = {(rand.float32() - 0.5) * 900, -500 - rand.float32() * 700},
            colour = rand.choice(colours[:]),
            spin   = rand.float32() * 360,
        })
    }
}

update_juice :: proc(dt: f32) {
    for i := 0; i < len(floaters); {
        floaters[i].t += dt
        floaters[i].pos.y -= dt * 40
        if floaters[i].t > 1.6 {
            delete(floaters[i].text)
            unordered_remove(&floaters, i)
        } else {
            i += 1
        }
    }
    for i := 0; i < len(confetti); {
        c := &confetti[i]
        c.t += dt
        c.vel.y += 1200 * dt
        c.vel.x *= 1 - dt * 0.8
        c.pos += c.vel * dt
        c.spin += dt * 400
        if c.t > 3 {
            unordered_remove(&confetti, i)
        } else {
            i += 1
        }
    }
    g.shake = max(g.shake - dt, 0)
    g.snip.flash = max(g.snip.flash - dt * 5, 0)
    g.snip.verdict_t = max(g.snip.verdict_t - dt, 0)
}
