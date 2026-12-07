package bravofoxtrot

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strings"

import rlgl "vendor:raylib/rlgl"

import slate "../slate/src"

// =============================================================================
// Slash commands: the usual workspace ones, plus some that should not exist.
// Typing "/" in the chat box opens an autosuggest list of all of them.
// =============================================================================

Command :: struct {
    name:        string,
    args:        string,
    description: string,
    egg:         bool,
    achievement: Achievement,
    run:         proc(args: string),
}

// Regular commands come first: their index is their slot in save.commands_used
COMMANDS := [?]Command {
    {"help", "", "List the commands (the boring ones)", false, .Slash_First, cmd_help},
    {"shrug", "[message]", "Append a shrug to your message", false, .Slash_First, cmd_shrug},
    {"me", "[action]", "Narrate yourself in the third person", false, .Slash_First, cmd_me},
    {"status", "", "Set your status", false, .Slash_First, cmd_status},
    {"away", "", "Set yourself as away", false, .Slash_First, cmd_away},
    {"lunch", "", "Lunch, 30 mins", false, .Slash_First, cmd_lunch},
    {"topic", "[text]", "Set the channel topic", false, .Slash_First, cmd_topic},
    {"invite", "[name]", "Invite someone to #bravofoxtrot", false, .Slash_First, cmd_invite},
    {"leave", "", "Leave #bravofoxtrot", false, .Slash_First, cmd_leave},
    {"mute", "", "Mute this channel", false, .Slash_First, cmd_mute},
    {"remind", "[what]", "Set a reminder", false, .Slash_First, cmd_remind},
    {"giphy", "[search]", "Post a GIF", false, .Slash_First, cmd_giphy},
    {"poll", "[question]", "Ask the channel a question", false, .Slash_First, cmd_poll},
    {"dm", "[name]", "Open a direct message", false, .Slash_First, cmd_dm},
    {"who", "", "List who's in the channel", false, .Slash_First, cmd_who},
    // Easter eggs
    {"flip", "", "Turn the workspace upside down", true, .Cmd_Flip, cmd_flip},
    {"barrelroll", "", "Perform a legally distinct aerial manoeuvre", true, .Cmd_Barrel_Roll, cmd_barrel_roll},
    {"enhance", "", "Enhance. Enhance. ENHANCE.", true, .Cmd_Enhance, cmd_enhance},
    {"rm", "-rf", "Delete everything. What could go wrong", true, .Cmd_Rmrf, cmd_rmrf},
    {"sudo", "[anything]", "Do it, but with authority", true, .Cmd_Sudo, cmd_sudo},
    {"earthquake", "", "Shake things up", true, .Cmd_Earthquake, cmd_earthquake},
    {"touchgrass", "", "Go outside, briefly", true, .Cmd_Touch_Grass, cmd_touch_grass},
    {"bloom", "", "Look directly at the sun", true, .Cmd_Bloom, cmd_bloom},
    {"halo", "", "Skip the cutscene", true, .Cmd_Halo, cmd_halo},
    {"dmca", "", "File a copyright claim against the channel", true, .Cmd_Dmca, cmd_dmca},
    {"exit", "", "Leave the app", true, .Cmd_Exit, cmd_exit},
    {"ping", "", "Check the connection", true, .Cmd_Ping, cmd_ping},
    {"ratio", "", "Get ratio'd. On purpose.", true, .Cmd_Ratio, cmd_ratio},
    {"summon", "[name]", "Perform a summoning ritual", true, .Cmd_Summon, cmd_summon},
    {"coffee", "", "Make a round for the office", true, .Cmd_Coffee, cmd_coffee},
    {"quote", "", "Auto-screenshot the last hot take", true, .Cmd_Aimbot, cmd_quote},
    {"konami", "", "Up up down down left right left right", true, .Cmd_Konami, cmd_konami},
    {"patchnotes", "", "Read today's patch notes", true, .Cmd_Patch_Notes, cmd_patch_notes},
    {"reboot", "", "Turn the channel off and on again", true, .Cmd_Reboot, cmd_reboot},
    {"gravity", "", "Remember that gravity exists", true, .Cmd_Gravity, cmd_gravity},
}

