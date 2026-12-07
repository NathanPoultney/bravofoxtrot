#+build !js
package bloomsurvivors

import slate "../slate/src"

main :: proc() {
    slate.atlas_set_filter(.Bilinear)
    slate.run(game_callbacks(), game_window_config())
}
