# Nest wall controller for Mitsubishi mini-splits: overview and build plan

Prepared 2026-12-31 from source review and host-side rendering. **Nothing here has run on a Nest, an Atom or a mini-split yet.**

Labels used below:

- **[SOURCE]** read in the code or docs at the commits in section 11
- **[RUN]** executed during preparation
- **[OWNER]** stated by the project owner
- **[PROPOSED]** a design choice that can still change
- **[UNVERIFIED]** believed but not checked

---

## 1. Goal

Use a US 3rd-gen Nest Learning Thermostat as the wall controller for one Mitsubishi indoor unit. An M5Stack AtomS3 Lite on the unit's CN105 port talks to the Nest directly over Wi-Fi. Home Assistant (HA) is an optional observer and second controller, never a dependency.

### In scope for version 1

- Heat, Cool and Off, target temperature, running state
- The Nest's room temperature used as the mini-split's room temperature
- Fan speed, vertical vane and (where fitted) horizontal vane, set from the Nest's Settings menu
- Mode, fan, vanes, errors and offline state on the home screen
- Pairing: hold the Atom's button for 2 s, then pick the device on the Nest

### Out of scope for version 1

- Choosing Dry or Fan-only from the Nest. If another controller selects them, the Nest still displays them.
- Auto / Heat•Cool
- Coordination between thermostats that share an outdoor unit
- TLS on the Nest-to-Atom link

## 2. Fixed constraints [OWNER]

- One Nest per indoor unit. Several indoor units share each outdoor unit, so **avoid Auto and Heat•Cool everywhere**.
- Some indoor units have motorized left-right vanes; others don't.
- Keep the Nest's original base, for its temperature and humidity sensors.
- Power the Nest through its rear micro-USB port with a flush right-angle plug, not 24 VAC.
- Atoms already run in production on the mini-splits. The CN105 wiring and signal levels are proven there. **Develop on a spare Atom, not a production one.**
- The Atom's front button is easy to reach once installed.
- muart runs on the Atoms, from the public repository.
- Custom work in unfr0zen is acceptable.

## 3. Architecture

```
Nest Learning Thermostat, 3rd gen
  unfr0zen (remote mode) + "Mini Split" theme
  + small fork: Fan / Vane / Wide vane / Pair pages, mDNS search
        |
        |  MQTT over Wi-Fi. The Nest is the client.
        v
AtomS3 Lite (ESPHome)
  nest_link component (ours): MQTT endpoint, sync logic, pairing, button, LED
  muart mitsubishi_itp (stock)
        |                              \
        |  CN105 serial                 \  ESPHome native API (optional)
        v                                v
Mitsubishi indoor unit              Home Assistant
```

**Responsibilities**

- The **mini-split** is the truth for what is applied.
- The **Atom** owns synchronization. Requests from the Nest and HA go through it, and both mirror the confirmed result.
- The **Nest** displays, collects input and measures the room.

### Decisions

| # | Decision | Reason |
|---|---|---|
| D1 | Do not fork muart | ESPHome combines several `external_components`, so our code can sit beside it and use its standard climate, select and sensor entities |
| D2 | The Atom hosts the MQTT endpoint | Stock unfr0zen already has an MQTT client with sleep, wake and reconnect handling |
| D3 | Use unfr0zen's remote mode | It simulates wiring, never switches the base's outputs, and keeps the base's real sensors when seated [SOURCE] |
| D4 | **Open:** purpose-built endpoint or Mosquitto | See section 4. Settle it in milestone 1 |
| D5 | Fork unfr0zen only for menu pages and pairing | Themes can only draw. They receive no input [SOURCE] |
| D6 | Pairing is the MQTT login itself | No second protocol to design |

### Alternatives rejected

- **HA as the bridge:** puts HA in the control path. Still useful as a behavior reference on the bench.
- **ESPHome API client inside unfr0zen:** possible, but needs a new encrypted protobuf client in a fast-moving codebase, plus wake handling for a second port.

## 4. Open decision D4: the MQTT endpoint on the Atom

An earlier recommendation was Espressif's Mosquitto port. Writing this plan exposed two problems with it:

