package bravofoxtrot

import "core:fmt"
import "core:strings"

import slate "../slate/src"

Achievement :: enum {
    // Gameplay
    Receipts_Department,
    Pixel_Perfect,
    Context_Is_For_Cowards,
    Deleted_But_Not_Forgotten,
    I_Said_Dont,
    Quote_Collector,
    Mod_Abuse,
    Unsolicited,
    Receiptception,
    Called_It,
    Aged_Like_Milk,
    Combo_Ten,
    Lurker_Energy,
    TGIF,
    Full_Week,
    // Bloom
    Is_Bloom_On,
    Staring_Into_The_Sun,
    Bloom_Bro_Approved,
    Raytraced,
    // Mentions (type them in the chat box)
    Say_Unreal_Engine,
    Say_Bloom,
    Say_Halo,
    Say_Remaster,
    Say_Dont_Quote_Me,
    Say_Powered_By_Slate,
    Say_Titanfall,
    Say_Recomp,
    Say_GTA_VI,
    Say_Clanker,
    Say_WoW,
    Say_CoD,
    Say_Download_A_Car,
    Say_Heated_Seats,
    Say_Nintendo,
    Say_Emulation,
    Say_Copyright,
    Say_Plumber,
    // Copyright (gameplay)
    Preservation_Society,
    Content_IDd,
    // Hidden
    Dont_Quote_This_Achievement,
    // Hidden: Bravo Canyon
    Canyon_Found,
    Canyon_Receipt,
    Canyon_Scrapyard,
    // Slash commands
    Slash_First,
    Power_User,
    Cmd_Flip,
    Cmd_Barrel_Roll,
    Cmd_Enhance,
    Cmd_Rmrf,
    Cmd_Sudo,
    Cmd_Earthquake,
    Cmd_Touch_Grass,
    Cmd_Bloom,
    Cmd_Halo,
    Cmd_Dmca,
    Cmd_Exit,
    Cmd_Ping,
    Cmd_Ratio,
    Cmd_Summon,
    Cmd_Coffee,
    Cmd_Aimbot,
    Cmd_Konami,
    Cmd_Patch_Notes,
    Cmd_Reboot,
    Cmd_Gravity,
    Paste_Captioned,
}

Achievement_Section :: enum {
    Gameplay,
    Bloom,
    Mentions,
    Copyright,
    Hidden,
    Commands,
}

Achievement_Info :: struct {
    name:        string,
    description: string,
    section:     Achievement_Section,
    hidden:      bool,
}

