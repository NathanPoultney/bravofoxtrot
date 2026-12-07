package bloomsurvivors

import slate "../slate/src"

Achievement :: enum {
    Lights_On,
    First_Light,
    Five_Hundred,
    Two_Thousand,
    Survive_5,
    Survive_10,
    Showcase_Friday,
    Untouchable,
    Beat_Fran,
    Beat_Pam,
    Beat_Eclipse,
    Bloom_Bro_Mode,
    Staring_Into_The_Sun,
    Who_Turned_The_Sun_Off,
    Day_One_Patch,
    Cease_And_Desist,
    Evolve_Sun,
    Evolve_JJ,
    Evolve_Path,
    Psycho_Settings,
    Full_Loadout,
    Raytraced,
    Uncapped,
    Reset_To_Defaults,
    Level_30,
    Lurker_Hunter,
    Potato_Masher,
    Co_Op,
}

Achievement_Info :: struct {
    name:        string,
    description: string,
}

ACHIEVEMENTS := [Achievement]Achievement_Info {
    .Lights_On              = {"Lights On", "Start a run"},
    .First_Light            = {"First Light", "Defeat your first Shadow"},
    .Five_Hundred           = {"Bloom Patrol", "Defeat 500 enemies in one run"},
    .Two_Thousand           = {"Light Pollution", "Defeat 2,000 enemies in one run"},
    .Survive_5              = {"Five Minute Showcase", "Survive 5 minutes"},
    .Survive_10             = {"Extended Cut", "Survive 10 minutes"},
    .Showcase_Friday        = {"Showcase Friday", "Survive all 15 minutes"},
    .Untouchable            = {"Untouchable", "Survive 5 minutes without taking a hit"},
    .Beat_Fran              = {"Locked at 60", "Defeat FrameRate Fran"},
    .Beat_Pam               = {"Reverted", "Defeat Patch Notes Pam"},
    .Beat_Eclipse           = {"Here Comes The Sun", "Defeat The Eclipse"},
    .Bloom_Bro_Mode         = {"Bloom Bro Mode", "Reach Bloom Bro Mode bloom"},
    .Staring_Into_The_Sun   = {"Staring Into The Sun", "Max out the bloom"},
    .Who_Turned_The_Sun_Off = {"Who Turned The Sun Off", "Put on sunglasses"},
    .Day_One_Patch          = {"Day-One Patch", "Get nerfed by the patch notes"},
    .Cease_And_Desist       = {"Cease and Desist", "Get served by Legal"},
    .Evolve_Sun             = {"Final Form", "Evolve Bloom Aura into Staring Into The Sun"},
    .Evolve_JJ              = {"Flare Enthusiast", "Evolve Lens Flare into J.J. Mode"},
    .Evolve_Path            = {"Commitment Issues", "Evolve Ray Tracing into Path Tracing"},
    .Psycho_Settings        = {"Psycho Settings", "Max out a weapon"},
    .Full_Loadout           = {"Settings Menu Enjoyer", "Fill all six weapon slots"},
    .Raytraced              = {"(raytraced)", "Turn on Ray Tracing"},
    .Uncapped               = {"Uncapped", "Max out Frame Rate. Fran approves"},
    .Reset_To_Defaults      = {"Reset To Defaults", "Reroll a level-up"},
    .Level_30               = {"Level 30 Bloom", "Reach level 30 in one run"},
    .Lurker_Hunter          = {"Lurk No More", "Defeat 50 Lurker Lou ghosts (all time)"},
    .Potato_Masher          = {"Potato Masher", "Defeat 100 Potato PCs (all time)"},
    .Co_Op                  = {"Drop-In Bro", "Play with a friend on a second controller"},
}

Toast :: struct {
    achievement: Achievement,
    t:           f32,
}

toasts: [16]Toast
toast_count: int

TOAST_DURATION : f32 : 3.5

unlock :: proc(achievement: Achievement) {
    if is_host() && net.run_active {
        net_broadcast_unlock(achievement)
    }
    if save.unlocked[int(achievement)] {
        return
    }
    save.unlocked[int(achievement)] = true
    save_write()
    if toast_count < len(toasts) {
        toasts[toast_count] = {achievement = achievement}
        toast_count += 1
    }
    audio_play(.Achievement)
}

achievement_count :: proc() -> (unlocked, total: int) {
    for a in Achievement {
        if save.unlocked[int(a)] {
            unlocked += 1
        }
        total += 1
    }
    return
}

check_time_achievements :: proc() {
    if run.time >= 300 {
        unlock(.Survive_5)
        if run.hits_taken == 0 {
            unlock(.Untouchable)
        }
    }
    if run.time >= 600 {
        unlock(.Survive_10)
    }
}

update_toasts :: proc(dt: f32) {
    if toast_count == 0 {
        return
    }
    toasts[0].t += dt
    if toasts[0].t >= TOAST_DURATION {
        for i in 1 ..< toast_count {
            toasts[i - 1] = toasts[i]
        }
        toast_count -= 1
    }
}

draw_toasts :: proc() {
    if toast_count == 0 {
        return
    }
    toast := toasts[0]
    info := ACHIEVEMENTS[toast.achievement]

    slide := min(toast.t * 4, 1) * min((TOAST_DURATION - toast.t) * 4, 1)
    w: f32 = 360
    h: f32 = 66
    x := f32(VIRTUAL_W) - (w + 16) * ease_out(slide)
    y: f32 = 96

    // The achievement toast always has extra bloom. It's tradition.
    for i in 0 ..< 5 {
        grow := f32(5 - i) * 5
        slate.draw_rectangle_rounded({x - grow, y - grow, w + grow * 2, h + grow * 2}, 0.4, 12, {255, 220, 140, u8(10 + i * 5)})
    }
    slate.draw_rectangle_rounded({x, y, w, h}, 0.25, 12, {42, 46, 52, 255})
    slate.draw_rectangle_rounded_outline({x, y, w, h}, 0.25, 12, 2, COL_WARN)
    draw_emoji("trophy", {x + 34, y + h * 0.5}, 34)
    draw_label(font_bold, "ACHIEVEMENT UNLOCKED", {x + 64, y + 10}, 12, COL_WARN)
    draw_label(font_black, info.name, {x + 64, y + 26}, 18, {255, 255, 255, 255})
    draw_label(font_regular, info.description, {x + 64, y + 46}, 12, COL_DIM, w - 74)
}
