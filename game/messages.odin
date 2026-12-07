package bravofoxtrot

// =============================================================================
// Content tables. Every person, studio, game and console here is fictional.
// =============================================================================

Member :: struct {
    name:     string,
    initials: string,
    colour:   Colour,
    status:   string,
}

CAST := [?]Member {
    {"Leaky Lenny", "LL", {236, 112, 99, 255}, "my source is a guy"},
    {"Patch Notes Pam", "PP", {93, 173, 226, 255}, "reading changelogs"},
    {"FrameRate Fran", "FF", {88, 214, 141, 255}, "30fps is a war crime"},
    {"Bloom Bro", "BB", {247, 220, 111, 255}, "MORE BLOOM"},
    {"Hype Train Hayden", "HH", {187, 143, 206, 255}, "choo choo"},
    {"Actually Andy", "AA", {245, 176, 65, 255}, "well, actually"},
    {"Lurker Lou", "LO", {149, 165, 166, 255}, "..."},
    {"Mod Morgan", "MM", {72, 201, 176, 255}, "keep it civil"},
}

LENNY :: 0
PAM :: 1
FRAN :: 2
BLOOM_BRO :: 3
HAYDEN :: 4
ANDY :: 5
LOU :: 6
MORGAN :: 7

AUTHOR_YOU :: -1
AUTHOR_NEWSBOT :: -2
AUTHOR_ACHIEVEBOT :: -3
AUTHOR_LEGAL :: -4
AUTHOR_WORKBOT :: -5

YOU_NAME :: "you (@receipts)"

GAMES := [?]string {
    "Half-Baked 3",
    "Space Courier 2",
    "Knight Shift",
    "Goose Protocol",
    "Soup Souls",
    "Tactical Breadfall",
    "Crab Rave Tactics",
    "Shadow of the Intern",
    "Farm Sim But Sad",
    "Mega Hedgehog Kart",
    "Cyber Farmer 2099",
    "Lawnmower Legends",
    "Dungeon Landlord",
    "Final Fantasia XXVI",
}

STUDIOS := [?]string {
    "Studio Nimbus",
    "Bungle Games",
    "Fog Machine Software",
    "Big Hat Interactive",
    "Moonlit Toaster",
    "Polygon Pals",
    "Crunch Time Studios",
    "Seventeen Bit",
}

CONSOLES := [?]string {"the PlayBox 6", "the XStation Series Z", "the Nexus Switchboard 2", "PC (eventually)"}

// {G} game, {S} studio, {C} console
TAKES := [?]string {
    "{G} is getting a {C} port next month",
    "{S} is being bought by a bank. like an actual bank",
    "{G} is 100% shadow dropping at the showcase",
    "the {G} delay is because the horse physics are too good",
    "{S} has a battle royale in the works and it's about accountants",
    "{G} is going to have bloom. like, a LOT of bloom",
    "{C} is getting a price cut this week",
    "{G} 2 is already done, they're just sitting on it",
    "{S} is remastering the remaster of {G}",
    "there's a secret {G} level only unlocked by crying into the mic",
    "{G} runs at 12fps on {C} and they're calling it cinematic",
    "{S} is rebooting {G} as a gritty card game",
    "my cousin at {S} says {G} has a crafting system for the crafting system",
    "{G} is going to be 40 hours long and 38 of them are walking",
    "{S} is announcing a new IP and it's a sequel",
    "{C} is getting a version with a bigger power button",
    "{G} has a day-one patch that's bigger than the game",
    "{S} is making a {G} movie and it's a musical",
    "{G} is coming to {C} with ray traced soup",
    "they're adding a battle pass to {G}. the single player one",
    "{G} launches next friday. tell no one",
    "{S} found the source code for {G} in a microwave",
    "{G} is getting a GOTY edition before it's out",
    "the next {S} game is an open world game about one room",
}

DQMOT_SUFFIXES := [?]string {
    "don't quote me on that",
    "don't quote me on that tho",
    "dqmot",
    "DQMOT",
    "but don't quote me",
    "...don't quote me on that",
    "source: trust me :sunglasses: don't quote me",
    "(don't quote me on that)",
    "pls don't quote me on that :pray:",
    ":zipper_mouth: dqmot",
    "don't quote me on that :eyes:",
    "don't quote me, i'm just saying",
}

DO_QUOTE_LINES := [?]string {
    "{G} is a 10/10 and you CAN quote me on that :fire:",
    "please quote me on this: {S} will never miss",
    "do quote me on that. frame it. hang it up",
    "quote me. i dare you. {G} is peak",
    "screenshot this: {C} wins the generation",
}

SARCASM_LINES := [?]string {
    "oh yeah {G} is definitely coming out on time :clown: /s",
    "can't wait for the {G} microtransactions /s",
    "{S} would never delay a game /s",
    "love paying $90 for a {C} controller /s",
}

