#Requires -Version 5.1
# Run in a fresh Windows PowerShell process after building Release.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Use Windows PowerShell (powershell.exe) to load the .NET Framework build of HarmonyX.'
}

function Assert-Condition([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$project = Join-Path $PSScriptRoot '..\src\TyrannyAchievementEnabler\TyrannyAchievementEnabler.csproj'
$properties = dotnet msbuild $project -nologo -p:Configuration=Release -getProperty:TyrannyManagedDir,BepInExCoreDir,TargetPath,Version
if ($LASTEXITCODE -ne 0) { throw 'Could not read the project properties.' }
$paths = ($properties | Out-String | ConvertFrom-Json).Properties
$managed = $paths.TyrannyManagedDir
$gameAssembly = Join-Path $managed 'Assembly-CSharp.dll'
Assert-Condition (Test-Path -LiteralPath $paths.TargetPath) 'Build the solution in Release first.'
Assert-Condition ((Get-Item -LiteralPath $gameAssembly).VersionInfo.FileVersion -eq '1.2.1.160') 'The offline tracker fixture targets Tyranny 1.2.1.160.'

foreach ($name in 'Mono.Cecil', 'MonoMod.Utils', 'MonoMod.RuntimeDetour', '0Harmony', 'BepInEx') {
    [void][Reflection.Assembly]::LoadFrom((Join-Path $paths.BepInExCoreDir "$name.dll"))
}
foreach ($name in 'UnityEngine', 'Assembly-CSharp-firstpass', 'Assembly-CSharp') {
    [void][Reflection.Assembly]::LoadFrom((Join-Path $managed "$name.dll"))
}

$plugin = [Reflection.Assembly]::LoadFrom($paths.TargetPath)
Assert-Condition ($plugin.ImageRuntimeVersion -eq 'v2.0.50727') 'Unexpected plugin runtime.'
$metadata = $plugin.GetType('TyrannyAchievementEnabler.Plugin').GetCustomAttributes([BepInEx.BepInPlugin], $false)[0]
Assert-Condition ($metadata.Version.ToString() -eq $paths.Version) 'BepInEx and project versions differ.'
$patch = $plugin.GetType('TyrannyAchievementEnabler.Patches.IRoll20sPatch', $true)
$privateStatic = [Reflection.BindingFlags]'NonPublic, Static, DeclaredOnly'
$target = [Game.CommandLine].GetMethod('IRoll20s', [Reflection.BindingFlags]'Public, Static, DeclaredOnly')
$setter = [AchievementTracker].GetProperty('DisableAchievements').GetSetMethod()
$singleton = [AchievementTracker].GetField('m_instance', $privateStatic)
$messages = [SDK.CommandLine].Assembly.GetType('Console').GetField('m_MessageBuffer', $privateStatic)
$logger = [BepInEx.Logging.ManualLogSource]::new('Offline test')
$harmony = [HarmonyLib.Harmony]::new($metadata.GUID)

function Reset-TestTracker {
    # There is no native Unity player in this process. In Unity 5.4.4p4 the null check
    # only compares m_CachedPtr to zero. This sentinel is never dereferenced.
    $tracker = [Runtime.Serialization.FormatterServices]::GetUninitializedObject([AchievementTracker])
    [UnityEngine.Object].GetField('m_CachedPtr', 'Public, NonPublic, Instance').SetValue($tracker, [IntPtr]1)
    $singleton.SetValue($null, $tracker)
    [SDK.GameState]::CheatsEnabled = $false
}

function Assert-Toggle([bool]$Enabled, $Disabled) {
    $target.Invoke($null, @())
    Assert-Condition ([SDK.GameState]::CheatsEnabled -eq $Enabled) 'Cheats did not toggle.'
    if ($null -ne $Disabled) {
        Assert-Condition ([AchievementTracker]::Instance.DisableAchievements -eq $Disabled) 'Unexpected achievement eligibility.'
    }
    $expected = if ($Enabled) { 'Cheats Enabled - Warning - Achievements disabled for this game.' } else { 'Cheats Disabled' }
    Assert-Condition ($messages.GetValue($null)[-1].m_message -ceq $expected) 'Console text changed.'
}

function Assert-SameInstruction($Actual, $Expected, [string]$Context) {
    Assert-Condition ($Actual.opcode -eq $Expected.opcode -and
        [object]::Equals($Actual.operand, $Expected.operand) -and
        $Actual.labels.Count -eq $Expected.labels.Count -and
        $Actual.blocks.Count -eq $Expected.blocks.Count) "Changed instruction in $Context."
    for ($j = 0; $j -lt $Expected.labels.Count; $j++) {
        Assert-Condition ($Actual.labels[$j].Equals($Expected.labels[$j])) "Changed branch target in $Context."
    }
    for ($j = 0; $j -lt $Expected.blocks.Count; $j++) {
        Assert-Condition ($Actual.blocks[$j].Equals($Expected.blocks[$j])) "Changed exception boundary in $Context."
    }
}

function Assert-RejectedIL([string]$Name, [scriptblock]$Change) {
    $code = [HarmonyLib.PatchProcessor]::GetOriginalInstructions($target)
    & $Change $code
    $before = @($code | ForEach-Object { [HarmonyLib.CodeInstruction]::new($_) })
    $result = $patch.GetMethod('Transpiler', $privateStatic).Invoke($null, (,$code))
    Assert-Condition (-not $patch.GetField('matched', $privateStatic).GetValue($null)) "Accepted $Name."
    Assert-Condition ($result.Count -eq $before.Count) "Changed instruction count for $Name."
    for ($i = 0; $i -lt $result.Count; $i++) {
        Assert-SameInstruction $result[$i] $before[$i] $Name
    }
    "PASS  Preserved incoming IL for $Name."
}

try {
    Reset-TestTracker
    Assert-Toggle $true $true
    Assert-Toggle $false $true
    'PASS  The original command disables achievements and the flag stays set.'

    $original = [HarmonyLib.PatchProcessor]::GetOriginalInstructions($target)
    $calls = @($original | Where-Object { $setter.Equals($_.operand) })
    Assert-Condition ($calls.Count -eq 1) 'Expected one original setter call.'
    $end = $original.IndexOf($calls[0])
    $applied = $patch.GetMethod('Apply', $privateStatic).Invoke($null, @($harmony, $logger))
    Assert-Condition $applied 'Harmony failed to apply the plugin.'
    $targets = @($harmony.GetPatchedMethods())
    Assert-Condition ($targets.Count -eq 1 -and $targets[0].Equals($target)) 'Unexpected Harmony target.'
    $current = [HarmonyLib.PatchProcessor]::GetCurrentInstructions($target)
    Assert-Condition ($current.Count -eq $original.Count) 'Instruction count changed.'
    for ($i = 0; $i -lt $current.Count; $i++) {
        if ($i -ge $end - 2 -and $i -le $end) {
            Assert-Condition ($current[$i].opcode -eq [Reflection.Emit.OpCodes]::Nop -and $null -eq $current[$i].operand) 'Expected nop.'
        } else {
            Assert-SameInstruction $current[$i] $original[$i] "IRoll20s() at index $i"
        }
    }
    'PASS  Only the three assignment instructions changed in Game.CommandLine.IRoll20s().'

    Reset-TestTracker
    1..3 | ForEach-Object { Assert-Toggle $true $false; Assert-Toggle $false $false }
    [AchievementTracker]::Instance.DisableAchievements = $true
    Assert-Toggle $true $true
    Assert-Toggle $false $true
    $singleton.SetValue($null, $null)
    Assert-Toggle $true $null
    Assert-Toggle $false $null
    'PASS  Repeated toggles, original messages, existing blocks and a missing tracker.'

    Reset-TestTracker
    [SDK.CommandLine]::IRoll20s()
    Assert-Condition ([SDK.GameState]::CheatsEnabled -and $messages.GetValue($null)[-1].m_message -ceq 'Cheats Enabled') 'SDK command changed.'
    [SDK.CommandLine]::IRoll20s()
    Assert-Condition (-not [SDK.GameState]::CheatsEnabled -and -not [AchievementTracker]::Instance.DisableAchievements) 'SDK toggle failed.'
    'PASS  The separate SDK.CommandLine.IRoll20s() still behaves as originally implemented.'

    $shifted = [HarmonyLib.PatchProcessor]::GetOriginalInstructions($target)
    $shifted.Insert(0, [HarmonyLib.CodeInstruction]::new([Reflection.Emit.OpCodes]::Nop))
    $result = $patch.GetMethod('Transpiler', $privateStatic).Invoke($null, (,$shifted))
    Assert-Condition ($result.Count -eq $current.Count + 1 -and $result[0].opcode -eq [Reflection.Emit.OpCodes]::Nop) 'Lost preceding instruction.'
    for ($i = 0; $i -lt $current.Count; $i++) {
        Assert-SameInstruction $result[$i + 1] $current[$i] "shifted IL at index $i"
    }
    'PASS  The transpiler finds a shifted assignment without fixed offsets.'

    Assert-RejectedIL 'a missing setter' { param($code) $code.RemoveAt($end) }
    Assert-RejectedIL 'duplicate assignments' { param($code) $code.AddRange($code.GetRange($end - 2, 3)) }
    Assert-RejectedIL 'a false assignment' { param($code) $code[$end - 1].opcode = [Reflection.Emit.OpCodes]::Ldc_I4_0 }
    Assert-RejectedIL 'a different getter' { param($code) $code[$end - 2].operand = $code[0].operand }
    Assert-RejectedIL 'an incoming branch' { param($code) $code[$end].labels.Add([Reflection.Emit.Label]::new()) }
    Assert-RejectedIL 'an exception boundary' {
        param($code)
        $code[$end - 1].blocks.Add([HarmonyLib.ExceptionBlock]::new([HarmonyLib.ExceptionBlockType]::BeginExceptionBlock))
    }
    Assert-RejectedIL 'an instruction prefix' {
        param($code)
        $code.Insert($end - 2, [HarmonyLib.CodeInstruction]::new([Reflection.Emit.OpCodes]::Tailcall))
    }
} finally {
    $harmony.UnpatchSelf()
    $logger.Dispose()
}

Reset-TestTracker
Assert-Toggle $true $true
'PASS  Removing the plugin restores the original behavior.'