REGULAR_COMMAND_COUNT :: 15

// -----------------------------------------------------------------------------
// Running commands
// -----------------------------------------------------------------------------

find_command :: proc(name: string) -> int {
    for command, i in COMMANDS {
        if command.name == name {
            return i
        }
    }
    return -1
}

split_command :: proc(text: string) -> (name, args: string) {
    body := text[1:]
    if space := strings.index_byte(body, ' '); space >= 0 {
        return strings.to_lower(body[:space], context.temp_allocator), strings.trim_space(body[space + 1:])
    }
    return strings.to_lower(body, context.temp_allocator), ""
}

run_command :: proc(text: string) {
    name, args := split_command(text)
    index := find_command(name)
    if index < 0 {
        workbot(fmt.tprintf("\"/%s\" is not a command. (yet. don't quote me on that)", name))
        return
    }

    unlock(.Slash_First)
    command := COMMANDS[index]
    if command.egg {
        unlock(command.achievement)
    } else if index < len(save.commands_used) && !save.commands_used[index] {
        save.commands_used[index] = true
        save_write()
        all := true
        for i in 0 ..< REGULAR_COMMAND_COUNT {
            all &&= save.commands_used[i]
        }
        if all {
            unlock(.Power_User)
        }
    }
    audio_play(command.egg ? .Whoosh : .Click)
    command.run(args)
}

workbot :: proc(text: string) {
    post_message(AUTHOR_WORKBOT, .Bot, text)
}

say_later :: proc(at: f32, author: int, text: string) {
    schedule(Pending_Event{at = at, kind = .Reply, author = author, text = text})
}

cast_by_name :: proc(query: string) -> int {
    lower := strings.to_lower(strings.trim_left(query, "@"), context.temp_allocator)
    if len(lower) == 0 {
        return -1
    }
    for member, i in CAST {
        if strings.contains(strings.to_lower(member.name, context.temp_allocator), lower) {
            return i
        }
    }
    return -1
}

// --- Regular ---------------------------------------------------------------

cmd_help :: proc(args: string) {
    builder := strings.builder_make(context.temp_allocator)
    strings.write_string(&builder, "Commands:")
    for i in 0 ..< REGULAR_COMMAND_COUNT {
        fmt.sbprintf(&builder, " /%s", COMMANDS[i].name)
    }
    strings.write_string(&builder, ". Some commands are not listed. Don't quote me on that.")
    workbot(strings.to_string(builder))
}

cmd_shrug :: proc(args: string) {
    post_message(AUTHOR_YOU, .Chat, len(args) > 0 ? fmt.tprintf("%s \\_(o_o)_/", args) : "\\_(o_o)_/")
}

cmd_me :: proc(args: string) {
    if len(args) == 0 {
        workbot("/me what? you have to actually do something")
        return
    }
    post_message(AUTHOR_YOU, .Chat, fmt.tprintf("*%s*", args))
    if rand.float32() < 0.5 {
        say_later(1.2, pick_poster(), "why are you narrating")
    }
}

cmd_status :: proc(args: string) {
    side.status_open = true
}

cmd_away :: proc(args: string) {
    set_status(len(STATUSES) - 1)
}

cmd_lunch :: proc(args: string) {
    set_status(1)
}

cmd_topic :: proc(args: string) {
    if len(args) == 0 {
        workbot(fmt.tprintf("The topic is: %s", channel_topic()))
        return
    }
    fx.topic = strings.clone(args, g.week_alloc)
    workbot(fmt.tprintf("you set the channel topic: %s", args))
    say_later(1.4, MORGAN, "who changed the topic")
}

cmd_invite :: proc(args: string) {
    member := cast_by_name(args)
    if member < 0 {
        workbot("Invite who? Everyone is already here. Everyone is always here.")
        return
    }
    workbot(fmt.tprintf("%s is already in #bravofoxtrot. %s has always been in #bravofoxtrot.", CAST[member].name, CAST[member].name))
}

