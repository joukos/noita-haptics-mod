# Noita Haptics (milestone 4, build 7: per-toy settings, earthquakes, landing, liquids)

Connects Noita to a Buttplug.io device through Intiface Central.

What you feel so far. Wherever the game has its own number for something,
the mod uses it.

- **Wand shots**: a short tick on the "hits" motor. Stronger for spells the game
  gives more damage, a bigger explosion, or more recoil shake
  (`camera_shake_when_shot`), and for multicasts. If the game's shot callback
  stays silent for a spell, the mod still catches the shot by spotting Minä's
  new projectiles on screen.
- **Explosions on screen**: anything that explodes in view, yours or not.
  Strength comes from the game's own screen-shake value for that explosion
  (`config_explosion.camera_shake`: fireball 7.5, grenade 10, rocket 20, oil
  barrel 40, nuke 60), weaker the further it is from Minä. It moves through
  the toy: lands on the hits motor, then rolls to the steady motor, faster for
  close blasts. Rockets and bigger leave a rumble that rocks back and forth
  between the motors and dies out.
- **Earthquakes and big events**: a tremor that rocks between the motors for
  the game's own long screen shakes: the Holy Mountain collapsing when you
  anger the gods, meteor and other rains, boss attacks, the Sun, and the
  Earthquake spell crumbling the ground on screen. It is sized by the strength
  the game's script shakes the screen with, lessened with distance, and lasts
  about 1 to 3 seconds. (The mod adds one line to the start of each vanilla
  script that shakes the screen, to hear about it.)
- **Landing**: a low thud on the "steady" motor when Minä lands, sized by how
  far she fell (from the top of the jump) and how fast. Small hops don't count;
  landing on the bottom of a pool is cushioned.
- **Liquids**: falling into a liquid is a softer splash whose ripples rock
  between the motors. While Minä is in a liquid, a slow wave rolls between the
  motors, stronger the deeper she is; with her head under it turns into a
  deeper, slower, muffled swell. Thick liquids (oil, blood, slime, mud...) roll
  slower, and fizzy or magical ones (acid, poison, alcohol...) crackle on top.
  The game says which liquid it is, though it notes that may not always be
  accurate.
- **Screen-shaking enemy shots**: an enemy firing something that shakes the
  screen (rockets and the like) gives a light kick.
- **Kicks**: a medium punch on the "hits" motor when Minä's kick connects,
  a little stronger on creatures than on items, props, rocks and debris.
  Kicking air or plain ground does nothing.
- **Damage taken**: a spike sized by how much of your max health the hit took.
  Big hits (10% or more) and explosions also use the "steady" motor.
- **Electrocution build-up**: holding a wand with Electric Charge in liquid.
  The buzz follows the game's own charge counter (`ElectricChargeComponent`
  charge vs. `charge_time_frames`) and flickers faster as the zap gets close.
  The zap itself is a hard jolt on both motors.
  The status panel shows it as "zap 60%".
- **Death**: a slow, somber wave over about five seconds: a soft swell sinks
  through both motors, then quieter and slower echoes bounce between them.
- **UI and inventory clicks** (off by default): short clicks on the "hits"
  motor when you open or close the inventory, move a spell or item to another
  slot, or switch wands. Plain clicks don't vibrate. They come through even while
  the inventory pauses the game; everything else stays quiet then.
- **Low health**: a heartbeat on the "steady" motor below 25% health, faster
  and stronger as health drops.

Each one has its own strength slider in the mod settings, and its own column in
the [Toys] panel.

## What you need

- Noita (Steam, Windows or Linux through Proton)
- Intiface Central, with the toy paired and its server started
  (Linux: Flathub `com.nonpolynomial.intiface_central` or AUR `intiface-central`)
- `pollnet.dll`, **32-bit Windows build**, version 1.x, from
  https://github.com/probable-basilisk/pollnet/releases (latest is v1.1.0).
  Use the 32-bit Windows DLL on Linux too: Noita runs as a Windows game under Proton.

## Install

1. Copy this `noita_haptics` folder into Noita's `mods` folder, so you have
   `.../Noita/mods/noita_haptics/mod.xml`. (From a git clone, name the folder
   `noita_haptics`, for example `git clone <repo url> noita_haptics`.)
   - Steam on Linux: `~/.local/share/Steam/steamapps/common/Noita/mods/`
   - Steam on Windows: `C:\Program Files (x86)\Steam\steamapps\common\Noita\mods\`
2. Put `pollnet.dll` in `mods/noita_haptics/bin/`.
3. In Intiface Central: connect the toy, then press **Start Server**
   (default address `ws://127.0.0.1:12345`).
4. Start Noita. Under **Mods**, set **Unsafe mods** to **Allowed**, enable
   **Noita Haptics**, accept the full-permissions prompt, and restart if asked.
5. Start or continue a run. Messages in the bottom-left corner say when
   Intiface and the toy are connected.

## Keys

| Key  | Does |
| ---- | ---- |
| Home | Motor test: one long buzz on the "steady effects" motor, then two short buzzes on the "hits" motor. Also unmutes after a panic stop. |
| End  | Panic: stop everything and mute until Home is pressed. |

With the inventory open, a status line in the bottom-right corner shows whether
Intiface and the toys are connected, with **[Toys]** next to it for the per-toy
panel, where each toy has its own **[Test]** button. To see the status line
while playing too, turn on **Status line outside the inventory** in the
settings.

