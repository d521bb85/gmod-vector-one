-- Vector One | single-player, gm_construct only
if not game.SinglePlayer() or game.GetMap() ~= "gm_construct" or engine.ActiveGamemode() ~= "sandbox" then
    return
end
if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("vectorone/timeline.lua")
    AddCSLuaFile("vectorone/cockpit.lua")
    AddCSLuaFile("vectorone/structure.lua")
    include("vectorone/flight.lua")
else
    include("vectorone/structure.lua")
    include("vectorone/cockpit.lua")
end
