# Testing Tyranny Achievement Enabler

## Automated checks

Run these commands from the repository root after configuring the local references in [the build instructions](../README.md#build-from-source).

```powershell
dotnet build .\TyrannyAchievementEnabler.sln -c Release -warnaserror
powershell.exe -NoProfile -NonInteractive -File .\tests\Test-Patch.ps1
```

Use Windows PowerShell 5.1 for the second command. The test loads the installed .NET Framework assemblies and HarmonyX into its own process. It reads the local paths from MSBuild. Use `Directory.Build.local.props` for a nondefault installation so that the build and the test use the same paths.

The test uses Tyranny 1.2.1.160 and a temporary tracker in memory. It invokes the real command directly, with a stand-in for Unity's native object lifetime check. It does not open the game, read saves or contact a platform service. A failed assertion terminates the script with an error.

The checks cover the following behavior.

| Case | Expected result |
| --- | --- |
| Before applying the patch | Enabling cheats sets the block. Disabling cheats leaves it set. |
| Applying the patch | Harmony targets only the method declared by `Game.CommandLine`. Exactly three instructions become `nop`. All other instructions and branch targets stay intact. |
| Repeated toggles | Cheats toggle, both original messages appear and the tracker stays eligible. |
| Preexisting block | The tracker stays blocked. |
| Missing tracker | The command still toggles cheats and prints the usual messages. |
| SDK method | The inherited command's separate implementation keeps its behavior. |
| Shifted instruction sequence | An earlier extra instruction does not prevent a valid match. |
| Incompatible IL | Missing or duplicate assignments, a different value or getter, branch targets, exception boundaries and prefixes leave the input unchanged. |
| Removing the patch | A fresh tracker is blocked again when cheats are enabled. |

## In-game checks

1. Install the Release DLL and open Tyranny. Check the current `BepInEx\LogOutput.log` for the success lines in the [README](../README.md#verify-the-installation). Check for later warnings as well.
2. Use a disposable new campaign that has never had cheats enabled. Keep a separate manual save from before the test. Avoid overwriting existing progress.
3. Run `iroll20s` in the console. Expect the original warning. Check that a harmless command gated by cheats is available. Run `iroll20s` again and expect `Cheats Disabled`.
4. Enable cheats again, save through the game in a new slot, then reload that save. The achievement block should remain clear. If inspecting a copy of the archive, open it read-only and check that the Boolean following `m_disableAchievements` under `AchievementTracker` in `MobileObjects.save` is `False`.
5. For an end-to-end check, meet the normal requirements of an achievement that has never been completed on this save or account. Confirm the platform notification or achievement list through the game. Do not grant, reset or simulate a platform unlock.
6. An already blocked campaign should remain blocked. Never use a valued campaign for an unpatched control test.

The automated checks cannot establish that a particular Steam account received an achievement. A successful plugin startup alone cannot establish the eligibility of a save.

## Version 1.0.0 integration result

On the Steam build 1.2.1.160, the plugin loaded in Unity 5.4.4p4. A temporary test at the main menu used an isolated `AchievementTracker` and passed `iroll20s` through `SDK.CommandLine.RunCommand` twice. Both toggle states and both original console messages matched expectations.

With cheats enabled, the game serialized the test tracker into an in-memory XML stream. The XML contained `m_disableAchievements=False`, and the game's deserializer returned the same Boolean. The test restored the console state and removed its tracker. The release contains only the preventive plugin.

This check did not load a campaign, write a save file or unlock a Steam achievement.