cmd_leave :: proc(args: string) {
    workbot("You can't leave #bravofoxtrot. You've tried before. We have receipts. :receipt:")
}

cmd_mute :: proc(args: string) {
    workbot("#bravofoxtrot muted for 1 hour. Notifications will now arrive slightly quieter.")
    say_later(1.0, LENNY, "BIG NEWS EVERYONE (sorry, were you muted?)")
}

cmd_remind :: proc(args: string) {
    workbot(fmt.tprintf("OK, I'll remind you about \"%s\" never.", len(args) > 0 ? args : "that"))
}

cmd_giphy :: proc(args: string) {
    query := len(args) > 0 ? args : "something"
    post_message(AUTHOR_YOU, .Chat, fmt.tprintf("[GIF: %s] (imagine it. it's the one you're thinking of)", query))
    say_later(1.1, pick_poster(), "the gif didn't load but i laughed anyway")
}

cmd_poll :: proc(args: string) {
    question := len(args) > 0 ? args : "is bloom good?"
    poll := post_message(AUTHOR_YOU, .Chat, fmt.tprintf("POLL: %s  (react :fire: for yes, :skull: for no)", question))
    for i in 0 ..< 7 {
        schedule(Pending_Event{at = 0.6 + f32(i) * 0.35, kind = .Add_Reaction, message_id = poll.id, text = rand.float32() < 0.5 ? ":fire:" : ":skull:"})
    }
    say_later(3.2, ANDY, "well, actually, this poll is not statistically significant")
}

cmd_dm :: proc(args: string) {
    member := cast_by_name(args)
    if member < 0 {
        workbot("DM who? Try /dm lou (Lou won't reply, but still)")
        return
    }
    open_view(.DM, member)
}

cmd_who :: proc(args: string) {
    builder := strings.builder_make(context.temp_allocator)
    strings.write_string(&builder, "In #bravofoxtrot:")
    for member, i in CAST {
        fmt.sbprintf(&builder, "%s %s", i == 0 ? "" : ",", member.name)
    }
    strings.write_string(&builder, ", and you (unfortunately).")
    workbot(strings.to_string(builder))
}

// --- Easter eggs -------------------------------------------------------------

cmd_flip :: proc(args: string) {
    fx.flip_t = FLIP_TIME
    workbot("Workspace flipped. Your mouse has been flipped too, for fairness.")
    say_later(1.5, LENNY, "my source in australia says this is normal")
}

cmd_barrel_roll :: proc(args: string) {
    fx.roll_t = ROLL_TIME
    say_later(1.8, AUTHOR_LEGAL, "That manoeuvre is trademarked by a fox. Please describe it as 'a spin'.")
}

cmd_enhance :: proc(args: string) {
    fx.enhance_t = ENHANCE_TIME
    fx.enhance_at = g.mouse
    say_later(1.2, ANDY, "well, actually, you can't add pixels that aren't there")
}

cmd_rmrf :: proc(args: string) {
    if !strings.contains(args, "rf") {
        workbot("rm: missing operand. (you know which flags you want. don't pretend.)")
        return
    }
    fx.rmrf_t = RMRF_TIME
    g.shake = max(g.shake, 0.3)
    workbot("rm: removing everything in #bravofoxtrot... done.")
    say_later(1.6, LOU, "did anyone get that before it was deleted?")
    say_later(RMRF_TIME + 0.2, MORGAN, "restored from backup. please stop.")
}

cmd_sudo :: proc(args: string) {
    workbot("you are not in the sudoers file. This incident will be reported.")
    say_later(1.5, MORGAN, "reported.")
}

cmd_earthquake :: proc(args: string) {
    if save.no_shake {
        say_later(0.6, MORGAN, "screen shake is turned off in your settings, so please imagine the channel shaking. very scary. lots of rumbling.")
        return
    }
    g.shake = 2.4
    say_later(0.8, FRAN, "MY MONITOR FELL OFF THE DESK")
    say_later(1.8, BLOOM_BRO, "the bloom is shaking too. beautiful")
}

