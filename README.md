# Tyranny Achievement Enabler

Version 1.0.0 · Tyranny (2016) · Windows x64 · BepInEx 5

This plugin prevents the `iroll20s` console command from disabling achievements. You can still toggle cheats on and off. Tyranny checks the original requirements and handles each unlock.

> [!IMPORTANT]
> The console still displays **Cheats Enabled - Warning - Achievements disabled for this game.** Tyranny prints this hardcoded message whenever cheats are enabled. Check the [BepInEx log](#verify-the-installation) to confirm that the patch loaded.

## Existing saves

**Start with a new campaign or a save from before achievements were disabled.** The plugin leaves an existing block in place, including one inherited through New Game+.

To continue with the same save, see [Re-Enabling Achievements in Tyranny](https://www.reddit.com/r/TyrannyGame/comments/5eeeck/reenabling_achievements_in_tyranny/), a community guide on Reddit that explains how to edit the save manually. **Back up your `.savegame` file before editing it.**

Re-enabling achievements does not retroactively unlock any that Tyranny already marked as complete while achievements were disabled.

## Requirements

| Component | Tested version |
| --- | --- |
| Tyranny for Windows, Steam edition | 1.2.1.160, 64-bit |
| Unity runtime included with Tyranny | 5.4.4p4, Mono |
| BepInEx 5 for Unity Mono, x64 | 5.4.23.6 |
| HarmonyX supplied with BepInEx | 2.9.0.0 in `BepInEx\core\0Harmony.dll` |

The compiled plugin uses the game's runtime and BepInEx's copy of HarmonyX. The .NET SDK is only needed to build from source.

## Compatibility

The plugin has been tested only on Tyranny 1.2.1.160 (Steam, Windows x64). **The GOG edition has not been tested.**

The plugin does not check the game version or storefront. Other builds may work if BepInEx loads the plugin for `Tyranny.exe`, the required game methods are present, and `Game.CommandLine.IRoll20s()` contains the [expected instruction sequence](#how-it-works).

Before using `iroll20s` on an untested build, [check the BepInEx log](#verify-the-installation) to confirm that the patch is active.

## Installation

This repository contains source code, tests and documentation. [Build the plugin](#build-from-source) to obtain the DLL.

1. Close Tyranny. In Steam, open the game's local files and locate `Tyranny.exe`.
2. If BepInEx 5 x64 is already working, keep the existing installation. Otherwise, install the Unity Mono x64 build of BepInEx 5 in this directory, start the game once, then exit.
3. Create `BepInEx\plugins\TyrannyAchievementEnabler\` under the game directory.
4. Copy **only** `TyrannyAchievementEnabler.dll` into that folder. Keep one copy of the plugin under `BepInEx\plugins`.
5. Launch Tyranny and verify the log before using `iroll20s`.

Keep the original game assemblies and the BepInEx core files in place. The plugin has no runtime settings.

### Verify the installation

Open `BepInEx\LogOutput.log` from the latest launch. Look for these entries from `Tyranny Achievement Enabler`.

```text
Neutralized one DisableAchievements = true assignment in IRoll20s().
Harmony patch applied to Game.CommandLine.IRoll20s().
Achievement protection is active.
```

These lines confirm that the plugin applied its patch. They do not report the eligibility of a loaded save.

If the plugin reports inactive protection, an unexpected instruction pattern, or a later warning that it left the method unchanged, avoid using `iroll20s` on a campaign you want to keep eligible. Check your game version and any other mod that changes the same command. If there are no plugin entries, confirm that BepInEx starts and the DLL is under `BepInEx\plugins`.

## Build from source

Use a Windows machine with a local copy of Tyranny and BepInEx. The project targets .NET Framework 3.5 (`net35`, AnyCPU) and was built with .NET SDK 10.0.116. The first restore may require NuGet access for Microsoft's .NET Framework 3.5 reference assemblies. The game, BepInEx and HarmonyX references come from your installation.

From the repository root in PowerShell, create the local settings file once.

```powershell
Copy-Item -LiteralPath .\Directory.Build.local.props.example -Destination .\Directory.Build.local.props
```

Set `TyrannyDir` in `Directory.Build.local.props` to the folder containing `Tyranny.exe`. Git ignores this file. The default location is the Steam library under Program Files (x86). You can override the following MSBuild properties independently.

| Property | Default relative to the game folder | Local references |
| --- | --- | --- |
| `TyrannyManagedDir` | `Data\Managed` | `Assembly-CSharp.dll`, `Assembly-CSharp-firstpass.dll`, `UnityEngine.dll` |
| `BepInExCoreDir` | `BepInEx\core` | `BepInEx.dll`, `0Harmony.dll` |

```powershell
dotnet build .\TyrannyAchievementEnabler.sln --configuration Release
```

For a one-off build, you can specify the game directory on the command line.

```powershell
$gameDir = Read-Host 'Enter the full path to the folder containing Tyranny.exe'
dotnet build .\TyrannyAchievementEnabler.sln -c Release "-p:TyrannyDir=$gameDir"
```

The build produces `src\TyrannyAchievementEnabler\bin\Release\net35\TyrannyAchievementEnabler.dll`. Follow the installation steps to deploy it. Building does not change the game directory.

See [Testing](docs/Testing.md) for the automated checks and in-game verification procedure.

## How it works

One HarmonyX transpiler targets `Game.CommandLine.IRoll20s()`. It finds the call to `AchievementTracker.Instance`, the constant `true` and the call to the `DisableAchievements` setter. It replaces those three instructions with `nop` in memory. The getter and the constant supply both values consumed by the setter, keeping the evaluation stack balanced.

The plugin requires one unambiguous assignment and checks for unexpected branches and exception boundaries. If the pattern differs, it leaves the incoming instructions unchanged and logs a warning. The separate `SDK.CommandLine.IRoll20s()` method, the achievement tracker, save handling and Steam API remain untouched.

## Uninstallation

Close Tyranny, remove `BepInEx\plugins\TyrannyAchievementEnabler\TyrannyAchievementEnabler.dll` and restart the game. Leave BepInEx and any other mods installed. The original behavior returns on the next launch. Enabling cheats again without the plugin can permanently disable achievements for that campaign.
