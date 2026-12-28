<h1 align="center">Flight Deck</h1>

<p align="center">A full screen dashboard widget for <b>FrSky ETHOS</b>: model picture, flight battery, switch states, timers and all six trims on one screen.</p>

<p align="center">
<a href="https://github.com/yizhaq/FlightDeck/releases/download/v0.1-beta/FlightDeck_beta.zip"><b>⬇️ Download (beta)</b></a>
</p>

<p align="center"><img src="images/flightdeck_modes.png" alt="Colorful, Clean and Minimal styles" width="100%"></p>

> **Beta.** Developed on a Tandem X18RS with ETHOS 26.2.1 (800x480). Other radios and versions are untested.

## Features

- **Battery:** LiPo 2S / 3S / 4S / 6S, voltage, percentage, optional minimum, steady readout
- **Voice alerts:** at 70%, 40% and near critical (3.70 V per cell). The last one can be the voltage, your own sound file, or both. The panel flashes red when critical
- **Voltage on demand:** press a switch to hear it (SJ by default)
- **Panels:** 2 or 4, choose from Engine, Gear, Flaps, Airbrake, Rates, Lights, sensors, flight timer and countdown
- **Timers:** started by a switch (SH by default). Press to start or stop, hold 2 seconds to reset
- **Trims:** all six, laid out like the radio, with the radio's own values (256 = 25%)
- **Saved settings:** everything you set is kept after a restart
- **Three styles:** Colorful, Clean and Minimal
- **Model picture:** BMP and PNG with transparency, or JPG


## Screenshots

*Renders from a simulation, not photos of a radio.*

<table>
<tr>
<td align="center" width="50%"><img src="images/screen_colorful.png" alt="Colorful"><br><sub>Colorful</sub></td>
<td align="center" width="50%"><img src="images/screen_clean.png" alt="Clean, 4 panels"><br><sub>Clean, 4 panels</sub></td>
</tr>
<tr>
<td align="center" width="50%"><img src="images/screen_minimal.png" alt="Minimal, 2 panels"><br><sub>Minimal, 2 panels</sub></td>
<td align="center" width="50%"><img src="images/screen_clean_4.png" alt="Clean, black background"><br><sub>Clean, black background</sub></td>
</tr>
<tr>
<td align="center" width="50%"><img src="images/screen_critical.png" alt="Critical battery: flashes red"><br><sub>Critical battery: flashes red</sub></td>
<td align="center" width="50%"><img src="images/screen_gear.png" alt="Panel setup"><br><sub>Panel setup</sub></td>
</tr>
<tr>
<td align="center" width="50%"><img src="images/screen_countdown.png" alt="Countdown setup"><br><sub>Countdown setup</sub></td>
<td width="50%"></td>
</tr>
</table>

<details>
<summary><b>Layouts</b></summary>

<p align="center"><img src="images/flightdeck_layouts.png" alt="Layouts" width="600"></p>

</details>

<details>
<summary><b>Setup windows</b></summary>

<p align="center"><img src="images/flightdeck_popups.png" alt="Setup windows" width="600"></p>

</details>

<details>
<summary><b>Battery states</b></summary>

<p align="center"><img src="images/flightdeck_battery.png" alt="Battery states" width="600"></p>

</details>

<details>
<summary><b>Background colours</b></summary>

<p align="center"><img src="images/flightdeck_colours.png" alt="Background colours" width="600"></p>

</details>

## Install

1. Download [FlightDeck_beta.zip](https://github.com/yizhaq/FlightDeck/releases/download/v0.1-beta/FlightDeck_beta.zip), extract it and copy the `FlightDeck` folder to `scripts/` on the radio.
2. Restart the radio.
3. Add a new screen, choose a full screen layout and select **Flight Deck**.
4. Open the widget settings and set the voltage source (default: ADC2) and cell count.

Put model pictures in `bitmaps/models/`.

## Using it

- **Tap a panel** to change its position count, direction and colours, or the countdown time. The window closes with RTN or by itself after 8 seconds.
- **Press SJ** to hear the current voltage.
- **Press SH** to start or stop a timer. Hold it for 2 seconds to reset.


## Settings

| Section | What you set |
|---|---|
| Screen style | Colorful, Clean or Minimal. Minimal follows the radio's own background |
| Background colour | Colour themes (Colorful and Clean) |
| Model image | Picture file from `bitmaps/models/` |
| Battery | Voltage source, cells, ratio and offset correction, show minimum |
| Sound and alerts | Voice alerts, last alert type, language, voice, read switch |
| Panels and timers | 2 or 4 panels, what each one shows, timer switches |
| Trims | Position, line or bar, colours, numbers, names, trim range |


## Tips

- Set **Trim range** to match your model's trim range (256 by default, which is 25%).
- After a battery swap, alerts are armed again once telemetry has been lost for 10 seconds.
- Levels already passed when you connect are not announced. A critical battery is.

## Reporting problems

Open an issue and include your radio model, ETHOS version, a photo of the screen and what you did before it happened.

## Safety

This widget is a display aid. It does not replace the radio's own low voltage alarms and failsafe settings. Check the readings against a meter before relying on them, and test on the bench with the propeller removed.

Unofficial community script, not affiliated with FrSky.