cmd_touch_grass :: proc(args: string) {
    fx.grass_t = GRASS_TIME
    say_later(1.0, MORGAN, "proud of you")
    say_later(GRASS_TIME - 0.5, HAYDEN, "back already? how was outside")
}

cmd_bloom :: proc(args: string) {
    fx.bloom_t = BLOOM_TIME
    say_later(0.8, BLOOM_BRO, "YES. YES. THIS IS WHAT I'VE BEEN SAYING :sunny: :sunny: :sunny:")
    say_later(2.6, FRAN, "i can't see. i can't see anything")
}

cmd_halo :: proc(args: string) {
    canyon_enter()
}

cmd_dmca :: proc(args: string) {
    fx.dmca_t = DMCA_TIME
    say_later(1.0, AUTHOR_LEGAL, "We appreciate you saving us the paperwork. :scales:")
    say_later(DMCA_TIME, ANDY, "well, actually, you can't file a claim against yourself. ...can you?")
}

cmd_exit :: proc(args: string) {
    workbot("There is no exit. Have you tried :q! ? (that doesn't work either)")
    say_later(1.4, LOU, "i've been trying to leave since 2019")
}

cmd_ping :: proc(args: string) {
    workbot("pong")
    order := [?]int{PAM, FRAN, HAYDEN, BLOOM_BRO, ANDY, LENNY, MORGAN}
    for member, i in order {
        say_later(0.4 + f32(i) * 0.3, member, "pong")
    }
    say_later(0.4 + f32(len(order)) * 0.3 + 1.2, LOU, "...pong")
}

cmd_ratio :: proc(args: string) {
    ratio := post_message(AUTHOR_YOU, .Chat, "ratio")
    labels := [?]string{":skull:", ":fire:", ":100:", ":joy:", ":clown:", ":eyes:"}
    for i in 0 ..< 30 {
        schedule(Pending_Event{at = 0.3 + f32(i) * 0.12, kind = .Add_Reaction, message_id = ratio.id, text = labels[i % len(labels)]})
    }
    say_later(2.4, ANDY, "you can't ratio nobody. you replied to nothing. you ratio'd the void")
}

cmd_summon :: proc(args: string) {
    member := cast_by_name(args)
    if member < 0 {
        member = LOU
    }
    schedule(Pending_Event{at = 0.3, kind = .Typing, author = member})
    if member == LOU {
        say_later(1.4, LOU, "i have been here the whole time")
    } else {
        say_later(1.4, member, "who summoned me. i was in the middle of a take")
    }
}

cmd_coffee :: proc(args: string) {
    for i in 0 ..< 6 {
        say_later(0.4 + f32(i) * 0.4, i == 3 ? LOU : pick_poster(), i == 3 ? "decaf please" : ":coffee:")
    }
    say_later(3.2, FRAN, "this coffee is running at 30fps")
}

cmd_quote :: proc(args: string) {
    say_later(0.6, MORGAN, "auto-screenshotting is an aimbot. we have anti-cheat here. (it's me. i'm the anti-cheat)")
}

cmd_konami :: proc(args: string) {
    fx.caps_t = CAPS_TIME
    float_text("+30 LIVES", {TEXT_X + 260, FEED_Y + FEED_H - 80}, COL_WARN)
    spawn_confetti()
    say_later(0.8, HAYDEN, "why is everyone yelling")
    say_later(2.0, PAM, "patch notes: caps lock is now mandatory")
}

cmd_patch_notes :: proc(args: string) {
    notes := [?]string {
        "Patch 1.0.4: Bloom increased by 40%. Removed the floor (it was unused). Fixed a bug where players were having fun.",
        "Patch 1.0.5: Reduced the size of the sun. Increased the size of the sun. Added a second sun.",
        "Patch 1.0.6: Lurker Lou now has a 0.5% chance to speak. Screenshots are now 4% more legally binding.",
        "Patch 1.0.7: The Legal Department has been nerfed. (Legal has appealed. The nerf has been reverted.)",
    }
    say_later(0.5, PAM, rand.choice(notes[:]))
}