1. **No publish function.** Its public API is `mosq_broker_run`, `mosq_broker_stop` and two callbacks. To send commands to the Nest, our code would need a second, loopback MQTT client. [SOURCE]
2. **It retains everything.** On connecting, the Nest publishes retained HA discovery messages. A simulated heat/cool unit produced **54 messages totaling 32,046 bytes**, the largest 1,842 bytes. State JSON was another 2,138 bytes. [RUN] Raw data buckets are retained too and were not measured. The AtomS3 Lite has 512 KB of SRAM and no documented PSRAM. The port hard-codes `retain_available = true`. [SOURCE]

**Recommendation [PROPOSED]:** write a small, single-client MQTT 3.1.1 endpoint inside `nest_link`. It reads the few topics it needs, discards the rest as they stream in, and publishes directly. Keep Mosquitto as the fallback.

What the endpoint must handle, from unfr0zen's client [SOURCE]:

- The client tries MQTT 5 first. Reply `CONNACK` code 1 and it redials at once with 3.1.1, and stays on 3.1.1 until its process restarts.
- `CONNECT` with user name, password and a retained will; client ID `nestlocal-<serial>`. It asks for a persistent session; always answer "session present" = 0 so it subscribes again.
- One filter per `SUBSCRIBE`, at QoS 1. Filters: `nestlocal/<serial>/set/#`, `homeassistant/status`, `nestlocal/<serial>/sensors/+`.
- Incoming `PUBLISH` at QoS 0 and 1. Send `PUBACK` for QoS 1.
- `PINGREQ` and `DISCONNECT`.
- **Keepalive is 3,600 s.** Do not drop a silent connection before 5,400 s. A sleeping Nest wakes about every 30 minutes.
- Discard payloads of any length without buffering them whole.
- Accept a new connection from the same serial as a replacement for a stale one.
- There is no queue for a sleeping client under this design, so resend the complete desired state after every connect.

## 5. Interface: Nest and Atom

Topic prefix `nestlocal`; `<s>` is the Nest's serial.

### Stock topics the Atom reads

`nestlocal/<s>/state` (JSON, retained). Useful fields: `mode`, `target`, `current_temperature`, `backplate_temperature`, `current_humidity`, `action`, `battery_level`, `external_power`, `remote_status`, `wakes`, `asleep`.

`nestlocal/<s>/availability`: `online` or `offline`.

### Stock commands the Atom sends

Publish plain text to `nestlocal/<s>/set/<command>`. **Never retain commands**: the Nest would receive them again on every connection. Bad payloads are only logged on the Nest, with no error topic.

| Command | Payload | Notes |
|---|---|---|
| `mode` | `off`, `heat`, `cool` | Never send `heat_cool` |
| `target` | °C, 4.5 to 35 | Clamp to the mini-split's range before applying |
| `remote_status` | `heat_cool idle`, `heat_cool heating`, `heat_cool cooling`, `heat_cool fan` | Expires after 15 min. Resend every 5 min and on change |
| `clear_schedule` | any | Once, when pairing |
| `stock_temperature_rounding` | `OFF` | Reports to 0.01 °C instead of 0.5 °C or 1 °F |
| `raw/device` | JSON object | Carries the theme fields below. Send only when a value changes |

- The first word of `remote_status` lists the modes on offer, not the current mode. **Keep it constant**: changing it restarts the Nest's screen program.
- `heat_cool` equipment also offers the Heat•Cool mode on the Nest. If someone selects it, the bridge must put the previous mode back. Hiding the choice is a fork task to investigate.
- **Do not send `external_temperature`.** It would replace the Nest's own reading.

### Theme fields, merged into `raw/device`

| Field | Values |
|---|---|
| `ms_mode` | `"dry"`, `"fan"`, or `""` |
| `ms_running` | `false` when Dry or Fan is set but idle |
| `ms_fan` | `"auto"`, `"quiet"`, 1 to 4 |
| `ms_vane` | `"auto"`, `"swing"`, 1 (flat) to 5 (down) |
| `ms_wide` | `"auto"`, `"swing"`, `"split"`, 1 (far left) to 5 (far right). Omit for units without it |
| `ms_error` | Amber text such as `"Error E6"`, or `""` |
| `ms_notice` | White text such as `"Standby"`, or `""`. An error takes precedence |
| `ms_link` | `false` when the mini-split can't be reached |

