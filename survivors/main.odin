package bloomsurvivors

import slate "../slate/src"

CONTENT_DIRECTORY :: "content"

game_window_config :: proc() -> slate.Window_Config {
    window_config := slate.DEFAULT_WINDOW_CONFIG
    window_config.title = "#bravofoxtrot - Bloom Survivors"
    window_config.width = VIRTUAL_W
    window_config.height = VIRTUAL_H
    window_config.flags |= {.Resizable, .VSync}
    window_config.target_fps = 60
    return window_config
}

game_callbacks :: proc() -> slate.Callbacks {
    return slate.Callbacks{register = register, init = init}
}

register :: proc() {
    when ODIN_OS == .JS {
        // The web build preloads content as a single archive (see build_web.ps1)
        slate.vfs_mount_archive("content.zip")
    } else {
        slate.vfs_mount_directory(CONTENT_DIRECTORY)
    }
}

init :: proc() {
    game_init()

    theme := slate.terminal_get_theme()
    theme.panel_background = {0x12, 0x14, 0x18, 240}
    slate.terminal_set_theme(theme)

    slate.register_scene("bloomsurvivors:main", slate.Scene {
        is_opaque   = true,
        is_blocking = true,
        on_step     = on_step,
        on_draw     = on_draw,
    })
    slate.scene_push("bloomsurvivors:main")

    autotest_init()
}

on_step :: proc(dt: f32) {
    g.real_time += dt
    // The whole game freezes while Slate's dev terminal (the ` key) is open
    if slate.terminal_is_open() {
        return
    }
    g.time += dt
    update_render_scale()
    mouse, _ := slate.get_mouse_virtual_position(scene_canvas)
    g.mouse = mouse / render_scale
    g.mouse_moved = g.mouse != g.last_mouse
    g.last_mouse = g.mouse
    update_nav()
    update_toasts(dt)

    #partial switch g.screen {
    case .Playing:
        if g.nav.pause && !run.over {
            set_screen(.Paused)
            ui_consume()
            break
        }
        check_drop_in()
        // Fixed 60Hz simulation, however fast the display runs
        run.accumulator += min(dt, 0.1) * autotest_speed()
        for run.accumulator >= SIM_DT {
            run.accumulator -= SIM_DT
            run_tick()
            run.banner.t += SIM_DT
            update_chat(SIM_DT)
            if run.pending_levels > 0 && !run.over {
                break
            }
        }
        if run.over {
            if run.end_timer > 2.5 {
                set_screen(.Results)
            }
        } else if run.pending_levels > 0 {
            run.accumulator = 0
            begin_level_up()
        }
    }
    autotest_step()
}

on_draw :: proc(dt, alpha: f32) {
    slate.clear_window({0, 0, 0, 255})

    update_render_scale()
    slate.begin_canvas(scene_canvas)
    slate.clear_canvas(COL_BG)
    begin_layout_scale()

    in_run := g.screen == .Playing || g.screen == .Level_Up || g.screen == .Paused || g.screen == .Results || (g.screen == .Settings && g.settings_return == .Paused)
    bloom_value: f32 = 0
    whiteout: f32 = 0
    if in_run {
        draw_world()
        draw_hud()
        draw_chat()
        bloom_value = run.bloom_shown
        whiteout = run.whiteout
    }

    switch g.screen {
    case .Title:
        draw_title()
        // The title logo glows at a fixed, comfortable level
        bloom_value = 3
    case .Effects_Prompt:
        draw_effects_prompt()
        bloom_value = 1
    case .Playing:
    case .Level_Up:
        draw_level_up()
    case .Paused:
        draw_paused()
    case .Results:
        draw_results()
    case .Settings:
        draw_settings()
        bloom_value = min(bloom_value, 2)
    case .Achievements:
        draw_achievements()
        bloom_value = 3
    }

    draw_toasts()

    level := bloom_level_at(visual_bloom(bloom_value))
    draw_bloom_extras(level, g.time)
    end_layout_scale()
    slate.end_canvas()

    if save.reduced_effects {
        // No white-out at all
        whiteout = 0
    }
    offset := Vector2{}
    if run.shake > 0 && g.screen == .Playing && !save.no_shake && !save.reduced_effects {
        offset = {sin32(g.time * 37) * run.shake * 10, sin32(g.time * 29 + 1) * run.shake * 8}
    }
    bloom_present(level, whiteout * 0.75, offset * render_scale)
}