ACHIEVEMENTS := [Achievement]Achievement_Info {
    .Receipts_Department       = {"Receipts Department", "Take your first clean screenshot", .Gameplay, false},
    .Pixel_Perfect             = {"Pixel Perfect", "A crop with 95% tightness or better", .Gameplay, false},
    .Context_Is_For_Cowards    = {"Context Is For Cowards", "Crop out the \"don't quote me\" part", .Gameplay, false},
    .Deleted_But_Not_Forgotten = {"Deleted But Not Forgotten", "Snip a message with under 0.3s before it vanishes", .Gameplay, false},
    .I_Said_Dont               = {"I Said DON'T", "Quote the same person 3 times in one day", .Gameplay, false},
    .Quote_Collector           = {"Quote Collector", "Quote every regular in the channel at least once", .Gameplay, false},
    .Mod_Abuse                 = {"Mod Abuse", "Screenshot Mod Morgan", .Gameplay, false},
    .Unsolicited               = {"Unsolicited", "Screenshot someone who said \"DO quote me\"", .Gameplay, false},
    .Receiptception            = {"Receiptception", "Screenshot your own screenshot", .Gameplay, true},
    .Called_It                 = {"Called It", "Cash a receipt: the rumour came true", .Gameplay, false},
    .Aged_Like_Milk            = {"Aged Like Milk", "A rumour you archived got debunked", .Gameplay, false},
    .Combo_Ten                 = {"Combo Breaker... Not", "Reach a x10 combo", .Gameplay, false},
    .Lurker_Energy             = {"Lurker Lou Energy", "Finish a day without a single screenshot", .Gameplay, false},
    .TGIF                      = {"TGIF", "Survive Showcase Friday", .Gameplay, false},
    .Full_Week                 = {"Full Week", "Complete Monday to Friday", .Gameplay, false},
    .Is_Bloom_On               = {"Is Bloom On?", "Change the bloom setting 20 times", .Bloom, false},
    .Staring_Into_The_Sun      = {"Staring Into The Sun", "Finish a day on max bloom", .Bloom, false},
    .Bloom_Bro_Approved        = {"Bloom Bro Approved", "Play a full week without dropping below Ultra bloom", .Bloom, false},
    .Raytraced                 = {"(raytraced)", "Tick the RTX-ish Bloom box. It does nothing.", .Bloom, false},
    .Say_Unreal_Engine         = {"Compiling Shaders (1/9001)", "Mention Unreal Engine", .Mentions, false},
    .Say_Bloom                 = {"Bloom Is A Lifestyle", "Mention bloom in the chat", .Mentions, false},
    .Say_Halo                  = {"Finish The Fight (Again)", "Mention Halo", .Mentions, false},
    .Say_Remaster              = {"Remaster Of The Remaster", "Mention a remake, remaster or Definitive Edition", .Mentions, false},
    .Say_Dont_Quote_Me         = {"Hoisted By Your Own Petard", "Say \"don't quote me\" yourself. Big mistake.", .Mentions, false},
    .Say_Powered_By_Slate      = {"Powered by Slate", "Give the engine a shout-out", .Mentions, false},
    .Say_Titanfall             = {"Titanfall 3 Confirmed (Don't Quote Me)", "Mention Titanfall", .Mentions, false},
    .Say_Recomp                = {"It Runs On A Fridge Now", "Mention a recompilation or decompilation", .Mentions, false},
    .Say_GTA_VI                = {"See You In The Next Delay", "Mention GTA VI", .Mentions, false},
    .Say_Clanker               = {"Clanker Detected", "Use the c-word on the bots", .Mentions, false},
    .Say_WoW                   = {"Just One More Raid", "Mention WoW (or WoW Forever)", .Mentions, false},
    .Say_CoD                   = {"Annual Release Enjoyer", "Mention CoD / Call of Duty", .Mentions, false},
    .Say_Download_A_Car        = {"I Would, Actually", "Say \"you wouldn't download a car\"", .Mentions, false},
    .Say_Heated_Seats          = {"Seat Warmer Subscription", "Mention BMW heated seats", .Mentions, false},
    .Say_Nintendo              = {"The Ninjas Are Coming", "Mention Nintendo. Legal will be in touch.", .Copyright, false},
    .Say_Emulation             = {"Legally Distinct", "Mention emulators or ROMs", .Copyright, false},
    .Say_Copyright             = {"Fair Use (Probably)", "Mention copyright, DMCA or fair use", .Copyright, false},
    .Say_Plumber               = {"Cease And Desist Speedrun", "Mention Mario, Zelda, Pokemon or Palworld", .Copyright, false},
    .Preservation_Society      = {"Preservation Society", "Screenshot a fan game before Legal takes it down", .Copyright, false},
    .Content_IDd               = {"Content ID'd", "Have one of your receipts removed for copyright", .Copyright, false},
    .Dont_Quote_This_Achievement = {"Don't Quote Me On This Achievement", "(edited)", .Hidden, true},
    .Canyon_Found                = {"Bravo Canyon", "Drop in from a message about Halo", .Hidden, true},
    .Canyon_Receipt              = {"Receipt Retrieved", "Steal a receipt back from Legal's base", .Hidden, true},
    .Canyon_Scrapyard            = {"Clanker Scrapyard", "Scrap 10 Clanker drones in one canyon round", .Hidden, true},
    .Slash_First                 = {"Slash And Burn", "Use your first slash command", .Commands, false},
    .Power_User                  = {"Power User", "Use every regular slash command (/help lists them)", .Commands, false},
    .Cmd_Flip                    = {"Australia Mode", "/flip the workspace", .Commands, false},
    .Cmd_Barrel_Roll             = {"Legally Distinct Spin", "/barrelroll", .Commands, false},
    .Cmd_Enhance                 = {"Enhance!", "/enhance a pixel", .Commands, false},
    .Cmd_Rmrf                    = {"Recursive Regret", "/rm -rf the channel", .Commands, false},
    .Cmd_Sudo                    = {"This Incident Will Be Reported", "/sudo", .Commands, false},
    .Cmd_Earthquake              = {"Seismic Take", "/earthquake", .Commands, false},
    .Cmd_Touch_Grass             = {"Went Outside (Briefly)", "/touchgrass", .Commands, false},
    .Cmd_Bloom                   = {"Solar Flare", "/bloom", .Commands, false},
    .Cmd_Halo                    = {"Skip The Cutscene", "/halo straight into the canyon", .Commands, false},
    .Cmd_Dmca                    = {"Self-Report", "/dmca your own channel", .Commands, false},
    .Cmd_Exit                    = {"There Is No Exit", "Try to /exit", .Commands, false},
    .Cmd_Ping                    = {"Ping Storm", "/ping", .Commands, false},
    .Cmd_Ratio                   = {"Ratio'd The Void", "/ratio", .Commands, false},
    .Cmd_Summon                  = {"Summoning Circle", "/summon someone", .Commands, false},
    .Cmd_Coffee                  = {"Office Culture", "/coffee for everyone", .Commands, false},
    .Cmd_Aimbot                  = {"Aimbot Detected", "Try to /quote automatically", .Commands, false},
    .Cmd_Konami                  = {"Thirty Lives", "/konami", .Commands, false},
    .Cmd_Patch_Notes             = {"Day One Patch", "Read the /patchnotes", .Commands, false},
    .Cmd_Reboot                  = {"Off And On Again", "/reboot the channel", .Commands, false},
    .Cmd_Gravity                 = {"Newtonian Discourse", "Turn on /gravity", .Commands, false},
    .Paste_Captioned             = {"Ctrl+C, Ctrl+V", "Paste a screenshot back into the chat with a caption", .Gameplay, false},
}