FILLER_LINES := [?]string {
    "anyone playing {G} this weekend?",
    "the {G} trailer has 4 seconds of gameplay and i've watched it 80 times",
    "is {C} worth it yet",
    "lol :joy:",
    "brb lunch",
    "my backlog is a cry for help :sob:",
    "who's watching the stream later :popcorn:",
    "{S} socials just posted an emoji :eyes: it's happening",
    "patch notes are up for {G}, they nerfed the soup",
    "that's wild",
    "honestly {G} looks fine",
    "can we talk about how good the {G} menu music is",
    "my {C} just made a noise like a kettle",
    "i preordered {G} and i feel nothing",
    "has anyone actually finished {G}",
    "i miss when games came with manuals",
    "my fan game got a cease and desist and i hadn't even started making it",
    "anyone know a lawyer who also plays games",
    "remember when you could just upload a gameplay video",
    "the {G} trailer got copyright claimed by the {G} trailer",
}

CAST_LINES := [len(CAST)][]string {
    LENNY = {"hearing whispers about {S}... :eyes:", "my source just went quiet. that means something", "can't say much but watch this space", "my source at legal stopped replying. bad sign"},
    PAM = {"patch 1.0.4 for {G}: 'fixed the fix'", "{G} hotfix notes say 'various improvements'. thrilling", "reminder: read the patch notes people", "patch notes: removed one (1) song for licensing reasons"},
    FRAN = {"{G} capped at 30fps :snail: i'm calling my lawyer", "60fps or i walk. i'm not walking but still", "the {C} version has a performance mode that does nothing"},
    BLOOM_BRO = {"{G} screenshots need more bloom tbh", "real ones play with bloom maxed :sunny: :sunglasses:", "the sun in {G} isn't even blinding. fake"},
    HAYDEN = {"{G} GOTY CALLED IT :trophy:", "CHOO CHOO HYPE TRAIN FOR {G} :train: :train: :train:", "this is the best year for games ever (again)"},
    ANDY = {"well, actually :thinking: {G} was first announced in 2019", "actually it's pronounced {S}", "technically {C} is a toaster with HDMI", "well, actually, fair use is a four-factor test", "technically, owning the cartridge doesn't mean you own the game"},
    LOU = {"hi :wave:", "...", "lurking :ghost:"},
    MORGAN = {"friendly reminder: be nice in #bravofoxtrot", "pinned the showcase schedule", "please keep leaks in the leaks thread (we don't have one)"},
}

NEWS_LINES := [?]string {
    ":newspaper: [GameWire] {S} announces remaster of a remaster of {G}",
    ":snail: [GameWire] {G} delayed to 'when it's done'",
    "[GameWire] {C} sales 'fine', says {S}",
    "[GameWire] {S} lays off the department that does layoffs",
    "[GameWire] {G} review embargo lifts tomorrow, probably",
    "[GameWire] {S} says single player games are 'back' (they never left)",
    "[GameWire] {G} patch adds photo mode to the photo mode",
    "[GameWire] {S} trademarks the word 'game'",
    "[GameWire] Day-one patch increases {G} bloom by 40%",
    "[GameWire] Studies show players prefer bloom 'about this much'",
    ":rotating_light: [GameWire] Fan remake of {G} receives cease and desist 4 minutes after announcement",
    ":scales: [GameWire] Nintendo legal team wins 'Fastest Takedown' award for the 9th year running",
    "[GameWire] Nintendo files patent for 'pressing a button to do a thing'",
    "[GameWire] Fan game legally renamed to 'Plumbing Adventure (Not That One)'",
    "[GameWire] {S} removes 2009 soundtrack from {G} re-release 'for licensing reasons'",
    "[GameWire] Game preservation society asks politely. Again.",
}

EDIT_LINES := [?]string {
    "jk",
    "nvm",
    "(i was joking)",
    "ignore that",
    "anyway how's everyone's day",
    "my source was a fortune cookie",
    "that was my cat on the keyboard",
}

VICTIM_REPLIES := [?]string {
    "I SAID DON'T :sob:",
    "that was taken out of context",
    "deleting my account :face_palm:",
    "this is why we can't have nice things",
    "i literally said don't quote me",
    "framed. i've been framed",
    "the screenshot is fake. the pixels are wrong",
    "ok but what if i'm right tho",
}

CROWD_REPLIES := [?]string {
    "LMAO :rofl:",
    "receipts department never sleeps",
    "archived forever",
    "the fastest snip in the west",
    "printing this out :scroll:",
    "pinning this",
    "this is going in the hall of fame",
    "you love to see it",
}

MISS_LINES := [?]string {
    "did anyone get that before it was deleted? :eyes:",
    "wait what did they say",
    "i saw it. no screenshot though",
    "too slow, chat",
}