Example:

```json
{"ms_fan": 3, "ms_vane": 2, "ms_wide": 3, "ms_mode": "", "ms_error": "", "ms_notice": "", "ms_link": true}
```

### Mapping to muart

| Theme | muart |
|---|---|
| Fan auto, quiet, 1, 2, 3, 4 | `AUTO`, `QUIET`, `LOW`, `MEDIUM`, `HIGH`, custom mode `VERYHIGH` |
| Vane auto, 1 to 5, swing | `Auto`, `1` to `5`, `Swing` |
| Wide auto, 1 to 5, split, swing | `Auto`, `<<`, `<`, `\|`, `>`, `>>`, `<>`, `Swing` |

### New messages for the fork [PROPOSED]

- **Nest to Atom:** `nestlocal/<s>/minisplit/request`, for example `{"id": 17, "fan": 3}`. Keys: `fan`, `vane`, `wide`. Not retained.
- **Atom to Nest:** the confirmed value arrives through `raw/device`. For rejection, `nestlocal/<s>/set/minisplit_result`, for example `{"id": 17, "error": "not supported"}`.
- **Capabilities:** add `ms_caps` to `raw/device`, for example `["fan", "vane", "wide"]`, so the menu hides what the unit lacks.
- The menu shows an error if nothing confirms within about 10 s. muart polls every 5 s by default.
- The Nest's client drops publishes made while disconnected, so the page must check the connection first.

## 6. Synchronization rules

Port the behavior of HA's `follow.py` rather than inventing it. Its constants [SOURCE]: settle 8 s, wait up to 5 s for a mode change before sending targets, resend every 5 min, 3 attempts, and treat targets within 0.3 °C as equal.

1. Whichever side changes first leads. Ignore the other side's echoes until things settle.
2. After any reconnect or reboot, the **mini-split leads**. Never push an old Nest target onto it.
3. The Nest shows whole °F, while muart uses °C. Compare with tolerance, or the two will chase each other.
4. Apply a mode before its target. The Nest may bring back a different target when its mode changes.
5. Clamp targets to what the mini-split accepts and reflect the clamped value back.
6. If the mini-split enters Heat•Cool or Auto, display it but don't command it.

### Room temperature

- Feed `current_temperature` into an ESPHome template sensor listed under muart's `temperature_source` `sources`.
- Set muart's `echo_interval` to about `60s` and `timeout` to `60min`, its maximum. An idle Nest may report only every 30 min. On timeout muart falls back to the indoor unit's own sensor. [SOURCE]
- The source selection is saved, but defaults to internal. Select the Nest once after pairing. [SOURCE]
- **Safety check:** if the display is off its base, remote mode shows a **made-up temperature**. Stock state has no field that says so clearly. Until the fork reports whether the base is seated, reject implausible jumps, and test this case. Don't let a simulated number drive the heat pump.

### Failure behavior

| Failure | Expected behavior |
|---|---|
| HA down | No effect on the Nest or mini-split |
| Nest unreachable | Mini-split keeps its settings; room temperature falls back after the timeout |
| Atom unreachable | The Atom can't send `ms_link: false`. Stock Nest shows idle once `remote_status` expires at 15 min. Improve the theme to treat `ui.nest.state.remote_status == "none"` as offline; the fork can detect it sooner |
| CN105 silent | Atom sends `ms_link: false` |
| Mode conflict on a shared outdoor unit | Unknown. Record what muart's error and standby sensors report on real hardware |

## 7. Pairing

1. Hold the front button for 2 s. The LED flashes blue and a 5-minute window opens.
2. On the Nest: Settings → Mini-split → Pair.
3. The Nest lists the devices that are in pairing mode, by name.
4. Choose one. The LED turns solid green and the window closes.

**Protocol [PROPOSED]**

