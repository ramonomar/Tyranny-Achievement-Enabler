using System;
using System.Collections.Generic;
using System.Reflection;
using System.Reflection.Emit;
using BepInEx.Logging;
using HarmonyLib;

namespace TyrannyAchievementEnabler.Patches
{
    internal static class IRoll20sPatch
    {
        private static ManualLogSource log;
        private static bool matched;

        internal static bool Apply(Harmony harmony, ManualLogSource logger)
        {
            log = logger;
            matched = false;

            // SDK.CommandLine declares a different method with the same name and signature.
            MethodInfo target = typeof(Game.CommandLine).GetMethod(
                nameof(Game.CommandLine.IRoll20s),
                BindingFlags.Public | BindingFlags.Static | BindingFlags.DeclaredOnly,
                null, Type.EmptyTypes, null);

            if (target == null || target.ReturnType != typeof(void) || target.ContainsGenericParameters)
                throw new MissingMethodException("Expected public static void Game.CommandLine.IRoll20s().");

            var existing = Harmony.GetPatchInfo(target);
            if (existing != null && existing.Owners.Count != 0)
                log.LogWarning("Other Harmony patches already target IRoll20s(). Checking the incoming IL.");

            var transpiler = new HarmonyMethod(typeof(IRoll20sPatch), nameof(Transpiler));
            MethodInfo replacement = harmony.Patch(target, transpiler: transpiler);
            return replacement != null && matched;
        }

        private static IEnumerable<CodeInstruction> Transpiler(IEnumerable<CodeInstruction> instructions)
        {
            // Harmony can rerun the transpiler when another mod patches this command.
            matched = false;
            var code = new List<CodeInstruction>(instructions);
            var tracker = typeof(AchievementTracker);
            var instance = AccessTools.DeclaredPropertyGetter(tracker, nameof(AchievementTracker.Instance));
            var setter = AccessTools.DeclaredPropertySetter(tracker, nameof(AchievementTracker.DisableAchievements));

            if (instance == null || !instance.IsStatic || instance.ReturnType != tracker ||
                instance.GetParameters().Length != 0 || setter == null || setter.IsStatic ||
                setter.ReturnType != typeof(void) || setter.GetParameters().Length != 1 ||
                setter.GetParameters()[0].ParameterType != typeof(bool))
            {
                log.LogWarning("Unexpected AchievementTracker accessors. Leaving IRoll20s() unchanged.");
                return code;
            }

            // Count all references to the setter before changing anything, even unfamiliar forms.
            int count = 0;
            int end = -1;
            for (int i = 0; i < code.Count; i++)
            {
                if (setter.Equals(code[i].operand))
                {
                    count++;
                    end = i;
                }
            }

            if (count != 1 || end < 2 || code[end].opcode != OpCodes.Callvirt ||
                code[end - 1].opcode != OpCodes.Ldc_I4_1 || code[end - 2].opcode != OpCodes.Call ||
                !instance.Equals(code[end - 2].operand))
            {
                log.LogWarning("Expected one DisableAchievements = true assignment. Found " + count +
                    " setter reference(s) with incompatible IL. Leaving IRoll20s() unchanged.");
                return code;
            }

            int start = end - 2;
            if (start > 0 && code[start - 1].opcode.OpCodeType == OpCodeType.Prefix)
            {
                log.LogWarning("Unexpected instruction prefix. Leaving IRoll20s() unchanged.");
                return code;
            }

            for (int i = start; i <= end; i++)
            {
                if (code[i].labels.Count != 0 || code[i].blocks.Count != 0)
                {
                    log.LogWarning("Unexpected branch or exception boundary. Leaving IRoll20s() unchanged.");
                    return code;
                }
            }

            // The getter and true push two values. The instance setter consumes both.
            // Replacing all three together preserves the stack and the original console messages.
            for (int i = start; i <= end; i++)
                code[i] = new CodeInstruction(OpCodes.Nop);

            matched = true;
            log.LogInfo("Neutralized one DisableAchievements = true assignment in IRoll20s().");
            return code;
        }
    }
}
