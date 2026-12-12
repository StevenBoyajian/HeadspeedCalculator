# Headspeed Calculator V2.2.2

Copyright (C) 2026 StevenBoyajian — https://github.com/StevenBoyajian

GNU General Public License version 3 or (at your option) any later version. See LICENSE. Provided without warranty.

## Install
Copy HeadSpeed.lua to /SCRIPTS/TOOLS/ on your RadioMaster TX16S MK3 SD card, replacing the previous version. Requires EdgeTX firmware with Lua LVGL support. Open SYS > Tools > Headspeed Calculator.

## Setup
Tap the white gear icon next to Exit. Native focus outlines may appear when the control has focus. Defaults, Voltages, Governor and About tabs use native LVGL controls. Use the scroll wheel on number editors or # for direct numeric entry. Save applies the entire edited configuration to the calculator and persists it. Cancel discards staged edits. Save current as default copies the current calculator inputs into the draft; then press Save. Load saved defaults discards unsaved setup edits and returns to the calculator with saved values. Restore factory defaults stages the original values; press Save to confirm. Reset ESC restores the saved ESC percentage.

Settings use two alternating files, HeadSpeed.cfg and HeadSpeed.bak, in /SCRIPTS/TOOLS/. No model settings are modified. The last valid saved record is loaded when the tool starts. Keep both files when backing up saved settings. The tool uses factory defaults if neither record is valid.

Factory drivetrain: 12S LiPo, 535 Kv, 13T pinion, 125T main gear, 80% ESC output. LiPo voltage assumptions (fresh high, fresh low, baseline, end): 3.90, 3.85, 3.80, 3.70 V/cell. HV: 4.00, 3.95, 3.90, 3.80. Governor guidance thresholds: 60%, 85%.

Voltage entries are estimated operating voltages, not charge or discharge instructions. Calculations ignore motor and drivetrain losses. Verify actual RPM and manufacturer operating limits. Governor thresholds are configurable guidance, not universal operating limits.

## Validation
This revision is checked with desktop Lua and simulated LVGL callbacks for initialization, navigation and calculation. Actual MK3 rendering, persistence and interaction require radio testing. Review source provenance and third-party licensing obligations before public redistribution.

## Upgrade from V2.2
Existing saved settings remain unchanged, including saved motor Kv. To use the new 535 Kv default, edit and save Defaults or restore factory defaults and press Save. The setup icon uses native LVGL line objects inside a button; actual appearance and focus behavior require radio verification.

## V2.2.2 visual refinement
Smaller gear graphic, adjusted for MK3 native button padding. Header controls are created after calculator inputs to avoid selecting Setup first. The native focus outline is intentionally retained when a control is focused; the physical appearance and initial focus still need radio verification. No settings or calculation changes.