REACTIONS := [?]string {":skull:", ":joy:", ":receipt:", ":eyes:", ":billed_cap:", ":fire:", ":100:", ":salute:", ":clown:", ":rofl:", ":moai:", ":popcorn:", ":sob:"}

BLOOM_LOW_LINES := [?]string {
    "is bloom on? everything looks so flat :face_palm:",
    "who turned the sun off",
    "my eyes aren't even watering. bloom must be off",
    "you're playing without bloom? in this economy?",
}

BLOOM_HIGH_LINES := [?]string {
    "NOW we're talking :sunny: :sunny: :sunny: can't see a thing. beautiful",
    "finally, next-gen",
    "my monitor is warm to the touch. perfect",
}

BLOOM_ANY_LINES := [?]string {
    "what bloom level are you all on",
    "bloom is a lifestyle",
}

// -----------------------------------------------------------------------------
// Copyright & the Legal Department (a fictional bot, but we all know who it's for)
// -----------------------------------------------------------------------------

FAN_GAME_LINES := [?]string {
    "i made a fan game where a plumber eats a mushroom :mushroom: uploading now!",
    "my pocket monsters x {G} crossover fan game is LIVE",
    "someone uploaded the full {G} soundtrack, grab it before it's gone",
    "free fan remaster of an old platformer just dropped. 60fps. no lawyers please",
    "here's a ROM hack i made :video_game: it adds bloom",
    "my elf-boy-with-a-sword fan game demo is up!",
    "made a kart racer fan game with all the classic characters. what could go wrong",
}

LEGAL_TAKEDOWN_LINES := [?]string {
    "This content has been removed in response to a copyright claim. Have a nice day.",
    ":rotating_light: A cease and desist has been delivered to #bravofoxtrot. Please remain calm.",
    "Hello. This is Legal. We noticed you had fun. That has been addressed.",
    "Removed. Our lawyers are faster than your Wi-Fi.",
}

LEGAL_MENTION_LINES := [?]string {
    "Hello. This is Legal. We noticed you said a word.",
    "Our ninjas have been dispatched :lawyer: Please hold.",
    "Your message has been flagged for containing a trademark and/or a vibe.",
}

CONTENT_ID_LINE :: "Your screenshot contained 0.4 seconds of copyrighted pixels and has been removed."

// -----------------------------------------------------------------------------
// Rumours: quotable takes that later come true (or don't)
// -----------------------------------------------------------------------------

Rumour :: struct {
    take:      string,
    confirmed: string,
    debunked:  string,
}

RUMOURS := [?]Rumour {
    {"Half-Baked 3 is getting announced this week", "[GameWire] Half-Baked 3 officially announced!", "[GameWire] Studio Nimbus: 'we have never heard of Half-Baked 3'"},
    {"Space Courier 2 is delayed again", "[GameWire] Space Courier 2 delayed to 'next fiscal mood'", "[GameWire] Space Courier 2 is somehow on time"},
    {"the PlayBox 6 is getting a price cut", "[GameWire] PlayBox 6 price cut confirmed", "[GameWire] PlayBox 6 price goes UP actually"},
    {"Goose Protocol has a secret co-op mode", "[GameWire] Goose Protocol co-op mode revealed: two geese", "[GameWire] Goose Protocol devs: 'there is only one goose'"},
    {"Soup Souls is getting a DLC about bread", "[GameWire] Soup Souls DLC 'The Crouton Crown' announced", "[GameWire] Soup Souls DLC is about forks. No bread"},
    {"Bungle Games is getting acquired", "[GameWire] Bungle Games acquired by a hedge fund named Greg", "[GameWire] Bungle Games: 'we are not for sale (yet)'"},
    {"Knight Shift is shadow dropping friday", "[GameWire] Knight Shift shadow-dropped. Servers on fire", "[GameWire] Knight Shift will drop 'when the shadows are right'"},
    {"Mega Hedgehog Kart has a bloom slider", "[GameWire] Mega Hedgehog Kart adds bloom slider (goes to 11)", "[GameWire] Mega Hedgehog Kart removes all bloom. Fans riot"},
}

// -----------------------------------------------------------------------------
// Days
// -----------------------------------------------------------------------------

DAY_NAMES := [?]string {"Monday", "Tuesday", "Wednesday", "Thursday", "Friday"}
DAY_SHORT := [?]string {"MON", "TUE", "WED", "THU", "FRI"}
DAY_SUBTITLES := [?]string {
    "A quiet start. Nobody will say anything quotable. (They will.)",
    "Rumour season opens.",
    "Hump day. The takes get hotter.",
    "Leak o'clock.",
    "SHOWCASE DAY. The channel is going to melt.",
}
