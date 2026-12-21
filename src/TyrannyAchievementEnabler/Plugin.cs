using System;
using BepInEx;
using HarmonyLib;
using TyrannyAchievementEnabler.Patches;

namespace TyrannyAchievementEnabler
{
    [BepInPlugin(PluginId, "Tyranny Achievement Enabler", PluginVersion)]
    [BepInProcess("Tyranny.exe")]
    public sealed class Plugin : BaseUnityPlugin
    {
        private const string PluginId = "tyranny.achievementenabler";
        private const string PluginVersion = "1.0.0";
        private Harmony harmony;

        private void Awake()
        {
            Logger.LogInfo("Initializing version " + PluginVersion + ".");

            try
            {
                Logger.LogInfo("Unity " + UnityEngine.Application.unityVersion +
                    ", HarmonyX " + typeof(Harmony).Assembly.GetName().Version + ".");

                harmony = new Harmony(PluginId);
                if (IRoll20sPatch.Apply(harmony, Logger))
                {
                    Logger.LogInfo("Harmony patch applied to Game.CommandLine.IRoll20s().");
                    Logger.LogInfo("Achievement protection is active.");
                    return;
                }
            }
            catch (Exception error)
            {
                Logger.LogError("Failed to patch Game.CommandLine.IRoll20s(): " + error);
            }

            RemovePatch();
            Logger.LogWarning("Achievement protection is inactive. Using iroll20s may disable achievements.");
        }

        private void OnDestroy()
        {
            RemovePatch();
        }

        private void RemovePatch()
        {
            if (harmony == null)
                return;

            try
            {
                harmony.UnpatchSelf();
                harmony = null;
            }
            catch (Exception error)
            {
                Logger.LogError("Failed to remove the achievement patch: " + error);
            }
        }
    }
}