cmd_reboot :: proc(args: string) {
    fx.reboot_t = REBOOT_TIME
    say_later(REBOOT_TIME + 0.3, AUTHOR_WORKBOT, "#bravofoxtrot has rebooted. Nothing was fixed.")
}

cmd_gravity :: proc(args: string) {
    fx.gravity_t = GRAVITY_TIME
    say_later(1.2, ANDY, "well, actually, messages don't have mass")
    say_later(GRAVITY_TIME, PAM, "gravity has been patched out")
}

// -----------------------------------------------------------------------------
// Effects
// -----------------------------------------------------------------------------

FLIP_TIME :: 7.0
ROLL_TIME :: 1.6
ENHANCE_TIME :: 4.5
RMRF_TIME :: 4.5
GRASS_TIME :: 6.0
BLOOM_TIME :: 8.0
DMCA_TIME :: 5.0
CAPS_TIME :: 20.0
REBOOT_TIME :: 3.2
GRAVITY_TIME :: 6.0

fx: struct {
    flip_t:     f32,
    roll_t:     f32,
    enhance_t:  f32,
    enhance_at: Vector2,
    rmrf_t:     f32,
    grass_t:    f32,
    bloom_t:    f32,
    dmca_t:     f32,
    caps_t:     f32,
    reboot_t:   f32,
    gravity_t:  f32,
    topic:      string,
}

update_command_fx :: proc(dt: f32) {
    fx.flip_t = max(fx.flip_t - dt, 0)
    fx.roll_t = max(fx.roll_t - dt, 0)
    fx.enhance_t = max(fx.enhance_t - dt, 0)
    fx.rmrf_t = max(fx.rmrf_t - dt, 0)
    fx.grass_t = max(fx.grass_t - dt, 0)
    fx.bloom_t = max(fx.bloom_t - dt, 0)
    fx.dmca_t = max(fx.dmca_t - dt, 0)
    fx.caps_t = max(fx.caps_t - dt, 0)
    fx.reboot_t = max(fx.reboot_t - dt, 0)
    fx.gravity_t = max(fx.gravity_t - dt, 0)
}

reset_command_fx :: proc() {
    fx = {}
}

channel_topic :: proc() -> string {
    return len(fx.topic) > 0 ? fx.topic : "gaming news, takes, and receipts  |  don't quote me on that"
}

effective_bloom_level :: proc() -> int {
    return fx.bloom_t > 0 ? BLOOM_LEVEL_COUNT - 1 : save.bloom_level
}

smooth01 :: proc(x: f32) -> f32 {
    t := clamp(x, 0, 1)
    return t * t * (3 - 2 * t)
}

// Ramps 0 -> 1 over `ramp` seconds at the start and back to 0 at the end of an effect
fx_envelope :: proc(remaining, total, ramp: f32) -> f32 {
    if remaining <= 0 {
        return 0
    }
    return smooth01(min(total - remaining, remaining) / ramp)
}

fx_screen_transform :: proc() -> (angle, zoom: f32, focus: Vector2) {
    angle = 180 * fx_envelope(fx.flip_t, FLIP_TIME, 0.6)
    if fx.roll_t > 0 {
        angle += 360 * smooth01(1 - fx.roll_t / ROLL_TIME)
    }
    zoom = 1 + 1.6 * fx_envelope(fx.enhance_t, ENHANCE_TIME, 0.5)
    focus = zoom != 1 ? fx.enhance_at : Vector2{f32(VIRTUAL_W) * 0.5, f32(VIRTUAL_H) * 0.5}
    return
}

// Wraps the final draw of the scene to the window; returns true if a matrix was pushed
begin_screen_fx :: proc(destination: Rectangle) -> bool {
    angle, zoom, focus := fx_screen_transform()
    if angle == 0 && zoom == 1 {
        return false
    }
    pivot := Vector2{destination.x + focus.x / f32(VIRTUAL_W) * destination.width, destination.y + focus.y / f32(VIRTUAL_H) * destination.height}
    rlgl.DrawRenderBatchActive()
    rlgl.PushMatrix()
    rlgl.Translatef(pivot.x, pivot.y, 0)
    rlgl.Rotatef(angle, 0, 0, 1)
    rlgl.Scalef(zoom, zoom, 1)
    rlgl.Translatef(-pivot.x, -pivot.y, 0)
    return true
}

