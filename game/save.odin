package bravofoxtrot

import slate "../slate/src"

SAVE_FILE :: "bravofoxtrot_save.json"

Save_Data :: struct {
    version:       int,
    high_score:    int,
    weeks_played:  int,
    bloom_level:   int,
    bloom_changes: int,
    rtx:           bool,
    volume:        f32,
    unlocked:      [128]bool,
    status:        int,
    commands_used: [32]bool,
    no_shake:      bool,
    colour_mode:   int,
    message_pace:  int,
}

save := Save_Data {
    version     = 1,
    bloom_level = 2,
    volume      = 0.7,
}

save_load :: proc() {
    loaded: Save_Data
    if slate.storage_read_json(SAVE_FILE, &loaded) == nil && loaded.version == 1 {
        save = loaded
    }
    save.bloom_level = clamp(save.bloom_level, 0, BLOOM_LEVEL_COUNT - 1)
    save.status = clamp(save.status, 0, len(STATUSES) - 1)
    save.colour_mode = clamp(save.colour_mode, 0, len(COLOUR_MODES) - 1)
    save.message_pace = clamp(save.message_pace, -1, 1)
    apply_colour_mode()
}

save_write :: proc() {
    _ = slate.storage_write_json(SAVE_FILE, save)
    platform_sync_storage()
}
