# OpenHAB Configuration — Agent Guide

This directory (`/etc/openhab`) is the configuration directory for an OpenHAB home automation installation. It is
**not** a software project — there is no build step. OpenHAB reads configuration files directly from this directory at
runtime.

Primary automation language: **JRuby DSL** via the `openhab-scripting` gem.
Key ecosystems integrated: HomeKit, Alexa, Z-Wave JS, Zigbee (via zigbee2mqtt), MQTT, Matter, ESPHome.

---

## Required Workflow: Plan Before Editing

**All changes to this repository must go through plan mode. No file may be created or modified without an approved plan.**

Before making any edits:

1. Enter plan mode and thoroughly explore the relevant parts of the codebase.
2. Write a plan describing what will change and why.
3. Wait for explicit user approval of the plan.
4. Only then proceed with edits.

This applies to every task — no matter how small. A one-line item change still requires an approved plan.

---

## Git Workflow

**Changes land directly on `main`.** This repository has a GitHub remote
(`git@github.com:ktgeek/openhab-stuff.git`), but it is a single-maintainer configuration repo with no
pull-request workflow — there is no review queue for a branch to wait in. Commit to `main`; do not create
a feature branch or open a PR unless explicitly asked.

This overrides the general "branch before committing when the repo has a forge remote" default. The
plan-before-editing requirement above still applies in full — landing on `main` is not permission to skip
the approved plan.

**Commit messages** use `<area>: <description>`, or a bare `<description>` where no area is meaningful:

    items: move dimmers from homekit to matter
    persistence: drop the 30-day retention default

Conventional Commits' `type(scope):` prefix is deliberately **not** used here — this is a configuration
repo, and `feat`/`fix`/`chore` do not map usefully onto item, rule and service config changes. The area is
the part of the repo touched: `items`, `rules`, `things`, `services`, `persistence`, `transform`, `spec`, `agents`.

Descriptions are imperative and lowercase with no trailing period. Subject aims for 50 characters, capped
at 72; body wraps at 72 and explains *why*, not what.

**Do not infer the commit convention from the existing log.** Commits predating this section are
inconsistent and are not a guide. This written statement is the authority.

---

## Directory Structure

