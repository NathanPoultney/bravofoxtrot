package bloomsurvivors

import slate "../slate/src"

SAVE_FILE :: "bloomsurvivors_save.json"
SAVE_VERSION :: 1

Save_Data :: struct {
    version:         int,
    high_score:      int,
    best_time:       f32,
    best_kills:      int,
    best_level:      int,
    runs:            int,
    wins:            int,
    total_kills:     int,
    lurker_kills:    int,
    potato_kills:    int,
    volume:          f32,
    // Comfort settings. Reduced effects is offered on first launch.
    asked_effects:   bool,
    reduced_effects: bool,
    bloom_cap:       int,
    no_shake:        bool,
    unlocked:        [64]bool,
}

save := Save_Data {
    version   = SAVE_VERSION,
    volume    = 0.7,
    bloom_cap = BLOOM_LEVEL_COUNT - 1,
}

save_load :: proc() {
    loaded: Save_Data
    if slate.storage_read_json(SAVE_FILE, &loaded) == nil && loaded.version == SAVE_VERSION {
        save = loaded
    }
    save.bloom_cap = clamp(save.bloom_cap, 0, BLOOM_LEVEL_COUNT - 1)
    save.volume = clamp(save.volume, 0, 1)
}

save_write :: proc() {
    _ = slate.storage_write_json(SAVE_FILE, save)
    platform_sync_storage()
}
