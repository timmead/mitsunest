# Mitsunest

Use an unlocked 3rd-gen Nest Learning Thermostat, running [unfr0zen](https://github.com/unfr0zen/unfr0zen), as the wall controller for a Mitsubishi heat pump. An M5Stack AtomS3 Lite on the indoor unit's CN105 port runs ESPHome with [muart's component](https://github.com/muart-group/esphome-components) and talks to the Nest directly over Wi-Fi.

Nothing here has run on hardware yet. [PLAN.md](PLAN.md) has the design, the milestones and the open questions.

| Path | Contents |
|---|---|
| `esphome/components/` | The `nest_link` ESPHome component. Empty until milestone M1 |
| `esphome/firmware/` | Atom configurations |
| `unfr0zen/` | Our changes to unfr0zen: patches on a pinned commit, and the Mini Split theme. See [its README](unfr0zen/README.md) |
| `tools/fetch-sources.sh` | Clones every reference repository at its pinned commit into `upstream/` |

## Build the Atom firmware

```sh
pip install -r esphome/requirements.txt
cp esphome/firmware/secrets.example.yaml esphome/firmware/secrets.yaml
esphome compile esphome/firmware/reference.yaml
```

`reference.yaml` is a stand-in with placeholder CN105 pins, for proving the toolchain. Don't flash it. This repository is public: keep credentials in `secrets.yaml`, which git ignores.

## Licensing

`unfr0zen/` is GPL-3.0 ([its license](unfr0zen/LICENSE)), except the Figtree fonts, which are under the [SIL Open Font License](unfr0zen/theme/minisplit/fonts/OFL-Figtree.txt). Everything else is Apache-2.0 ([LICENSE](LICENSE)). muart's component has no license file, so don't publish firmware binaries that contain it.