end_screen_fx :: proc(pushed: bool) {
    if pushed {
        rlgl.DrawRenderBatchActive()
        rlgl.PopMatrix()
    }
}

// Maps a mouse position through the inverse screen transform, so flipped and
// enhanced screens still click where you'd expect
unproject_screen_fx :: proc(point: Vector2) -> Vector2 {
    angle, zoom, focus := fx_screen_transform()
    if angle == 0 && zoom == 1 {
        return point
    }
    radians := -angle * math.PI / 180
    d := (point - focus) / zoom
    c, s := math.cos(radians), math.sin(radians)
    return focus + Vector2{d.x * c - d.y * s, d.x * s + d.y * c}
}

// How far a message has fallen under /gravity (0 when gravity is off)
gravity_drop :: proc(message: ^Message) -> f32 {
    if fx.gravity_t <= 0 {
        return 0
    }
    elapsed := GRAVITY_TIME - fx.gravity_t
    // Each message lets go at a slightly different moment; all float back up at the end
    delay := f32(u32(message.id) * 2654435761 % 1000) / 1000 * 0.8
    fall := max(elapsed - delay, 0)
    drop := min(0.5 * 1400 * fall * fall, f32(VIRTUAL_H))
    if fx.gravity_t < 0.8 {
        drop *= smooth01(fx.gravity_t / 0.8)
    }
    return drop
}

// ALL CAPS while /konami is active, leaving :emoji: names intact
shout :: proc(text: string) -> string {
    bytes := transmute([]u8)strings.clone(text, context.temp_allocator)
    in_emoji := false
    for &b, i in bytes {
        if b == ':' {
            // an emoji name is :lower_case: with no spaces before the closing colon
            if !in_emoji {
                close := strings.index_byte(string(bytes[i + 1:]), ':')
                space := strings.index_byte(string(bytes[i + 1:]), ' ')
                in_emoji = close > 0 && (space < 0 || space > close)
            } else {
                in_emoji = false
            }
            continue
        }
        if !in_emoji && b >= 'a' && b <= 'z' {
            b -= 32
        }
    }
    return string(bytes)
}

hash01 :: proc(n: int) -> f32 {
    return f32((u32(n) * 2654435761 + 12345) % 10000) / 10000
}

// Overlays drawn in layout space on top of the whole game
draw_command_fx :: proc() {
    w := f32(VIRTUAL_W)
    h := f32(VIRTUAL_H)

    if fx.dmca_t > 0 && g.screen == .Playing {
        a := fx_envelope(fx.dmca_t, DMCA_TIME, 0.3)
        feed := Rectangle{SIDEBAR_W, HEADER_H, FEED_W, h - HEADER_H}
        slate.draw_rectangle(feed, {14, 16, 19, u8(235 * a)})
        cx := SIDEBAR_W + FEED_W * 0.5
        text_centred(font_black, "This channel has been removed", {cx, 280}, 34, with_alpha(COL_BAD, u8(255 * a)))
        text_centred(font_regular, "in response to a copyright claim by: you (@receipts)", {cx, 330}, 18, {220, 223, 228, u8(255 * a)})
        text_centred(font_regular, "The claimant and the defendant are the same person. Legal is thrilled.", {cx, 360}, 15, {140, 146, 156, u8(255 * a)})
    }

    if fx.grass_t > 0 {
        a := fx_envelope(fx.grass_t, GRASS_TIME, 1.2)
        for i in 0 ..< 220 {
            x := hash01(i) * (w + 40) - 20
            height := (60 + hash01(i + 999) * 260) * a
            sway := sin32(g.time * 2 + f32(i) * 0.7) * 14 * a
            shade := u8(110 + hash01(i + 77) * 100)
            base := Vector2{x, h + 4}
            slate.draw_triangle(base + {sway, -height}, base + {-9, 0}, base + {9, 0}, {40, shade, 60, 255})
        }
        if a > 0.6 {
            text_centred(font_black, "touching grass...", {w * 0.5, h - 160}, 30, {255, 255, 255, u8(255 * (a - 0.6) / 0.4)})
        }
    }

    if fx.reboot_t > 0 {
        slate.draw_rectangle(Rectangle{0, 0, w, h}, {0, 0, 0, 255})
        elapsed := REBOOT_TIME - fx.reboot_t
        lines := [?]string {
            "BRAVO-OS BIOS v0.0.1 (don't quote me on that)",
            "Checking memory........ 640K (should be enough for anyone)",
            "Detecting bloom........ YES",
            "Loading takes.......... 9001 takes loaded",
            "Mounting /receipts..... OK",
            "Starting #bravofoxtrot.",
        }
        for line, i in lines {
            if elapsed > f32(i) * 0.4 {
                draw_label(font_regular, line, {40, 40 + f32(i) * 26}, 18, {180, 220, 180, 255})
            }
        }
        if int(g.time * 3) % 2 == 0 {
            slate.draw_rectangle(Rectangle{40, 40 + f32(len(lines)) * 26 + 4, 12, 18}, {180, 220, 180, 255})
        }
    }
}