- The Atom always advertises `_nest-link._tcp` over mDNS with TXT values `id`, `name`, `proto` and `pairing` (0 or 1). ESP-IDF can update TXT values at run time; ESPHome already does so in its mDNS code.
- The Nest generates a random password of at least 128 bits, then connects with its serial as the user name.
- While the window is open, the Atom accepts the first new Nest and stores its serial and password. Otherwise it rejects unknown logins.
- Keep the old pairing until the new one has connected successfully.
- The Nest stores the Atom's `id`, last address and password. If a connection fails, it searches for the `id` again. No fixed IP address is needed.
- Manual IP entry is the fallback, because mDNS doesn't normally cross VLANs. unfr0zen's hold-duration page is an existing ring-driven number picker.
- Also expose "Start pairing" as a button entity in HA.

**With stock unfr0zen**, before the fork exists: give the Atom's address, a user name and a password to unfr0zen's setup, then hold the button. Accept the client ID's serial on first login.

**Known limit:** plain MQTT sends the password unencrypted on the local network, and anyone on that network could claim an Atom during the window. Both sides can support TLS later.

## 8. Nest fork

### Menu

Press → Settings → **Fan** → turn to an option → press.

| Entry | Options |
|---|---|
| Fan | Auto, Quiet, Low, Medium, High, Very high |
| Vane | Auto, 1 to 5, Swing |
| Wide vane | Auto, far left, left, center, right, far right, split, swing |
| Mini-split | Connection status, Pair, manual address |

- Apply on the press, not while turning.
- Move the checkmark only when the mini-split confirms.
- Stay on the page after a choice. Back returns to the menu.
- Hide the stock Fan control, a run timer for ducted systems. Where it appears in remote mode is [UNVERIFIED].

### Where the code goes [SOURCE]

| Area | File or directory |
|---|---|
| Page flow | `platform/common/nlclient/src/custom_flow.h` |
| Page drawing and requests | `platform/common/nlclient/src/custom_screen.c` |
| Translations (every catalog needs the same IDs) | `platform/common/nlclient/src/locales/*.inc` |
| Menu list | `crates/unfr0zen-core/src/nlclient/menu.rs` |
| UI to service request files | `crates/nestlocal/src/nlclient/settings_ui.rs` |
| MQTT client and topics | `crates/nestlocal/src/mqtt/` |
| Wake on network traffic | `crates/nestlocal/src/system/wake.rs` |
| Remote mode, base detection | `crates/nestlocal/src/thermostat/remote.rs` |
| Existing mDNS responder (announces only) | `crates/nestlocal/src/matter/mod.rs` |

Useful facts:

- The Themes page already handles a list of any length with a checkmark. Other pages are limited to 5 rows. Start from Themes.
- The Matter pages are the model for pairing status.
- The UI and service exchange small files written atomically in a run-time directory. Follow the `schedule.request` pattern.
- Broker settings are read once at startup. Simplest approach: save the pairing outside the installer's options file, then restart the service.
- An unpaired unit has no broker, and the MQTT client only starts when one is configured. The fork must handle that state.
- The UI is a payload injected into Nest's closed `nlclient`. **It has no data relocations**, so constant tables of pointers won't work. Read `platform/common/nlclient/README.md` first.

### Fork maintenance

- Official updates need unfr0zen's signing key. Create your own with `unfr0zen-bundle keygen` and sign your bundles, or enable "allow unsigned updates" during setup.
- **Installing an official update removes the fork's pages.**
- Themes live separately and survive firmware updates.

### Upstreaming

- Open an issue first for anything large. Features are expected to work over MQTT, Zigbee and Matter, and on every generation, or to justify exceptions.
- **AI policy:** contributors must understand every line they submit, and must disclose the AI tool and which parts it wrote. Review Claude Code's work with that in mind before opening a pull request.
- A generic "extra options from the followed device" page is more likely to fit than a Mitsubishi-specific one.

## 9. Hardware checks

These can invalidate the USB plan, so do them early. They don't block the Atom software.