The toy also stops while the game is paused (setting), when Minä dies, and when
Noita closes (Intiface stops devices when the client disconnects).

## Several toys and per-toy settings

Every vibrating toy connected in Intiface Central plays along. A toy with one
motor plays whichever of the steady and hits channels is stronger; a toy with
three or more motors plays hits on one motor and steady on the rest.

To set each toy separately, open the inventory and click **[Toys]** at the end of
the status line in the bottom-right corner. The panel has one row per toy and one
column per kind of event (hover an icon for its name):

- **Cells**: left click +10%, right click -10%. Shift+left click turns the
  effect off for that toy (and back on). Shift+right click makes the cell follow
  the Mod Settings again. White numbers are set for the toy, grey ones come from
  the Mod Settings, and "-" is off.
- **All**: the toy's overall strength, on top of Maximum intensity.
- **Hits on**: which motor plays the short hits, on toys with two motors.
- **[Test]**: buzzes only that toy, so you can tell the rows apart.
- The small bars left of each name show what its motors are doing right now.
- Toys are remembered by the name Intiface shows (rename them in Intiface if you
  like). Toys that aren't connected stay listed in grey with their settings.

**Sharing:** click a toy's name to pick it, then **[Copy code]** puts its
settings on the clipboard as a short code like `NH1-AAAAAAA62K2K`. Paste that
anywhere. To use someone's code, copy it, pick your toy and click
**[Paste code]**. **[Reset]** makes the picked toy follow the Mod Settings
again. The code is also written to `logger.txt` and shown in the game's message
log when copied.

## Settings (Mods > Mod settings)

These are the defaults for every toy. A toy follows them unless you change a
value for it in the [Toys] panel.

- **Intiface address**: change only if you moved Intiface's port.
- **Maximum intensity**: hard cap on everything the mod sends. Default 60%.
- **Updates per second**: how often the toy gets new commands (default 10).
  Lower it if the toy keeps dropping its Bluetooth connection.
- **Swap motors**: use this if the motor test shows the long buzz on the motor
  you'd rather have for hits.
- **Strength per effect** (Wand shots, Explosions and screen shake,
  Earthquakes and big events, Kicks, Landing, Liquids,
  Damage taken, Low health heartbeat, Electrocution build-up, Death): 0% to 200%,
  0% turns the effect off.
- **Keep feeling the world after death** (off by default): explosions and
  screen-shaking shots keep coming through behind the game-over screen.
- **UI and inventory clicks** (on/off) and **UI click strength** (0 to 100%).
- **Smoothing: ramp-up** (0 to 1000 ms): glide up to new levels instead of
  jumping. Short events are held longer so a single shot still comes through.
- **Smoothing: fade-out** (0 to 2000 ms): fade down after events instead of
  stopping sharply. Pausing, the Stop button and End still cut off at once.
- **Idle level** (0 to 30%): a gentle constant buzz on the steady motor while
  playing.
- **Same on both motors**: drive both motors with everything.
- **Log events**: writes every event (shots, hits, kicks, explosions) and where
  it was detected to `logger.txt`, for troubleshooting.
- **Status line outside the inventory** (off by default), **Stop when paused**.

## Troubleshooting

- "needs unsafe mods": Unsafe mods is not set to Allowed.
- "could not load bin/pollnet.dll": the DLL is missing, is the 64-bit build,
  or is in the wrong folder.
- "can't reach Intiface": Intiface Central isn't running or its server isn't
  started. The mod keeps retrying every 5 seconds.
- Toy keeps disconnecting: lower **Updates per second**, keep the toy close to
  the Bluetooth adapter, and check the adapter (see Intiface's Satisfyer notes).
  When the toy drops, the mod asks Intiface to scan again, so it can come back
  without restarting anything.
- Noita's own log (`logger.txt` in the Noita folder) has every Haptics line.

## Developing

`luajit tests/run_tests.lua` (run from this folder) runs the mod against a fake
Intiface server with stubbed Noita functions. No game or toy needed.

Files:

- `init.lua`: Noita callbacks, keys, settings, pause and death handling
- `files/buttplug.lua`: Buttplug client (spec v3: handshake, device list, ScalarCmd, ping, reconnect)
- `files/shake_hook.lua`: the line put in front of the game's screen-shaking scripts, and their list
- `files/body_watch.lua`: watches Minä landing and being in liquids
- `files/profiles.lua`: per-toy settings, their storage and share codes
- `files/panel.lua`, `files/ui/`: the [Toys] panel and its icons
- `files/clipboard.lua`: Windows clipboard through FFI, for share codes
- `files/haptics.lua`: engine with an "ambient" and an "impulse" channel, attack/hold/decay envelopes, and the shot, hit and heartbeat patterns
- `files/world_watch.lua`: watches on-screen explosives and screen-shaking shots, and reads the held wand's electric charge
- `files/kick_marker.xml`, `files/kick_marker.lua`: added to the player's kick list; the game spawns it at the kick point and it checks what the kick hit
- `files/ui_watch.lua`: watches inventory open/close, slot changes and wand switching
- `files/player_shot.lua`, `files/player_damage.lua`: hook scripts attached to the player as LuaComponents. They run in their own Lua states and report to `init.lua` through game globals.
- `files/pollnet_ffi.lua`: FFI binding for pollnet's WebSocket client
- `files/json.lua`: small JSON encoder/decoder