// -----------------------------------------------------------------------------
// Autosuggest
// -----------------------------------------------------------------------------

SUGGEST_MAX :: 8
SUGGEST_ROW_H :: 30

suggest: struct {
    selected:   int,
    first:      int,
    last_mouse: Vector2,
}

// Commands whose names start with what's typed after the "/"
command_matches :: proc() -> [dynamic]int {
    matches := make([dynamic]int, context.temp_allocator)
    text := chat_text()
    if !chat.focused || len(text) == 0 || text[0] != '/' {
        return matches
    }
    name, _ := split_command(text)
    typed_args := strings.index_byte(text, ' ') >= 0
    for command, i in COMMANDS {
        if typed_args ? command.name == name : strings.has_prefix(command.name, name) {
            append(&matches, i)
        }
    }
    return matches
}

suggest_rect :: proc(count: int) -> Rectangle {
    input := input_rect()
    h := f32(min(count, SUGGEST_MAX)) * SUGGEST_ROW_H + 34
    return Rectangle{input.x, input.y - h - 8, 620, h}
}

suggest_row_rect :: proc(count, row: int) -> Rectangle {
    rect := suggest_rect(count)
    return Rectangle{rect.x + 6, rect.y + 28 + f32(row) * SUGGEST_ROW_H, rect.width - 12, SUGGEST_ROW_H}
}

complete_command :: proc(index: int) {
    completed := fmt.tprintf("/%s ", COMMANDS[index].name)
    copy(chat.buffer[:], completed)
    chat.length = len(completed)
}

// Handles arrow keys, Tab and clicks on the suggestion list. Returns the command
// Enter should run when what's typed isn't a full command name yet, or -1.
update_command_suggest :: proc() -> (enter_runs: int) {
    enter_runs = -1
    matches := command_matches()
    if len(matches) == 0 {
        suggest.selected = 0
        suggest.first = 0
        return
    }
    suggest.selected = clamp(suggest.selected, 0, len(matches) - 1)
    if slate.is_key_pressed(.DOWN) || slate.is_key_pressed_repeat(.DOWN) {
        suggest.selected = (suggest.selected + 1) % len(matches)
    }
    if slate.is_key_pressed(.UP) || slate.is_key_pressed_repeat(.UP) {
        suggest.selected = (suggest.selected + len(matches) - 1) % len(matches)
    }
    // keep the selection scrolled into view
    if suggest.selected < suggest.first {
        suggest.first = suggest.selected
    }
    if suggest.selected >= suggest.first + SUGGEST_MAX {
        suggest.first = suggest.selected - SUGGEST_MAX + 1
    }
    suggest.first = clamp(suggest.first, 0, max(len(matches) - SUGGEST_MAX, 0))

    // Hovering picks a row, but only when the mouse actually moves
    if g.mouse != suggest.last_mouse {
        suggest.last_mouse = g.mouse
        visible := min(len(matches) - suggest.first, SUGGEST_MAX)
        for row in 0 ..< visible {
            if point_in_rect(g.mouse, suggest_row_rect(len(matches), row)) {
                suggest.selected = suggest.first + row
            }
        }
    }

    if slate.is_key_pressed(.TAB) {
        complete_command(matches[suggest.selected])
    }

    name, _ := split_command(chat_text())
    if find_command(name) < 0 {
        enter_runs = matches[suggest.selected]
    }
    return
}