// -----------------------------------------------------------------------------
// Toasts
// -----------------------------------------------------------------------------

Toast :: struct {
    achievement: Achievement,
    t:           f32,
}

toasts: [dynamic]Toast

TOAST_DURATION : f32 : 4.0

unlock :: proc(achievement: Achievement) {
    if save.unlocked[int(achievement)] {
        return
    }
    save.unlocked[int(achievement)] = true
    save_write()

    append(&toasts, Toast{achievement = achievement, t = 0})
    audio_play(.Achievement)

    // Queued (not posted directly) so callers holding ^Message pointers stay valid
    if g.screen == .Playing || g.screen == .Paused {
        info := ACHIEVEMENTS[achievement]
        schedule(Pending_Event{at = 0.3, kind = .Reply, author = AUTHOR_ACHIEVEBOT, text = fmt.aprintf(":trophy: unlocked: %s", info.name, allocator = g.day_alloc)})
    }
}

achievement_count :: proc() -> (unlocked, total: int) {
    for achievement in Achievement {
        if save.unlocked[int(achievement)] {
            unlocked += 1
        }
        total += 1
    }
    return
}

update_toasts :: proc(dt: f32) {
    if len(toasts) == 0 {
        return
    }
    toasts[0].t += dt
    if toasts[0].t >= TOAST_DURATION {
        ordered_remove(&toasts, 0)
    }
}

draw_toasts :: proc() {
    if len(toasts) == 0 {
        return
    }
    toast := toasts[0]
    info := ACHIEVEMENTS[toast.achievement]

    slide := min(toast.t * 4, 1) * min((TOAST_DURATION - toast.t) * 4, 1)
    w: f32 = 380
    h: f32 = 74
    x := f32(VIRTUAL_W) - (w + 20) * ease_out(slide)
    y: f32 = 70

    // The achievement toast always has extra bloom. It's tradition.
    for i in 0 ..< 6 {
        grow := f32(6 - i) * 6
        slate.draw_rectangle_rounded({x - grow, y - grow, w + grow * 2, h + grow * 2}, 0.4, 12, {255, 220, 140, u8(14 + i * 6)})
    }
    slate.draw_rectangle_rounded({x, y, w, h}, 0.25, 12, {42, 46, 52, 255})
    slate.draw_rectangle_rounded_outline({x, y, w, h}, 0.25, 12, 2, COL_WARN)

    // Trophy-ish icon
    slate.draw_circle(Vector2{x + 36, y + h * 0.5}, 22, COL_WARN)
    text_centred(font_black, "!", {x + 36, y + h * 0.5 - 14}, 28, {60, 40, 0, 255})

    draw_label(font_bold, "ACHIEVEMENT UNLOCKED", {x + 70, y + 12}, 13, COL_WARN)
    draw_label(font_black, info.name, {x + 70, y + 30}, 19, {255, 255, 255, 255})
    draw_label(font_regular, info.description, {x + 70, y + 52}, 13, COL_DIM, w - 80)
}

