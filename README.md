# FOH Live Meters

A REAPER meter panel for live multitrack recording and playback. It shows input levels, peak hold, remaining recording time, and project position in one window.

## Requirements

- [REAPER 7.86 or later](https://www.reaper.fm/download.php) for the built-in `.ReaperPkg` installer. [REAPER release notes](https://www.reaper.fm/whatsnew.txt)
- The macOS Apple Silicon build requires an Apple Silicon Mac running the ARM64 version of REAPER. The package includes the native `reaper_foh_input.dylib` extension for reading live hardware inputs.
- ReaPack and SWS are unnecessary. The topmost pin is optional and available when js_ReaScriptAPI is installed.

## Install on a clean system

1. Follow the `.reaperpkg` download link in the [latest release](https://github.com/Jurgerius/FOH-Live-Meters/releases/latest). In Safari, if the download opens automatically, turn off **Safari → Settings → General → Open “safe” files after downloading** and download the file again.
2. Open REAPER and choose **Actions → Show action list**. Search for **Install Package**, run the action, and select the downloaded `.ReaperPkg` file. Keep the package intact. If the browser extracted it automatically, download the original file again.
3. Restart REAPER so it loads the bundled extension.
4. Open the **Action List** and run **Script: FOH_Live_Meters_Native.lua**. Select your audio interface in **Preferences → Audio → Device** and assign hardware inputs to the tracks you want to monitor.

### Troubleshooting

| Symptom | What to check |
| --- | --- |
| The **Install Package** action is missing | Check **Help → About REAPER** and update to 7.86 or later. |
| REAPER cannot read the package | Confirm you selected the original `.ReaperPkg` file and downloaded it completely. |
| The script opens but live inputs are unavailable | Restart REAPER after installation. On Apple Silicon, check that REAPER runs natively and that `UserPlugins/reaper_foh_input.dylib` exists under the active REAPER resource folder. Use **Options → Show REAPER resource path in explorer/finder** to locate it. |

## Using the panel

- **Meters only** shows vertical meters, with L and R grouped on a stereo track and a separate bar for each channel on multichannel tracks.
- **Meters + history** adds a waveform history for each channel. Stereo and multichannel histories share the space beneath their track meter.
- **Fit all meters** lays out the full project in the available window. Turn it off for standard-size meters and scrolling.
- Click a meter or peak readout to reset that channel's peak hold. **Option + click** resets all peak holds.
- Hover a meter or a history lane for its current level and held peak. Right-click the panel for docking and view options.

## Repository contents

The [Scripts](Scripts) directory contains the Lua panel and its settings action. The [installer](releases) includes both scripts and the compiled macOS ARM64 extension.