// True when a click landed on the suggestion list (and was used)
click_command_suggest :: proc() -> bool {
    matches := command_matches()
    if len(matches) == 0 || !point_in_rect(g.mouse, suggest_rect(len(matches))) {
        return false
    }
    visible := min(len(matches) - suggest.first, SUGGEST_MAX)
    for row in 0 ..< visible {
        if point_in_rect(g.mouse, suggest_row_rect(len(matches), row)) {
            complete_command(matches[suggest.first + row])
        }
    }
    return true
}

draw_command_suggest :: proc() {
    matches := command_matches()
    if len(matches) == 0 {
        return
    }
    rect := suggest_rect(len(matches))
    slate.draw_rectangle_rounded({rect.x + 3, rect.y + 5, rect.width, rect.height}, 0.06, 8, {0, 0, 0, 120})
    slate.draw_rectangle_rounded(rect, 0.06, 8, {30, 34, 40, 255})
    slate.draw_rectangle_rounded_outline(rect, 0.06, 8, 1, {70, 76, 86, 255})
    draw_label(font_bold, "COMMANDS", {rect.x + 14, rect.y + 8}, 12, COL_DIM)
    draw_label(font_regular, "Up/Down to pick  |  Tab to complete  |  Enter to run", {rect.x + 330, rect.y + 8}, 12, COL_DIM)

    visible := min(len(matches) - suggest.first, SUGGEST_MAX)
    for row in 0 ..< visible {
        index := matches[suggest.first + row]
        command := COMMANDS[index]
        row_rect := suggest_row_rect(len(matches), row)
        if suggest.first + row == suggest.selected {
            slate.draw_rectangle_rounded(row_rect, 0.25, 6, COL_SIDEBAR_HI)
        }
        name := fmt.tprintf("/%s", command.name)
        draw_label(font_bold, name, {row_rect.x + 10, row_rect.y + 6}, 16, COL_TEXT)
        name_w, _ := slate.measure_text(font_bold, name, 16)
        x := row_rect.x + 18 + name_w
        if len(command.args) > 0 {
            draw_label(font_regular, command.args, {x, row_rect.y + 7}, 14, COL_DIM)
            args_w, _ := slate.measure_text(font_regular, command.args, 14)
            x += args_w + 10
        }
        draw_label(font_regular, command.description, {max(x, row_rect.x + 230), row_rect.y + 7}, 14, {170, 176, 186, 255})
        if command.egg {
            done := save.unlocked[int(command.achievement)]
            tag := done ? "found" : "secret"
            tag_w, _ := slate.measure_text(font_bold, tag, 11)
            tag_rect := Rectangle{row_rect.x + row_rect.width - tag_w - 22, row_rect.y + 7, tag_w + 12, 17}
            slate.draw_rectangle_rounded(tag_rect, 0.5, 6, done ? Colour{50, 56, 64, 255} : COL_WARN)
            draw_label(font_bold, tag, {tag_rect.x + 6, tag_rect.y + 2}, 11, done ? COL_DIM : Colour{30, 30, 30, 255})
        }
    }
    if len(matches) > SUGGEST_MAX {
        draw_label(font_regular, fmt.tprintf("%d-%d of %d  (arrow keys scroll)", suggest.first + 1, suggest.first + visible, len(matches)), {rect.x + 110, rect.y + 8}, 12, COL_DIM)
    }
}