| Path | Purpose |
|------|---------|
| `automation/ruby/` | Active automation rules (21 `.rb` files) and libraries (`lib/`, 20 files) |
| `items/` | Item definitions (21 `.items` files, one per room/feature area) |
| `things/` | DSL Thing definitions (mostly managed via UI; check here first) |
| `rules/` | Legacy DSL rules directory — mostly empty; `automation/ruby/` is primary |
| `services/` | Service configuration (`.cfg` files) — **CRITICAL: see warnings below** |
| `persistence/` | Data persistence strategies (`timescaledb.persist`) |
| `system/` | Host-level system config tracked here for visibility/rollback, not read by OpenHAB from this path directly — see warnings below |
| `linux.parameters` | Service environment (`OPENHAB_HTTP_ADDRESS`, `EXTRA_JAVA_OPTS`), read by systemd, not by OpenHAB; `bin/rspec` also sources it for `EXTRA_JAVA_OPTS` — see warnings below |
| `bin/` | `rspec`, a wrapper that runs the specs with the service's `EXTRA_JAVA_OPTS` — see Running Tests |
| `transform/` | State transformation files (`.map` key→value maps, `.rb` Ruby transformers) |
| `sitemaps/` | Web UI layout (`default.sitemap`) |
| `spec/` | RSpec test suite for automation rules (`spec/lib/` for the libraries, `spec/support/` for harness workarounds) |
| `html/`, `sounds/`, `icons/` | Static assets |
| `Gemfile` / `Gemfile.lock` | Gems for the spec harness (`bundle exec rspec`, `rubocop`); see the Gems section below |
| `automation/ruby/Gemfile` / `Gemfile.lock` | Gems production loads (the add-on's default `bundle_gemfile`); see the Gems section below |
| `.rubocop.yml` | Linting configuration |

---

## Item Naming Convention

Pattern: `Floor_Room_DeviceName_Feature_Type` where Floor is optional and used only for disambiguation or to place items
in a logical hierarchy. The following prefixes are used to indicate floor level:

| Prefix | Meaning |
|--------|---------|
| `FF_` | First floor |
| `SF_` | Second floor |
| `C_` | Basement (cellar) |

Examples: `FF_Kitchen_Island_Dimmer`, `SF_Thermostat`, `C_Basement_Occupancy`, `Basement_WallOutlet_Switch`,
`ExerciseRoom_BikeTrainer_Switch`

Names that are multiple words such as "Exercise Room" or "Bike Trainer" should be camel-cased without spaces as in
`ExerciseRoom_BikeTrainer_Switch`.

**Groups** are used extensively for scene control and logical hierarchy:

```
All_Kitchen_Lights → Normal_Kitchen_Lights → FF_Kitchen
```

**Semantic tags** are applied for cross-ecosystem compatibility:

```
["Lightbulb"]  ["Switch"]  ["Measurement"]  ["Setpoint"]
```

Always check existing `.items` files for naming patterns before adding new items.

---

## JRuby Scripting Environment

Configured in `services/jruby.cfg`. The following are **auto-required on startup** — do not explicitly require them in
rule files:

- `openhab/dsl` — core OpenHAB DSL (items, rules, triggers, timers, etc.)
- `active_support/core_ext/object/blank` — `.blank?` / `.present?`
- `active_support/core_ext/string/inflections` — `.underscore`, `.camelize`, etc.

Additional libraries must be explicitly required:

```ruby
require "zwave"        # loads automation/ruby/lib/zwave.rb
require "time_helpers" # loads automation/ruby/lib/time_helpers.rb
```

### Gems

Two Gemfiles, kept in sync apart from what is deliberately different:

- `automation/ruby/Gemfile` is what production loads. The add-on's `bundle_gemfile` defaults to it, and while it exists
  `gems=` in `services/jruby.cfg` is ignored. Its `:openhab` group holds the rule gems (`activesupport ~> 8.1`,
  `minitest ~> 5`) and `openhab-scripting`, whose `path:` is the local openhab-jruby checkout, so production runs
  unreleased code. `check_update=false` stops a restart from running `bundle update --all`.
- `Gemfile` at the config root is for the spec harness. It has the same `:openhab` group, plus the
  `bundler-openhab-stub` plugin and the `:test` group (rspec, rubocop and its plugins, timecop, and `nokogiri`, which
  `openhab-scripting`'s rspec harness requires without declaring it).

Each file has its own lockfile, and the two have different `BUNDLED WITH` versions on purpose. The add-on embeds Bundler
4.0.23 (as of openHAB 5.3.0.M5); a lockfile marked with a newer version makes it install that one and restart itself,
and the add-on makes `exec` raise, so production fails to load gems. The plugin needs Bundler 4.1, which is why
production's Gemfile doesn't have it: inside openHAB the add-on itself provides the `openhab` gem. Regenerate
production's lockfile with Bundler 4.0.23 and the `openhab` gem stubbed (see the comment in the Gemfile), never with
the local 4.1.

Both `:openhab` groups also carry `irb` and `rdoc`, because `jrubyscripting console` requires irb and a bundled gem
(irb is one since Ruby 4.0) is only on the load path when it is locked; without it the console fails with a
`LoadError` that mentions the Gemfile. They are pinned (`irb ~> 1.16.0`, `rdoc ~> 7.2.0`) to the versions the add-on's
JRuby ships, because rdoc 8 depends on `rbs` and its native extension. `jrubyscripting console jline` is a basic REPL
that needs no gems.

Two more facts about the M5 add-on. It runs a bare `Bundler.require`, which loads only the `:default` group, so
`openhab/dsl` still comes from `require=` in `jruby.cfg`; every group's gems are on the load path. And it doesn't watch
the openhab-jruby checkout, only gemspecs in its gem home and the rubylib directories, so an edit there reaches
production only after a jrubyscripting reload or an openHAB restart.

Do not add gems without understanding the impact on the JRuby runtime.

---

## Rooms

The rooms (or distinct areas) defined in the house are:

| Room | Floor, Outside, or Meta |
|------|-------------------------|
| Front Yard | Outside |
| Backyard | Outside |
| Garage | First Floor |
| Entrance | First Floor |
| Dining Room | First Floor |
| Upstairs aka Upstairs Hallway | Second Floor |
| Basement | Cellar |
| Family Room | First Floor |
| Exercise Room | Cellar |
| Kitchen | First Floor |
| Office | First Floor |
| Laundry Room | First Floor |
| Basement Hallway | Cellar |
| Bedroom | Second Floor |
| Hidden Room | Second Floor |
| Living Room | First Floor |
| Christmas | Meta |
| Dinah's Room | Second Floor |
| Evan's Bedroom | Second Floor |
| Kitchen Bathroom | First Floor |
| Side Yard | Outside |

---

## Automation Rules Architecture

All active rules live in `automation/ruby/*.rb`. Rule files are named by room or feature:

```
backyard.rb       basement.rb       basement_remote.rb  bedroom.rb
entrance_lights.rb  evans_bedroom.rb   evening_lights.rb   family_room.rb
front_lights.rb   garage.rb         holiday.rb          kitchen.rb
kitchen_bathroom.rb  laundry_room.rb  living_room.rb    lock_rules.rb
office.rb         profiles.rb       scenes.rb           sun.rb
thermostats.rb
```

**Common automation patterns:**

- Z-Wave paddle multi-click triggers: `SINGLE`, `TWO`, `THREE`, `FOUR` clicks → scene changes
- Occupancy-based automation via Hiome sensors (REST API)
- Sun position triggers for outdoor/evening lighting (`sun.rb`, `evening_lights.rb`)
- Time-of-day thermostat scheduling (`thermostats.rb`)
- LED status indicators (7-color) mapped to house state via HomeSeer

**Custom profiles** (in `profiles.rb`):

- `upcase_state` — String normalization
- `binary_open_state` — Contact sensor state inversion
- `adjust_rainin_state` — Rain sensor calibration
- `number_channel_switch` — Converts a 0/1 Number channel for a ON/OFF Switch Item
- `is_low_state` — Converts a Number channel to a ON/OFF Switch Item given a threshold configuration
- `sea_level_pressure` — Converts a station pressure channel to sea-level pressure given the sensor's `elevation` in
  meters (`Weather.sea_level_pressure`); `Backyard_Barometric_Pressure` uses it with the house's 242 m

**ESPHome-backed items:**

- Perimeter door sensors (`House_Perimeter_Contacts` members) are `Contact` items (`OPEN`/`CLOSED`), not `Switch` — use
  `.open?`/`.closed?` and `OPEN`/`CLOSED` in rules and specs. `Front_Yard_Decoration_Mat_Contact` is still a
  `Switch` despite its name.
- The garage door openers expose only `door#current_operation` and `door#position`; `garage.rb` derives
  `Garage_{Small,Large}Door_State` and `_State_Binary` from them (`IDLE` plus position → `OPEN`/`CLOSED`, `IS_*` →
  the transitional state), so those two items have no channel link of their own.

---

## Library Files (`automation/ruby/lib/`)

Check these before implementing new device logic — reuse existing abstractions.

| File | Purpose |
|------|---------|
| `zwave.rb` | Z-Wave constants, thermostat modes, scene trigger helpers |
| `zigbee.rb` | Zigbee2MQTT device abstractions |
| `tasmota.rb` | Tasmota (MQTT) device helpers |
| `esphome/lc5050c.rb` | `Esphome::LC5050C` palette and effect-name constants for the LC5050C ESPHome LED controller (the office door LEDs, `Office_DoorLED_LightEffects`); used by `office.rb` and `holiday.rb`, loaded with `require "esphome/lc5050c"` |
| `harmony.rb` | `Harmony.rules`, one Harmony hub's activity-switch rules for `family_room.rb` and `basement.rb`: a switch ON starts its activity, OFF powers off only if that activity is running, and the switches follow the hub's reported activity |
| `homekit.rb` | HomeKit integration helpers |
| `homeseer.rb` | HomeSeer LED indicator color control |
| `kwikset.rb` | Kwikset smart lock keypad event parsing (Z-Wave based) |
| `aqara_cube.rb` | Aqara Cube multi-action wireless controller |
| `awtrix.rb` | AWTRIX NG clocks (Office and Bedroom): `Color` as `[r, g, b]`, `INDICATORS`, `Awtrix::Clock` (the `mqtt.awtrixlight` actions; converts colors to Java `int[]` for indicators and hex strings for notifications, and builds the single notification params map), and `Awtrix.all_clocks`, a `ClockGroup` that fans a notification or indicator out to every clock — rules call this, not `Clock` directly |
| `announce.rb` | `Announce.show`, one message on the TVs that are on (`TvNotification`) and on every clock (`Awtrix.all_clocks`), for the garage and lock rules; clock indicators stay in the rules |
| `tv_notification.rb` | Apple TV notification delivery |
| `weather.rb` | Weather Underground / PWSWeather station uploads, plus Xweather present-weather lookup (`current_conditions`, pinned to the KDPA station) and its mapping to AWTRIX NG overlays (`overlay_for`), and `sea_level_pressure` (station to sea-level pressure for the upload and the `sea_level_pressure` profile) |
| `holiday_decorations.rb` | `HolidayDecorations.rule`, one holiday's rules for `holiday.rb`: a sunset `on` proc, and a `NightOff.rule` around the `off` proc, both guarded by `Holidays.current?` |
| `holidays.rb` | Holiday constants used by decoration lighting rules, and `Holidays.current?` to test `Holiday_Mode` against one |
| `night_off.rb` | `NightOff.rule`, the shared "turn off at 10:30pm, or when VisitorMode ends overnight" rule pattern (`evening_lights.rb`, and `holiday.rb` through `HolidayDecorations`) |
| `nut_ups.rb` | NUT (Network UPS Tools) `ups.status` flag constants |
| `sun_status.rb` | `UP`/`DOWN` states for the `Sun_Status` item, maintained by `sun.rb`, and `SunStatus.up?`/`down?` to test it |
| `color.rb` | Common `HSBType` colors, plus `Color.for_temperature` (deep blue at -10°F, hue 185 at 32°F, red at 100°F), snapped to 8-bit RGB so it equals the state the clocks report back |
| `time_helpers.rb` | Time/schedule utility methods |

---

## Integrations in Use

| Integration | Protocol/Method | Notes |
|-------------|----------------|-------|
| MQTT | MQTT broker (UUID: `26bcbec1ee`) | Tasmota devices, Zigbee2MQTT bridge (surfaced as `homeassistant:device:` Things via MQTT discovery), Awtrix, Homie, both Harmony hubs (harmony-ng, see below) |
| Z-Wave JS | `zwavejs` binding (`zwavejs:gateway`) | Wall switches, thermostats, locks, smoke/leak sensors |
| Zigbee | via zigbee2mqtt | Sensors, bulbs |
| Matter | Matter binding (bridge role) | Bidirectionally links items with Apple Home over Matter: commands from Siri/the Home app/HomeKit automations arrive as item commands in openHAB, and openHAB item state changes are reported back out to Apple Home. Covers the thermostats, on/off and dimmable lights (including the `All_Hall_Lights` and `Front_Yard_Lights` groups, which `OnOffLight` accepts as a `Group:Switch`), color LED strips, and temperature/humidity/occupancy/contact sensors — the Matter bridge has no device type for garage door openers, smoke/CO alarms, leak sensors, light sensors, or generic virtual switches, so those stay on HomeKit below. `KitchenBathroom_Fan_Switch` is a single-switch `Fan` (`fanControl-fanModeSequence=5`, so Apple shows no speeds). `OnOffPlugInUnit` appears as an outlet rather than a light, so "turn off the lights" leaves it alone: it carries the Harmony activity switches (`FamilyRoom_Harmony_{WatchTV,WatchPC,ListenToMusic}_Switch` and `Basement_Harmony_WatchAppleTV_Switch`), the Werewolf Jeff mat, and the two outlets that have no "In Use" item (`Bedroom_WallOutlet`, `SF_Hallway_MiscDecoration_Switch`). Some items stay on HomeKit although Matter has a type for them, because the move would lose function: the front door lock (`DoorLock` is a single Switch, so the separate current/jammed state that `lock_rules.rb` sets would be lost), the outlets that have an "In Use" item (no `InUseStatus`), the contact sensors that report battery-low (no battery status), the Bedroom and Family Room ceiling fans (HomeKit shows fan and light as one accessory, Matter would split them), and the Office fan (its speed would have to be a Dimmer where 0% means off, which needs `office.rb` changes). It never talks to the Z-Wave radio or any device directly — Z-Wave JS (above) is still the actual device connection; Matter only bridges to/from openHAB's item layer. |
| ESPHome | ESPHome add-on (`esphome:device:`) | Native-API ESP devices: the Konnected perimeter contact zones (`konnected`), both garage door openers (`small-garage-door`, `large-garage-door`), and the front yard decoration mat (`jeff-mat`). These replaced the earlier MQTT/Home Assistant-discovery Things for the same hardware. |
| Bond Home | Bond binding | Ceiling fans |
| Hiome | REST API | Occupancy counting sensors |
| Kwikset | Z-Wave (see `kwikset.rb`) | Smart lock keypad events |
| HomeKit | HomeKit binding (bridge role) | Same bidirectional item-layer bridge as Matter above, via the legacy HomeKit Accessory Protocol — driven by item metadata rather than per-device Things. |
| Alexa | Alexa binding | Amazon Echo devices |
| Amazon Echo Control | `amazonechocontrol` binding | Echo / Echo Show devices |
| Harmony Hub | MQTT, Home Assistant discovery (`homeassistant:device:` Things) | Two hubs, both off the Logitech firmware and running harmony-ng. Each hub's activity select channel feeds `FamilyRoom_Harmony_Activity` / `Basement_Harmony_Activity`, and the select's options, published in the discovery information, are the activity list. `Harmony.rules` (`harmony.rb`, called from `family_room.rb` and `basement.rb`) maps that activity to the room's Matter switches (Family Room: "Family Room TV" / "Family Room PC" for the "Use PC" activity / "Family Room Music"; Basement: "Basement TV" for Watch AppleTV): ON starts the activity, OFF sends `PowerOff` only if that activity is the one running, and the switches (`autoupdate="false"`) follow the hub's reported activity, so the remote stays in sync. Each hub also has an MQTT trigger Thing for remote buttons: the Basement hub's (`mqtt:topic:26bcbec1ee:basement_harmony_hub_mqtt`: `BasementMovie`, `BasementNormal`, `BasementWallOutlet`) drives the Movie and Normal scenes and the wall outlet in `basement.rb`, and the Family Room hub's (`mqtt:topic:26bcbec1ee:familyroom_harmony_hub_mqtt`: `FamilyRoomLEDS`, `FamilyRoomLights`) toggles `FamilyRoom_LED_Color` and `FamilyRoom_Lights_Switch` in `family_room.rb`. |
| LG WebOS | WebOS binding | TV control |
| Onkyo / Pioneer AVR | Dedicated bindings | Audio receiver control |
| Xweather | REST API (`weather.rb`) | Present-weather codes polled every 10 minutes by `backyard.rb` into `Backyard_Weather_Condition`, then mapped to the AWTRIX NG weather overlay on the Bedroom and Office clocks (`Bedroom_AwtrixClock_Overlay`, `Office_AwtrixClock_Overlay`, cleared with an empty string). Conditions come only from Xweather, from the KDPA station rather than the one nearest the house (K06C), which has no present-weather sensor and only ever reports cloud cover; a failed lookup clears the overlay. Frost is the one exception and uses `Backyard_Temperature`. |
| AWTRIX NG | MQTT, `mqtt:awtrix-ng-clock` / `mqtt:awtrix-ng-app` Things | Matrix notification display (Office and Bedroom clocks); app names allow only letters, digits, `-` and `_`. The app `text-color` channel only accepts a color and can't be cleared, so `backyard.rb` colors the outdoor temp by feels-like temperature (`Color.for_temperature`) on both clocks, except that from 9:30pm to 7am the Bedroom app is set to the clock's own `Bedroom_AwtrixClock_TextColor` instead. |
| OpenHAB Cloud | Cloud service | Remote access |

> **Note:** Matter and HomeKit above bridge openHAB's item layer to Apple Home, bidirectionally — a command from Siri/the Home app becomes an openHAB item command, and item state changes are reported back out. Neither talks to underlying device hardware directly; a command arriving via Matter for a Z-Wave thermostat still gets sent to the device over Z-Wave JS, not Matter.

**Reference documentation** — check these for the authoritative list of supported accessory
types, characteristics, and configuration parameters before adding or editing metadata:

- OpenHAB core docs: <https://www.openhab.org/docs/>
- Add-ons index: <https://www.openhab.org/addons/>
- HomeKit: <https://www.openhab.org/addons/integrations/homekit/>
- Matter: <https://www.openhab.org/addons/bindings/matter/>
- Alexa: <https://www.openhab.org/docs/ecosystem/alexa/>

---

## Adding New Devices

Follow this checklist when onboarding a new device:

1. **Thing** — Define in the UI, or check `things/` for existing DSL patterns; follow established Thing conventions for
   the binding in use.
2. **Item** — Add to the appropriate room `.items` file in `items/`; follow the `Floor_Room_DeviceName_Feature_Type`
   naming convention; add semantic tags for HomeKit/Alexa compatibility.
3. **Rule** — If automation is needed, add to the relevant `automation/ruby/*.rb` file (or create a new one); check
   `lib/` for reusable device abstractions first.
4. **Library** — If a new device type needs reusable logic, add a helper module to `automation/ruby/lib/`.
5. **Persistence** — The catch-all in `persistence/timescaledb.persist` already stores and restores every item; add
   `timescaledb` item metadata for extended retention. A one-shot item that shouldn't be restored (TTS, toast, clock
   text) joins the `Persistence_NoRestore` group, and a scene trigger joins `Clear_Scenes`. Don't name an item in
   `timescaledb.persist` — see Persistence below.
6. **Transform** — Add a `.map` file to `transform/` if state mapping is needed (e.g., numeric codes → human-readable
   strings).

---

## Developer Workflow

### Running Tests

```bash
bin/rspec                                       # run all specs
bin/rspec spec/kitchen_spec.rb                  # run a single spec file
bundle exec rspec                               # the same without the service's JVM flags
```

`bin/rspec` sets `JAVA_OPTS` to the `EXTRA_JAVA_OPTS` it sources from `linux.parameters` (ZGC, heap size, transparent
huge pages), so the spec JVM is configured like the service's; it reads nothing else from that file, because the
harness turns every exported `OPENHAB_*` variable into a system property. It doesn't speed anything up: launches took
the same time with and without the flags. It sources the file with bash, so keep `linux.parameters` to plain `KEY=value`
lines with double-quoted values.

Tests use `openhab/rspec` (from `openhab-scripting`) which provides a mocked OpenHAB runtime. `timecop` is available for
testing time-dependent rules. Each spec file corresponds to a rule file: `spec/kitchen_spec.rb` tests
`automation/ruby/kitchen.rb`. Specs for the libraries in `automation/ruby/lib/` live in `spec/lib/`, named after the
library: `spec/lib/weather_spec.rb` tests `automation/ruby/lib/weather.rb`. A rule spec is a bare
`RSpec.describe "kitchen.rb"` (rule files define no class); a lib spec describes its module, which
`RSpec/DescribeClass` enforces for `spec/lib/`.

Run rspec from this directory (the config root): the harness builds its clone at `Dir.pwd/.karaf`, and `.rspec` and the
`Gemfile` are found from the current directory too. Keep `spec/`, `.rspec` and the Gemfile used for specs out of
`automation/ruby/`: the harness and production both load every `.rb` under it as a rule, so a spec file there runs a
second time without rspec's hooks, and production tries to run it as an automation script.

Use an existing spec, such as `spec/garage_spec.rb`, as a template when creating new spec files. A rule with an `id:`
is found with `rules["id"]`; for one without, `rule_named("rule name")` (`spec/support/rule_helpers.rb`) finds it by
name, so don't add an id to a rule only for a spec.

A rule spec says how the rule responds to whatever triggered it: one example per trigger, plus the branches inside the
rule (an `only_if`, an unknown state, a time window). It never asserts that the rule ignores something it has no trigger
for, such as a click type it doesn't handle, because that only restates the trigger list.

`spec/profiles_spec.rb` drives a profile the way a binding would: it links an item (built in the example, with
`autoupdate: false`) to a channel of a real thing the harness gave a mock handler, and sends a state through that
handler's `callback.state_updated`. The harness gives each example its own `ProfileFactory`, so the spec `load`s
`profiles.rb` first. The profile runs on openHAB's own threads, so the spec waits for the item to change.

Run specs under JRuby 10.1.3.0 (`chruby jruby-10.1.3.0`), ignoring `.ruby-version`: it is the JRuby that the openHAB
5.3.0.M5 add-on embeds and that openhab-jruby's CI uses, and it implements Ruby 4.0.9. chruby gives each JRuby its own
gem directory, named after the Ruby version it implements (`~/.gem/jruby/4.0.9`), so a newly installed JRuby needs one
`bundle install` before `bundle exec rspec` finds its gems. rspec is the only thing here that needs JRuby (rubocop runs
under MRI, see Linting). `.rspec` puts `automation/ruby/lib` on the load path so a spec can `require` a library at file
level; the harness only adds it later, in `before(:suite)`.

The first run clones the live instance (`/var/lib/openhab`) into the gitignored `.karaf/`, which takes about a
minute; later runs reuse it. The harness's own copy (openhab-jruby#588) skips anything the user running rspec can't
read, anything that is neither a file nor a directory, and anything that disappears while it is copied, each with a
warning on stderr, so check that warning if a spec needs a file from there. It also leaves out the top-level `cache/`,
`openhab-start-level`, hidden entries (the `openhab` user's home clutter) and any `*.bak` file, and makes `tmp/` empty.
The harness's own cleanup deletes `cache`, `jsondb/backup` and `marketplace` from the clone, plus the marketplace and
add-on-service files (`jsondb/org.openhab.marketplace.json`, `jsondb/org.openhab.jsonaddonservice.json`,
`config/org/openhab/jsonaddonservice.config`) and the fileinstall config directory
(`config/org/apache/felix/fileinstall`); it would delete all of `jsondb` only if `include_jsondb` were false, which it
isn't by default. Its `rm_rf` of `tmp/*` and `logs/*` doesn't expand the globs. A clone is about 0.6 GB. `nokogiri` is
in the root `Gemfile`'s `:test` group because `openhab-scripting`'s rspec harness requires it without declaring it. The
`bundler-openhab-stub` plugin (openhab-jruby#602, which needs Bundler 4.1) stands in for the `openhab` gem that the live
openHAB JVM normally provides, taking its version from `$OPENHAB_USERDATA/etc/version.properties`; it is required by
openhab-jruby, so keep it in the root `Gemfile`.

The harness loads every rule file on the rspec thread, so `thermostats.rb`'s top-level `ensure_states!` would stay on
for every example: a spec's `update` to the state an item already has is dropped, and an `updated` rule never fires.
`spec/spec_helper.rb` turns it off before each example. Rules keep the setting they were created with, so they still
behave as in production. Reported as openhab/openhab-jruby#593; remove that hook once a fix ships.

The harness clones production's addon settings into `.karaf/`. Its maintainers' guidance is to install the bindings but
never start them: their XML and storage-based type providers give things their real shape, and the harness's mock
handler factory stands in for the handlers. `spec/support/karaf_addons.rb` hooks the harness's `cleanup_instance` and,
on every launch, rebuilds the clone's addon settings from production's: every category is dropped except `binding`,
which is copied as production has it (the harness blocks the others from starting anyway). Installing the bindings
needs their jars, and the clone's Maven repository (`tmp/mvn`) starts empty, so the same hook copies production's into
it, only what is missing or changed in size, rather than have Karaf download about 140 MB. Pointing the clone's
`org.ops4j.pax.url.mvn.cfg` at production's repository instead would put `/var/lib/openhab/` in `etc/`, which the
harness's isolation check (below) refuses to start with.

Two add-ons production runs from jars in `/usr/share/openhab/addons` rather than from a binding in the settings: the
hand-installed AWTRIX NG build of the Awtrix3 add-on (until its PR merges) and the esphome add-on. `karaf_addons.rb`
copies the jars listed in `EXTRA_JARS` into `.karaf/spec-addons/` and points the clone's fileinstall at that directory
instead of production's addons directory, for their thing types: that directory also holds jars the specs don't want
(the PostgreSQL driver), and esphome's `jakarta.validation-api` is in the runtime's system repository, not there.
esphome sits outside every bundle tree the harness blocks, so `karaf_addons.rb` blocks it by name, and it needs
`jakarta.validation-api` (also in `EXTRA_JARS`) to resolve and the `bluetooth` binding. The AWTRIX NG jar has the same
symbolic name as the `mqtt` binding's own `awtrixlight` bundle, as in production, and adds the `awtrix-ng-*` thing
types. If a jar isn't found the run prints a warning and the things that need it have no thing type, so openHAB holds
them back.

The clone also inherits production's ConfigAdmin store, where every config still names the production file it was
loaded from (`felix.fileinstall.filename=file:/var/lib/openhab/etc/….cfg`), and the clone's fileinstall saves each
config update to the file named. Left alone, a run could rewrite production's `org.openhab.addons.cfg` and make openHAB
uninstall add-ons. The harness's `isolate_clone` (openhab-jruby#587) runs on every launch, before its own cleanup of the
clone: it repoints the clone's configs at itself, turns off fileinstall's config saving, and raises before Karaf starts
if anything in the clone's `config/` or `etc/` still mentions `/var/lib/openhab/`. If it raises, something new is
leaking production paths: fix that rather than loosening the check. Since a regression here costs data, not a failing
spec, check a launch against hashes of production's `etc/*.cfg` and `config/org/openhab/*` after a harness upgrade.

Things only get their mock handlers a few seconds after Karaf reports started, so `spec/support/thing_initialization.rb`
waits in `before(:suite)` until the number of things with a handler has stopped changing (about 6s); without that,
examples that happen to run first see things with no handler. If no thing has a handler after 30s the launch is bad and
it raises, so a flaky startup is one error instead of dozens of failures. Every thing has its thing type, so openHAB
doesn't hold any back; before the esphome and AWTRIX NG jars were deployed, the wait had to force those to initialize.

The harness runs against the live conf directory, and `services/runtime.cfg` re-applies production's default
persistence service (`timescaledb`) after the harness has made its mock service the default. So
`spec/support/mock_persistence.rb` sets the default again in `before(:suite)`; otherwise every `average_since`-style
lookup in a rule logs a warning and finds nothing.

The Awtrix clocks' actions (`mqtt.awtrixlight`) come from a real thing handler, and the harness's mock handlers provide
none, so `spec/support/awtrix_clocks.rb` gives every example a stand-in `Awtrix.all_clocks`. A spec that asserts on the
clocks stubs `Awtrix.all_clocks` itself, which takes precedence.

**Expected log noise.** A full run still writes these to the instance's `openhab.log`; none is a spec problem:

- 3 ERRORs per launch (`FrameworkEvent ERROR`, each logging a `ZipException` and its cause, so 6 `ZipException` lines)
  on `geronimo-osgi-locator.jar`: the distro's own `org.apache.aries.javax.jax.rs-api` bundle embeds a jar with a
  malformed zip extra field that JDK 21 rejects when Karaf reads bundle headers. Production hits it only at first
  install; the harness re-provisions on every launch.
- `No ProfileFactory found which supports profile 'basic-profiles:state-filter'` WARNs, all for the `Backyard_Humidity`
  link (`items/backyard.items`): the harness blocks the `org.openhab.transform` bundle tree from starting, so profiles
  from `basicprofiles` don't exist, and the warning is logged when specs update that item. The count follows which specs
  run: 31 for the full suite, none for a launch of `spec/laundry_room_spec.rb` alone.
- `A thing with UID ... is already tracked by ThingManager` ERRORs, in 7 of 25 launches on 5.3.0.M5 and JRuby 10.1.1.0
  (7 to 22 of the things); under JRuby 10.1.3.0 the first launch hit 73 things and the next two hit none. It is a race
  in openHAB core, where `ThingRegistryImpl` announces a thing twice while the `ThingManager` is registering as a
  tracker. Every thing still got its handler in the launches checked (the suite passed after the 73), so it isn't a sign
  of a bad launch.
- Xweather "no observation" / "bad gateway" WARNs: the weather specs exercise the failure paths on purpose.
- `Loading script …/lib/*.rb` and `CurrencyService … removed` WARNs: harness and jrubyscripting internals.
- `Dependency listener not found; dependency tracking disabled.` WARN, once per launch: `$dependencyListener` is set
  only by the jrubyscripting add-on's script engine, and the harness doesn't run that add-on, so dependency tracking is
  always off in the specs.
- Jetty, on the `upnp-main` thread: on 5.3.0.M4 an `ExceptionInInitializerError` on every launch; on 5.3.0.M5 none, but
  the 8 `NoClassDefFoundError` WARNs that follow it (`HttpParser`, `PreEncodedHttpField`) are still there on every
  launch. The specs use neither.
- `Unknown lock state 254` WARN: a rule logging while a spec drives the lock.

**Flaky launches.** The suite is expected to be green (seeds 17902 and 40648 both pass), but a launch can still hit a
race in the harness's startup that can't be fixed from this repo, so rerun before chasing a failure. On 5.3.0.M5 and
JRuby 10.1.1.0, with the bindings and both jars installed, 25 launches of `spec/laundry_room_spec.rb` all passed in
about 86s each (one launch of it under JRuby 10.1.3.0 took 85s, and the full suite about 115s, of which the launch is
about 73s); one earlier launch in 29 (the first after the jars were added) raised `$ir was not populated by the default
script scope` from the harness's own wait, with `ConfigXmlConfigDescriptionProvider` "Timeout waiting for reg change"
ERRORs in the log. The signs are an error outside the examples (`$ir was not populated`, `NoMethodError`/`NameError`
while loading `openhab/rspec` or `openhab/dsl`, "Bundle has been uninstalled"), the "no thing got a handler" error from
`thing_initialization.rb`, or a launch that never finishes (run it under `timeout`; a healthy one takes about 90s).
`.karaf/logs/openhab.log` accumulates across launches, so compare against its size before the run.

### Linting

```bash
bundle exec rubocop                   # check all files
bundle exec rubocop --autocorrect     # auto-fix safe violations
```

Run rubocop under MRI (`chruby ruby-4.0.9`, the Ruby version JRuby 10.1.3.0 implements), not JRuby: it only parses
Ruby, needs nothing from the openHAB runtime, and starts much faster (about a second for a spec file). rspec is the one
that needs JRuby (`chruby jruby-10.1.3.0`, see Running Tests).

Key rules enforced by `.rubocop.yml`:

- Double-quoted strings required
- Target Ruby version: 4.0 (JRuby 10.1 implements Ruby 4.0)
- Plugins: `rubocop-openhab-scripting`, `rubocop-performance`, `rubocop-rspec`
- Metrics cops: disabled
- `scripts/` directory: excluded from linting
- `RSpec/DescribeClass` skips the rule specs (`spec/*_spec.rb`) but applies to `spec/lib/`; `RSpec/ExampleLength` allows
  10 lines

Run rubocop before submitting any rule changes.

**rubocop only applies to `.rb` files** (`automation/ruby/`, `spec/`, and any Ruby transformers in
`transform/` — e.g. `transform/outletinuse.rb`; note `transform/` also holds non-Ruby `.map` files,
which are not `.rb` and are not lintable by rubocop). It is a Ruby parser/linter
and has no knowledge of OpenHAB's other config DSLs. **Never run it against `.items`, `.sitemap`,
`.persist`, `.map`, `.cfg`, or `.things` files** — it will fail with `Lint/Syntax` parse errors that
look like real problems but are just rubocop trying to parse a non-Ruby file as Ruby. There is no
linter/syntax checker for these file types in this repo; verify them by cross-checking against
existing entries in the same file and, where possible, confirming via the OpenHAB MCP tools
(`search_items`, `get_thing_details`, etc.) that the config was accepted at runtime.

---

## Style Conventions

**Line length:** target 120 characters for documentation and code, matching RuboCop's default
`Layout/LineLength` (already enforced for `.rb` files via `.rubocop.yml`). Standard exceptions apply
(Markdown tables, bare URLs/links, fenced code blocks keeping their own idiomatic wrapping).

**Project-specific exception:** the non-prose config DSL files in this repo — `.items`, `.sitemap`,
`.persist`, `.things`, `.map`, and `.cfg` — are exempt from the 120-character guideline. These mirror
the file types already grouped together in the Linting section above as "not lintable like Ruby";
they're terse config, not prose, and wrapping a device/item definition line doesn't improve readability.

---

## Sensitive and Critical Files

**Do not expose credential values in responses. Do not rewrite service config files wholesale.**

| File / Pattern | Risk |
|----------------|------|
| `transform/weather_secrets.map` | Weather Underground / PWSWeather credentials and Xweather keys (`xweather_id`, `xweather_secret`) |
| `services/openhabcloud.cfg` | OpenHAB Cloud UUID and secret |
| Any `.cfg` file containing `password`, `secret`, `token`, or `key` fields | Credentials |
| `services/*.cfg` (all) | System-critical; incorrect edits can prevent OpenHAB from starting |
| `persistence/timescaledb.persist` | Modifying persistence strategies can cause data loss or startup failures |
| `linux.parameters` | `EnvironmentFile` of `openhab.service` (loaded after `/etc/default/openhab`, so it wins); a bad edit changes the JVM flags or HTTP listen address, and only applies after `systemctl restart openhab`. Must stay at the top of this directory: the packaged unit hardcodes `/etc/openhab/linux.parameters` |
| `system/log4j2.xml` | Live logging config, symlinked from `/var/lib/openhab/etc/log4j2.xml` (see below) — bad XML breaks logging on hot-reload |

When changes to `services/*.cfg` are required: explain the specific field and value to change rather than rewriting the
entire file.

**`system/log4j2.xml`**: `/var/lib/openhab/etc/log4j2.xml` (the path OpenHAB/Karaf actually reads) is a symlink into
this repo's `system/log4j2.xml`, so edits here take effect directly and are versioned. This file is registered as a
dpkg conffile for the `openhab` package, and `/etc/apt/apt.conf.d/50unattended-upgrades` sets `--force-confold`, so
package upgrades will not silently overwrite local changes — a differing default is left alongside as `.dpkg-dist`
for manual review instead. The one residual risk: if a future openHAB package reinstall/repair ever writes straight
to that path bypassing the conffile-modified check, it would replace the symlink with a plain file, silently
decoupling it from git — worth a quick `ls -la /var/lib/openhab/etc/log4j2.xml` check after any major openHAB
upgrade to confirm it's still a symlink.

---

## Transformation Files

- **`.map` files** — Simple key→value state mappings loaded by the Map transformation service.
  Example — `lock_user.map`: `1=Keith`, `2=Sarah`, `3=kids`
- **`.rb` files** — Ruby-based transformers (e.g., `outletinuse.rb` for outlet in-use state formatting)

---

## Persistence

- **`timescaledb.persist`** — Primary (and only) persistence strategy, via the native **TimescaleDB** addon (time-series
  database built on PostgreSQL), connecting to `192.168.23.50:5432/tsopenhab`. Strategies in use: `everyChange`,
  `restoreOnStartup`.

Retention policy: 3-year (1095-day) global default (`services/timescaledb.cfg`), as of 2026-08-01 — was 30 days.
Compression activates after 45 days. Every item gets `everyChange + restoreOnStartup` via the catch-all `*` rule and
inherits the 3-year default, except the members of `Clear_Scenes` (scene triggers) and `Persistence_NoRestore`
(one-shot command channels), which are stored with `everyChange` only.

Lines in an Items block of a `.persist` file are **additive**: an item gets the strategies of every line that matches
it, and is stored once per matching `everyChange` line. Naming an item on its own line while `*` also matches it
therefore stores every change twice (and still restores it), and an exclusion (`!Group*`) only applies to the line it
is written on. Keep the item lists out of `timescaledb.persist`: put the exclusions on the `*` line and use groups.

39 long-lived sensor and energy items (named in a comment in `timescaledb.persist`'s "Long-lived sensor and energy
items" section, since `*` already covers them) carry
`timescaledb=" " [retentionDays="1095", aggregation="...", downsampleInterval="..."]` item metadata so the addon's
nightly downsampling job actually aggregates them (`AVG`/`SUM`/`MAX` depending on the item — weather
station items downsample every 5m, everything else every 1h). `Backyard_Last_Updated` is explicitly
special-cased *down* to `retentionDays="14"`, since as a near-continuous heartbeat timestamp it would otherwise
dominate storage under the new 3-year default (93% of non-long-lived write volume in a 10-day sample). The `FamilyRoom_Harmony_*` and `Basement_Harmony_*` items get the same 14-day cap, since their history isn't
worth keeping.

**Important structural note:** TimescaleDB's native retention/compression policies (`timescaledb_information.jobs` in
Postgres) operate per-chunk on the whole `items` hypertable, not per-item — so the global `retentionDays` config value
is a hard ceiling no per-item metadata can exceed, while a bare per-item `retentionDays` (with no `aggregation`) runs
an independent per-item DELETE that *can* prune an item earlier than the global default. Also: editing
`services/timescaledb.cfg`'s `retentionDays`/`compressionAfterDays` values alone does **not** change the live Postgres
policy on an already-existing job — the addon logs "policy set" on every restart regardless of whether anything
changed, but never reconciles an existing job. Live changes require a direct `alter_job()` call against Postgres (see
`git log` for the two incidents this caused / fixed).

The nightly downsampling job deletes raw rows older than the raw window, including rows in chunks already
compressed (after 45 days). Postgres caps decompression per DML transaction at 100000 tuples by default, which made
the high-volume items fail with "tuple decompression limit exceeded" from 2026-10-26. The `openhab` role therefore
has `timescaledb.max_tuples_decompressed_per_dml_transaction = 0` (set 2026-11-06 via `ALTER ROLE`). It lives in
Postgres, not in this repo, so re-apply it if the database is rebuilt.

Items that must survive reboots (e.g., thermostat modes, switch states, LED indicator colors) are covered by the
catch-all `restoreOnStartup` strategy — no explicit listing required unless the item needs extended retention.

An item with no backing channel (a virtual switch) that rarely changes keeps a single row, which retention eventually
prunes; the item is then NULL after the next restart, and `item.off?` is false for NULL. Rules that read such an item
should treat NULL deliberately: `!item.on?` to default to off (as `entrance_lights.rb` and `night_off.rb` do), not
`item.off?`.

---

## Keeping This File Up to Date

When executing any task that adds new devices, bindings, libraries, or changes structural conventions, **update this
file** as part of the same task. `AGENTS.md` should always accurately reflect the current state of the repository.

---

## Model Context Protocol (MCP) Servers

### Openhab MCP Server

When working with these files information on things, items, and more can be retrieved from the OpenHAB MCP server. The
server is running on the same host as OpenHAB and is configured as an MCP server with the name `openhab`