| Check | Pass condition |
|---|---|
| **H1 Fit** | Right-angle plug fits with the display fully seated, and the press action still works |
| **H2 Sensors** | With the base seated, no 24 VAC and USB power, temperature and humidity respond |
| **H3 Endurance** | One week on USB. Battery stays near 3.9 V and never falls below 3.6 V. `external_power` stays true |
| **H4 Heat bias** | Steady reading against a separate thermometer. Correct a constant error with `backplate_temperature_offset` (±5 °C) |
| **H5 Recovery** | After full discharge, the Nest restarts without help when power returns |

Evidence so far:

- unfr0zen treats USB power and a seated base as separate conditions, so H2 is a supported code path. [SOURCE]
- On a **2nd-gen** Nest, another project saw the display power the base and read its sensors with no HVAC wires. It also found the **USB port blocked when mounted**. That test ran on battery, not USB. [SOURCE: Nest-Home-Assistant bench test]
- No evidence was found of long-term USB operation on a 3rd-gen Nest.

Notes:

- Test with a cable that has its data wires connected. A power-only cable may charge slowly or not register. [UNVERIFIED]
- If H1 fails: a spacer with a 20-pin extension, or wires soldered to the port inside the display.
- Confirm with the inspector that both the supply and the in-wall low-voltage cable are acceptable. [UNVERIFIED]

### AtomS3 Lite

ESP32-S3FN8, 8 MB flash, 512 KB SRAM. Front button GPIO41, active low. RGB LED GPIO35 (WS2812, GRB). Grove port: G1, G2, 5 V, GND. Copy the CN105 pins from the production configuration. Holding the separate **reset** button for about 2 s enters download mode, so label the two clearly.

## 10. Milestones

### M0: repository and baseline

- Create the layout below. Fetch the pinned sources with `tools/fetch-sources.sh`.
- Import the current production Atom YAML, with secrets removed. **It is not in this bundle.**
- Compile it unchanged and record flash use and free memory.

**Done when** the baseline builds reproducibly on a pinned ESPHome release.

```
esphome/components/nest_link/   ESPHome component (from M1)
esphome/firmware/               Atom YAML, secrets.example.yaml
unfr0zen/UPSTREAM               pinned upstream commit
unfr0zen/patches/               the fork, as a patch series on that commit
unfr0zen/theme/minisplit/       included in the seed bundle
tools/fake_nest.py              simulated Nest client (from M1)
docs/protocol.md                section 5, kept current (from M1)
PLAN.md
```

The unfr0zen fork lives in this repository [OWNER], as patches on a pinned commit. See `unfr0zen/README.md`.

### M1: endpoint spike (settles D4)

- Build the minimal endpoint and a `fake_nest.py` that reproduces the Nest client: MQTT 5 attempt, 3.1.1 fallback, 54 retained messages, long silence, abrupt disconnects.
- Run it with stock muart, HA's API connection and OTA support.

**Done when** all hold on a spare Atom:

- 100 reconnects with no memory growth
- Largest free block and minimum free heap recorded, with a margin agreed before going on
- A connection silent for 85 minutes is kept, and one silent past 90 minutes is cleaned up
- muart's CN105 polling isn't disturbed

### M2: core bridge

Mode, target, status, room temperature, and the rules in section 6. Set `api: reboot_timeout: 0s`: ESPHome's default reboots the Atom after 15 min without an API client.

**Done when** simulator tests cover echoes, simultaneous edits, reconnects, °F rounding, clamping and stale room temperature, and HA being off changes nothing.

### M3: theme data and first real Nest

- Install stock unfr0zen in remote mode on one Nest. Take the installer's NAND backup first.
- Copy `theme/minisplit` to `/media/scratch/.unfr0zen/themes/` and choose it under Settings → Themes.
- Add the `remote_status == "none"` offline rule to the theme.

**Done when** Nest changes reach a mini-split and back, and errors and offline state display. Measure touch-to-action delay with the Nest awake and asleep.

### M4: pairing on the Atom

Button, LED, window, stored login, replacement, HA button, mDNS advertisement.

**Done when** an unknown login is refused outside the window, and re-pairing never loses the old Nest on failure.

### M5: Nest fork, fan and vane pages

Fan first, end to end, then Vane and Wide vane.

