# Tyranny Achievement Enabler

Tyranny Achievement Enabler prevents the `iroll20s` console command from disabling achievements. You can still toggle cheats on and off. **Tyranny** unlocks achievements when you meet the usual requirements.

> [!IMPORTANT]
> [Check the BepInEx log](#verify-the-installation) before using `iroll20s`. Tyranny displays the same warning whenever you enable cheats, even when the plugin is active.
>
> `Cheats Enabled - Warning - Achievements disabled for this game.`

## Existing saves

**Start a new campaign or load a save from before achievements were disabled.** The plugin leaves existing restrictions in place, including those inherited through New Game+.

To restore eligibility in an affected save, see the community guide [Re-Enabling Achievements in Tyranny](https://www.reddit.com/r/TyrannyGame/comments/5eeeck/reenabling_achievements_in_tyranny/). **Back up your `.savegame` file before editing it.**

Re-enabling achievements does not retroactively unlock any that Tyranny marked as complete while achievements were disabled.

## Requirements

| Component | Tested version |
| --- | --- |
| Tyranny for 64-bit Windows | `1.2.1.160` (Steam) |
| Unity Mono (included with Tyranny) | `5.4.4p4` |
| BepInEx 5 for Unity Mono (Windows x64) | `5.4.23.6` |
| HarmonyX (included with BepInEx) | `2.9.0.0` |

The plugin uses the game's runtime and the copy of HarmonyX in `BepInEx\core\0Harmony.dll`. You need the .NET SDK only to [build from source](#build-from-source).

## Compatibility

Testing covered only the Steam build listed above. **The GOG edition is untested.**

The plugin does not check the game version or storefront. BepInEx must be able to load the plugin for `Tyranny.exe`. The required game methods must be present, and `Game.CommandLine.IRoll20s()` must contain the [expected instruction sequence](#how-it-works).

## Installation

1. Close Tyranny and open the folder containing `Tyranny.exe`.
2. If you haven't installed BepInEx 5 yet, extract [`BepInEx_win_x64_5.4.23.6.zip`](https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.6/BepInEx_win_x64_5.4.23.6.zip) into the game folder, launch Tyranny once, and close it.
3. Download [`TyrannyAchievementEnabler-1.0.0.zip`](https://github.com/ramonomar/Tyranny-Achievement-Enabler/releases/download/v1.0.0/TyrannyAchievementEnabler-1.0.0.zip) and extract it into the game folder. Replace the old DLL if prompted.
4. Check that the DLL is at `BepInEx\plugins\TyrannyAchievementEnabler\TyrannyAchievementEnabler.dll`. Keep only one copy of this DLL under `BepInEx\plugins`.
5. Launch Tyranny and [verify the installation](#verify-the-installation) before using `iroll20s`.

The ZIP contains only the plugin DLL in its installation folder. Leave the game assemblies and BepInEx core files in place. No configuration is required.

### Verify the installation

Open `BepInEx\LogOutput.log` after launching Tyranny. Look for these messages from `Tyranny Achievement Enabler`.

```text
Neutralized one DisableAchievements = true assignment in IRoll20s().
Harmony patch applied to Game.CommandLine.IRoll20s().
Achievement protection is active.
```

These messages confirm that the plugin applied its patch. They do not tell you whether the loaded save is eligible for achievements.

**Do not use `iroll20s` unless protection is active.** Check for later warnings that the plugin left `IRoll20s()` unchanged. If the log reports an unexpected instruction pattern, check your game version and any other plugins that modify the same command.

If the log has no entries for the plugin, check that BepInEx loaded and that the DLL is under `BepInEx\plugins`.

## Uninstallation

1. Close Tyranny.
2. Delete `BepInEx\plugins\TyrannyAchievementEnabler\TyrannyAchievementEnabler.dll`. Leave BepInEx and your other plugins in place.
3. Launch Tyranny again.

Enabling cheats with `iroll20s` after removing the plugin can permanently disable achievements for that campaign.

## Build from source

Use a local installation of Tyranny with BepInEx 5 on Windows. The project targets .NET Framework 3.5 (`net35`, AnyCPU) and was built with .NET SDK `10.0.116`. The first build may need NuGet access to restore the .NET Framework 3.5 reference assemblies.

Open PowerShell in the repository root. By default, the build looks for Tyranny in Steam's library under `Program Files (x86)`. The installed plugin does not use this path.

Build the [solution](TyrannyAchievementEnabler.sln) in Release mode.

```powershell
dotnet build .\TyrannyAchievementEnabler.sln -c Release
```

If Tyranny is installed elsewhere, pass the folder containing `Tyranny.exe` as `TyrannyDir`.

```powershell
$gameDir = Read-Host 'Path to the folder containing Tyranny.exe'
dotnet build .\TyrannyAchievementEnabler.sln -c Release "-p:TyrannyDir=$gameDir"
```

To save the path for both builds and tests, copy the [example settings](Directory.Build.local.props.example) once and set `TyrannyDir` in `Directory.Build.local.props`. Git ignores this file.

```powershell
Copy-Item -LiteralPath .\Directory.Build.local.props.example -Destination .\Directory.Build.local.props
```

You can override either of these MSBuild properties independently.

| Property | Default relative to the game folder | Local references |
| --- | --- | --- |
| `TyrannyManagedDir` | `Data\Managed` | `Assembly-CSharp.dll`, `Assembly-CSharp-firstpass.dll`, `UnityEngine.dll` |
| `BepInExCoreDir` | `BepInEx\core` | `BepInEx.dll`, `0Harmony.dll` |

The build produces `src\TyrannyAchievementEnabler\bin\Release\net35\TyrannyAchievementEnabler.dll`. Building and testing leave the game folder unchanged.

To install your build, close Tyranny and copy the DLL to `BepInEx\plugins\TyrannyAchievementEnabler\`. Create the folder if needed.

### Running the tests

After building the plugin, run the [test script](tests/Test-Patch.ps1) with Windows PowerShell 5.1. If you use a custom game folder, set `TyrannyDir` in `Directory.Build.local.props` so the tests use the same folder as the build.

```powershell
powershell.exe -NoProfile -NonInteractive -File .\tests\Test-Patch.ps1
```

The tests use a temporary achievement tracker to check cheat toggles, existing restrictions, incompatible instruction sequences, and patch removal. See [Testing](docs/Testing.md) for the full list of checks and the in-game verification steps.

## How it works

The [plugin](src/TyrannyAchievementEnabler/Plugin.cs) patches `Assembly-CSharp.dll` in memory. The file on disk stays intact. The BepInEx plugin ID and HarmonyX patch owner are both `tyranny.achievementenabler`.

The [HarmonyX transpiler](src/TyrannyAchievementEnabler/Patches/IRoll20sPatch.cs) targets only `Game.CommandLine.IRoll20s()`. It looks for three instructions that set `AchievementTracker.Instance.DisableAchievements` to `true`. The getter and the constant push two values onto the evaluation stack, and the setter consumes both. Replacing all three instructions with `nop` keeps the stack balanced.

The plugin requires exactly one matching assignment and checks for unexpected prefixes, branch targets, and exception boundaries. If the pattern differs, it leaves the incoming instructions unchanged and logs a warning. The separate `SDK.CommandLine.IRoll20s()` method, the achievement tracker, save handling, and the Steam API remain untouched.