// -----------------------------------------------------------------------------
// Chat mentions
// -----------------------------------------------------------------------------

is_word_char :: proc(c: u8) -> bool {
    return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
}

// Case-insensitive search for a whole word or phrase.
contains_word :: proc(lower_text, word: string) -> bool {
    offset := 0
    for offset < len(lower_text) {
        index := strings.index(lower_text[offset:], word)
        if index < 0 {
            return false
        }
        start := offset + index
        end := start + len(word)
        before_ok := start == 0 || !is_word_char(lower_text[start - 1])
        after_ok := end >= len(lower_text) || !is_word_char(lower_text[end])
        if before_ok && after_ok {
            return true
        }
        offset = start + 1
    }
    return false
}

contains_any :: proc(lower_text: string, words: ..string) -> bool {
    for word in words {
        if contains_word(lower_text, word) {
            return true
        }
    }
    return false
}

Mention_Rule :: struct {
    achievement: Achievement,
    words:       []string,
    responder:   int,
    replies:     []string,
}

MENTION_RULES := [?]Mention_Rule {
    {.Say_Unreal_Engine, {"unreal engine", "unreal", "ue5", "ue4"}, FRAN, {"ah yes, traversal stutter", "*shader compilation intensifies*", "my GPU just flinched"}},
    {.Say_Bloom, {"bloom"}, BLOOM_BRO, {"FINALLY someone said it :sunny:", "say it louder. BLOOM.", "bloom is not a setting, it's a feeling"}},
    {.Say_Halo, {"halo"}, HAYDEN, {"halo is SO back", "wake me up when they finish the fight (again)", "remember when we had couch co-op"}},
    {.Say_Remaster, {"remake", "remakes", "remaster", "remastered", "remasters", "definitive edition"}, PAM, {"the definitive definitive edition drops next year", "remaster of a remake of a port. art", "now with 4K bloom"}},
    {.Say_Powered_By_Slate, {"powered by slate", "slate engine", "slate"}, AUTHOR_ACHIEVEBOT, {"Slate engine detected. Running at 60fps (don't quote me on that)", "Odin + raylib + vibes", "this message was rendered with love and a texture atlas"}},
    {.Say_Titanfall, {"titanfall", "titanfall 3", "tf3"}, LENNY, {"my source says titanfall 3 is real. don't quote me on that", "protect the pilot. protect the franchise", "standby for... nothing. again."}},
    {.Say_Recomp, {"recompilation", "decompilation", "recomp", "decomp", "recompiled", "decompiled"}, ANDY, {"well, actually, a recomp is not an emulator", "it runs on a fridge now. 120fps", "the decomp people are faster than the remaster people"}},
    {.Say_GTA_VI, {"gta vi", "gta 6", "gta6", "gtavi", "grand theft auto vi", "grand theft auto 6"}, LENNY, {"see you in the next delay", "my source says it's coming out. eventually. dqmot", "trailer 3 when"}},
    {.Say_Clanker, {"clanker", "clankers"}, AUTHOR_ACHIEVEBOT, {"...i'm going to pretend i didn't see that", "AchievementBot has logged this incident", ":robot: beep boop. rude."}},
    {.Say_WoW, {"wow", "wow forever", "world of warcraft"}, LOU, {"wow forever? ...i'm back", "one more raid. then bed. (lie)", "my guild is still waiting for me"}},
    {.Say_Download_A_Car, {"you wouldn't download a car", "you wouldnt download a car", "wouldn't download a car", "wouldnt download a car"}, ANDY, {"well, actually, i would :red_car: 3D printer's warming up", "you wouldn't screenshot a message :camera_flash:", "piracy. it's a crime. (dramatic music)"}},
    {.Say_Heated_Seats, {"bmw heated seats", "heated seats"}, PAM, {":seat: patch notes: heated seats now $17.99/month", "seat warmth is a live service now", "battle pass tier 40 unlocks the passenger seat"}},
    {.Say_Nintendo, {"nintendo", "big n", "nintendo lawyers", "nintendo ninjas"}, AUTHOR_LEGAL, {"Hello. This is Legal. We noticed you said a word.", "Our ninjas have been dispatched. Please hold.", "Your message has been flagged for containing a trademark and/or a vibe."}},
    {.Say_Emulation, {"emulator", "emulators", "emulation", "emu", "rom", "roms", "rom hack", "yuzu", "dolphin"}, LENNY, {"i don't know what a ROM is and neither do you. officially", "an emulator? in THIS economy? in THIS jurisdiction?", "deleting my downloads folder. no reason"}},
    {.Say_Copyright, {"copyright", "copyrighted", "dmca", "fair use", "cease and desist", "takedown", "content id"}, ANDY, {"well, actually, fair use is a four-factor test", "this message is protected under 'it's a joke, your honour'", "i'm not a lawyer but i play one in #bravofoxtrot"}},
    {.Say_Plumber, {"mario", "zelda", "pokemon", "pokémon", "palworld", "luigi", "pikachu"}, AUTHOR_LEGAL, {"We have opened a file on you. It is a very nice file.", "That name is a registered trademark of being sued.", "Please refer to him as 'the jumping man'."}},
    {.Say_CoD, {"cod", "call of duty"}, FRAN, {"new year, new call of duty", "the yearly release has arrived", "it's the same map but it's FALL now"}},
}