**Done when** the menu works on hardware, unsupported options are hidden, and a disconnected Atom produces a clear error.

### M6: Nest fork, pairing pages

mDNS search, device list, saved pairing, rediscovery after an address change, manual address.

**Done when** a factory-fresh pair connects without typing an address, and survives the Atom changing its IP address.

### M7: soak and rollout

Two weeks in one room, including HA outages, Wi-Fi outages and power cuts. Then roll out room by room, keeping the previous Atom firmware ready to restore.

## 11. Pinned sources

| Repository | Commit | Notes |
|---|---|---|
| [unfr0zen](https://github.com/unfr0zen/unfr0zen) | `2b62d5e` | GPLv3, changes daily |
| [homeassistant-unfr0zen](https://github.com/unfr0zen/homeassistant-unfr0zen) | `811469d` | GPL-3.0-or-later; `follow.py` is the sync reference |
| [muart esphome-components](https://github.com/muart-group/esphome-components) | `33d492e` | No license file found. Moved from `5a1c7a2` on 2026-12-31 to get the itp-packet pin below, plus one MHK2 fix |
| [itp-packet](https://github.com/muart-group/itp-packet) | tag `v2.1.1`, `622d496` | MIT. muart pins this tag from `33eab3f` on; before that it followed the `v2` **branch**. Same code as `064cb68`, the branch head this plan was checked against |
| [ESPHome](https://github.com/esphome/esphome) | `6b24b5f` (2027.1.0-dev) | Read for reference. Build on a release; 2026.12.3 was the newest tag seen |
| [esp-protocols](https://github.com/espressif/esp-protocols) | `f180689` | Mosquitto port |
| [Nest-Home-Assistant](https://github.com/Moinster/Nest-Home-Assistant) | `e84f4f2` | USB and base bench test |

**Licensing:** code ported from `follow.py` carries the GPL. With no license file in muart, ask its maintainers before distributing binaries that include it.

## 12. What's in the bundle

Paths are as shipped in the bundle. Here, the theme, preview, render script and patches sit under `unfr0zen/` (patches in `test-patches/`), and `theme/common/` is taken from the unfr0zen checkout instead of being copied.

| Path | Contents | Status |
|---|---|---|
| `theme/minisplit/` | Home screen theme, with Figtree fonts and their license | All 22 scenes render and come to rest in unfr0zen's engine [RUN]. Not run on a Nest |
| `theme/common/` | unfr0zen's helper modules, needed only for rendering. Don't install them | Copied unchanged, GPLv3 |
| `preview/images/` | Contact sheets: three badges, four badges, alerts, edge cases | |
| `preview/scenes.json` | Test data for the scenes | |
| `tools/render-theme.sh` | Re-renders the scenes against an unfr0zen checkout | Tested from a clean copy [RUN] |
| `tools/fetch-sources.sh` | Clones the pinned sources | Tested [RUN] |
| `patches/theme-preview-test.patch` | Rendering test, applied and removed by the script | Applies at the pinned commit |
| `patches/measure-announcement-test.patch` | Reproduces the 54-message, 32 KB measurement | Applies at the pinned commit |

There is **no ESPHome component or Nest fork code yet**.

## 13. Open questions

1. Does the right-angle plug fit behind a seated 3rd-gen display?
2. Which ESPHome version and CN105 pins does the production configuration use?
3. How much memory is left with muart, the endpoint and HA's API all running?
4. What does CN105 report when another room holds the outdoor unit in the opposite mode?
5. Does a 3rd-gen Nest sleep while on USB power? This affects delay and heat.
6. Are the Nests and Atoms on the same network segment, with client isolation off?
7. Can Heat•Cool be hidden while both Heat and Cool remain available?

## 14. Suggested first prompt for Claude Code

> Read PLAN.md fully. Start with M0, then M1. Before writing code, run `tools/fetch-sources.sh` and confirm the facts in section 4 against the source. I'll provide my production Atom YAML. Work only with a spare Atom, and don't flash anything without asking me. Treat items marked [PROPOSED] as open to challenge, and tell me when the source contradicts the plan.