// Called when the player sends a chat message.
handle_player_message :: proc(text: string, message_id: int = -1) {
    lower := strings.to_lower(text, context.temp_allocator)

    delay: f32 = 1.0
    for rule in MENTION_RULES {
        if !contains_any(lower, ..rule.words) {
            continue
        }
        unlock(rule.achievement)
        reply := rule.replies[g.next_id % len(rule.replies)]
        schedule(Pending_Event{at = delay, kind = .Reply, author = rule.responder, text = reply})
        delay += 0.9
    }

    // Saying the N-word (Nintendo) gets your message taken down
    if message_id >= 0 && contains_any(lower, "nintendo", "mario", "zelda", "pokemon", "palworld", "rom", "roms") {
        schedule(Pending_Event{at = delay + 0.4, kind = .Takedown, message_id = message_id})
    }

    // Saying it yourself means you get quoted. Obviously.
    if contains_any(lower, "don't quote me", "dont quote me", "dqmot", "do not quote me", "don't quote me on that") {
        unlock(.Say_Dont_Quote_Me)
        quoter := pick_poster()
        schedule(Pending_Event{at = delay + 0.6, kind = .Typing, author = quoter})
        quoted_you_pending = Quoted_You{active = true, at = g.day_time + delay + 1.5, author = quoter, text = strings.clone(text, g.day_alloc), minute = current_minute()}
    }
}

Quoted_You :: struct {
    active: bool,
    at:     f32,
    author: int,
    text:   string,
    minute: int,
}

quoted_you_pending: Quoted_You

update_quoted_you :: proc() {
    if !quoted_you_pending.active || g.day_time < quoted_you_pending.at {
        return
    }
    pending := quoted_you_pending
    quoted_you_pending = {}

    receipt := post_message(pending.author, .Receipt, "oh you don't want to be quoted? :eyes:")
    receipt.quoted_author = AUTHOR_YOU
    receipt.quoted_text = pending.text
    receipt.quoted_minute = pending.minute
    receipt.quoted_label = strings.clone(fmt.tprintf("Screenshot %s at %s.png", DAY_SHORT[g.day], format_clock(pending.minute)), g.day_alloc)
    measure_message(receipt)
    for i in 0 ..< 5 {
        schedule(Pending_Event{at = 0.3 + f32(i) * 0.3, kind = .Add_Reaction, message_id = receipt.id, text = i % 2 == 0 ? ":skull:" : ":receipt:"})
    }
    float_text("YOU GOT QUOTED", {TEXT_X + 260, FEED_Y + FEED_H - 80}, COL_BAD)
    g.shake = 0.3
}
